#!/bin/bash
#
# Build QDirStat.app for the local machine with Qt 6 from Homebrew.
# See doc/Building-macOS.md
#
# Usage:  macos/build.sh [clean]

set -euo pipefail

cd "$(dirname "$0")/.."

for formula in qtbase qt5compat gettext; do
    if ! brew list --versions "$formula" >/dev/null; then
        echo "Missing: $formula. Run:  brew install qtbase qt5compat gettext" >&2
        exit 1
    fi
done

qt="$(brew --prefix qtbase)"
gettext="$(brew --prefix gettext)"

if [ "${1:-}" = "clean" ] && [ -f Makefile ]; then
    make distclean >/dev/null 2>&1 || true
    rm -rf src/QDirStat.app
fi

# Remove the generated sub-Makefiles: qmake writes only the toplevel one, and
# old ones would silently keep the arguments of an earlier qmake call.
rm -f src/Makefile

"$qt/bin/qmake" \
    "QMAKE_APPLE_DEVICE_ARCHS=$(uname -m)" \
    "INCLUDEPATH+=$gettext/include" \
    "LIBS+=-L$gettext/lib -lintl"

make -j"$(sysctl -n hw.ncpu)"

codesign --force --sign - src/QDirStat.app
codesign --verify src/QDirStat.app

echo
echo "Built: $PWD/src/QDirStat.app"
