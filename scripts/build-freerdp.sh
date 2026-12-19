#!/bin/bash
#
# Builds the pinned FreeRDP release (libfreerdp, libfreerdp-client, WinPR) and
# its one external dependency, OpenSSL, into a self-contained prefix. The app
# links them statically: it carries no libraries of its own, so library
# validation has nothing to refuse, ad hoc signed or not (docs/RELEASING.md).
# OpenSSL is also built shared, for the test server only.
#
# Pins:
#   FREERDP_VERSION          "<version> <sha256 of the release tarball>"
#   scripts/OPENSSL_VERSION  "<version> <sha256 of the release tarball>"
#
# Usage: scripts/build-freerdp.sh [--force] [--print-key]
#
# Environment:
#   VISTARA_ARCHS       target architectures (default: "arm64 x86_64"). With
#                       more than one, each is built in a work directory of
#                       its own and the libraries are joined with lipo.
#   VISTARA_ARCH        one architecture, as VISTARA_ARCHS with one entry
#   VISTARA_BUILD_DIR   work directory (default: <repo>/build/freerdp)
#
# Output: $VISTARA_BUILD_DIR/prefix/{include,lib}, with every static library
# the app links joined in lib/libvistara-freerdp.a

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ARCHS="${VISTARA_ARCHS:-${VISTARA_ARCH:-arm64 x86_64}}"
read -r -a ARCH_LIST <<<"$ARCHS"
ARCH="${ARCH_LIST[0]}"
DEPLOYMENT_TARGET="14.0"
WORK="${VISTARA_BUILD_DIR:-$ROOT/build/freerdp}"
PREFIX="$WORK/prefix"
STAMP="$PREFIX/.vistara-build-key"

read -r FREERDP_VERSION FREERDP_SHA256 <"$ROOT/FREERDP_VERSION"
read -r OPENSSL_VERSION OPENSSL_SHA256 <"$ROOT/scripts/OPENSSL_VERSION"

FREERDP_URL="https://github.com/FreeRDP/FreeRDP/releases/download/$FREERDP_VERSION/freerdp-$FREERDP_VERSION.tar.gz"
OPENSSL_URL="https://github.com/openssl/openssl/releases/download/openssl-$OPENSSL_VERSION/openssl-$OPENSSL_VERSION.tar.gz"

sha256() { shasum -a 256 "$1" | cut -d' ' -f1; }

# Everything that changes the result: both pins, the architectures, this script.
BUILD_KEY="$(printf '%s\n' "$FREERDP_VERSION" "$FREERDP_SHA256" "$OPENSSL_VERSION" "$OPENSSL_SHA256" \
  "${ARCH_LIST[*]}" "$(sha256 "${BASH_SOURCE[0]}")" | shasum -a 256 | cut -d' ' -f1)"

FORCE=0
for arg in "$@"; do
  case "$arg" in
    --force) FORCE=1 ;;
    --print-key) echo "$BUILD_KEY"; exit 0 ;;
    *) echo "unknown argument: $arg" >&2; exit 2 ;;
  esac
done

log() { printf '\n==> %s\n' "$*"; }
die() { echo "error: $*" >&2; exit 1; }

[[ "$(uname -s)" == "Darwin" ]] || die "this script builds for macOS and must run on macOS"
for tool in cmake curl shasum tar make install_name_tool otool lipo libtool nm xcrun; do
  command -v "$tool" >/dev/null || die "missing required tool: $tool"
done

if [[ $FORCE -eq 0 && -f "$STAMP" && "$(cat "$STAMP")" == "$BUILD_KEY" ]]; then
  echo "FreeRDP $FREERDP_VERSION (${ARCH_LIST[*]}) is up to date in $PREFIX"
  exit 0
fi

# ---------------------------------------------------------------------------
# Several architectures: build each on its own, then join the libraries.
if [[ ${#ARCH_LIST[@]} -gt 1 ]]; then
  sub_args=()
  [[ $FORCE -eq 1 ]] && sub_args+=(--force)
  for arch in "${ARCH_LIST[@]}"; do
    log "Building for $arch"
    start=$SECONDS
    VISTARA_ARCHS="$arch" VISTARA_BUILD_DIR="$WORK/$arch" "${BASH_SOURCE[0]}" ${sub_args[@]+"${sub_args[@]}"}
    echo "Built $arch in $((SECONDS - start)) s"
  done

  log "Joining ${ARCH_LIST[*]} into $PREFIX"
  first="$WORK/${ARCH_LIST[0]}/prefix"
  # The shim compiles against one set of headers for every slice, so the
  # headers must not differ between architectures. Only these may: each
  # build's own install paths, and the architecture's name, which FreeRDP
  # uses for its build information only. None changes a type or a layout.
  same_except=(-I 'INSTALL_PREFIX' -I 'DATA_PATH' -I 'INSTALL_SYSCONFDIR' -I 'INSTALL_LOCALEDIR' -I 'TARGET_ARCH')
  for arch in "${ARCH_LIST[@]:1}"; do
    diff -r "${same_except[@]}" "$first/include" "$WORK/$arch/prefix/include" ||
      die "the installed headers differ between ${ARCH_LIST[0]} and $arch"
  done
  rm -rf "$PREFIX"
  cp -R "$first" "$PREFIX"
  rm -f "$PREFIX/.vistara-build-key"
  while IFS= read -r lib; do
    name="${lib#"$first/"}"
    slices=()
    for arch in "${ARCH_LIST[@]}"; do slices+=("$WORK/$arch/prefix/$name"); done
    lipo -create "${slices[@]}" -output "$PREFIX/$name"
  done < <(find "$first/lib" -maxdepth 1 -type f \( -name '*.dylib' -o -name '*.a' \))

  status=0
  while IFS= read -r lib; do
    archs="$(lipo -archs "$lib")"
    for arch in "${ARCH_LIST[@]}"; do
      [[ " $archs " == *" $arch "* ]] || { echo "$lib: expected $arch, found $archs" >&2; status=1; }
    done
  done < <(find "$PREFIX/lib" -maxdepth 1 -type f \( -name '*.dylib' -o -name '*.a' \))
  [[ $status -eq 0 ]] || die "verification failed"
  for arch in "${ARCH_LIST[@]}"; do
    echo "$arch slice: $(du -sk "$WORK/$arch/prefix/lib" | cut -f1) KiB of libraries"
  done
  echo "universal: $(du -sk "$PREFIX/lib" | cut -f1) KiB of libraries"

  echo "$BUILD_KEY" >"$STAMP"
  log "Done: FreeRDP $FREERDP_VERSION with OpenSSL $OPENSSL_VERSION (${ARCH_LIST[*]}) in $PREFIX"
  exit 0
fi

JOBS="$(sysctl -n hw.ncpu)"
GENERATOR=()
if command -v ninja >/dev/null; then GENERATOR=(-G Ninja); fi

rm -rf "$PREFIX" "$WORK/src" "$WORK/obj"
mkdir -p "$PREFIX" "$WORK/src" "$WORK/obj" "$WORK/downloads"

# fetch <url> <sha256> <destination directory>
fetch() {
  local url="$1" expected="$2" dest="$3" archive actual
  archive="$WORK/downloads/$(basename "$url")"
  if [[ ! -f "$archive" || "$(sha256 "$archive")" != "$expected" ]]; then
    curl --fail --location --silent --show-error --retry 3 --proto '=https' --output "$archive" "$url"
  fi
  actual="$(sha256 "$archive")"
  if [[ "$actual" != "$expected" ]]; then
    rm -f "$archive"
    die "checksum mismatch for $url: expected $expected, got $actual"
  fi
  mkdir -p "$dest"
  tar -xzf "$archive" -C "$dest" --strip-components 1
}

# Keep Homebrew and MacPorts out of the build: nothing they provide may leak in.
export PKG_CONFIG_LIBDIR="$PREFIX/lib/pkgconfig"
unset PKG_CONFIG_PATH
export MACOSX_DEPLOYMENT_TARGET="$DEPLOYMENT_TARGET"

# ---------------------------------------------------------------------------
log "OpenSSL $OPENSSL_VERSION ($ARCH)"
fetch "$OPENSSL_URL" "$OPENSSL_SHA256" "$WORK/src/openssl"
(
  cd "$WORK/src/openssl"
  # --openssldir points at a directory no user can write to, so a bundled
  # OpenSSL never reads an openssl.cnf or CA files from a path baked in at
  # build time. no-module keeps all providers inside libcrypto: there is no
  # modules directory to ship.
  ./Configure "darwin64-$ARCH-cc" shared no-tests no-docs no-apps no-module no-engine \
    --prefix="$PREFIX" --libdir=lib --openssldir=/var/empty \
    "-mmacosx-version-min=$DEPLOYMENT_TARGET"
  make -j"$JOBS" build_sw
  make install_sw
)

# OpenSSL records absolute install names. Make them relative, so the test
# server's FreeRDP libraries record @rpath references.
chmod u+w "$PREFIX"/lib/libssl.3.dylib "$PREFIX"/lib/libcrypto.3.dylib
install_name_tool -id @rpath/libcrypto.3.dylib "$PREFIX/lib/libcrypto.3.dylib"
install_name_tool -id @rpath/libssl.3.dylib \
  -change "$PREFIX/lib/libcrypto.3.dylib" @rpath/libcrypto.3.dylib \
  "$PREFIX/lib/libssl.3.dylib"

# ---------------------------------------------------------------------------
log "FreeRDP $FREERDP_VERSION ($ARCH)"
fetch "$FREERDP_URL" "$FREERDP_SHA256" "$WORK/src/freerdp"

# Channels Vistara does not use. Fewer parsers of untrusted server data means
# less attack surface. Kept: cliprdr, disp, drdynvc, drive, printer, rdpdr,
# rdpgfx, rdpsnd, smartcard, and the small input and graphics helpers.
DISABLED_CHANNELS=(AUDIN LOCATION PARALLEL RDACCESS RDP2TCP RDPEAR RDPECAM RDPECI REMDESK SERIAL SSHAGENT TSMF URBDRC)
CHANNEL_FLAGS=()
for channel in "${DISABLED_CHANNELS[@]}"; do CHANNEL_FLAGS+=("-DCHANNEL_$channel=OFF"); done
# The printer channel's client is off by default without CUPS. Vistara gives
# it a printer backend of its own (Packages/RDPKit/Sources/CFreeRDP/printer.c),
# so CUPS stays off: no Mac printer is reached through it.
CHANNEL_FLAGS+=("-DCHANNEL_PRINTER_CLIENT=ON")
# Smart cards (docs/DESIGN.md, Smart cards): the channel reaches the Mac's
# readers through WinPR's PC/SC layer, which opens macOS's PC/SC framework
# when a session first asks, so nothing is linked for it. FreeRDP's emulated
# card stays built: RDPKit's tests present it in place of a reader, and the
# app never asks for it.
CHANNEL_FLAGS+=("-DWITH_SMARTCARD_PCSC=ON" "-DWITH_SMARTCARD_EMULATE=ON")

# FreeRDP picks its target from CMAKE_SYSTEM_PROCESSOR, which is the host's
# unless cross compiling: building x86_64 on Apple silicon must say so.
CROSS_FLAGS=()
if [[ "$ARCH" != "$(uname -m)" ]]; then
  CROSS_FLAGS=(-DCMAKE_SYSTEM_NAME=Darwin -DCMAKE_SYSTEM_PROCESSOR="$ARCH")
fi

# H.264 stays off, as without FFmpeg it always was: FreeRDP 3.35.0 added a
# VideoToolbox decoder that is on by default on macOS (WITH_APPLE_VIDEOTOOLBOX).
# Turning H.264 on is a decision of its own: another parser of server data, and
# the app's frame path tested with it.

# Runtime checks. Of the options FreeRDP calls runtime checks (rdp.c,
# option_is_runtime_checks), 3.33.1 has one: WITH_VERBOSE_WINPR_ASSERT, on by
# default (cmake/CommonConfigOptions.cmake). With it on, a failed WINPR_ASSERT
# logs a backtrace and aborts, and every connection logs a warning that the
# build "might slow down the application". With it off, WINPR_ASSERT is plain
# assert(), which a Release build compiles out through NDEBUG: about 9,900
# checks in the code that parses server data would go away silently.
# Vistara turns the option off and keeps the asserts by leaving NDEBUG out of
# the release flags, so a failed assert still stops the process (with the
# condition, file, and line in the crash report) instead of running on in a
# broken state. The checks cost the same either way; only the verbose logging
# of a failure goes. CI and releases use this same build, so a failed assert
# is loud in both, and the tested libraries are the shipped ones.
# Nothing else in FreeRDP depends on NDEBUG (only uwac, which is not built).
RUNTIME_CHECK_FLAGS=(
  -DWITH_VERBOSE_WINPR_ASSERT=OFF
  -DCMAKE_C_FLAGS_RELEASE=-O3
  -DCMAKE_CXX_FLAGS_RELEASE=-O3
)

# The version is the release's own. By default FreeRDP asks git for a tag,
# and the source is unpacked inside Vistara's checkout: a Vistara tag such as
# v0.5.1-beta would make it FreeRDP 0.5.1, with libraries named libwinpr0.
cmake -S "$WORK/src/freerdp" -B "$WORK/obj/freerdp" ${GENERATOR[@]+"${GENERATOR[@]}"} \
  -DCMAKE_BUILD_TYPE=Release \
  -DUSE_VERSION_FROM_GIT_TAG=OFF \
  "${RUNTIME_CHECK_FLAGS[@]}" \
  -DCMAKE_OSX_ARCHITECTURES="$ARCH" \
  -DCMAKE_OSX_DEPLOYMENT_TARGET="$DEPLOYMENT_TARGET" \
  -DCMAKE_INSTALL_PREFIX="$PREFIX" \
  -DCMAKE_INSTALL_LIBDIR=lib \
  -DCMAKE_PREFIX_PATH="$PREFIX" \
  -DCMAKE_IGNORE_PREFIX_PATH="/opt/homebrew;/usr/local;/opt/local" \
  -DOPENSSL_ROOT_DIR="$PREFIX" \
  -DBUILD_SHARED_LIBS=OFF \
  -DOPENSSL_USE_STATIC_LIBS=ON \
  -DBUILD_TESTING=OFF \
  -DWITH_CLIENT_COMMON=ON \
  -DWITH_CLIENT=OFF \
  -DWITH_SERVER=OFF \
  -DWITH_SAMPLE=OFF \
  -DWITH_X11=OFF \
  -DWITH_MANPAGES=OFF \
  -DWITH_WINPR_TOOLS=OFF \
  -DWITH_FFMPEG=OFF \
  -DWITH_APPLE_VIDEOTOOLBOX=OFF \
  -DWITH_SWSCALE=OFF \
  -DWITH_CAIRO=OFF \
  -DWITH_OPUS=OFF \
  -DWITH_KRB5=OFF \
  -DWITH_PKCS11=OFF \
  -DWITH_JSON_DISABLED=ON \
  -DWITH_AAD=OFF \
  -DWITH_URIPARSER=OFF \
  -DWITH_CUPS=OFF \
  -DWITH_FUSE=OFF \
  -DWITH_MACAUDIO=ON \
  -DWITH_INTERNAL_MD4=ON \
  -DWITH_INTERNAL_MD5=ON \
  -DWITH_INTERNAL_RC4=ON \
  "${CHANNEL_FLAGS[@]}" ${CROSS_FLAGS[@]+"${CROSS_FLAGS[@]}"}
cmake --build "$WORK/obj/freerdp" --parallel "$JOBS"
cmake --install "$WORK/obj/freerdp"

# The licenses the app ships with (scripts/embed-licenses.sh), from the
# pinned sources: FreeRDP's and OpenSSL's, and the notice of the public
# domain MD4 and MD5 code WinPR builds in (WITH_INTERNAL_MD4, _MD5).
LICENSES="$PREFIX/share/vistara-licenses"
mkdir -p "$LICENSES"
cp "$WORK/src/freerdp/LICENSE" "$LICENSES/FreeRDP-LICENSE.txt"
cp "$WORK/src/openssl/LICENSE.txt" "$LICENSES/OpenSSL-LICENSE.txt"
# md5.c's opening comment, from the author's line to the end of the terms.
awk 'NR == 1 { next } /^ \*\// { exit } { sub(/^ \* ?/, ""); print }' \
  "$WORK/src/freerdp/winpr/libwinpr/crypto/md5.c" | sed -n '/^Author:/,/cut-down "BSD license"/p' \
  >"$LICENSES/MD4-MD5-NOTICE.txt"

# One archive for the app to link: FreeRDP, WinPR, and OpenSSL's static
# libraries. The linker takes only the objects it needs from it.
archives=()
while IFS= read -r archive; do archives+=("$archive"); done < <(
  find "$PREFIX/lib" -maxdepth 1 -type f -name 'lib*.a' ! -name 'libvistara-freerdp.a' | sort
)
echo "Joining ${#archives[@]} static libraries: ${archives[*]##*/}"
libtool -static -no_warning_for_no_symbols -o "$PREFIX/lib/libvistara-freerdp.a" "${archives[@]}"

# ---------------------------------------------------------------------------
log "Verifying $PREFIX"
status=0
for name in freerdp3 freerdp-client3 winpr3 ssl crypto vistara-freerdp; do
  [[ -f "$PREFIX/lib/lib$name.a" ]] || { echo "missing static library: lib$name.a" >&2; status=1; }
done
# FreeRDP must not be shared: the linker would take a dylib over the archive.
for name in freerdp3 freerdp-client3 winpr3; do
  ! compgen -G "$PREFIX/lib/lib$name*.dylib" >/dev/null || { echo "unexpected shared lib$name" >&2; status=1; }
done
for name in ssl crypto; do
  [[ -f "$PREFIX/lib/lib$name.3.dylib" ]] || { echo "missing lib$name.3.dylib for the test server" >&2; status=1; }
done
archs="$(lipo -archs "$PREFIX/lib/libvistara-freerdp.a")"
[[ " $archs " == *" $ARCH "* ]] || { echo "libvistara-freerdp.a: expected $ARCH, found $archs" >&2; status=1; }
while IFS= read -r lib; do
  archs="$(lipo -archs "$lib")"
  [[ " $archs " == *" $ARCH "* ]] || { echo "$lib: expected $ARCH, found $archs" >&2; status=1; }
  # First line of `otool -L` is the file name, the second its own install name.
  while IFS= read -r dep; do
    case "$dep" in
      @rpath/* | /usr/lib/* | /System/Library/*) ;;
      *) echo "$lib: non-relocatable reference: $dep" >&2; status=1 ;;
    esac
  done < <(otool -L "$lib" | tail -n +2 | awk '{print $1}')
done < <(find "$PREFIX/lib" -maxdepth 1 -type f -name '*.dylib')
for name in FreeRDP-LICENSE OpenSSL-LICENSE; do
  grep -F "Apache License" "$PREFIX/share/vistara-licenses/$name.txt" >/dev/null ||
    { echo "$name.txt is not the Apache License" >&2; status=1; }
done
grep -F "Redistribution and use in source and binary forms" "$PREFIX/share/vistara-licenses/MD4-MD5-NOTICE.txt" \
  >/dev/null || { echo "MD4-MD5-NOTICE.txt lacks the terms" >&2; status=1; }
[[ -f "$PREFIX/include/freerdp3/freerdp/freerdp.h" ]] || { echo "missing FreeRDP headers" >&2; status=1; }
grep -q "FREERDP_VERSION_FULL \"$FREERDP_VERSION\"" "$PREFIX/include/freerdp3/freerdp/version.h" ||
  { echo "installed headers do not report version $FREERDP_VERSION" >&2; status=1; }
# The runtime-check option is off, and the asserts are still compiled in:
# assert() calls __assert_rtn, which NDEBUG would have removed. (Not grep -q:
# under pipefail, a grep that stops reading early can fail the pipeline.)
# The build configuration the library reports is the generated buildflags.h.
grep -F "WITH_VERBOSE_WINPR_ASSERT=OFF" "$PREFIX/include/freerdp3/freerdp/buildflags.h" >/dev/null ||
  { echo "libfreerdp3 does not report WITH_VERBOSE_WINPR_ASSERT=OFF" >&2; status=1; }
for name in freerdp3 winpr3; do
  nm -u "$PREFIX/lib/lib$name.a" 2>/dev/null | grep "___assert_rtn" >/dev/null ||
    { echo "lib$name: asserts are compiled out" >&2; status=1; }
done
# The smart card channel, WinPR's PC/SC layer, and the emulated card for tests.
for check in "freerdp-client3 smartcard_DeviceServiceEntry" "winpr3 PCSC_GetSCardApiFunctionTable" \
  "freerdp3 Emulate_New"; do
  read -r name symbol <<<"$check"
  nm "$PREFIX/lib/lib$name.a" 2>/dev/null | grep -F "$symbol" >/dev/null ||
    { echo "lib$name lacks $symbol" >&2; status=1; }
done
[[ $status -eq 0 ]] || die "verification failed"

echo "$BUILD_KEY" >"$STAMP"
log "Done: FreeRDP $FREERDP_VERSION with OpenSSL $OPENSSL_VERSION ($ARCH) in $PREFIX"
