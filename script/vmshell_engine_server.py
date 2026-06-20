#!/usr/bin/env python3
"""
VmShellPDF Engine Server.

This small HTTP service is the iOS-safe bridge to the same desktop conversion
stack used by the macOS build. iOS apps cannot execute LibreOffice, Ghostscript,
qpdf, Poppler, OCRmyPDF, or project Python helpers inside the app sandbox, so
the mobile app sends explicit user-initiated full-engine jobs here.
"""

from __future__ import annotations

import argparse
import csv
import html
import json
import os
import shutil
import subprocess
import sys
import tempfile
import textwrap
from email import policy
from email.parser import BytesParser
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Iterable
from urllib.parse import urlparse


ROOT = Path(__file__).resolve().parents[1]
VENV_BIN = ROOT / ".venv" / "bin"
DEFAULT_HOST = "127.0.0.1"
DEFAULT_PORT = 8777
SUPPORTED_FORMATS = {
    "doc",
    "docx",
    "xls",
    "xlsx",
    "ppt",
    "pptx",
    "txt",
    "pdf",
    "odt",
    "ods",
    "odp",
    "csv",
    "rtf",
}


def engine_path() -> str:
    parts = [
        str(VENV_BIN),
        "/Applications/LibreOffice.app/Contents/MacOS",
        "/Applications/Collabora Office.app/Contents/MacOS",
        "/opt/homebrew/bin",
        "/usr/local/bin",
        "/usr/bin",
        "/bin",
        "/usr/sbin",
        "/sbin",
        os.environ.get("PATH", ""),
    ]
    return ":".join(part for part in parts if part)


def env() -> dict[str, str]:
    result = dict(os.environ)
    result["PATH"] = engine_path()
    return result


def which(name: str) -> str | None:
    if name == "python":
        candidates = [VENV_BIN / "python", VENV_BIN / "python3"]
        for candidate in candidates:
            if candidate.exists() and os.access(candidate, os.X_OK):
                return str(candidate)
    if name == "soffice":
        for candidate in [
            "/Applications/LibreOffice.app/Contents/MacOS/soffice",
            "/Applications/Collabora Office.app/Contents/MacOS/soffice",
        ]:
            if Path(candidate).exists() and os.access(candidate, os.X_OK):
                return candidate
    return shutil.which(name, path=engine_path())


def require(name: str) -> str:
    found = which(name)
    if not found:
        raise RuntimeError(f"Missing engine '{name}'. Run script/bootstrap_conversion_engines.sh first.")
    return found


def run(args: list[str], cwd: Path | None = None) -> str:
    proc = subprocess.run(
        args,
        cwd=str(cwd) if cwd else None,
        env=env(),
        text=True,
        capture_output=True,
        check=False,
    )
    if proc.returncode != 0:
        detail = "\n".join(part for part in [proc.stdout, proc.stderr] if part).strip()
        raise RuntimeError(detail or f"{args[0]} exited with {proc.returncode}")
    return proc.stdout


def safe_name(name: str) -> str:
    clean = "".join(ch if ch.isalnum() or ch in "._- " else "_" for ch in name).strip()
    return clean or "input"


def output_for(work: Path, source: Path, ext: str, suffix: str = "converted") -> Path:
    stem = source.stem or "document"
    return work / f"{stem}-{suffix}.{ext}"


def first_with_ext(directory: Path, ext: str) -> Path:
    matches = sorted(directory.glob(f"*.{ext}"))
    if not matches:
        raise RuntimeError(f"Conversion did not produce .{ext} output.")
    return matches[0]


def libreoffice_convert(source: Path, target_ext: str, work: Path) -> Path:
    out_dir = work / "lo"
    out_dir.mkdir(exist_ok=True)
    run([require("soffice"), "--headless", "--convert-to", target_ext, "--outdir", str(out_dir), str(source)])
    produced = first_with_ext(out_dir, target_ext)
    final = output_for(work, source, target_ext)
    shutil.copy2(produced, final)
    return final


def pdf_text(source: Path) -> str:
    pdftotext = require("pdftotext")
    out = source.with_suffix(".txt")
    run([pdftotext, str(source), str(out)])
    return out.read_text(encoding="utf-8", errors="replace")


def write_text(source: Path, target_ext: str, work: Path) -> Path:
    text = pdf_text(source)
    out = output_for(work, source, target_ext)
    if target_ext == "rtf":
        escaped = text.replace("\\", "\\\\").replace("{", "\\{").replace("}", "\\}")
        out.write_text(r"{\rtf1\ansi " + escaped.replace("\n", r"\par ") + "}", encoding="utf-8")
    else:
        out.write_text(text, encoding="utf-8")
    return out


def pdf_to_docx(source: Path, work: Path) -> Path:
    out = output_for(work, source, "docx")
    pdf2docx = which("pdf2docx")
    if pdf2docx:
        run([pdf2docx, "convert", str(source), str(out)])
        return out

    python = require("python")
    script = (
        "from pdf2docx import Converter\n"
        "import sys\n"
        "cv = Converter(sys.argv[1])\n"
        "cv.convert(sys.argv[2])\n"
        "cv.close()\n"
    )
    run([python, "-c", script, str(source), str(out)])
    return out


def pdf_tables(source: Path) -> list[list[str]]:
    python = require("python")
    payload = (
        "import json, pdfplumber, sys\n"
        "rows=[]\n"
        "with pdfplumber.open(sys.argv[1]) as pdf:\n"
        "    for page in pdf.pages:\n"
        "        tables = page.extract_tables() or []\n"
        "        for table in tables:\n"
        "            for row in table:\n"
        "                rows.append([(cell or '') for cell in row])\n"
        "print(json.dumps(rows))\n"
    )
    raw = run([python, "-c", payload, str(source)])
    rows = json.loads(raw or "[]")
    if not rows:
        text_rows = []
        for line in pdf_text(source).splitlines():
            columns = [part.strip() for part in line.replace("\t", "  ").split("  ") if part.strip()]
            if len(columns) > 1:
                text_rows.append(columns)
        rows = text_rows
    if not rows:
        raise RuntimeError("No table-like rows were extracted from the PDF.")
    return rows


def write_csv(source: Path, work: Path) -> Path:
    out = output_for(work, source, "csv")
    rows = pdf_tables(source)
    with out.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerows(rows)
    return out


def write_xlsx(source: Path, work: Path) -> Path:
    out = output_for(work, source, "xlsx")
    rows = pdf_tables(source)
    python = require("python")
    payload = (
        "import json, sys, xlsxwriter\n"
        "rows=json.loads(sys.stdin.read())\n"
        "book=xlsxwriter.Workbook(sys.argv[1])\n"
        "sheet=book.add_worksheet('Tables')\n"
        "for r,row in enumerate(rows):\n"
        "    for c,value in enumerate(row):\n"
        "        sheet.write(r,c,value)\n"
        "book.close()\n"
    )
    proc = subprocess.run(
        [python, "-c", payload, str(out)],
        input=json.dumps(rows),
        env=env(),
        text=True,
        capture_output=True,
        check=False,
    )
    if proc.returncode != 0:
        raise RuntimeError((proc.stdout + proc.stderr).strip() or "xlsxwriter failed")
    return out


def write_pptx(source: Path, work: Path) -> Path:
    out = output_for(work, source, "pptx")
    text = pdf_text(source)
    pages = [chunk.strip() for chunk in text.split("\f") if chunk.strip()] or [text.strip()]
    python = require("python")
    payload = (
        "import json, sys\n"
        "from pptx import Presentation\n"
        "prs=Presentation()\n"
        "blank=prs.slide_layouts[6]\n"
        "for index,page in enumerate(json.loads(sys.stdin.read()), start=1):\n"
        "    slide=prs.slides.add_slide(blank)\n"
        "    title=slide.shapes.add_textbox(914400, 457200, 7315200, 685800)\n"
        "    title.text_frame.text=f'Page {index}'\n"
        "    body=slide.shapes.add_textbox(914400, 1371600, 7315200, 4572000)\n"
        "    body.text_frame.word_wrap=True\n"
        "    body.text_frame.text=page[:2500]\n"
        "prs.save(sys.argv[1])\n"
    )
    proc = subprocess.run(
        [python, "-c", payload, str(out)],
        input=json.dumps(pages),
        env=env(),
        text=True,
        capture_output=True,
        check=False,
    )
    if proc.returncode != 0:
        raise RuntimeError((proc.stdout + proc.stderr).strip() or "python-pptx failed")
    return out


def html_to_pdf(source: Path, work: Path) -> Path:
    text = source.read_text(encoding="utf-8", errors="replace")
    html_file = work / f"{source.stem}.html"
    html_file.write_text(
        "<!doctype html><meta charset='utf-8'><style>"
        "body{font-family:-apple-system,BlinkMacSystemFont,Helvetica,Arial,sans-serif;line-height:1.45;}"
        "pre{white-space:pre-wrap;font-family:SFMono-Regular,Menlo,monospace;}"
        "</style><pre>"
        + html.escape(text)
        + "</pre>",
        encoding="utf-8",
    )
    return libreoffice_convert(html_file, "pdf", work)


def convert_file(source: Path, target: str, work: Path) -> Path:
    source_ext = source.suffix.lower().lstrip(".")
    if target not in SUPPORTED_FORMATS:
        raise RuntimeError(f"Unsupported target format: {target}")
    if source_ext == target:
        out = output_for(work, source, target, "copy")
        shutil.copy2(source, out)
        return out

    if source_ext == "pdf":
        if target == "txt":
            return write_text(source, "txt", work)
        if target == "rtf":
            return write_text(source, "rtf", work)
        if target == "csv":
            return write_csv(source, work)
        if target in {"xlsx", "xls", "ods"}:
            xlsx = write_xlsx(source, work)
            if target == "xlsx":
                return xlsx
            return libreoffice_convert(xlsx, target, work)
        if target in {"docx", "doc", "odt"}:
            docx = pdf_to_docx(source, work)
            if target == "docx":
                return docx
            return libreoffice_convert(docx, target, work)
        if target in {"pptx", "ppt", "odp"}:
            pptx = write_pptx(source, work)
            if target == "pptx":
                return pptx
            return libreoffice_convert(pptx, target, work)
        raise RuntimeError(f"Unsupported PDF target: {target}")

    if target == "pdf" and source_ext in {"txt", "csv"}:
        try:
            return libreoffice_convert(source, "pdf", work)
        except RuntimeError:
            return html_to_pdf(source, work)

    return libreoffice_convert(source, target, work)


def make_pdfa(source: Path, work: Path) -> Path:
    out = output_for(work, source, "pdf", "pdfa")
    run([
        require("ocrmypdf"),
        "--skip-text",
        "--output-type",
        "pdfa",
        "--optimize",
        "1",
        str(source),
        str(out),
    ])
    return out


def make_ocr(source: Path, work: Path) -> Path:
    out = output_for(work, source, "pdf", "ocr")
    language = os.environ.get("VMSHELL_OCR_LANGUAGES", "eng+chi_sim+chi_tra")
    run([
        require("ocrmypdf"),
        "--language",
        language,
        "--force-ocr",
        "--deskew",
        "--clean",
        "--optimize",
        "1",
        str(source),
        str(out),
    ])
    return out


def compress_pdf(source: Path, work: Path, preset: str = "screen") -> Path:
    out = output_for(work, source, "pdf", f"compressed-{preset}")
    settings = {
        "screen": "/screen",
        "print": "/printer",
        "archive": "/prepress",
    }.get(preset, "/screen")
    run([
        require("gs"),
        "-sDEVICE=pdfwrite",
        "-dCompatibilityLevel=1.7",
        f"-dPDFSETTINGS={settings}",
        "-dNOPAUSE",
        "-dQUIET",
        "-dBATCH",
        f"-sOutputFile={out}",
        str(source),
    ])
    return out


def merge_pdfs(files: list[Path], work: Path) -> Path:
    out = work / "VmShellPDF-merged.pdf"
    args = [require("qpdf"), "--empty", "--pages", *[str(file) for file in files], "--", str(out)]
    run(args)
    return out


def compare_documents(files: list[Path], work: Path) -> Path:
    if len(files) < 2:
        raise RuntimeError("Compare requires two files.")
    left, right = files[0], files[1]
    left_text = pdf_text(left) if left.suffix.lower() == ".pdf" else left.read_text(encoding="utf-8", errors="replace")
    right_text = pdf_text(right) if right.suffix.lower() == ".pdf" else right.read_text(encoding="utf-8", errors="replace")
    out = work / "VmShellPDF-diff.txt"
    lines = ["VmShellPDF Document Diff", f"Left: {left.name}", f"Right: {right.name}", ""]
    left_lines = left_text.splitlines()
    right_lines = right_text.splitlines()
    for index in range(max(len(left_lines), len(right_lines))):
        a = left_lines[index] if index < len(left_lines) else ""
        b = right_lines[index] if index < len(right_lines) else ""
        if a == b:
            lines.append(f"  {a}")
        else:
            if a:
                lines.append(f"- {a}")
            if b:
                lines.append(f"+ {b}")
    out.write_text("\n".join(lines), encoding="utf-8")
    return out


def dispatch(action: str, target: str, files: list[Path], fields: dict[str, str], work: Path) -> Path:
    if not files:
        raise RuntimeError("No input files were uploaded.")
    first = files[0]
    if action == "convert":
        return convert_file(first, target, work)
    if action == "pdfa":
        return make_pdfa(first, work)
    if action == "ocr":
        return make_ocr(first, work)
    if action == "compress":
        return compress_pdf(first, work, fields.get("preset", "screen"))
    if action == "table":
        if target == "xlsx":
            return write_xlsx(first, work)
        return write_csv(first, work)
    if action == "merge":
        return merge_pdfs(files, work)
    if action == "compare":
        return compare_documents(files, work)
    raise RuntimeError(f"Unsupported action: {action}")


class EngineHandler(BaseHTTPRequestHandler):
    server_version = "VmShellPDFEngine/1.0"

    def do_GET(self) -> None:
        parsed = urlparse(self.path)
        if parsed.path != "/health":
            self.send_error(HTTPStatus.NOT_FOUND, "Not found")
            return
        payload = {
            "ok": True,
            "formats": sorted(SUPPORTED_FORMATS),
            "engines": {
                name: bool(which(name))
                for name in ["soffice", "ocrmypdf", "tesseract", "gs", "qpdf", "pdftotext", "python"]
            },
        }
        self.send_json(payload)

    def do_POST(self) -> None:
        parsed = urlparse(self.path)
        if parsed.path != "/api/v1/convert":
            self.send_error(HTTPStatus.NOT_FOUND, "Not found")
            return

        token = os.environ.get("VMSHELL_ENGINE_TOKEN", "")
        if token:
            expected = f"Bearer {token}"
            if self.headers.get("Authorization") != expected:
                self.send_error(HTTPStatus.UNAUTHORIZED, "Invalid engine token")
                return

        try:
            fields, uploads = self.parse_multipart()
            action = fields.get("action", "convert").strip()
            target = fields.get("targetFormat", "pdf").strip().lower()
            with tempfile.TemporaryDirectory(prefix="vmshell-engine-") as tmp:
                work = Path(tmp)
                files = []
                for filename, data in uploads:
                    path = work / safe_name(filename)
                    path.write_bytes(data)
                    files.append(path)
                output = dispatch(action, target, files, fields, work)
                self.send_file(output)
        except Exception as exc:
            self.send_text(str(exc), HTTPStatus.BAD_REQUEST)

    def parse_multipart(self) -> tuple[dict[str, str], list[tuple[str, bytes]]]:
        content_type = self.headers.get("Content-Type", "")
        length = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(length)
        raw = (
            f"Content-Type: {content_type}\r\n"
            "MIME-Version: 1.0\r\n\r\n"
        ).encode("utf-8") + body
        message = BytesParser(policy=policy.default).parsebytes(raw)
        if not message.is_multipart():
            raise RuntimeError("Expected multipart/form-data.")

        fields: dict[str, str] = {}
        uploads: list[tuple[str, bytes]] = []
        for part in message.iter_parts():
            name = part.get_param("name", header="content-disposition")
            filename = part.get_filename()
            payload = part.get_payload(decode=True) or b""
            if filename:
                uploads.append((filename, payload))
            elif name:
                fields[name] = payload.decode("utf-8", errors="replace")
        return fields, uploads

    def send_json(self, payload: dict[str, object], status: HTTPStatus = HTTPStatus.OK) -> None:
        data = json.dumps(payload, ensure_ascii=False, indent=2).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def send_text(self, text: str, status: HTTPStatus) -> None:
        data = text.encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def send_file(self, path: Path) -> None:
        data = path.read_bytes()
        self.send_response(HTTPStatus.OK)
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Content-Disposition", f'attachment; filename="{path.name}"')
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, format: str, *args: object) -> None:
        sys.stderr.write("%s - %s\n" % (self.address_string(), format % args))


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Run the VmShellPDF desktop conversion engine server for iOS clients.",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=textwrap.dedent(
            """
            Examples:
              script/vmshell_engine_server.py --host 0.0.0.0 --port 8777
              VMSHELL_ENGINE_TOKEN=secret script/vmshell_engine_server.py
            """
        ),
    )
    parser.add_argument("--host", default=os.environ.get("VMSHELL_ENGINE_HOST", DEFAULT_HOST))
    parser.add_argument("--port", type=int, default=int(os.environ.get("VMSHELL_ENGINE_PORT", DEFAULT_PORT)))
    args = parser.parse_args()

    server = ThreadingHTTPServer((args.host, args.port), EngineHandler)
    print(f"VmShellPDF Engine Server listening on http://{args.host}:{args.port}")
    print("Health:", f"http://{args.host}:{args.port}/health")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
