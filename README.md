# VmShellPDF

VmShellPDF is a native SwiftUI/PDFKit document conversion app scaffolded for feature parity with Stirling-PDF. The repository contains macOS and iOS targets using the same App Store Connect identity, shared product name, shared icon source, iCloud entitlement, and privacy-first local-processing model.

## App Store Connect

The real App Store Connect parameters are recorded in `Config/AppStoreConnect.json` and wired into the Xcode project:

- App name: `VmShellPDF`
- Apple app id: `6781792286`
- SKU: `APP-VmShellPDF`
- Team ID / App ID Prefix: `K3D46J3PCK`
- Bundle ID: `com.vmshell.vmshellpdf`
- Version: `1.0` / build `1`
- Primary locale: `en-US`

## Current macOS tools

- Import PDF files
- Merge PDFs
- Split PDF pages
- Rotate pages
- Extract page ranges
- Convert images to PDF
- Export PDF pages to PNG
- Add PDF passwords
- Unlock PDFs with a password
- Export metadata reports
- Convert PDF to/from DOC, DOCX, XLS, XLSX, PPT, PPTX, TXT, ODT, ODS, ODP, CSV, and RTF through the universal conversion entrypoint
- Local output folder with iCloud directory detection
- English, Simplified Chinese, and Traditional Chinese UI text
- System, light, dark, graphite, ocean, and forest themes

## Current iOS tools

The iOS target has a native SwiftUI/PDFKit/Vision implementation for mobile-safe document work:

- Import single files or batches from Files/iCloud Drive
- Output to local Documents or the configured iCloud container
- Convert PDF to TXT, copy PDF, and create PDF from TXT, CSV, or RTF
- Batch conversion report with per-file success/failure rows
- OCR scanned PDFs into searchable PDFs with Chinese and English recognition through Vision
- Compress PDFs with screen, print, and archive presets
- Add watermarks, headers, footers, page numbers, and Bates numbers
- Perform irreversible PDF redaction by flattening matched text areas into the output pages
- Extract simple PDF tables to CSV
- Compare PDF/TXT/CSV/RTF document text and export a diff report
- Merge selected PDF files
- Share exported files with the iOS share sheet
- Follow the system language and color scheme

Some desktop-grade conversions cannot run as in-process iOS libraries because iOS apps cannot execute bundled macOS/Linux command-line engines such as LibreOffice, Ghostscript, qpdf, Poppler, OCRmyPDF, or Python helper scripts. For full-fidelity Office/OpenDocument conversion and PDF/A output, the iOS app exposes an explicit VmShellPDF Engine Server configuration. Files are sent only when the user runs a task that requires that server; there is no silent cloud conversion.

## SwiftPM local build

```bash
./script/build_and_run.sh
./script/build_and_run.sh --install
./script/build_and_run.sh --verify
```

The install mode copies the app to `~/Applications/VmShellPDF.app`.

## Xcode build

Generate or refresh the Xcode project after changing `project.yml`:

```bash
xcodegen generate
```

Build the macOS target:

```bash
xcodebuild -project VmShellPDF.xcodeproj -scheme VmShellPDF-macOS -configuration Debug -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO build
```

Build the iOS target:

```bash
xcodebuild -project VmShellPDF.xcodeproj -scheme VmShellPDF-iOS -configuration Debug -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

Build the iOS Simulator target:

```bash
xcodebuild -project VmShellPDF.xcodeproj -scheme VmShellPDF-iOS -configuration Release -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

Archive and upload the iOS target to App Store Connect:

```bash
xcodebuild -project VmShellPDF.xcodeproj -scheme VmShellPDF-iOS -configuration Release -destination 'generic/platform=iOS' -archivePath build/iOSArchives/VmShellPDF-iOS.xcarchive -allowProvisioningUpdates archive
xcodebuild -exportArchive -archivePath build/iOSArchives/VmShellPDF-iOS.xcarchive -exportPath build/iOSExport -exportOptionsPlist Config/ExportOptions-iOS-AppStore.plist -allowProvisioningUpdates
```

Signing, sandbox, and iCloud document entitlements live in `Config/`.

## Conversion engines

Install and refresh the local conversion/OCR/PDF toolchain:

```bash
./script/bootstrap_conversion_engines.sh
```

This installs LibreOffice, qpdf, Poppler, Ghostscript, OCRmyPDF, Tesseract with language packs, ImageMagick, Pandoc, and a project Python environment for pdfplumber/OpenXML helpers.

Run the desktop conversion engine server for iOS full-engine jobs:

```bash
VMSHELL_ENGINE_TOKEN=change-me script/vmshell_engine_server.py --host 0.0.0.0 --port 8777
```

Configure the same server URL and token in the iOS Settings page. The server exposes `GET /health` and `POST /api/v1/convert` and performs real conversions through the local macOS engine stack.
