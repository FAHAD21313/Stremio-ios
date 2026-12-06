#!/usr/bin/env bash
set -euo pipefail

work="${ORIGIN_BUILD:?set ORIGIN_BUILD to the dependency workspace}"
archives="$work/src"
mkdir -p "$archives"

archive() {
  local path="$archives/$1" url="$2" hash="$3"
  if [[ ! -f "$path" ]]; then
    curl --fail --silent --show-error --location --retry 3 "$url" -o "$path.part"
    printf '%s  %s\n' "$hash" "$path.part" | shasum -a 256 -c -
    mv "$path.part" "$path"
  else
    printf '%s  %s\n' "$hash" "$path" | shasum -a 256 -c -
  fi
}

checkout_dependency() {
  local directory="$1" remote="$2" commit="$3"
  if [[ ! -d "$directory/.git" ]]; then
    git init -q "$directory"
  fi
  if [[ "$(git -C "$directory" rev-parse --verify HEAD 2>/dev/null || true)" != "$commit" ]]; then
    git -C "$directory" fetch -q --depth=1 "$remote" "$commit"
    git -C "$directory" checkout -q --detach FETCH_HEAD
  fi
  [[ "$(git -C "$directory" rev-parse HEAD)" == "$commit" ]]
}

archive SDL2-2.30.12.tar.gz https://www.libsdl.org/release/SDL2-2.30.12.tar.gz \
  ac356ea55e8b9dd0b2d1fa27da40ef7e238267ccf9324704850d5d47375b48ea
archive mbedtls-3.6.2.tar.bz2 https://github.com/Mbed-TLS/mbedtls/releases/download/mbedtls-3.6.2/mbedtls-3.6.2.tar.bz2 \
  8b54fb9bcf4d5a7078028e0520acddefb7900b3e66fec7f7175bb5b7d85ccdca
archive curl-8.11.1.tar.xz https://curl.se/download/curl-8.11.1.tar.xz \
  c7ca7db48b0909743eaef34250da02c19bc61d4f1dcedd6603f109409536ab56
archive ffmpeg-7.1.1.tar.xz https://ffmpeg.org/releases/ffmpeg-7.1.1.tar.xz \
  733984395e0dbbe5c046abda2dc49a5544e7e0e1e2366bba849222ae9e3a03b1
archive boost_1_86_0.tar.bz2 https://archives.boost.io/release/1.86.0/source/boost_1_86_0.tar.bz2 \
  1bed88e40401b2cb7a1f76d4bab499e352fa4d0c5f31c0dbae64e24d34d7513b
archive MobileVLCKit-3.6.0.tar.xz https://download.videolan.org/pub/cocoapods/prod/MobileVLCKit-3.6.0-c73b779f-dd8bfdba.tar.xz \
  1a5077beeb7bf943a3fbbb91523752e50a10d490a3046cb9808d906784ddbc36

mkdir -p "$work/mac" "$work/ffmpeg" "$work/engine/deps/nuvio_boost-src" "$work/ios/vlckit"
tar -xzf "$archives/SDL2-2.30.12.tar.gz" -C "$work/mac"
tar -xJf "$archives/ffmpeg-7.1.1.tar.xz" -C "$work/ffmpeg"
tar -xjf "$archives/boost_1_86_0.tar.bz2" -C "$work/engine/deps/nuvio_boost-src" --strip-components 1
vlc="MobileVLCKit-binary/MobileVLCKit.xcframework/ios-arm64_armv7_armv7s"
tar -xJf "$archives/MobileVLCKit-3.6.0.tar.xz" -C "$work/ios/vlckit" \
  "$vlc" MobileVLCKit-binary/COPYING.txt

checkout_dependency "$work/gopeed/src" https://github.com/GopeedLab/gopeed.git \
  e0951de270dee2703bb5bea0e81832c7e701aeef
checkout_dependency "$work/engine/src" https://github.com/NuvioMedia/nuvio-engine.git \
  99a18601fa12858cc8c62576dc72b87edbd81b9a
libtorrent="$work/engine/deps/nuvio_libtorrent-src"
checkout_dependency "$libtorrent" https://github.com/arvidn/libtorrent.git \
  740a0b9aeabe00e762cc0efe4a0f27593db2550b
git -C "$libtorrent" submodule update --init --depth=1 deps/try_signal
