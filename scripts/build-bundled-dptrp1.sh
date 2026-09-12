#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
TOOLS="$ROOT/.bundled-tools"
VENV="$TOOLS/venv"
OUTPUT="$TOOLS/dptrp1"
STAMP="$TOOLS/version"
EXPECTED="dpt-rp1-py@9dda9d9a16c20477bd19374866e2095705765f96-pyinstaller@6.21.0-setuptools@80.10.2-licenses-v5-folder-rename"

if [[ -x "$OUTPUT/dptrp1" && -f "$STAMP" && "$(<"$STAMP")" == "$EXPECTED" ]]; then
  echo "$OUTPUT"
  exit 0
fi

command -v python3 >/dev/null || { echo "Python 3 is required only to build the bundled dptrp1 runtime." >&2; exit 1; }
rm -rf "$TOOLS"
mkdir -p "$TOOLS"
python3 -m venv "$VENV"
"$VENV/bin/python" -m pip install --disable-pip-version-check -r "$ROOT/requirements-bundle.txt"
"$VENV/bin/pyinstaller" --clean --noconfirm --onedir --name dptrp1 \
  --distpath "$TOOLS/dist" --workpath "$TOOLS/work" --specpath "$TOOLS" \
  "$ROOT/scripts/dptrp1-entry.py"
mv "$TOOLS/dist/dptrp1" "$OUTPUT"

mkdir -p "$OUTPUT/THIRD_PARTY_LICENSES"
"$VENV/bin/python" "$ROOT/scripts/collect-python-licenses.py" "$OUTPUT/THIRD_PARTY_LICENSES"
print -r -- "$EXPECTED" > "$STAMP"
rm -rf "$TOOLS/dist" "$TOOLS/work" "$TOOLS/venv" "$TOOLS/dptrp1.spec"
echo "$OUTPUT"
