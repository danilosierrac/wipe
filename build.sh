#!/bin/zsh
# Tests, builds and signs Wipe.app. A stable signature keeps the Accessibility permission across rebuilds.
set -e
cd "${0:A:h}"
W=$(mktemp -d)
for a in arm64 x86_64; do # alongside the tests, to save time
  swiftc -O -swift-version 5 -target $a-apple-macosx14.0 Sources/*.swift -o $W/Wipe-$a & pids+=($!)
done
swiftc -swift-version 5 -target arm64-apple-macosx14.0 $(ls Sources/*.swift | grep -v main.swift) Tests/main.swift -o $W/tests
$W/tests $W
mkdir -p Wipe.app/Contents/{MacOS,Resources} $W/Wipe.iconset
for s in 16 32 128 256 512; do
  sips -z $s $s $W/icon.png --out $W/Wipe.iconset/icon_${s}x${s}.png >/dev/null
  sips -z $((s*2)) $((s*2)) $W/icon.png --out $W/Wipe.iconset/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns $W/Wipe.iconset -o Wipe.app/Contents/Resources/Wipe.icns
cp Info.plist Wipe.app/Contents/
cp Fonts/* Wipe.app/Contents/Resources/
for p in $pids; do wait $p; done
lipo -create $W/Wipe-arm64 $W/Wipe-x86_64 -output Wipe.app/Contents/MacOS/Wipe
# Skip revoked certificates: macOS treats apps signed with one as malware.
ID=""
security find-certificate -a -c "Apple Development" -p | awk -v d=$W '/BEGIN/{n++} {print > (d "/cert" n ".pem")}'
for c in $W/cert*.pem(N); do
  h=$(openssl x509 -in $c -noout -fingerprint -sha1 | sed 's/.*=//' | tr -d ':')
  security find-identity -v -p codesigning | grep -q $h || continue
  if security verify-cert -c $c -p codeSign -R ocsp 2>&1 | grep -q REVOKED; then echo "Skipping revoked certificate $h"; continue; fi
  ID=$h; break
done
codesign --force --options runtime --sign "${ID:--}" Wipe.app
codesign --verify --strict Wipe.app
echo "Signed with ${ID:-ad hoc}"
echo "Built Wipe.app (previews in $W)"
