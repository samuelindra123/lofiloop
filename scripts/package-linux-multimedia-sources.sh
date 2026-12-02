#!/usr/bin/env bash
set -euo pipefail

readonly FFMPEG_VERSION="9.1"
readonly X264_SOURCE_VERSION="2:0.163.3060+git5db6aa6-2build1"
work_root="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/lofiloop-ffmpeg-${FFMPEG_VERSION}"
output="${1:-linux-multimedia-source.tar.xz}"
stage="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/lofiloop-source-stage"
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

ffmpeg_source="$work_root/ffmpeg-$FFMPEG_VERSION"
x264_source="$(find "$work_root" -maxdepth 1 -type d -name 'x264-*' -print -quit)"
if [[ ! -d "$ffmpeg_source" || ! -d "$x264_source" ]]; then
  printf 'Corresponding FFmpeg and x264 source trees are required for the source archive\n' >&2
  exit 1
fi
x264_source_version="$(sed -n '1s/.*(\([^)]*\)).*/\1/p' "$x264_source/debian/changelog")"
if [[ "$x264_source_version" != "$X264_SOURCE_VERSION" ]]; then
  printf 'Expected x264 source %s, found %s\n' "$X264_SOURCE_VERSION" "${x264_source_version:-unknown}" >&2
  exit 1
fi

rm -rf "$stage"
mkdir -p "$stage/lofiloop-linux-multimedia-source/lofiloop" \
  "$stage/lofiloop-linux-multimedia-source/ffmpeg" \
  "$stage/lofiloop-linux-multimedia-source/x264"
cp -a "$ffmpeg_source/." "$stage/lofiloop-linux-multimedia-source/ffmpeg/"
cp -a "$x264_source/." "$stage/lofiloop-linux-multimedia-source/x264/"
cp "$repo_root/scripts/build-linux-ffmpeg.sh" \
  "$stage/lofiloop-linux-multimedia-source/lofiloop/"
cat > "$stage/lofiloop-linux-multimedia-source/BUILD-INFO.txt" <<EOF
LofiLoop Linux corresponding multimedia source

FFmpeg source: $FFMPEG_VERSION (verified against FFmpeg signing key fingerprint
FCF986EA15E6E293A5644F10B4322F04D67658D8)
x264 Debian source package: $X264_SOURCE_VERSION
Build system: Ubuntu 22.04 x86_64
Build script: lofiloop/build-linux-ffmpeg.sh

The x264 package was retrieved from the signed Ubuntu Jammy source archive; the
source package version used was $X264_SOURCE_VERSION. x264 is built from this
source tree and FFmpeg is linked against its shared library at build time.
EOF
tar -C "$stage" -cJf "$output" lofiloop-linux-multimedia-source
sha256sum "$output"
