#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tools_dir="$repo_root/app/src-tauri/resources/ffmpeg"
cli="$repo_root/target/release/lofiloop-cli"
work_root="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/lofiloop-media-${GITHUB_RUN_ID:-local}"
fixtures="$work_root/media fixtures – résumé"
gui_fixtures="$work_root/gui fixtures with spaces"
reports="$work_root/reports"

mkdir -p "$fixtures" "$reports"
ln -s "$fixtures" "$gui_fixtures"
export XDG_CONFIG_HOME="$work_root/xdg-config"
export XDG_DATA_HOME="$work_root/xdg-data"
mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME"
if [[ -n "${GITHUB_ENV:-}" ]]; then
  printf 'LOFILOOP_TEST_FIXTURES=%s\n' "$fixtures" >> "$GITHUB_ENV"
  printf 'LOFILOOP_GUI_TEST_FIXTURES=%s\n' "$gui_fixtures" >> "$GITHUB_ENV"
fi
export LOFILOOP_FFMPEG_DIR="$tools_dir"
export FFMPEG_BIN="$tools_dir/ffmpeg"
export FFPROBE_BIN="$tools_dir/ffprobe"
export PATH="$(dirname "$cli"):$PATH"

temp_disk_samples="$reports/temp-disk-samples.txt"
(
  while [[ -d "$work_root" ]]; do
    du -sb "$work_root" 2>/dev/null || true
    sleep 1
  done
) > "$temp_disk_samples" &
disk_sampler=$!
trap 'kill "$disk_sampler" 2>/dev/null || true' EXIT

"$cli" --check-deps

"$FFMPEG_BIN" -hide_banner -loglevel error -y \
  -f lavfi -i 'testsrc2=size=320x240:rate=24' -t 6 \
  -an -c:v libx264 -preset ultrafast -pix_fmt yuv420p -threads 1 \
  "$fixtures/video without audio.mp4"
"$FFMPEG_BIN" -hide_banner -loglevel error -y \
  -f lavfi -i 'testsrc2=size=320x240:rate=24' \
  -f lavfi -i 'sine=frequency=330:sample_rate=44100' -t 6 \
  -c:v libx264 -preset ultrafast -pix_fmt yuv420p -c:a aac -b:a 96k -threads 1 \
  "$fixtures/video with audio.mp4"
"$FFMPEG_BIN" -hide_banner -loglevel error -y \
  -f lavfi -i 'testsrc2=size=320x240:rate=24' \
  -f lavfi -i 'anullsrc=channel_layout=stereo:sample_rate=44100' -t 6 \
  -c:v libx264 -preset ultrafast -pix_fmt yuv420p -c:a aac -shortest -threads 1 \
  "$fixtures/video with silent audio.mp4"
"$FFMPEG_BIN" -hide_banner -loglevel error -y \
  -f lavfi -i 'sine=frequency=440:sample_rate=44100:duration=4' -ac 2 -c:a pcm_s16le \
  "$fixtures/track 1.wav"
"$FFMPEG_BIN" -hide_banner -loglevel error -y \
  -f lavfi -i 'sine=frequency=660:sample_rate=48000:duration=5' -ac 1 -c:a aac -b:a 96k \
  "$fixtures/track 2.m4a"
"$FFMPEG_BIN" -hide_banner -loglevel error -y \
  -f lavfi -i 'sine=frequency=880:sample_rate=32000:duration=3' -ac 2 -c:a flac \
  "$fixtures/track 3.flac"
"$FFMPEG_BIN" -hide_banner -loglevel error -y \
  -f lavfi -i 'sine=frequency=550:sample_rate=22050:duration=6' -ac 1 -c:a pcm_s16le \
  "$fixtures/track 4.wav"
"$FFMPEG_BIN" -hide_banner -loglevel error -y \
  -f lavfi -i 'sine=frequency=770:sample_rate=44100:duration=4' -ac 2 -c:a aac -b:a 96k \
  "$fixtures/track 5.m4a"
chmod a-w "$fixtures/video without audio.mp4"

verify() {
  local -a args=("$1" --duration "$2" --tolerance 0.8 --audio "$3" --decode --aspect-ratio 4/3 \
    --report "$reports/$(basename "$1").json")
  [[ -n "${4:-}" ]] && args+=(--width "$4")
  [[ -n "${5:-}" ]] && args+=(--height "$5")
  [[ -n "${6:-}" ]] && args+=(--fps "$6")
  python3 "$repo_root/scripts/verify_media_output.py" "${args[@]}"
}

run_render() {
  local name="$1" video="$2" duration="$3" output="$fixtures/$1.mp4"
  shift 3
  if ! /usr/bin/time -v -o "$reports/$name.time.txt" "$cli" \
    --video "$video" --duration "$duration" --loop 3.5 \
    --video-xfade 0.5 --audio-xfade 0.5 --audio-fade 1 \
    --bitrate 500k --audio-bitrate 128k --lufs -14 \
    --output "$output" "$@" > "$reports/$name.log" 2>&1; then
    cat "$reports/$name.log" >&2
    return 1
  fi
  printf '%s\n' "$output"
}

silent_out="$(run_render 'loop silent source audio preserved' "$fixtures/video with silent audio.mp4" 8s --policy keep)"
verify "$silent_out" 8 required 320 240 24

no_audio_out="$(run_render 'loop short, xfade off' "$fixtures/video without audio.mp4" 4s \
  --video-xfade 0 --audio-xfade 0)"
verify "$no_audio_out" 4 absent 320 240 24

keep_out="$(run_render 'loop original audio keep' "$fixtures/video with audio.mp4" 17s --policy keep)"
verify "$keep_out" 17 required 320 240 24

replace_out="$(run_render 'loop external audio replace' "$fixtures/video with silent audio.mp4" 18s \
  --audio "$fixtures/track 1.wav" --policy replace)"
verify "$replace_out" 18 required 320 240 24

duck_out="$(run_render 'loop mixed duck audio' "$fixtures/video with audio.mp4" 15s \
  --audio "$fixtures/track 2.m4a" --policy duck)"
verify "$duck_out" 15 required 320 240 24

scaled_out="$(run_render 'loop scaled fps bitrate' "$fixtures/video without audio.mp4" 9s \
  --height 180 --fps 30 --bitrate 300k --video-xfade 0.5)"
verify "$scaled_out" 9 absent 240 180 30

no_audio_xfade_out="$(run_render 'loop audio xfade off' "$fixtures/video without audio.mp4" 13s \
  --audio "$fixtures/track 3.flac" --audio-xfade 0 --video-xfade 0)"
verify "$no_audio_xfade_out" 13 required 320 240 24

partial_out="$(run_render 'loop partial final cycle' "$fixtures/video with audio.mp4" 17.3s \
  --audio "$fixtures/track 4.wav" --video-xfade 0.5)"
verify "$partial_out" 17.3 required 320 240 24

stress_out="$(run_render 'loop bounded 60s workload' "$fixtures/video without audio.mp4" 60s \
  --video-xfade 0.5)"
verify "$stress_out" 60 absent 320 240 24

merge_two="$fixtures/merged two tracks.m4a"
/usr/bin/time -v -o "$reports/merge-two.time.txt" "$cli" --merge \
  "$fixtures/track 1.wav" "$fixtures/track 2.m4a" --merge-xfade 0.5 \
  --bitrate-audio 128k -o "$merge_two"
python3 "$repo_root/scripts/verify_media_output.py" "$merge_two" --duration 8.5 \
  --video absent --audio required --audio-count 1 --sample-rate 48000 --channels 2 \
  --decode --report "$reports/merge-two.json"

merge_five="$fixtures/merged five tracks without crossfade.m4a"
/usr/bin/time -v -o "$reports/merge-five.time.txt" "$cli" --merge \
  "$fixtures/track 1.wav" "$fixtures/track 2.m4a" "$fixtures/track 3.flac" \
  "$fixtures/track 4.wav" "$fixtures/track 5.m4a" --merge-xfade 0 \
  --merge-no-normalize --bitrate-audio 128k -o "$merge_five"
python3 "$repo_root/scripts/verify_media_output.py" "$merge_five" --duration 22 \
  --video absent --audio required --audio-count 1 --sample-rate 48000 --channels 2 \
  --decode --report "$reports/merge-five.json"
python3 "$repo_root/scripts/verify_audio_order.py" "$merge_five" \
  --sequence '4:440,5:660,3:880,6:550,4:770'

# An existing destination is kept when a render fails, and replaced only after a new
# complete render has passed its final probe.
existing="$fixtures/existing output with space.mp4"
printf 'previous complete output\n' > "$existing"
if "$cli" --video "$fixtures/not a media file.mp4" --duration 8s -o "$existing"; then
  printf 'invalid media unexpectedly succeeded\n' >&2
  exit 1
fi
grep -Fq 'previous complete output' "$existing"
"$cli" --video "$fixtures/video without audio.mp4" --duration 8s --loop 3.5 \
  --video-xfade 0.5 -o "$existing"
verify "$existing" 8 absent 320 240 24

# The frontend/backend should return to an idle state after an invalid media request.
if "$cli" --video "$fixtures/video without audio.mp4" --duration NaN -o "$fixtures/nan-duration.mp4"; then
  printf 'NaN duration unexpectedly succeeded\n' >&2
  exit 1
fi
if "$cli" --video "$fixtures/video without audio.mp4" --duration -1s -o "$fixtures/invalid.mp4"; then
  printf 'invalid duration unexpectedly succeeded\n' >&2
  exit 1
fi
if "$cli" --video "$fixtures/video without audio.mp4" --duration 8s --video-xfade -1 \
  -o "$fixtures/invalid-crossfade.mp4"; then
  printf 'negative crossfade unexpectedly succeeded\n' >&2
  exit 1
fi
if "$cli" --video "$fixtures/video without audio.mp4" --duration 8s --audio-xfade -1 \
  -o "$fixtures/invalid-audio-crossfade.mp4"; then
  printf 'negative audio crossfade unexpectedly succeeded\n' >&2
  exit 1
fi
if "$cli" --video "$fixtures/missing input.mp4" --duration 8s -o "$fixtures/missing-input.mp4"; then
  printf 'missing input unexpectedly succeeded\n' >&2
  exit 1
fi
printf 'not multimedia data\n' > "$fixtures/corrupted media file.mp4"
if "$cli" --video "$fixtures/corrupted media file.mp4" --duration 8s -o "$fixtures/corrupt.mp4"; then
  printf 'corrupted media unexpectedly succeeded\n' >&2
  exit 1
fi

missing_ffmpeg="$work_root/missing-ffmpeg"
mkdir -p "$missing_ffmpeg"
if LOFILOOP_FFMPEG_DIR="$missing_ffmpeg" LOFILOOP_BUNDLED_FFMPEG_DIR="$missing_ffmpeg" \
  PATH="$missing_ffmpeg" "$cli" --check-deps > "$reports/missing-ffmpeg.log" 2>&1; then
  printf 'missing FFmpeg unexpectedly passed dependency validation\n' >&2
  exit 1
fi
missing_ffprobe="$work_root/missing-ffprobe"
mkdir -p "$missing_ffprobe"
ln -sf "$FFMPEG_BIN" "$missing_ffprobe/ffmpeg"
if LOFILOOP_FFMPEG_DIR="$missing_ffprobe" LOFILOOP_BUNDLED_FFMPEG_DIR="$missing_ffprobe" \
  PATH="$missing_ffprobe" "$cli" --check-deps > "$reports/missing-ffprobe.log" 2>&1; then
  printf 'missing FFprobe unexpectedly passed dependency validation\n' >&2
  exit 1
fi
grep -qi ffprobe "$reports/missing-ffprobe.log"

"$cli" --video "$fixtures/video without audio.mp4" --duration 8s --loop 3.5 \
  --video-xfade 0.5 -o "$fixtures/recovery after failures.mp4"
verify "$fixtures/recovery after failures.mp4" 8 absent 320 240 24

readonly_dir="$fixtures/read only output"
mkdir -p "$readonly_dir"
chmod 555 "$readonly_dir"
if "$cli" --video "$fixtures/video without audio.mp4" --duration 8s \
  -o "$readonly_dir/blocked.mp4"; then
  printf 'render unexpectedly succeeded in a read-only output directory\n' >&2
  exit 1
fi
chmod 755 "$readonly_dir"

python3 - "$reports/summary.json" "$fixtures" "$reports" <<'PY'
import json, pathlib, sys
summary, fixtures, reports = map(pathlib.Path, sys.argv[1:])
files = sorted(p.name for p in reports.glob("*.json"))
summary.write_text(json.dumps({"fixture_dir": str(fixtures), "reports": files}, indent=2) + "\n")
PY
kill "$disk_sampler" 2>/dev/null || true
wait "$disk_sampler" 2>/dev/null || true
awk 'BEGIN { peak=0 } $1 > peak { peak=$1 } END { print peak }' "$temp_disk_samples" \
  > "$reports/peak-temp-disk-bytes.txt"
trap - EXIT
printf 'Linux multimedia smoke matrix passed. Reports: %s\n' "$reports"
