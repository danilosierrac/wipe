#!/bin/zsh
# Builds Wipe.zip for other people's Macs: Developer ID signature, then Apple's notarisation.
# Once, before the first release: xcrun notarytool store-credentials wipe
set -e
cd "${0:A:h}"
ID=$(security find-identity -v -p codesigning | awk '/Developer ID Application/ && !/REVOKED/ {print $2; exit}')
[ -n "$ID" ] || { echo "No Developer ID Application certificate. Create one in Xcode > Settings > Accounts > Manage Certificates."; exit 1; }
./build.sh
codesign --force --options runtime --timestamp --sign $ID Wipe.app
rm -f Wipe.zip
ditto -c -k --keepParent Wipe.app Wipe.zip
xcrun notarytool submit Wipe.zip --keychain-profile wipe --wait
xcrun stapler staple Wipe.app
rm Wipe.zip
ditto -c -k --keepParent Wipe.app Wipe.zip
spctl -a -vv Wipe.app
echo "Wipe.zip is ready"
