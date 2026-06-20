#!/usr/bin/env bash
set -euo pipefail

printf "%-14s %s\n" "engine" "path/version"
for bin in soffice ocrmypdf tesseract gs qpdf pdftotext pdffonts magick pandoc java python3; do
  if path="$(command -v "$bin" 2>/dev/null)"; then
    printf "%-14s %s\n" "$bin" "$path"
  else
    printf "%-14s %s\n" "$bin" "missing"
  fi
done

if [[ -x ".venv/bin/python" ]]; then
  .venv/bin/python - <<'PY'
mods = ["ocrmypdf", "pdfplumber", "xlsxwriter", "pypdf", "fitz", "docx", "pptx", "odf", "pandas"]
for mod in mods:
    try:
        __import__(mod)
        print(f"python:{mod} ready")
    except Exception as exc:
        print(f"python:{mod} missing: {exc}")
PY
else
  echo "python venv missing: .venv"
fi

APP_MANIFEST="$HOME/Applications/VmShellPDF.app/Contents/Resources/Engines/manifest.txt"
if [[ -f "$APP_MANIFEST" ]]; then
  echo "bundled-engines manifest ready: $APP_MANIFEST"
else
  echo "bundled-engines manifest missing"
fi
