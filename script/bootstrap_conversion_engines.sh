#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VENV_DIR="$ROOT_DIR/.venv"

if ! command -v brew >/dev/null 2>&1; then
  echo "Homebrew is required to install local conversion engines." >&2
  exit 1
fi

brew install qpdf poppler ghostscript imagemagick tesseract tesseract-lang ocrmypdf pandoc
brew install --cask libreoffice

python3 -m venv "$VENV_DIR"
"$VENV_DIR/bin/python" -m pip install --upgrade pip wheel setuptools
"$VENV_DIR/bin/python" -m pip install \
  pypdf \
  pdfplumber \
  pymupdf \
  pdf2docx \
  python-docx \
  python-pptx \
  XlsxWriter \
  openpyxl \
  odfpy \
  pandas \
  pyexcel \
  tabula-py \
  ocrmypdf

echo "VmShellPDF conversion engines are ready."
