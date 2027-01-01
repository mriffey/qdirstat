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

# Remove all generated files. Not using "make distclean" for this because the
# old Makefiles don't work any more after an Xcode update.

clean()
{
    rm -f  .qmake.stash Makefile {src,doc,man,scripts}/Makefile
    rm -f  src/ui_*.h src/qrc_icons.cpp
    rm -rf src/.obj src/.moc src/QDirStat.app
}

# The build files are only good for the macOS SDK that they were created with

sdk="$(xcrun --sdk macosx --show-sdk-version)"
old_sdk="$(sed -n 's/^QMAKE_MAC_SDK\.macosx\.SDKVersion *= *//p' .qmake.stash 2>/dev/null | tail -1 || true)"

if [ "${1:-}" = "clean" ]; then
    clean
elif [ -n "$old_sdk" ] && [ "$old_sdk" != "$sdk" ]; then
    echo "The macOS SDK has changed from $old_sdk to $sdk - building from scratch"
    clean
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
