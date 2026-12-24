#!/bin/bash
# Builds a signed iOS app (.ipa) for TestFlight and the App Store.
#
#   tool/build_ipa.sh                 build it
#   tool/build_ipa.sh --config-only   only check the settings and write the
#                                     two files below
#
# Settings come from app/.env.signing or from environment variables with the
# same names, which win. README.md, "Release builds", explains each one.
#
# It writes two git-ignored files to build/ios-signing/:
#   Signing.xcconfig     which team, certificate and profiles sign the archive
#   ExportOptions.plist  the same, for turning the archive into an .ipa
# Xcode gets the first through XCODE_XCCONFIG_FILE, for this build only, so the
# Xcode project holds no account details, and debug, simulator and
# --no-codesign builds are not affected.
set -euo pipefail

app_id=com.everydaymo.everydayMo
widget_id=$app_id.QuickActionsWidget

cd "$(dirname "$0")/.."
env_file=$PWD/.env.signing
out=$PWD/build/ios-signing

fail() {
  echo "iOS signing: $1" >&2
  exit 1
}

# setting NAME: the environment variable, else the value in .env.signing.
# Reads the file as text; nothing in it is run.
setting() {
  local value=${!1:-}
  if [[ -z $value && -f $env_file ]]; then
    value=$(sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$env_file" | tail -n 1 | sed 's/[[:space:]]*$//')
  fi
  printf '%s' "$value"
}

config_only=false
case ${1:-} in
  '') ;;
  --config-only) config_only=true ;;
  *) fail "unknown option $1 (the only one is --config-only)" ;;
esac

team=$(setting IOS_TEAM_ID)
app_profile=$(setting IOS_APP_PROFILE)
widget_profile=$(setting IOS_WIDGET_PROFILE)
certificate=$(setting IOS_SIGNING_CERTIFICATE)
certificate=${certificate:-Apple Distribution}
method=$(setting IOS_EXPORT_METHOD)
method=${method:-app-store-connect}

missing=()
[[ -n $team ]] || missing+=(IOS_TEAM_ID)
[[ -n $app_profile ]] || missing+=(IOS_APP_PROFILE)
[[ -n $widget_profile ]] || missing+=(IOS_WIDGET_PROFILE)
if ((${#missing[@]})); then
  fail "not set up yet. Missing: ${missing[*]}.
Set them in $env_file or as environment variables.
They come from your Apple Developer account: see README.md, \"Release builds\" > iOS."
fi

[[ $team =~ ^[A-Z0-9]{10}$ ]] || fail "IOS_TEAM_ID should be 10 capital letters and digits."
# These go into an xcconfig and a plist, where other characters have meanings.
for name in "$app_profile" "$widget_profile" "$certificate" "$method"; do
  [[ $name =~ ^[A-Za-z0-9\ ._:\(\)-]+$ ]] ||
    fail "\"$name\" has a character this script can't use. Use letters, digits, spaces and . _ : ( ) - only."
done

mkdir -p "$out"

# Xcode applies these to every target, so each target looks up its profile by
# its own bundle id. Targets with no profile here (plugins) get none.
cat >"$out/Signing.xcconfig" <<EOF
// Written by tool/build_ipa.sh; do not edit or commit.
CODE_SIGN_STYLE = Manual
DEVELOPMENT_TEAM = $team
CODE_SIGN_IDENTITY = $certificate
CODE_SIGN_IDENTITY[sdk=iphoneos*] = $certificate
SIGNING_PROFILE_${app_id//./_} = $app_profile
SIGNING_PROFILE_${widget_id//./_} = $widget_profile
PROVISIONING_PROFILE_SPECIFIER = \$(SIGNING_PROFILE_\$(PRODUCT_BUNDLE_IDENTIFIER:c99extidentifier))
EOF

cat >"$out/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>$method</string>
	<key>teamID</key>
	<string>$team</string>
	<key>signingStyle</key>
	<string>manual</string>
	<key>signingCertificate</key>
	<string>$certificate</string>
	<key>provisioningProfiles</key>
	<dict>
		<key>$app_id</key>
		<string>$app_profile</string>
		<key>$widget_id</key>
		<string>$widget_profile</string>
	</dict>
	<key>manageAppVersionAndBuildNumber</key>
	<false/>
</dict>
</plist>
EOF
plutil -lint -s "$out/ExportOptions.plist"

if $config_only; then
  echo "Settings are filled in. Wrote Signing.xcconfig and ExportOptions.plist to $out"
  exit 0
fi

identities=$(security find-identity -v -p codesigning)
[[ $identities == *"$certificate"* ]] ||
  fail "no \"$certificate\" certificate with its private key in this Mac's keychain.
See README.md, \"Release builds\" > iOS, for how to add it."

XCODE_XCCONFIG_FILE=$out/Signing.xcconfig \
  flutter build ipa --release --export-options-plist="$out/ExportOptions.plist"
