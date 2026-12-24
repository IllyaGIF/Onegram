#!/bin/sh
set -eu

ROOT="$(cd "$(dirname "$0")" && pwd)"
SRC="$ROOT/src"
SOURCE_LIST="$ROOT/voip_core_sources.txt"
OUT="${1:-/private/tmp/tgcalls_ios6_core_build}"
ARCH="${ARCH:-i386}"
SDK="${SDK:-iphonesimulator}"
OPENSSL="${OPENSSL:?OPENSSL must name an OpenSSL 3.5 installation prefix built for $ARCH}"

case "$SDK" in
iphoneos)
  MIN_VERSION="-miphoneos-version-min=4.3"
  ;;
*)
  MIN_VERSION="-mios-simulator-version-min=6.0"
  ;;
esac

CXXFLAGS="-arch $ARCH -std=c++11 -stdlib=libstdc++ $MIN_VERSION -O2 -DTGCALLS_LEGACY_VOICE_ONLY=1"
INCLUDES="-I$OPENSSL/include -I$ROOT/include -I$SRC -I$SRC/tgcalls -I$ROOT/../../Telegraph/thirdparty/opus/include/opus -I$ROOT/../../submodules/libtgvoip -include $ROOT/include/legacy/prelude.h"

compile_unit() {
  object="$OUT/$(echo "$1" | tr '/' '_').o"
  echo "CXX $1"
  xcrun --sdk "$SDK" clang++ $CXXFLAGS $INCLUDES -c "$SRC/$1" -o "$object"
}

pack_archive() {
  echo "AR libTgVoipWebrtcIOS6Core.a"
  xcrun libtool -static -o "$OUT/libTgVoipWebrtcIOS6Core.a" "$OUT"/*.o
  echo "$OUT/libTgVoipWebrtcIOS6Core.a"
}

mkdir -p "$OUT"

while read -r unit; do
  [ -n "$unit" ] || continue
  compile_unit "$unit"
done < "$SOURCE_LIST"

pack_archive
