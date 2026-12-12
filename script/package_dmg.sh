#!/usr/bin/env bash
# Package the existing release bundle. Only --notarize-managed submits anything to Apple.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
fail() { echo "$*" >&2; exit 1; }
mode="${1:-}"
case "$mode" in
  --preview) channel=preview ;;
  --notarize-managed)
    channel=managed
    [[ -n "${VOXSTEAD_SIGN_IDENTITY:-}" && -n "${VOXSTEAD_NOTARY_PROFILE:-}" ]] ||
      fail "Set VOXSTEAD_SIGN_IDENTITY and VOXSTEAD_NOTARY_PROFILE before notarizing."
    ;;
  *) fail "Usage: $0 --preview | --notarize-managed" ;;
esac

app="$PWD/dist/Voxstead.app"
plist="$app/Contents/Info.plist"
read_key() { /usr/libexec/PlistBuddy -c "Print :$1" "$plist"; }
version="$(read_key CFBundleShortVersionString)"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Invalid version."
[[ "$(read_key CFBundleIdentifier)" == "labs.triherm.voxstead" ]] || fail "Unexpected bundle."
[[ "$(read_key VoxsteadIncludesWhisper)" == true ]] || fail "Build with VOXSTEAD_BUILD_CONFIGURATION=release first."
if [[ "$channel" == managed ]]; then
  [[ "$(read_key VoxsteadEdition)" == managed && "$(read_key VoxsteadAllowsChatGPTPlan)" == false ]] ||
    fail "Managed distribution requires a managed build with plan access disabled."
else
  [[ "$(read_key VoxsteadEdition)" == oss ]] || fail "Preview packaging expects an OSS build."
fi
validate_bundle() {
  local bundle="$1" binary details
  codesign --verify --deep --strict "$bundle"
  for binary in "$bundle/Contents/MacOS/"{Voxstead,whisper-cli-v1.9.5}; do
    [[ "$(lipo -archs "$binary")" == arm64 ]] || fail "Expected an arm64 binary."
    codesign --verify --strict "$binary"
    if otool -L "$binary" | tail -n +2 | grep -Ev '^[[:space:]]+(/usr/lib/|/System/Library/)' ; then
      fail "Unexpected non-system dependency in $binary."
    fi
    if [[ "$channel" == managed ]]; then
      details="$(codesign -dvvv "$binary" 2>&1)"
      [[ "$details" == *"Authority=Developer ID Application:"* && "$details" == *"(runtime)"* && "$details" == *"Timestamp="* ]] ||
        fail "Missing Developer ID, runtime or timestamp."
    fi
  done
  for notice in Whisper.txt whisper.cpp.txt Voxstead.txt; do
    [[ -s "$bundle/Contents/Resources/Licenses/$notice" ]] || fail "Missing $notice"
  done
  [[ "$(shasum -a 256 < "$bundle/Contents/Resources/ggml-base.bin" | cut -d' ' -f1)" == 60ed5bc3dd14eea856493d334349b405782ddcaf0028d4b5df4088345fba2efe ]] ||
    fail "Unexpected speech model."
}
validate_bundle "$app"
stage="$(mktemp -d "$PWD/dist/.package.XXXXXX")"
mount="$stage/mounted"
mounted=false
cleanup() {
  if [[ "$mounted" == true ]]; then hdiutil detach "$mount" || return; fi
  rm -rf "$stage"
}
trap cleanup EXIT
mkdir "$stage/image" "$stage/out" "$mount"
ditto "$app" "$stage/image/Voxstead.app"
ln -s /Applications "$stage/image/Applications"
filename="Voxstead-$version-$channel-arm64.dmg"
dmg="$stage/out/$filename"
output="$PWD/dist/release/v$version-$channel"
[[ ! -e "$output" ]] || fail "Output already exists: $output. Archive it before repackaging."
hdiutil create -quiet -volname "Voxstead $version" -srcfolder "$stage/image" -format UDZO -fs HFS+ "$dmg"
if [[ "$channel" == managed ]]; then
  codesign --sign "$VOXSTEAD_SIGN_IDENTITY" --timestamp "$dmg"
  codesign --verify --strict "$dmg"
  xcrun notarytool submit "$dmg" --keychain-profile "$VOXSTEAD_NOTARY_PROFILE" --wait
  xcrun stapler staple "$dmg"
  xcrun stapler validate "$dmg"
  spctl --assess --type open --context context:primary-signature "$dmg"
fi
hdiutil verify -quiet "$dmg"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mount" "$dmg"
mounted=true
validate_bundle "$mount/Voxstead.app"
[[ "$(readlink "$mount/Applications")" == /Applications ]] || fail "Missing Applications link."
if [[ "$channel" == managed ]]; then
  spctl --assess --type execute "$mount/Voxstead.app"
fi
hdiutil detach -quiet "$mount"
mounted=false
(cd "$stage/out" && shasum -a 256 "$filename" > SHA256SUMS && shasum -a 256 -c SHA256SUMS)
mkdir -p "$PWD/dist/release"
mv "$stage/out" "$output"
echo "$output/$filename"
