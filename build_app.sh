#!/bin/bash
# Builds Happy Math as an app you can share. Works on Mac and on Windows (Git Bash).
#   Mac:      dist/Happy Math.app  and  dist/Happy-Math-beta-0.0.1-mac.zip
#   Windows:  dist/Happy Math/Happy Math.exe  (zip the whole "Happy Math" folder)
# Run it with:  ./build_app.sh
# Set CONSOLE=1 to build a test version that prints errors instead of hiding them.
set -euo pipefail

VERSION="beta-0.0.1"
PROJECT="$(cd "$(dirname "$0")" && pwd)"

case "$(uname -s)" in
    MINGW*|MSYS*|CYGWIN*) WINDOWS=1 ;;
    *) WINDOWS=0 ;;
esac

# Paths as Python on this computer expects them.
native() {
    if [ "$WINDOWS" = 1 ]; then cygpath -w "$1"; else printf '%s\n' "$1"; fi
}

if [ -z "${PYTHON:-}" ]; then
    if command -v python3.14 >/dev/null; then PYTHON=python3.14; else PYTHON=python; fi
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Left alone, PyInstaller packs Python's own math module instead of our math.py.
# So we pack math.py as an extra file, and this small startup script loads it as
# "math" before the game starts. Python's own math functions are kept alongside
# ours so that other modules that need them still work.
cat > "$WORK/use_our_math.py" <<'EOF'
import importlib.util
import math as python_math
import os
import sys

path = os.path.join(sys._MEIPASS, "happy_math_files", "math.py")
spec = importlib.util.spec_from_file_location("math", path)
our_math = importlib.util.module_from_spec(spec)
spec.loader.exec_module(our_math)
for name, value in vars(python_math).items():
    if not hasattr(our_math, name):
        setattr(our_math, name, value)
sys.modules["math"] = our_math
EOF

OPTIONS=()
if [ "${CONSOLE:-0}" != 1 ]; then
    OPTIONS+=(--windowed)
fi
# Use a custom icon only if there is one.
if [ "$WINDOWS" = 1 ] && [ -f "$PROJECT/assets/icon.ico" ]; then
    OPTIONS+=(--icon "$(native "$PROJECT/assets/icon.ico")")
elif [ "$WINDOWS" = 0 ] && [ -f "$PROJECT/assets/icon.icns" ]; then
    OPTIONS+=(--icon "$PROJECT/assets/icon.icns")
fi

# PyInstaller must run from OUTSIDE the project folder. Otherwise our math.py
# replaces Python's own math module and PyInstaller crashes.
cd "$WORK"
"$PYTHON" -m PyInstaller --noconfirm \
    --name "Happy Math" \
    --distpath "$(native "$PROJECT/dist")" \
    --workpath "$(native "$WORK/build")" \
    --specpath "$(native "$WORK")" \
    --add-data "$(native "$PROJECT/math.py"):happy_math_files" \
    --runtime-hook "$(native "$WORK/use_our_math.py")" \
    ${OPTIONS[@]+"${OPTIONS[@]}"} \
    "$(native "$PROJECT/Happy Math beta-0.0.1.py")"

if [ "$WINDOWS" = 1 ]; then
    echo "Built: $PROJECT/dist/Happy Math/Happy Math.exe"
    exit 0
fi

if [ "${CONSOLE:-0}" = 1 ]; then
    echo "Built test version: $PROJECT/dist/Happy Math/Happy Math"
    exit 0
fi

# On a Mac, PyInstaller also leaves a plain folder next to the app. We only need the app.
rm -rf "$PROJECT/dist/Happy Math"

# ditto keeps the app's links and permissions intact inside the zip.
ZIP="$PROJECT/dist/Happy-Math-$VERSION-mac.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "$PROJECT/dist/Happy Math.app" "$ZIP"

echo "Built: $PROJECT/dist/Happy Math.app"
echo "Zip:   $ZIP"
