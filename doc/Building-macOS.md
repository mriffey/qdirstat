# Building QDirStat on macOS

## Local build

    brew install qtbase qt5compat gettext
    macos/build.sh
    open src/QDirStat.app

Use `macos/build.sh clean` to build everything from scratch. This is done
automatically after an Xcode update with a new macOS SDK.

The result in `src/` uses the Qt libraries from Homebrew, so it works only on this
machine. Its bundle ID is
`com.qdirstat.QDirStat.dev`, so it has its own macOS privacy permissions and
does not affect a released QDirStat in `/Applications`.

The build has an ad-hoc signature. macOS might ask again for permission to
access folders after each build. To prevent that, add the app to _System
Settings_ > _Privacy & Security_ > _Full Disk Access_.

If the build cannot find `libintl.h`, a `src/Makefile` from an earlier `qmake`
call without the gettext paths is still there. `macos/build.sh` removes it.


## Install

    brew uninstall --cask qdirstat      # only if the released version is installed
    macos/install.sh

This makes a self-contained copy with all Qt libraries in `/Applications`, so a
later `brew upgrade` can't break it. It works only on this CPU type. An existing
QDirStat.app there is moved to the trash.

This also removes the build copy in `src/`; otherwise macOS would list two
QDirStat apps. `macos/build.sh` creates it again.


## Release build

For universal binaries, signing and notarizing, see the GitHub workflow of
https://github.com/jesusha123/qdirstat-macos . Its old `BUILD.md` was for Qt 5;
it was removed in commit `a588dd9`.


## Dropbox

### Sizes

The content of an "online-only" file is not on the local disk. Such a file has
its normal byte size, but 0 blocks. QDirStat uses the allocated size for those,
just like for sparse files.

If a file has 0 blocks, QDirStat checks if the filesystem can report blocks at
all, and it used to do that by checking if the parent directory has any. But on
APFS, directories always have 0 blocks, so QDirStat used the byte size. Now it
also checks the filesystem type; see `FileInfo::filesystemCanReportBlocks()`.

### Cloud icon

In the tree, a cloud icon after the name means "online-only":

- File: Its content is not on this disk.
- Directory: All content in its subtree is online-only. If only some of the files
  are online-only, there is no icon. Empty files and Finder files like
  `.DS_Store` don't count.

This is based on the macOS `SF_DATALESS` file flag, so it also works for other
cloud storage that uses the macOS File Provider.

### Changing the state

The context menus for files in Dropbox have two more actions:

- _Dropbox: Make Online-Only_
- _Dropbox: Make Available Offline_

They work only for files (not for directories), and only if Dropbox uses the
macOS File Provider, i.e. if the Dropbox folder is in `~/Library/CloudStorage`.

This starts the same Dropbox actions as the Finder context menu. macOS has no
public API for that, so this uses a private one; see the comment in
`src/CloudFiles_mac.mm`. The public API
(`-[NSFileManager evictUbiquitousItemAtURL:error:]`) is only the fallback: It
fails with error -2008 for files that are set to "available offline", and in many
Dropbox folders that is the default.

Files that Dropbox has not uploaded yet are never made online-only.
