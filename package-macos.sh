#!/bin/sh
# Makes the disk image (.dmg) to distribute the macOS release, run on a Mac after build-macos.sh.
#
#   ./package-macos.sh [options]
#
#   --app PATH        the ochenta.app to put in it (default: build/macos/ochenta.app, made by build-macos.sh)
#   --out DIR         where the .dmg goes (default: build/packages, with package.sh's packages)
#   --sign IDENTITY   signs the .dmg too (a "Developer ID Application: ..." identity; default: - , unsigned,
#                     as an ad hoc signature means nothing on a disk image)
#   -h, --help        this text
#
# The result, ochenta-VERSION-macos.dmg (VERSION: the app's release number), opens in a Finder window
# with ochenta.app, a link to the Applications folder and, behind them, an arrow from one to the
# other telling to drag the app onto it (src/dmg-background.png and @2x, made by
# tools/make-dmg-background.py). Finder lays the window out, so the first time macOS may ask to let
# the terminal control Finder: allow it (System Settings > Privacy & Security > Automation). Without
# it the .dmg is still made, with both icons but no layout.
set -e
cd "$(dirname "$0")"
ROOT=$(pwd)

usage() { sed -n '2,/^set -e/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; }

APPDIR="build/macos/ochenta.app"
OUT="build/packages"
SIGN="-"
while [ $# -gt 0 ]; do
  case "$1" in
    --app) APPDIR="$2"; shift 2 ;;
    --app=*) APPDIR="${1#*=}"; shift ;;
    --out) OUT="$2"; shift 2 ;;
    --out=*) OUT="${1#*=}"; shift ;;
    --sign) SIGN="$2"; shift 2 ;;
    --sign=*) SIGN="${1#*=}"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1 (see --help)" >&2; exit 1 ;;
  esac
done

[ "$(uname -s)" = Darwin ] || { echo "package-macos.sh runs on macOS" >&2; exit 1; }
APPDIR=${APPDIR%/}
[ -d "$APPDIR/Contents/MacOS" ] || { echo "$APPDIR is not an app: run build-macos.sh first (or give it with --app)" >&2; exit 1; }
APPNAME=$(basename "$APPDIR")

# The version: the app's own, else the sources' release number
VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APPDIR/Contents/Info.plist" 2>/dev/null || true)
[ -n "$VERSION" ] || VERSION=$(sed -n "s/.*OCHENTA_RELEASE = '\([0-9]*\)'.*/\1/p" src/Release.inc)
[ -n "$VERSION" ] || { echo "No release number in the app nor in src/Release.inc" >&2; exit 1; }

# The volume's name, also the mounted image's folder, where Finder finds it to lay out its window
VOLNAME="ochenta"
if [ -e "/Volumes/$VOLNAME" ]; then
  echo "/Volumes/$VOLNAME is in use: eject that disk first (hdiutil detach /Volumes/$VOLNAME)" >&2
  exit 1
fi

mkdir -p "$OUT"
DMGFILE="$OUT/ochenta-$VERSION-macos.dmg"
WORK=$(mktemp -d)
DEV=""
cleanup() {
  [ -z "$DEV" ] || hdiutil detach "$DEV" -force >/dev/null 2>&1 || true
  rm -rf "$WORK"
}
trap cleanup EXIT

# What goes in: the app, the link to Applications, the background (hidden, in .background)
STAGE="$WORK/stage"
mkdir -p "$STAGE/.background"
ditto "$APPDIR" "$STAGE/$APPNAME"
ln -s /Applications "$STAGE/Applications"
BG=""
if [ -f src/dmg-background.png ]; then
  if [ -f src/dmg-background@2x.png ] && command -v tiffutil >/dev/null; then
    # Both sizes in one TIFF: Finder picks the 2x one on Retina screens
    tiffutil -cathidpicheck src/dmg-background.png src/dmg-background@2x.png \
      -out "$STAGE/.background/background.tiff" >/dev/null 2>&1 && BG=background.tiff
  fi
  if [ -z "$BG" ]; then
    cp src/dmg-background.png "$STAGE/.background/background.png"
    BG=background.png
  fi
else
  echo "Warning: src/dmg-background.png not found (python3 tools/make-dmg-background.py): no background" >&2
  rmdir "$STAGE/.background"
fi
# The disk's own icon: the app's
if [ -f "$APPDIR/Contents/Resources/ochenta.icns" ]; then
  cp "$APPDIR/Contents/Resources/ochenta.icns" "$STAGE/.VolumeIcon.icns"
fi

# A writable image first, to lay out its window
RW="$WORK/rw.dmg"
SIZE=$(( $(du -sm "$STAGE" | cut -f1) + 20 ))
hdiutil create -srcfolder "$STAGE" -volname "$VOLNAME" -fs HFS+ -fsargs "-c c=64,a=16,e=16" \
  -format UDRW -size "${SIZE}m" "$RW" >/dev/null
# (its first line is the whole disk, the one to eject)
DEV=$(hdiutil attach -readwrite -noverify -noautoopen "$RW" | grep '^/dev/disk' | head -1 | awk '{print $1}')
[ -n "$DEV" ] || { echo "Could not mount the image" >&2; exit 1; }
MNT="/Volumes/$VOLNAME"
[ -d "$MNT" ] || { echo "The image did not mount at $MNT" >&2; exit 1; }

# The disk's icon is shown when its folder has the custom icon flag (SetFile comes with Xcode's tools)
if [ -f "$MNT/.VolumeIcon.icns" ]; then
  if command -v SetFile >/dev/null; then
    SetFile -a C "$MNT"
  else
    rm -f "$MNT/.VolumeIcon.icns"
  fi
fi

# The window: 660x400 (the background's size; 28 more for the title bar), 128 point icons, the app
# at the left and Applications at the right, where the background's arrow begins and ends
BGLINE=""
[ -z "$BG" ] || BGLINE="set background picture of opts to file \".background:$BG\""
if ! osascript >/dev/null <<EOF
tell application "Finder"
  tell disk "$VOLNAME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set pathbar visible of container window to false
    set the bounds of container window to {200, 120, 860, 548}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 128
    set text size of opts to 13
    $BGLINE
    set position of item "$APPNAME" of container window to {165, 190}
    set position of item "Applications" of container window to {495, 190}
    close
    open
    update without registering applications
    delay 2
    close
  end tell
end tell
EOF
then
  echo "Warning: Finder did not lay out the window (allow the terminal to control Finder in System Settings >" >&2
  echo "Privacy & Security > Automation): the .dmg has no background nor icon positions" >&2
fi

# Finder writes its .DS_Store a moment later
I=0
while [ ! -f "$MNT/.DS_Store" ] && [ $I -lt 10 ]; do sleep 1; I=$((I + 1)); done
rm -rf "$MNT/.fseventsd" "$MNT/.Trashes" 2>/dev/null || true
chmod -Rf go-w "$MNT" 2>/dev/null || true
sync

# Detached (Finder may hold it a moment) and compressed, read only
I=0
until hdiutil detach "$DEV" >/dev/null 2>&1; do
  I=$((I + 1))
  [ $I -lt 10 ] || { echo "Could not eject $MNT" >&2; exit 1; }
  sleep 1
done
DEV=""
rm -f "$DMGFILE"
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -o "$DMGFILE" >/dev/null

if [ "$SIGN" != "-" ]; then
  codesign --force --timestamp --sign "$SIGN" "$DMGFILE"
fi
hdiutil verify "$DMGFILE" >/dev/null 2>&1 || { echo "The .dmg does not verify" >&2; exit 1; }
echo "Built $DMGFILE"
