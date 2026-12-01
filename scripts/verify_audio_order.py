#!/usr/bin/env python3
"""Check that merged test tones appear in the requested input order."""

import argparse
import os
import subprocess
import sys

import numpy as np


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("path")
    parser.add_argument("--sample-rate", type=int, default=48000)
    parser.add_argument("--sequence", required=True, help="comma-separated duration:frequency pairs")
    args = parser.parse_args()
    sequence = [tuple(map(float, item.split(":"))) for item in args.sequence.split(",")]
    ffmpeg = os.environ.get("FFMPEG_BIN", "ffmpeg")
    decoded = subprocess.run(
        [ffmpeg, "-hide_banner", "-v", "error", "-i", args.path, "-ac", "1", "-ar", str(args.sample_rate), "-f", "f32le", "-"],
        check=True,
        capture_output=True,
    ).stdout
    samples = np.frombuffer(decoded, dtype=np.float32)
    window_s = 0.75
    offset_s = 0.0
    results = []
    for duration_s, expected_hz in sequence:
        start_s = offset_s + max(0.0, (duration_s - window_s) / 2.0)
        start = int(start_s * args.sample_rate)
        end = start + int(window_s * args.sample_rate)
        segment = samples[start:end]
        if len(segment) < args.sample_rate // 2:
            raise SystemExit(f"not enough decoded samples for the {expected_hz:g} Hz segment")
        spectrum = np.abs(np.fft.rfft(segment * np.hanning(len(segment))))
        frequencies = np.fft.rfftfreq(len(segment), 1.0 / args.sample_rate)
        peak = float(frequencies[int(np.argmax(spectrum))])
        if abs(peak - expected_hz) > 6.0:
            raise SystemExit(f"expected {expected_hz:g} Hz at {offset_s:.2f}s, found {peak:.2f} Hz")
        results.append({"expected_hz": expected_hz, "measured_hz": round(peak, 3), "start_s": round(start_s, 3)})
        offset_s += duration_s
    print("audio order verified:", results)
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (ValueError, subprocess.CalledProcessError) as error:
        print(f"audio order verification failed: {error}", file=sys.stderr)
        if isinstance(error, subprocess.CalledProcessError):
            print(error.stderr.decode(errors="replace"), file=sys.stderr)
        raise SystemExit(1)
