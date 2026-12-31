#!/bin/sh
# release/publish.sh: build the downloads (build.sh) and publish them on the repository's Releases page as vVERSION
# (release/VERSION).
#
# The release is tagged at REV, or HEAD as it is when this starts, which must already be on GitHub, as the nativeshvc commit it is built
# with must be. Running it again at the same version replaces that release's files.
#
# Usage: release/publish.sh [--dry-run] [--no-build] [--leave-uncommitted]
#   --dry-run   the notes and the files, nothing published
#   --no-build  publish what is in build/release/dist, which must have been built from that commit (build.sh writes the commit to
#               dist/REV): for files checked before the release
#   --leave-uncommitted  go on when release/ or native/ has changes that are not committed, as when another branch of the
#               work is under way there. The release is built from the commit, so they are not in it: they are named
#   env: REV    the commit to release (default: HEAD): for files that were built and checked before others landed
# It needs the Android key (android_key.sh, once), and Xcode signed in to the team's account, which notarizes the Mac's app.
set -eu
cd "$(dirname "$0")/.."
DRY=0 BUILD=1 LEAVE=0
for a in "$@"; do
    case $a in
        --dry-run) DRY=1 ;;
        --no-build) BUILD=0 ;;
        --leave-uncommitted) LEAVE=1 ;;
        *) echo "publish: unknown argument $a" >&2; exit 2 ;;
    esac
done
die() { echo "publish: $*" >&2; exit 1; }
REV=$(git rev-parse --verify "${REV:-HEAD}^{commit}")   # the commit checked here is the one tagged, whatever lands meanwhile
VERSION=$(git show "$REV:release/VERSION")
TAG=v$VERSION
DIST=build/release/dist
NAME=FinalFantasyVI-$VERSION
ENGINE=${NSHVC:-../nativeshvc}
REPO=https://github.com/jeff-strutb/ff6
set -- "$DIST/$NAME-macOS.zip" "$DIST/$NAME-Windows.zip" "$DIST/$NAME-Linux-x86_64.tar.gz" "$DIST/$NAME-Linux-arm64.tar.gz" \
    "$DIST/$NAME-iOS.ipa" "$DIST/$NAME-Android-arm64.apk" "$DIST/$NAME-Android-x86_64.apk"

if [ $DRY = 0 ]; then
    OPEN=$(git status --porcelain -- release native)
    if [ -n "$OPEN" ]; then
        [ $LEAVE = 1 ] || die "release/ or native/ has uncommitted changes; commit them first"
        printf 'publish: not committed, so not in this release:\n%s\n' "$OPEN" >&2
    fi
    git fetch -q origin
    git merge-base --is-ancestor "$REV" origin/main || die "$REV is not on origin/main; push it first"
    git -C "$ENGINE" fetch -q origin
fi
[ $BUILD = 0 ] || CLEAN=1 NOTARIZE=1 REV=$REV VERSION=$VERSION release/build.sh
if [ $DRY = 0 ]; then
    BUILT=$(cat $DIST/REV 2>/dev/null || true)
    [ "${BUILT%% *}" = "$REV" ] || die "the files in $DIST are not built from $REV; build them first"
    git -C "$ENGINE" merge-base --is-ancestor "${BUILT#* }" origin/main || die "nativeshvc's ${BUILT#* } is not on its origin/main; push it first"
    [ ! -f $DIST/NOT-READY ] || { echo "publish: not to be published:" >&2; cat $DIST/NOT-READY >&2; exit 1; }
    for f in "$@"; do [ -f "$f" ] || die "no $f"; done
    # what is given away is looked at itself, not only what build.sh said of it
    W=$(mktemp -d)
    ditto -x -k "$1" "$W"
    codesign --verify --deep --strict "$W/Final Fantasy VI.app" && xcrun stapler validate -q "$W/Final Fantasy VI.app" ||
        { rm -rf "$W"; die "the Mac's app is not signed and notarized"; }
    rm -rf "$W"
    SIGNER=${ANDROID_HOME:-$(brew --prefix)/share/android-commandlinetools}/build-tools/35.0.0/apksigner
    for f in "$6" "$7"; do
        "$SIGNER" verify --print-certs "$f" | grep -q 'certificate DN: CN="*Strut B' || die "$f is not signed with the release's key"
    done
fi

NOTES=$(mktemp)
cat > "$NOTES" <<EOF
A native build of **Final Fantasy VI** (Super Famicom, 1994; Final Fantasy III in America): the whole game as C, compiled for your device, with nothing emulated.

**The download is the finished game.** The first time you start it, it asks for your own copies of the game, checks them by MD5 and makes its data from them in under a minute. After that you can archive or remove them. They are asked for once: new versions do not ask again. The game's data is copyrighted, so it is not included.

### New in 1.2
- **Beam Scan is your choice.** The filter now goes through Off, Cathode and Cathode (Beam Scan) in the pause screen. Beam Scan draws the picture from the top down as a television's beam does, which keeps motion sharper, but it flickers on some displays. So the picture is steady unless you pick it, and the filter stays on or off as you had it. Beam Scan needs a display at 120 Hz or more, and the game tells you if yours isn't. Two causes of its flicker on MacBook Pros are fixed too. I haven't seen it on a real 120 Hz display yet, so please say in an [issue]($REPO/issues) how it looks.
- **Intel graphics:** Sprites that were cut off, missing or flickering on some Intel graphics should be whole again. I don't have one here to try it on.
- **Adreno phones:** The dark grid over ground seen in perspective, on phones with an Adreno 740, should be gone ([#1]($REPO/issues/1)). I haven't tried it on one.
- **The credits:** a stray line no longer stands over the march's credits.
- \`settings.txt\`, in the folder with your saves, does nothing any more. You can delete it.

### New in 1.1
- **Phones and tablets run at an even 60 pictures a second**, whatever the screen can do, so motion stays smooth.
- **The game takes less of the graphics chip**, with the cathode ray filter on or off.
- **The cathode ray filter on 120 Hz displays:** on a computer it draws the picture from the top down as a television's beam does, which keeps motion sharper, and it no longer flashes when a picture comes late. The game checks as it starts whether your computer can do it.

### Download
- **macOS** (12 or later, Apple silicon and Intel): \`$NAME-macOS.zip\`. Unzip it, move Final Fantasy VI to Applications or a folder of your own, and open it. It is signed and notarized.
- **Windows** (10 or later, 64-bit, Direct3D 12 or 11): \`$NAME-Windows.zip\`. Unzip all of it and open \`ff6.exe\`. It is not signed for now: if SmartScreen stops it, choose More info, then Run anyway.
- **Linux** (Vulkan; GTK 3 for the first launch): \`$NAME-Linux-x86_64.tar.gz\` for PCs and the Steam Deck (glibc 2.31 or later), \`$NAME-Linux-arm64.tar.gz\` for 64-bit ARM (glibc 2.35 or later). Unpack it and open \`ff6\`. Add to Applications, at the end of the setup, puts it in your desktop's menu, where Steam's Add a Non-Steam Game finds it.
- **Android** (8 or later, with Vulkan): \`$NAME-Android-arm64.apk\` for nearly every phone and tablet, \`$NAME-Android-x86_64.apk\` for a 64-bit Intel or AMD processor. Copy it and your files to the device and open it there.
- **iPhone and iPad** (iOS 15 or later): \`$NAME-iOS.ipa\`. It is unsigned: sign and install it with a tool such as AltStore or Sideloadly and your own Apple ID, and put your files in Files. With a free Apple ID it has to be signed again every 7 days; the game's data and your saves stay as long as you use the same Apple ID and do not delete the app.

### What it needs
| Your copy | | MD5 |
|---|---|---|
| Final Fantasy III (USA) (Rev 1), \`.sfc\` | needed | \`544311e104805e926083acf29ec664da\` |
| Final Fantasy VI (Japan), \`.sfc\` | needed | \`97bf78e916b80f47cf35edf502be34dc\` |
| Final Fantasy VI Advance (USA), \`.gba\` | adds the bonus content, with the next | \`d1c3d1798a3f347fbab41f151c99dece\` |
| Final Fantasy VI Advance (Japan), \`.gba\` | adds the bonus content, with the one above | \`09daf6531ded19b7921367084e439b2f\` |
| Final Fantasy Anthology - Final Fantasy VI (USA) (Rev 1), \`.bin\` | adds the two movies | \`5f5b379fb4e313923b89f8863c9d08a2\` |

A ROM with a copier's header (\`.smc\`) is taken as well. Those that add something can also be added later: Add Files in the pause screen asks for them at the next start. The movies take 144 MB.

### Your saves
- **Windows and Linux:** \`saves\` beside the game, and the game's data in \`data\`. **Mac:** the same two in \`Final Fantasy VI Data\`, beside the app. **Phones and tablets:** inside the app.
- **Deleting the game's folder, or the app on a phone, deletes them.**
- **Updating on Windows and Linux:** unpack the new version over the folder you have, or start the new one once before you delete the old folder, so that it can copy your saves and data.

### If you have an earlier version
- **From the Builder, on Mac, Windows and Linux:** your saves are copied into the game's folder on the first start, and the old ones stay where they were. The first launch asks for your files once. A quick save made by the old version loads only if the party walked free when you made it, so save in the game itself first.
- **From the Builder, on Android:** that game was signed with a key of your own, so this one cannot be installed over it. Uninstall the old one first. **That deletes its saves.** From this version on, updates install over it and keep them.
- **From the Builder, on iPhone and iPad:** signed with the same Apple ID and bundle identifier it installs over the old one and keeps the saves.

### The game
- **English and Japanese in one game:** the pause screen changes the language at any time.
- **The picture takes your window's shape**, ultrawide too, with new scenery at the sides made of the game's own art ([screen by screen]($REPO/blob/$REV/docs/ff6/native/WIDE_VIEW.md)).
- **A cathode ray filter:** Filter in the pause screen shows the picture as on a television of the time. It is off until you choose it.
- **Skies, haze and the windows' shading are smooth**, without bands.
- **The PlayStation version's two movies**, with that version's disc, drawn anew on the graphics card as they play. Cinematics in the pause screen chooses Restored, Original or Off.
- **The original's bugs are fixed** ([every fix]($REPO/blob/$REV/docs/ff6/native/ORIGINAL_BUGS.md)).
- **The bonus content of Final Fantasy VI Advance**, with that version's two ROMs: the Dragon's Den, the Soul Shrine, four espers, three spells and fifteen new weapons and other gear.
- **Quick Save and Quick Load** on the pause screen, anywhere: in battles, menus and scenes too.
- **Keyboard and controllers for two players**, all changed on the pause screen.
- **Touch controls** made for the game, on phones and tablets, which are held on their side.
- **Saving after the ending**, to go on from the airship before the last tower.

Every feature is listed in the [README]($REPO/blob/$REV/README.md).

Source: [native/ff6/]($REPO/tree/$REV/native/ff6), [release/]($REPO/tree/$REV/release).
EOF

if [ $DRY = 1 ]; then
    cat "$NOTES"
    ls -la "$@" || true
    [ ! -f $DIST/NOT-READY ] || { echo "not to be published yet:"; cat $DIST/NOT-READY; }
    rm -f "$NOTES"
    exit 0
fi
if gh release view "$TAG" >/dev/null 2>&1; then
    # the same version again: its tag moves to the source these files are from
    git tag -f "$TAG" "$REV" >/dev/null
    git push -q -f origin "refs/tags/$TAG"
    gh release upload "$TAG" "$@" --clobber
    gh release edit "$TAG" --notes-file "$NOTES"
else
    gh release create "$TAG" "$@" --target "$REV" --title "Final Fantasy VI $VERSION" --notes-file "$NOTES"
fi
rm -f "$NOTES"
gh release view "$TAG" --json url -q .url
