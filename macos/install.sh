#!/bin/bash
#
# Install the QDirStat.app that was built with macos/build.sh.
#
# This makes a self-contained copy with all Qt libraries, so a later
# "brew upgrade" can't break the installed app. The copy is checked before
# anything in the target directory is changed.
#
# Usage:  macos/install.sh [<target-dir>]	# default: /Applications

set -euo pipefail

cd "$(dirname "$0")/.."

target_dir="${1:-/Applications}"
target="$target_dir/QDirStat.app"
stage="$(mktemp -d)"
app="$stage/QDirStat.app"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

cleanup()
{
    "$lsregister" -u "$app" >/dev/null 2>&1 || true
    rm -rf "$stage"
}

trap cleanup EXIT

if [ ! -d src/QDirStat.app ]; then
    echo "Not built yet. Run:  macos/build.sh" >&2
    exit 1
fi

if [ "$target_dir" = /Applications ] && brew list --cask qdirstat >/dev/null 2>&1; then
    echo "The Homebrew version is installed. Run:  brew uninstall --cask qdirstat" >&2
    exit 1
fi

if pgrep -f "$target/Contents/MacOS/" >/dev/null; then
    echo "QDirStat is running. Please quit it first." >&2
    exit 1
fi


# Add the Qt libraries

ditto src/QDirStat.app "$app"

# macdeployqt adds the SVG plugins, but it does not find the QtSvg library:
# Homebrew has it in a separate package. So copy that first and let
# macdeployqt handle it like any other library in the app.

svg_lib="Contents/Frameworks/QtSvg.framework/Versions/A/QtSvg"
mkdir -p "$app/Contents/Frameworks"
ditto "$(brew --prefix qtsvg)/lib/QtSvg.framework" "$app/Contents/Frameworks/QtSvg.framework"
rm -rf "$app/Contents/Frameworks/QtSvg.framework/"{Headers,Versions/A/Headers}
chmod -R u+w "$app/Contents/Frameworks"

"$(brew --prefix qtbase)/bin/macdeployqt" "$app" -verbose=0 "-executable=$app/$svg_lib"

# Remove the library search paths that point to Homebrew. If any is left, the
# app might load a second copy of Qt from there.

find "$app" -type f \( -perm -u+x -o -name '*.dylib' \) -print0 |
    while IFS= read -r -d '' file; do
        otool -l "$file" 2>/dev/null |
            awk '/cmd LC_RPATH/ { r = 1 } r && $1 == "path" { print $2; r = 0 }' |
            { grep -E '^(/opt/homebrew|/usr/local|@loader_path/.*(opt|Cellar|lib)(/|$))' || true; } |
            sort -u |
            while IFS= read -r rpath; do
                install_name_tool -delete_rpath "$rpath" "$file" 2>/dev/null
            done
    done

codesign --force --deep --sign - "$app" 2>/dev/null
codesign --verify --deep --strict "$app"


# Start it for a few seconds and make sure that it uses only its own libraries

log="$stage/libs.log"
DYLD_PRINT_LIBRARIES=1 "$app/Contents/MacOS/QDirStat" --dont-ask >"$log" 2>&1 &
pid=$!
sleep 5

if ! kill -0 "$pid" 2>/dev/null; then
    echo "The self-contained app does not start:" >&2
    grep -v '^dyld\[.*\]: <' "$log" >&2 || true
    exit 1
fi

kill "$pid"
wait "$pid" 2>/dev/null || true

if ! grep -q "$svg_lib" "$log"; then
    echo "The app can't load the QtSvg library, so it would have no SVG icons." >&2
    exit 1
fi

if grep -E '/opt/homebrew|/usr/local' "$log" >&2; then
    echo "The app still uses the libraries above from Homebrew." >&2
    exit 1
fi


# Install

if [ -d "$target" ]; then
    trash "$target"
fi

ditto "$app" "$target"
codesign --verify --deep --strict "$target"

# Remove the build copy: macOS lists each app it finds, so there would be two
# QDirStat apps. macos/build.sh creates it again.

"$lsregister" -u "$PWD/src/QDirStat.app" >/dev/null 2>&1 || true
rm -rf src/QDirStat.app

echo "Installed: $target"
