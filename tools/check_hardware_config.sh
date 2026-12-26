#!/usr/bin/env bash
set -euo pipefail

# 用最少的依赖验证硬件编解码选项能够通过 configure，不生成成品。
platform="${1:?platform}" arch="${2:?arch}" work="${3:?work root}" compiler="${4:-cc}"
script_dir="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$work"
work="$(cd "$work" && pwd)"
bash "$script_dir/build_hwaccel_runtime.sh" "$platform" "$work" 4 "$arch"
source "$work/hwaccel-install/ffmpeg-options.sh"
cat "$work/hwaccel-install/versions.txt"
curl -fL --retry 3 https://ffmpeg.org/releases/ffmpeg-9.0.2.tar.xz | tar -xJ -C "$work"
cd "$work/ffmpeg-9.0.2"
rm -f VERSION
if [[ "$platform" == linux ]]; then
  patch -p1 --batch --forward --fuzz=0 < "$script_dir/../patches/ffmpeg/0010-vaapi-report-missing-libraries.patch"
fi
export PKG_CONFIG_PATH="$work/hwaccel-install/lib/pkgconfig"
extra=()
case "$platform" in
  macos) extra=(--enable-videotoolbox) ;;
  windows) extra=(--enable-d3d11va --enable-dxva2 --target-os=mingw32 --pkg-config=pkgconf --extra-libs=-lstdc++) ;;
esac
./configure --cc="$compiler" --disable-autodetect --disable-programs --disable-doc --disable-debug --enable-gpl --enable-version3 \
  --pkg-config-flags=--static ${extra[@]:+"${extra[@]}"} --disable-encoders "${HARDWARE_FLAGS[@]}" || { tail -n 200 ffbuild/config.log; exit 1; }
bash "$script_dir/verify_encoder_config.sh" config_components.h "$HARDWARE_ENCODERS" "$HARDWARE_CONFIG"
grep -E '^EXTRALIBS' ffbuild/config.mak
if [[ "$platform" == linux ]]; then
  make -j4 libavutil/libavutil.a
fi
