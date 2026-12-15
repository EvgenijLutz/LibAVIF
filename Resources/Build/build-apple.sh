#!/bin/bash
# Build separate static XCFrameworks with Xcode, CMake, Ninja and Meson.
#
#   bash build-apple.sh                 # decode + encode -> build/LibAVIF
#   WITH_ENCODER=0 bash build-apple.sh  # decode only     -> build/AVIFDecoder
#   WITH_LIBYUV=0 bash build-apple.sh   # use libavif's built-in colour conversion
#   SIGNING_IDENTITY="" bash build-apple.sh  # skip signing
#
# The first encoder build downloads libaom if its source is missing.
# Each output directory includes Dependencies.txt for your Swift package.

cd "$(dirname "$0")" || exit 1
# common.sh uses tput, which can fail in a non-interactive terminal.
source ./common.sh || exit 1
set -euo pipefail

# --- Build settings ----------------------------------------------------------

WITH_ENCODER="${WITH_ENCODER:-1}"
WITH_LIBYUV="${WITH_LIBYUV:-1}"

# Only an unset variable falls back to common.sh. An empty value skips signing.
identity="${SIGNING_IDENTITY-$signing_identity}"
export DEVELOPER_DIR="${DEVELOPER_DIR:-$developer_path}"
jobs="${CMAKE_BUILD_PARALLEL_LEVEL:-$(getconf _NPROCESSORS_ONLN)}"

source_dir="$PWD/libavif-1.4.2"
deps="$PWD/dependencies"
dav="$deps/dav1d/dav1d-1.5.5"
aom="$deps/aom-v3.15.3"
yuv="$deps/libyuv-1768"

assert_path "$DEVELOPER_DIR"
assert_path "$source_dir"
assert_path "$dav"

# Device and simulator builds share these minimum deployment targets.
macos_min=12.0
ios_min=15.0
tvos_min=15.0
watchos_min=9.0
visionos_min=1.0

# --- Library selection -------------------------------------------------------
# Keep separate CMake caches for each combination of codecs and colour converters.
# Each module name corresponds to the archive at the same index, relative to
# the per-architecture build directory. Use the unmerged libavif archive.
mode=apple-dav1d
modules=(libavif libdav1d)
archives=(libavif_internal.a dav1d/lib/libdav1d.a)

# apple-dependencies.cmake exposes the Meson-built dav1d and bundled libyuv
# to libavif as SYSTEM targets without searching the host's installed libraries.
options=(
  -DCMAKE_PROJECT_libavif_INCLUDE="$PWD/apple-dependencies.cmake"
  -DCMAKE_BUILD_TYPE=Release
  -DCMAKE_C_STANDARD=11 -DCMAKE_C_STANDARD_REQUIRED=ON -DCMAKE_C_EXTENSIONS=OFF
  -DCMAKE_CXX_STANDARD=20 -DCMAKE_CXX_STANDARD_REQUIRED=ON -DCMAKE_CXX_EXTENSIONS=OFF
  -DBUILD_SHARED_LIBS=OFF
  -DAVIF_BUILD_APPS=OFF -DAVIF_BUILD_TESTS=OFF -DAVIF_BUILD_EXAMPLES=OFF
  -DAVIF_LIBSHARPYUV=OFF -DAVIF_LIBXML2=OFF
  -DAVIF_CODEC_DAV1D=SYSTEM -DAVIF_CODEC_LIBGAV1=OFF -DAVIF_CODEC_SVT=OFF
  -DAVIF_CODEC_RAV1E=OFF -DAVIF_CODEC_AVM=OFF
  -DAVIF_JPEG=OFF -DAVIF_ZLIBPNG=OFF
)

# dav1d handles every decode. Only the export build needs libaom.
case "$WITH_ENCODER" in
  1)
    output="$PWD/build/LibAVIF"
    mode+=-aom-enc
    if [[ ! -d "$aom" ]]; then
      git clone --depth 1 --branch v3.15.3 https://aomedia.googlesource.com/aom.git "$aom"
    fi
    options+=(
      -DAVIF_CODEC_AOM=LOCAL
      -DAVIF_CODEC_AOM_ENCODE=ON
      -DAVIF_CODEC_AOM_DECODE=OFF
      -DFETCHCONTENT_SOURCE_DIR_LIBAOM="$aom"
      -DENABLE_APPS=OFF
    )
    modules+=(libaom)
    archives+=(_deps/libaom-build/libaom.a)
    ;;
  0)
    output="$PWD/build/AVIFDecoder"
    options+=(-DAVIF_CODEC_AOM=OFF)
    ;;
  *) echo "WITH_ENCODER must be 0 or 1" >&2; exit 1 ;;
esac

# Prefer a standalone libyuv checkout when available. The bundled snapshot
# keeps the default colour conversion path available offline.
if [[ $WITH_LIBYUV == 0 ]]; then
  options+=(-DAVIF_LIBYUV=OFF)
elif [[ -f "$deps/libyuv/CMakeLists.txt" ]]; then
  options+=(-DAVIF_LIBYUV=LOCAL -DFETCHCONTENT_SOURCE_DIR_LIBYUV="$deps/libyuv")
  mode+=-yuv
  modules+=(libyuv)
  archives+=(_deps/libyuv-build/libyuv.a)
else
  assert_path "$yuv"
  options+=(-DAVIF_LIBYUV=SYSTEM -DYUV_SOURCE="$yuv")
  mode+=-yuv1768
  modules+=(libyuv)
  archives+=(libyuv.a)
fi

# --- Cross-compile dav1d with Meson ------------------------------------------
# Meson needs an explicit Clang target triple to distinguish devices from
# simulators, even when both builds use the same CPU architecture.
build_dav1d() {
  local prefix=$1 sdk=$2 arch=$3 sysroot=$4 cpu=$3 minimum=$5 os asm=true
  case "$sdk" in
    macosx) os=macos ;;
    iphone*) os=ios ;;
    appletv*) os=tvos ;;
    watch*) os=watchos ;;
    xr*) os=xros ;;
  esac

  local target="$arch-apple-$os$minimum"
  if [[ $sdk == *simulator ]]; then target+=-simulator; fi

  # Enable hand-written assembly on arm64. Intel builds avoid requiring NASM.
  case "$arch" in
    arm64) cpu=aarch64 ;;
    arm64_32) cpu=aarch64; asm=false ;; # ILP32 pointers require the portable implementation.
    x86_64) asm=false ;;
  esac

  mkdir -p "$prefix"
  cat > "$prefix/apple.ini.new" <<MESON
[binaries]
c = ['xcrun', '--sdk', '$sdk', 'clang', '-target', '$target', '-isysroot', '$sysroot']
ar = 'ar'
strip = 'strip'
[host_machine]
system = 'darwin'
cpu_family = '$cpu'
cpu = '$cpu'
endian = 'little'
MESON
  # Meson caches the target triple and SDK from the first configuration.
  if ! cmp -s "$prefix/apple.ini.new" "$prefix/apple.ini"; then
    rm -rf "$prefix/obj"
    mv "$prefix/apple.ini.new" "$prefix/apple.ini"
  else
    rm "$prefix/apple.ini.new"
  fi
  meson setup --reconfigure -Dc_std=c11 "$prefix/obj" "$dav" --prefix="$prefix" --libdir=lib \
    --cross-file "$prefix/apple.ini" --buildtype=release --default-library=static \
    -Denable_asm="$asm" -Denable_tools=false -Denable_tests=false -Denable_examples=false -Denable_docs=false
  meson compile -C "$prefix/obj" -j "$jobs"
  meson install -C "$prefix/obj" --no-rebuild
}

# --- Compile and combine architecture slices --------------------------------
root="$PWD/build/$mode"
sdks=()

# Reconfiguring libaom rewrites generated headers and rebuilds the encoder.
# Let Ninja track source and CMake file changes when the options are unchanged.
configuration_matches() {
  local dir=$1 cache flag
  shift
  [[ -f "$dir/build.ninja" && -f "$dir/CMakeCache.txt" ]] || return 1
  # Normalise CMake cache entries from NAME:TYPE=value to -DNAME=value.
  cache=$(sed -n 's/^\([A-Za-z0-9_]*\):[A-Z_]*=/-D\1=/p' "$dir/CMakeCache.txt")
  # Match complete lines so values such as 1 and 10 cannot be confused.
  cache=$'\n'"$cache"$'\n'
  for flag in "$@" "-DCMAKE_HOME_DIRECTORY=$source_dir"; do
    [[ "$cache" == *$'\n'"$flag"$'\n'* ]] || return 1
  done
}

build_architecture() {
  local system=$1 sdk=$2 minimum=$3 arch=$4 sysroot=$5
  local dir="$root/$sdk/$arch"

  # Xcode targets watchOS 26+ for arm64 devices. Earlier watches use arm64_32.
  if [[ $sdk == watchos && $arch == arm64 ]]; then minimum=26.0; fi
  echo "Building $sdk ($arch, minimum $minimum)"
  build_dav1d "$dir/dav1d" "$sdk" "$arch" "$sysroot" "$minimum"

  local flags=(
    "${options[@]}"
    -DCMAKE_OSX_ARCHITECTURES="$arch"
    -DCMAKE_OSX_DEPLOYMENT_TARGET="$minimum"
    -DCMAKE_OSX_SYSROOT="$sysroot"
    -DCMAKE_SYSTEM_NAME="$system"
    -DCMAKE_SYSTEM_PROCESSOR="$arch"
    -DDAV1D_PREFIX="$dir/dav1d"
  )
  if [[ $WITH_ENCODER == 1 && $arch != arm64 ]]; then
    # Generic C avoids NASM on Intel and 64-bit pointer assumptions on arm64_32.
    flags+=(-DAOM_TARGET_CPU=generic)
  fi

  if ! configuration_matches "$dir" "${flags[@]}"; then
    cmake -G Ninja -S "$source_dir" -B "$dir" "${flags[@]}"
  fi
  # The avif_static target would merge dependencies into libavif.a.
  cmake --build "$dir" --target avif --parallel "$jobs"
}

# Combine architectures within one SDK. Device and simulator libraries
# must remain separate until xcodebuild creates the XCFramework.
build_sdk() {
  local system=$1 sdk=$2 platform_min=$3
  shift 3
  local sysroot arch inputs index
  sysroot=$(xcrun --sdk "$sdk" --show-sdk-path)
  for arch in "$@"; do
    build_architecture "$system" "$sdk" "$platform_min" "$arch" "$sysroot"
  done

  sdks+=("$sdk")
  for index in "${!modules[@]}"; do
    inputs=()
    for arch in "$@"; do
      inputs+=("$root/$sdk/$arch/${archives[index]}")
    done
    xcrun lipo -create "${inputs[@]}" -output "$root/$sdk/${modules[index]}.a"
  done
}

# --- Public headers and Clang modules ----------------------------------------
# The public headers of these static libraries are common to all slices.
prepare_headers() {
  local name=$1 headers=$2 reference="$root/macosx/arm64"
  # SwiftPM copies the header trees into a shared include directory.
  # Only the public Swift module gets the auto-discovered module.modulemap.
  local public_headers header map="$name.modulemap"
  if [[ $name == libavif ]]; then map=module.modulemap; fi
  mkdir -p "$headers"
  case "$name" in
    libavif)
      # Keep the Swift-facing API C-only so clients can leave C++ interop off.
      mkdir -p "$headers/avif"
      cp "$source_dir"/include/avif/avif.h "$headers/avif/"
      public_headers=(avif/avif.h) ;;
    libaom)
      mkdir -p "$headers/aom"
      cp "$aom"/aom/*.h "$headers/aom/"
      public_headers=(aom/aomcx.h) ;;
    libdav1d)
      cp -R "$reference/dav1d/include/dav1d" "$headers/"
      public_headers=(dav1d/dav1d.h) ;;
    libyuv)
      if [[ -f "$deps/libyuv/CMakeLists.txt" ]]; then
        cp -R "$deps/libyuv/include/." "$headers/"
      else
        cp -R "$yuv/include/libyuv" "$headers/"
        cp "$reference/libyuv.h" "$headers/"
        # AOM omits compare_row.h, so its comparison routines aren't built.
        rm -f "$headers/libyuv/compare.h"
      fi
      public_headers=(libyuv.h) ;;
  esac
  {
    echo "module $name {"
    for header in "${public_headers[@]}"; do
      echo "  header \"$header\""
    done
    if [[ $name == libyuv ]]; then echo '  link "c++"'; fi
    echo '  export *'
    echo '}'
  } > "$headers/$map"
}

# --- Package one XCFramework per library ------------------------------------
create_xcframework() {
  local name=$1 headers framework libraries
  headers="$root/headers-$name"
  rm -rf "$headers"
  prepare_headers "$name" "$headers"
  libraries=()
  for sdk in "${sdks[@]}"; do
    libraries+=(-library "$root/$sdk/$name.a" -headers "$headers")
  done
  framework="$package/$name.xcframework"
  xcodebuild -create-xcframework "${libraries[@]}" -output "$framework"
  if [[ -n "$identity" ]]; then
    codesign --timestamp -s "$identity" "$framework"
  fi
}

# --- Build and publish -------------------------------------------------------
# Arguments are the CMake system, Xcode SDK, deployment target and architectures.
build_sdk Darwin   macosx           "$macos_min" arm64 x86_64
build_sdk iOS      iphoneos         "$ios_min" arm64
build_sdk iOS      iphonesimulator  "$ios_min" arm64 x86_64
build_sdk tvOS     appletvos        "$tvos_min" arm64
build_sdk tvOS     appletvsimulator "$tvos_min" arm64 x86_64
build_sdk watchOS  watchos          "$watchos_min" arm64_32 arm64
build_sdk watchOS  watchsimulator   "$watchos_min" arm64 x86_64
build_sdk visionOS xros             "$visionos_min" arm64
build_sdk visionOS xrsimulator      "$visionos_min" arm64 x86_64

# Finish packaging and signing every framework before replacing previous output.
package="$root/staging"
rm -rf "$package"
mkdir -p "$package"
for name in "${modules[@]}"; do
  create_xcframework "$name"
done

# List the files and system libraries needed by the consuming Swift target.
{
  printf 'Static XCFrameworks to link together\n'
  printf '  %s.xcframework\n' "${modules[@]}"
  if [[ $WITH_LIBYUV != 0 ]]; then
    echo 'System library: libc++ (.linkedLibrary("c++"))'
  fi
} > "$package/Dependencies.txt"

# Remove stale optional frameworks while preserving unrelated destination files.
mkdir -p "$output"
for name in libavif libdav1d libaom libyuv; do
  rm -rf "$output/$name.xcframework"
done
mv "$package"/*.xcframework "$package/Dependencies.txt" "$output/"
echo "Created frameworks in $output"
cat "$output/Dependencies.txt"
