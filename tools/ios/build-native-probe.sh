#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/../.." && pwd)"
build="$root/build/ios-probe"
native="$root/ios/Native"
deps="${ORIGIN_BUILD:-$HOME/origin-build}/ios/deps"
sdk="${IOS_SDK:-$(xcrun --sdk iphoneos --show-sdk-path)}"
target="arm64-apple-ios15.0"
name="NativeServicesProbe"
mkdir -p "$build" "$root/dist"
pkg="$(mktemp -d "$build/package.XXXXXX")"
trap 'rm -rf -- "$pkg"' EXIT
app="$pkg/Payload/$name.app"
mkdir -p "$app"

cflags=(-target "$target" -isysroot "$sdk" -std=c11 -D_DARWIN_C_SOURCE
  -DSB_PHONE=1 -DSB_IOS=1 -O2 -fno-strict-aliasing
  -I"$root/src" -I"$root/third_party/cjson" -I"$deps/include")
objects=()
for source in src/core/net.c src/core/store.c src/phone/ios/dlshim.c third_party/cjson/cJSON.c \
  ios/Native/Bridge/ServiceProbe.c ios/Native/Bridge/ServicePlatform.c; do
  object="$build/$(basename "$source" .c).o"
  flags=()
  if [[ "$source" == src/core/net.c ]]; then
    flags=(-include "$root/src/phone/ios/dlshim.h")
  fi
  xcrun --sdk iphoneos clang "${cflags[@]}" ${flags[@]+"${flags[@]}"} -c "$root/$source" -o "$object"
  objects+=("$object")
done

libs=("$deps/lib/libcurl.a" "$deps/lib/libmbedtls.a" "$deps/lib/libmbedx509.a" "$deps/lib/libmbedcrypto.a")
for name_optional in everest p256m; do
  if [[ -f "$deps/lib/lib$name_optional.a" ]]; then
    libs+=("$deps/lib/lib$name_optional.a")
  fi
done
xcrun --sdk iphoneos swiftc -sdk "$sdk" -target "$target" -parse-as-library -O \
  -module-name "$name" -import-objc-header "$native/Bridge/ServiceProbe.h" \
  "$native/App/ServiceProbeApp.swift" "${objects[@]}" "${libs[@]}" \
  -framework Security -framework SystemConfiguration -lz -liconv -lresolv \
  -Xlinker -dead_strip -o "$app/$name"

xcrun nm "$app/$name" > "$build/symbols.txt"
xcrun otool -L "$app/$name" > "$build/dependencies.txt"
if grep -Eq '[[:space:]]_(SDL_|gl[A-Z])' "$build/symbols.txt" ||
  grep -Eq 'OpenGLES|SDL2' "$build/dependencies.txt"; then
  echo "Unexpected renderer symbols or libraries in the native services probe" >&2
  exit 1
fi
cp "$native/Resources/Info.plist" "$native/Resources/ServiceProbe.json" "$root/assets/cacert.pem" "$app/"
plutil -lint "$app/Info.plist"
archive="$root/dist/native-services-probe.ipa"
(cd "$pkg" && zip -qry "$pkg/$name.ipa" Payload)
mv "$pkg/$name.ipa" "$archive"
unzip -tq "$archive"
