#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_BUNDLE="${1:-$ROOT_DIR/dist/VmShellPDF.app}"
ENGINES_DIR="$APP_BUNDLE/Contents/Resources/Engines"
BIN_DIR="$ENGINES_DIR/bin"
MANIFEST="$ENGINES_DIR/manifest.txt"

if [[ ! -d "$APP_BUNDLE/Contents/Resources" ]]; then
  echo "App bundle resources folder missing: $APP_BUNDLE" >&2
  exit 1
fi

mkdir -p "$BIN_DIR"

copy_tree() {
  local source="$1"
  local destination="$2"
  if [[ ! -e "$source" ]]; then
    return 0
  fi
  if command -v rsync >/dev/null 2>&1; then
    rsync -a --delete "$source"/ "$destination"/
  else
    rm -rf "$destination"
    mkdir -p "$(dirname "$destination")"
    cp -R "$source" "$destination"
  fi
}

if [[ -d "$ROOT_DIR/.venv" ]]; then
  copy_tree "$ROOT_DIR/.venv" "$ENGINES_DIR/python-venv"
  for python_link in "$ENGINES_DIR/python-venv/bin"/python3.*; do
    if [[ -L "$python_link" ]]; then
      target="$(readlink "$python_link")"
      if [[ "$target" = /* && -x "$target" ]]; then
        rm -f "$python_link"
        cp "$target" "$python_link"
        chmod +x "$python_link"
      fi
    fi
  done
  find "$ENGINES_DIR/python-venv" -type f -size 0 -exec chmod a-x {} +
  find "$ENGINES_DIR/python-venv" -type f \( \
    -name "*.py" -o -name "*.pyi" -o -name "*.txt" -o -name "*.md" -o \
    -name "*.json" -o -name "*.cfg" -o -name "*.csv" -o -name "*.html" -o \
    -name "*.typed" -o -name "*.dist-info" \
  \) -exec chmod a-x {} +
fi

if [[ -d "/Applications/LibreOffice.app" ]]; then
  rm -rf "$ENGINES_DIR/LibreOffice.app"
  copy_tree "/Applications/LibreOffice.app" "$ENGINES_DIR/LibreOffice"
  rm -rf "$ENGINES_DIR/LibreOffice/Contents/Resources/java"
  rm -rf "$ENGINES_DIR/LibreOffice/Contents/PlugIns"
fi

strip_non_macho_executable_bits() {
  find "$ENGINES_DIR" -type f -perm -111 -print0 | while IFS= read -r -d '' file; do
    local kind
    kind="$(file -b "$file" 2>/dev/null || true)"
    case "$kind" in
      *Mach-O*) ;;
      *) chmod a-x "$file" ;;
    esac
  done
}

write_wrapper() {
  local name="$1"
  local fallback="$2"
  local wrapper="$BIN_DIR/$name"
  local source="$BIN_DIR/$name.c"
  cat >"$source" <<'LAUNCHER'
#include <mach-o/dyld.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#ifndef WRAPPER_NAME
#define WRAPPER_NAME "engine"
#endif

#ifndef FALLBACK_PATH
#define FALLBACK_PATH ""
#endif

static int join_path(char *out, size_t size, const char *left, const char *right) {
    return snprintf(out, size, "%s/%s", left, right) > 0;
}

static int executable_file(const char *path) {
    return path != NULL && path[0] != '\0' && access(path, X_OK) == 0;
}

static int exec_with_target_argv0(const char *path, int argc, char **argv) {
    char **next_argv = calloc((size_t)argc + 1, sizeof(char *));
    if (!next_argv) {
        return 0;
    }
    next_argv[0] = (char *)path;
    for (int index = 1; index < argc; index++) {
        next_argv[index] = argv[index];
    }
    execv(path, next_argv);
    free(next_argv);
    return 0;
}

static int engine_root(char *out, size_t size) {
    char raw[PATH_MAX];
    uint32_t raw_size = sizeof(raw);
    if (_NSGetExecutablePath(raw, &raw_size) != 0) {
        return 0;
    }

    char resolved[PATH_MAX];
    if (realpath(raw, resolved) == NULL) {
        strncpy(resolved, raw, sizeof(resolved) - 1);
        resolved[sizeof(resolved) - 1] = '\0';
    }

    char *slash = strrchr(resolved, '/');
    if (!slash) { return 0; }
    *slash = '\0';
    slash = strrchr(resolved, '/');
    if (!slash) { return 0; }
    *slash = '\0';

    strncpy(out, resolved, size - 1);
    out[size - 1] = '\0';
    return 1;
}

static void configure_path(const char *root) {
    char value[8192];
    const char *existing = getenv("PATH");
    snprintf(
        value,
        sizeof(value),
        "%s/bin:%s/python-venv/bin:%s/LibreOffice/Contents/MacOS:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:%s",
        root,
        root,
        root,
        existing ? existing : ""
    );
    setenv("PATH", value, 1);
}

static int run_python_module(const char *root, const char *module, int argc, char **argv) {
    char python[PATH_MAX];
    join_path(python, sizeof(python), root, "python-venv/bin/python");
    if (!executable_file(python)) {
        join_path(python, sizeof(python), root, "python-venv/bin/python3");
    }
    if (!executable_file(python)) {
        return 0;
    }

    char **next_argv = calloc((size_t)argc + 3, sizeof(char *));
    if (!next_argv) {
        return 0;
    }
    next_argv[0] = python;
    next_argv[1] = "-m";
    next_argv[2] = (char *)module;
    for (int index = 1; index < argc; index++) {
        next_argv[index + 2] = argv[index];
    }
    execv(python, next_argv);
    free(next_argv);
    return 0;
}

int main(int argc, char **argv) {
    char root[PATH_MAX];
    if (!engine_root(root, sizeof(root))) {
        fprintf(stderr, "VmShellPDF engine launcher cannot resolve its bundle path.\n");
        return 127;
    }
    configure_path(root);

    if (strcmp(WRAPPER_NAME, "soffice") == 0) {
        char soffice[PATH_MAX];
        join_path(soffice, sizeof(soffice), root, "LibreOffice/Contents/MacOS/soffice");
        if (executable_file(soffice)) {
            exec_with_target_argv0(soffice, argc, argv);
        }
    }

    if (strcmp(WRAPPER_NAME, "ocrmypdf") == 0) {
        run_python_module(root, "ocrmypdf", argc, argv);
    }

    if (executable_file(FALLBACK_PATH)) {
        exec_with_target_argv0(FALLBACK_PATH, argc, argv);
    }

    fprintf(stderr, "VmShellPDF bundled engine '%s' is not available.\n", WRAPPER_NAME);
    return 127;
}
LAUNCHER
  clang -O2 -mmacosx-version-min=14.0 -arch arm64 -arch x86_64 \
    -DWRAPPER_NAME="\"$name\"" -DFALLBACK_PATH="\"$fallback\"" \
    "$source" -o "$wrapper"
  rm -f "$source"
  chmod +x "$wrapper"
}

write_wrapper "soffice" "/Applications/LibreOffice.app/Contents/MacOS/soffice"
write_wrapper "ocrmypdf" "/opt/homebrew/bin/ocrmypdf"
write_wrapper "tesseract" "/opt/homebrew/bin/tesseract"
write_wrapper "gs" "/opt/homebrew/bin/gs"
write_wrapper "qpdf" "/opt/homebrew/bin/qpdf"
write_wrapper "pdftotext" "/opt/homebrew/bin/pdftotext"
write_wrapper "pdffonts" "/opt/homebrew/bin/pdffonts"
write_wrapper "magick" "/opt/homebrew/bin/magick"
write_wrapper "pandoc" "/opt/homebrew/bin/pandoc"
write_wrapper "java" "/usr/bin/java"

strip_non_macho_executable_bits

sign_nested_engine_code() {
  if [[ "${CODE_SIGNING_ALLOWED:-YES}" == "NO" ]]; then
    return 0
  fi

  local identity="${NESTED_CODE_SIGN_IDENTITY:-${EXPANDED_CODE_SIGN_IDENTITY:-}}"
  if [[ -z "$identity" || "$identity" == "-" ]]; then
    return 0
  fi

  if ! command -v codesign >/dev/null 2>&1; then
    return 0
  fi

  local entitlements="$ROOT_DIR/Config/VmShellPDF-nested-engine.entitlements"
  if [[ ! -f "$entitlements" ]]; then
    echo "Nested engine entitlements file missing: $entitlements" >&2
    return 1
  fi

  find "$ENGINES_DIR" -type f -perm -111 -print0 | while IFS= read -r -d '' file; do
    local kind
    kind="$(file -b "$file" 2>/dev/null || true)"
    case "$kind" in
      *Mach-O*)
        codesign --force --sign "$identity" --timestamp=none --entitlements "$entitlements" "$file" >/dev/null 2>&1
        ;;
    esac
  done
}

{
  echo "VmShellPDF bundled conversion engine manifest"
  echo "Generated: $(date -u +"%Y-%m-%dT%H:%M:%SZ")"
  echo
  echo "Python venv: $([[ -x "$ENGINES_DIR/python-venv/bin/python" ]] && echo bundled || echo missing)"
  if [[ -x "$ENGINES_DIR/python-venv/bin/python" ]]; then
    "$ENGINES_DIR/python-venv/bin/python" - <<'PY'
mods = ["ocrmypdf", "pdfplumber", "xlsxwriter", "pypdf", "fitz", "docx", "pptx", "odf", "pandas"]
for mod in mods:
    try:
        __import__(mod)
        print(f"python:{mod}=ready")
    except Exception as exc:
        print(f"python:{mod}=missing:{exc}")
PY
  fi
  echo "LibreOffice: $([[ -x "$ENGINES_DIR/LibreOffice/Contents/MacOS/soffice" ]] && echo bundled || echo fallback)"
  for bin in soffice ocrmypdf tesseract gs qpdf pdftotext pdffonts magick pandoc java; do
    printf "%s=%s\n" "$bin" "$BIN_DIR/$bin"
  done
} >"$MANIFEST"

sign_nested_engine_code

echo "Bundled conversion engines into $ENGINES_DIR"
