#!/bin/bash
set -euo pipefail

project_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
output_dir="$project_dir/dist"
architecture="${MULI_ARCH:-$(uname -m)}"
signing_identity="${MULI_SIGN_IDENTITY:-OwnClip Local Code Signing}"
notary_profile="${MULI_NOTARY_PROFILE:-}"

case "$architecture" in
    arm64|x86_64) ;;
    *) printf 'Unsupported macOS architecture: %s\n' "$architecture" >&2; exit 1 ;;
esac
if [[ $# -gt 1 || ( $# -eq 1 && "$1" != --app-only ) ]]; then
    printf 'Usage: %s [--app-only]\n' "$0" >&2
    exit 1
fi
if [[ -z "$signing_identity" || "$signing_identity" == - ]]; then
    printf 'A persistent code signing identity is required.\n' >&2
    exit 1
fi

identities=$(/usr/bin/security find-identity -v -p codesigning)
matches=$(printf '%s\n' "$identities" | /usr/bin/awk -v requested="$signing_identity" '
    /^[[:space:]]*[0-9]+\) / {
        hash = $2
        name = $0
        sub(/^[^\"]*\"/, "", name)
        sub(/\"[[:space:]]*$/, "", name)
        if (name == requested || toupper(hash) == toupper(requested)) {
            printf "%s\t%s\n", hash, name
        }
    }')
count=$(printf '%s\n' "$matches" | /usr/bin/awk 'NF { count++ } END { print count+0 }')
if [[ "$count" != 1 ]]; then
    printf 'Expected one valid signing identity for "%s", found %s.\n' "$signing_identity" "$count" >&2
    printf 'Set MULI_SIGN_IDENTITY to a valid certificate name or SHA-1 fingerprint.\n' >&2
    exit 1
fi
IFS=$'\t' read -r signing_hash signing_name <<< "$matches"

signing_options=(--force --sign "$signing_hash")
developer_id=false
if [[ "$signing_name" == 'Developer ID Application:'* ]]; then
    developer_id=true
    signing_options+=(--options runtime --timestamp)
else
    signing_options+=(--timestamp=none)
fi
if [[ -n "$notary_profile" ]] && { [[ "${1:-}" == --app-only ]] || [[ "$developer_id" == false ]]; }; then
    printf 'Notarization requires a full DMG build and a Developer ID Application identity.\n' >&2
    exit 1
fi

if [[ -z "${DEVELOPER_DIR:-}" && "$(/usr/bin/xcode-select -p)" == /Library/Developer/CommandLineTools && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
build_dir="$project_dir/DerivedData/macOS-$architecture"
mkdir -p "$output_dir" "$project_dir/DerivedData"
work_dir="$(mktemp -d "$project_dir/DerivedData/package.XXXXXXXX")"
trap 'rm -rf -- "$work_dir"' EXIT

printf 'Building and signing Muli with %s\n' "$signing_name"
/usr/bin/xcodebuild -project "$project_dir/Muli.xcodeproj" -scheme Muli -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath "$build_dir" \
    ARCHS="$architecture" ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build

app="$work_dir/Muli.app"
/usr/bin/ditto "$build_dir/Build/Products/Release/Muli.app" "$app"
widget="$app/Contents/PlugIns/MuliWidget.appex"
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
app_group=$(/usr/libexec/PlistBuddy -c 'Print :MuliAppGroup' "$app/Contents/Info.plist")
for target in App Widget; do
    entitlements="$work_dir/$target.entitlements"
    cp "$project_dir/Configuration/$target-macOS.entitlements" "$entitlements"
    /usr/libexec/PlistBuddy -c "Set :com.apple.security.application-groups:0 $app_group" "$entitlements"
done

# Sign from the innermost extension to the enclosing application.
/usr/bin/codesign "${signing_options[@]}" --entitlements "$work_dir/Widget.entitlements" "$widget"
/usr/bin/codesign "${signing_options[@]}" --entitlements "$work_dir/App.entitlements" "$app"
/usr/bin/codesign --verify --deep --strict "$app"

if [[ "${1:-}" != --app-only ]]; then
    dmg_name="Muli-$version-$architecture.dmg"
    dmg="$work_dir/$dmg_name"
    image_dir="$work_dir/image"
    mkdir "$image_dir"
    /usr/bin/ditto "$app" "$image_dir/Muli.app"
    ln -s /Applications "$image_dir/Applications"
    /usr/bin/hdiutil create -volname '木历' -srcfolder "$image_dir" -fs HFS+ -format UDZO "$dmg"
    if [[ "$developer_id" == true ]]; then
        /usr/bin/codesign --sign "$signing_hash" --timestamp "$dmg"
    fi
    if [[ -n "$notary_profile" ]]; then
        /usr/bin/xcrun notarytool submit "$dmg" --keychain-profile "$notary_profile" --wait --output-format plist > "$work_dir/notary.plist"
        status=$(/usr/libexec/PlistBuddy -c 'Print :status' "$work_dir/notary.plist")
        if [[ "$status" != Accepted ]]; then
            cat "$work_dir/notary.plist" >&2
            exit 1
        fi
        /usr/bin/xcrun stapler staple "$dmg"
        /usr/bin/xcrun stapler validate "$dmg"
        /usr/bin/xcrun stapler staple "$app"
        /usr/bin/xcrun stapler validate "$app"
    fi
    /usr/bin/hdiutil verify "$dmg"
    mv -f "$dmg" "$output_dir/$dmg_name"
    printf 'DMG: %s\n' "$output_dir/$dmg_name"
fi

# Publish the complete signed bundle only after validation.
rm -rf -- "$output_dir/Muli.app"
mv "$app" "$output_dir/Muli.app"
printf 'App: %s\n' "$output_dir/Muli.app"
