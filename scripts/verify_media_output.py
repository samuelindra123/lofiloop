#!/usr/bin/env python3
"""Inspect a generated media file with the pinned FFmpeg toolchain."""

import argparse
import json
import os
import subprocess
import sys
from fractions import Fraction
from pathlib import Path


def run(args):
    return subprocess.run(args, check=True, capture_output=True, text=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("path")
    parser.add_argument("--duration", type=float, required=True)
    parser.add_argument("--tolerance", type=float, default=0.6)
    parser.add_argument("--video", choices=("required", "absent", "optional"), default="required")
    parser.add_argument("--audio", choices=("required", "absent", "optional"), default="optional")
    parser.add_argument("--width", type=int)
    parser.add_argument("--height", type=int)
    parser.add_argument("--fps", type=float)
    parser.add_argument("--aspect-ratio", type=Fraction, help="expected display ratio, for example 4/3")
    parser.add_argument("--audio-count", type=int)
    parser.add_argument("--sample-rate", type=int)
    parser.add_argument("--channels", type=int)
    parser.add_argument("--report")
    parser.add_argument("--decode", action="store_true")
    args = parser.parse_args()

    ffmpeg = os.environ.get("FFMPEG_BIN", "ffmpeg")
    ffprobe = os.environ.get("FFPROBE_BIN", "ffprobe")
    path = Path(args.path)
    if not path.is_file() or path.stat().st_size == 0:
        raise SystemExit(f"output file is missing or empty: {path}")

    probe = json.loads(run([
        ffprobe, "-v", "error", "-show_streams", "-show_format", "-of", "json", str(path)
    ]).stdout)
    streams = probe.get("streams", [])
    videos = [s for s in streams if s.get("codec_type") == "video"]
    audios = [s for s in streams if s.get("codec_type") == "audio"]
    if args.video == "required" and len(videos) != 1:
        raise SystemExit(f"expected one video stream, found {len(videos)}")
    if args.video == "absent" and videos:
        raise SystemExit(f"expected no video stream, found {len(videos)}")
    if args.video == "optional" and len(videos) > 1:
        raise SystemExit(f"expected at most one video stream, found {len(videos)}")
    if args.audio == "required" and not audios:
        raise SystemExit("expected an audio stream")
    if args.audio == "absent" and audios:
        raise SystemExit(f"expected no audio stream, found {len(audios)}")
    if args.audio_count is not None and len(audios) != args.audio_count:
        raise SystemExit(f"expected {args.audio_count} audio streams, found {len(audios)}")

    duration = float(probe["format"]["duration"])
    if abs(duration - args.duration) > args.tolerance:
        raise SystemExit(f"duration {duration:.3f}s outside target {args.duration:.3f}s ± {args.tolerance:.3f}s")
    video = videos[0] if videos else None
    fps = None
    display_ratio = None
    if video:
        if video.get("codec_name") != "h264":
            raise SystemExit(f"expected H.264 video, got {video.get('codec_name')}")
        if args.width and int(video.get("width", 0)) != args.width:
            raise SystemExit(f"width mismatch: {video.get('width')} != {args.width}")
        if args.height and int(video.get("height", 0)) != args.height:
            raise SystemExit(f"height mismatch: {video.get('height')} != {args.height}")
        fps_text = video.get("avg_frame_rate") or video.get("r_frame_rate") or "0/1"
        fps = float(Fraction(fps_text))
        if args.fps and abs(fps - args.fps) > 0.2:
            raise SystemExit(f"frame rate mismatch: {fps:.3f} != {args.fps:.3f}")
        sample_aspect_text = video.get("sample_aspect_ratio") or "1:1"
        sample_aspect = Fraction(sample_aspect_text.replace(":", "/"))
        display_ratio = Fraction(int(video["width"]), int(video["height"])) * sample_aspect
        if args.aspect_ratio and abs(float(display_ratio - args.aspect_ratio)) > 0.01:
            raise SystemExit(f"display aspect ratio mismatch: {display_ratio} != {args.aspect_ratio}")
    for audio in audios:
        if audio.get("codec_name") != "aac":
            raise SystemExit(f"expected native AAC audio, got {audio.get('codec_name')}")
        if args.sample_rate and int(audio.get("sample_rate", 0)) != args.sample_rate:
            raise SystemExit(f"sample rate mismatch: {audio.get('sample_rate')} != {args.sample_rate}")
        if args.channels and int(audio.get("channels", 0)) != args.channels:
            raise SystemExit(f"channel count mismatch: {audio.get('channels')} != {args.channels}")

    packet_json = json.loads(run([
        ffprobe, "-v", "error", "-show_packets", "-show_entries", "packet=stream_index,dts_time,pts_time",
        "-of", "json", str(path)
    ]).stdout)
    previous = {}
    packet_count = 0
    for packet in packet_json.get("packets", []):
        index = int(packet["stream_index"])
        dts = packet.get("dts_time")
        if dts not in (None, "N/A"):
            current = float(dts)
            if index in previous and current + 1e-6 < previous[index]:
                raise SystemExit(f"non-monotonic DTS in stream {index}: {current} < {previous[index]}")
            previous[index] = current
        packet_count += 1
    if packet_count == 0:
        raise SystemExit("ffprobe reported no packets")

    if args.decode:
        subprocess.run([ffmpeg, "-hide_banner", "-v", "error", "-i", str(path), "-f", "null", "-"], check=True)

    result = {
        "path": str(path),
        "size_bytes": path.stat().st_size,
        "duration_s": duration,
        "video": None if video is None else {"codec": video.get("codec_name"), "width": video.get("width"), "height": video.get("height"), "fps": fps, "display_aspect_ratio": str(display_ratio)},
        "audio": [{"codec": s.get("codec_name"), "sample_rate": s.get("sample_rate"), "channels": s.get("channels")} for s in audios],
        "packet_count": packet_count,
        "timestamps_monotonic": True,
        "full_decode": bool(args.decode),
    }
    print(json.dumps(result, indent=2))
    if args.report:
        Path(args.report).write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (KeyError, ValueError, json.JSONDecodeError, subprocess.CalledProcessError) as error:
        print(f"media verification failed: {error}", file=sys.stderr)
        if isinstance(error, subprocess.CalledProcessError):
            print(error.stderr, file=sys.stderr)
        raise SystemExit(1)
