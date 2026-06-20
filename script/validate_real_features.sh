#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_BUNDLE="${1:-$HOME/Applications/VmShellPDF.app}"
ENGINE_ROOT=""
if [[ -d "$APP_BUNDLE/Contents/Resources/Engines" ]]; then
  ENGINE_ROOT="$APP_BUNDLE/Contents/Resources/Engines"
fi

PATH_PARTS=()
if [[ -n "$ENGINE_ROOT" ]]; then
  PATH_PARTS+=("$ENGINE_ROOT/bin" "$ENGINE_ROOT/python-venv/bin" "$ENGINE_ROOT/LibreOffice/Contents/MacOS")
fi
PATH_PARTS+=("$ROOT_DIR/.venv/bin" "/opt/homebrew/bin" "/usr/local/bin" "/usr/bin" "/bin" "/usr/sbin" "/sbin" "$PATH")
export PATH="$(IFS=:; echo "${PATH_PARTS[*]}")"

PYTHON="$ROOT_DIR/.venv/bin/python"
if [[ -n "$ENGINE_ROOT" && -x "$ENGINE_ROOT/python-venv/bin/python" ]]; then
  PYTHON="$ENGINE_ROOT/python-venv/bin/python"
fi

WORK_DIR="$ROOT_DIR/work/validation-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$WORK_DIR"
REPORT="$WORK_DIR/report.txt"

log() {
  printf "%-26s %s\n" "$1" "$2" | tee -a "$REPORT"
}

require_cmd() {
  local name="$1"
  if ! command -v "$name" >/dev/null 2>&1; then
    log "$name" "missing"
    return 1
  fi
  log "$name" "$(command -v "$name")"
}

touch "$REPORT"
log "workspace" "$WORK_DIR"
log "python" "$PYTHON"

for cmd in soffice ocrmypdf tesseract gs qpdf pdftotext pdffonts; do
  require_cmd "$cmd"
done

"$PYTHON" - <<PY
from pathlib import Path
from PIL import Image, ImageDraw
import fitz
from docx import Document
from pptx import Presentation
from openpyxl import Workbook

work = Path("$WORK_DIR")

doc = fitz.open()
page = doc.new_page(width=612, height=792)
page.insert_text((72, 72), "VmShellPDF validation PDF", fontsize=18)
page.insert_text((72, 108), "Name    Department    Amount", fontsize=11)
rows = [
    ("Alice", "Finance", "1200"),
    ("Bob", "Engineering", "980"),
    ("Carol", "Legal", "1430"),
]
start_x, start_y = 72, 136
cell_w, cell_h = 130, 28
for r in range(4):
    y = start_y + r * cell_h
    page.draw_line((start_x, y), (start_x + cell_w * 3, y), color=(0, 0, 0), width=0.8)
for c in range(4):
    x = start_x + c * cell_w
    page.draw_line((x, start_y), (x, start_y + cell_h * 3), color=(0, 0, 0), width=0.8)
for c, text in enumerate(["Name", "Department", "Amount"]):
    page.insert_text((start_x + c * cell_w + 8, start_y + 18), text, fontsize=10)
for r, row in enumerate(rows, start=1):
    for c, text in enumerate(row):
        page.insert_text((start_x + c * cell_w + 8, start_y + r * cell_h + 18), text, fontsize=10)
doc.save(work / "sample.pdf")

image = Image.new("RGB", (1400, 600), "white")
draw = ImageDraw.Draw(image)
draw.text((80, 180), "VmShellPDF OCR TEST", fill=(0, 0, 0))
draw.text((80, 260), "Local privacy mode", fill=(0, 0, 0))
image.save(work / "scan.pdf", "PDF", resolution=180)

word = Document()
word.add_heading("VmShellPDF Word Validation", 0)
word.add_paragraph("This DOCX file validates LibreOffice conversion.")
word.save(work / "sample-word.docx")

wb = Workbook()
ws = wb.active
ws.title = "Validation"
ws.append(["Name", "Department", "Amount"])
for row in rows:
    ws.append(row)
wb.save(work / "sample.xlsx")

prs = Presentation()
slide = prs.slides.add_slide(prs.slide_layouts[5])
slide.shapes.title.text = "VmShellPDF Slide Validation"
prs.save(work / "sample.pptx")
PY
log "fixtures" "created"

pdftotext "$WORK_DIR/sample.pdf" "$WORK_DIR/sample.txt"
grep -q "VmShellPDF validation PDF" "$WORK_DIR/sample.txt"
log "PDF text extraction" "passed"

qpdf --check "$WORK_DIR/sample.pdf" >/dev/null
log "qpdf check" "passed"

gs -sDEVICE=pdfwrite -dCompatibilityLevel=1.7 -dPDFSETTINGS=/screen -dNOPAUSE -dQUIET -dBATCH \
  -sOutputFile="$WORK_DIR/sample-compressed.pdf" "$WORK_DIR/sample.pdf"
test -s "$WORK_DIR/sample-compressed.pdf"
log "Ghostscript compress" "passed"

ocrmypdf --language eng --skip-text --output-type pdfa --optimize 1 \
  "$WORK_DIR/sample.pdf" "$WORK_DIR/sample-pdfa.pdf" >/dev/null
test -s "$WORK_DIR/sample-pdfa.pdf"
log "PDF/A" "passed"

ocrmypdf --language eng --force-ocr --optimize 1 \
  "$WORK_DIR/scan.pdf" "$WORK_DIR/scan-ocr.pdf" >/dev/null
pdftotext "$WORK_DIR/scan-ocr.pdf" "$WORK_DIR/scan-ocr.txt"
grep -qi "VmShellPDF" "$WORK_DIR/scan-ocr.txt"
log "OCR searchable PDF" "passed"

soffice --headless --convert-to pdf --outdir "$WORK_DIR" "$WORK_DIR/sample-word.docx" >/dev/null
test -s "$WORK_DIR/sample-word.pdf"
log "LibreOffice DOCX->PDF" "passed"

"$PYTHON" - <<PY
import pdfplumber, xlsxwriter
from pathlib import Path
work = Path("$WORK_DIR")
rows = []
with pdfplumber.open(work / "sample.pdf") as pdf:
    for page in pdf.pages:
        for table in page.extract_tables():
            rows.extend(table)
if not rows:
    raise SystemExit("no table rows extracted")
book = xlsxwriter.Workbook(str(work / "tables.xlsx"))
sheet = book.add_worksheet("Tables")
for r, row in enumerate(rows):
    for c, value in enumerate(row):
        sheet.write(r, c, value or "")
book.close()
PY
test -s "$WORK_DIR/tables.xlsx"
log "PDF table extraction" "passed"

"$PYTHON" - <<'PY' | tee -a "$REPORT"
mods = ["ocrmypdf", "pdfplumber", "xlsxwriter", "pypdf", "fitz", "docx", "pptx", "odf", "pandas"]
for mod in mods:
    __import__(mod)
    print(f"python:{mod:<18} passed")
PY

log "report" "$REPORT"
