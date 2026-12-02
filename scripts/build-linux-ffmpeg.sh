#!/usr/bin/env bash
set -euo pipefail

# Build redistributable Linux multimedia tools in Ubuntu 22.04 CI.
# FFmpeg's release signature is checked against the pinned upstream key fingerprint.
readonly FFMPEG_VERSION="9.1"
readonly FFMPEG_KEY_FINGERPRINT="FCF986EA15E6E293A5644F10B4322F04D67658D8"
readonly X264_SOURCE_VERSION="2:0.163.3060+git5db6aa6-2build1"

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work_root="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/lofiloop-ffmpeg-${FFMPEG_VERSION}"
resource_dir="$repo_root/app/src-tauri/resources"
ffmpeg_source="$work_root/ffmpeg-$FFMPEG_VERSION"

mkdir -p "$work_root" "$resource_dir/ffmpeg" "$resource_dir/licenses"
rm -rf "$ffmpeg_source" "$resource_dir/ffmpeg" "$resource_dir/licenses"
mkdir -p "$resource_dir/ffmpeg" "$resource_dir/licenses"

x264_source_dir="$(find "$work_root" -maxdepth 1 -type d -name 'x264-*' -print -quit)"
if [[ -z "$x264_source_dir" || ! -f "$x264_source_dir/COPYING" || ! -f "$x264_source_dir/configure" ]]; then
  printf 'The exact x264 source package and license must be staged under %s\n' "$work_root" >&2
  exit 1
fi
x264_source_version="$(sed -n '1s/.*(\([^)]*\)).*/\1/p' "$x264_source_dir/debian/changelog")"
if [[ "$x264_source_version" != "$X264_SOURCE_VERSION" ]]; then
  printf 'Expected x264 source %s, found %s\n' "$X264_SOURCE_VERSION" "${x264_source_version:-unknown}" >&2
  exit 1
fi

x264_install="$work_root/x264-install"
mkdir -p "$x264_install"
cd "$x264_source_dir"
./configure --prefix="$x264_install" --enable-shared --enable-static --enable-pic --disable-cli
make -j"$(nproc)"
make install
x264_library="$(find "$x264_install" -name 'libx264.so.163' -print -quit)"
if [[ -z "$x264_library" ]]; then
  printf 'The pinned x264 source did not produce libx264.so.163\n' >&2
  exit 1
fi
export PKG_CONFIG_PATH="$x264_install/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
export LD_LIBRARY_PATH="$x264_install/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

cd "$work_root"
curl --fail --silent --show-error --location --retry 3 \
  "https://ffmpeg.org/releases/ffmpeg-${FFMPEG_VERSION}.tar.xz" -o ffmpeg.tar.xz
curl --fail --silent --show-error --location --retry 3 \
  "https://ffmpeg.org/releases/ffmpeg-${FFMPEG_VERSION}.tar.xz.asc" -o ffmpeg.tar.xz.asc
curl --fail --silent --show-error --location --retry 3 \
  https://ffmpeg.org/ffmpeg-devel.asc -o ffmpeg-devel.asc

export GNUPGHOME="$work_root/gnupg"
mkdir -m 700 -p "$GNUPGHOME"
gpg --batch --import ffmpeg-devel.asc
fingerprints="$(gpg --batch --with-colons --fingerprint --list-keys | awk -F: '$1 == "fpr" { print $10 }')"
if ! grep -Fxq "$FFMPEG_KEY_FINGERPRINT" <<<"$fingerprints"; then
  printf 'FFmpeg signing key fingerprint did not match the pinned fingerprint\n' >&2
  exit 1
fi
gpg --batch --verify ffmpeg.tar.xz.asc ffmpeg.tar.xz
tar -xJf ffmpeg.tar.xz

# The Ubuntu archive authenticates the pinned x264 package. CI also fetches its
# exact corresponding source package for the release source archive.
cd "$ffmpeg_source"
./configure \
  --prefix="$work_root/install" \
  --pkg-config-flags=--static \
  --extra-cflags="-I$x264_install/include" \
  --extra-ldflags="-L$x264_install/lib -Wl,-z,relro,-z,now" \
  --enable-gpl \
  --enable-libx264 \
  --enable-pic \
  --disable-ffplay \
  --disable-doc \
  --disable-debug \
  --disable-shared \
  --enable-static
make -j"$(nproc)" ffmpeg ffprobe

install -m 0755 ffmpeg "$resource_dir/ffmpeg/ffmpeg"
install -m 0755 ffprobe "$resource_dir/ffmpeg/ffprobe"

install -m 0644 "$x264_library" "$resource_dir/ffmpeg/libx264.so.163"
patchelf --set-rpath '$ORIGIN' "$resource_dir/ffmpeg/ffmpeg"
patchelf --set-rpath '$ORIGIN' "$resource_dir/ffmpeg/ffprobe"

install -m 0644 COPYING.GPLv2 "$resource_dir/licenses/FFmpeg-COPYING.GPLv2"
install -m 0644 "$work_root/ffmpeg-devel.asc" "$resource_dir/licenses/FFmpeg-signing-key.asc"
install -m 0644 "$x264_source_dir/COPYING" "$resource_dir/licenses/x264-COPYING"
cat > "$resource_dir/licenses/THIRD-PARTY-NOTICES.txt" <<EOF
LofiLoop Linux multimedia tools

FFmpeg $FFMPEG_VERSION is distributed under the GNU General Public License,
version 2 or later, because this build includes the GPL-licensed libx264 encoder.
The FFmpeg license text is in FFmpeg-COPYING.GPLv2.
The libx264 license text is in x264-COPYING.

libx264 is distributed under GPL version 2 or later. Its license and full
corresponding source are provided in the release's linux-multimedia-source.tar.xz.
The source archive also includes the exact FFmpeg $FFMPEG_VERSION source used to
build these binaries, build configuration, and Ubuntu source package metadata.

FFmpeg upstream: https://ffmpeg.org/
FFmpeg source release: https://ffmpeg.org/releases/ffmpeg-$FFMPEG_VERSION.tar.xz
libx264 upstream: https://code.videolan.org/videolan/x264
EOF

printf 'Built FFmpeg %s with pinned x264 %s\n' "$FFMPEG_VERSION" "$X264_SOURCE_VERSION"
version_text="$("$resource_dir/ffmpeg/ffmpeg" -hide_banner -version)"
sed -n '1,3p' <<<"$version_text"
encoders="$("$resource_dir/ffmpeg/ffmpeg" -hide_banner -encoders 2>&1)"
filters="$("$resource_dir/ffmpeg/ffmpeg" -hide_banner -filters 2>&1)"
require_pattern() {
  local pattern="$1"
  local output="$2"
  local capability="$3"
  if ! grep -Eq "$pattern" <<<"$output"; then
    printf 'Bundled FFmpeg is missing required capability: %s\n' "$capability" >&2
    exit 1
  fi
}
require_pattern 'libx264' "$encoders" 'libx264 encoder'
require_pattern 'AAC \(Advanced Audio Coding\)' "$encoders" 'native AAC encoder'
require_pattern 'xfade' "$filters" 'video xfade filter'
require_pattern 'acrossfade' "$filters" 'audio acrossfade filter'
require_pattern 'loudnorm' "$filters" 'loudness normalization filter'

# Exercise the muxers directly. FFmpeg presents MP4 through a group of aliases in
# its muxer listing, so checking a display name is less reliable than encoding files.
"$resource_dir/ffmpeg/ffmpeg" -hide_banner -loglevel error \
  -f lavfi -i 'color=c=black:s=32x24:r=2:d=1' -frames:v 2 \
  -c:v libx264 -pix_fmt yuv420p -an -f mp4 "$work_root/muxer-check.mp4"
"$resource_dir/ffmpeg/ffmpeg" -hide_banner -loglevel error \
  -f lavfi -i 'sine=frequency=440:duration=0.2' -c:a aac -f ipod \
  "$work_root/muxer-check.m4a"
printf 'Verified MP4/libx264 and M4A/native-AAC encoding with bundled FFmpeg\n'
"$resource_dir/ffmpeg/ffprobe" -hide_banner -version >/dev/null

ffmpeg_dependencies="$(ldd "$resource_dir/ffmpeg/ffmpeg")"
if grep -q 'not found' <<<"$ffmpeg_dependencies"; then
  printf '%s\n' "$ffmpeg_dependencies" >&2
  printf 'Bundled FFmpeg has an unresolved dynamic dependency\n' >&2
  exit 1
fi

printf 'FFmpeg and FFprobe resources installed under %s\n' "$resource_dir"
