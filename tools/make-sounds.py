#!/usr/bin/env python3
"""Generate termainder's notification sounds.

Usage: tools/make-sounds.py [OUTPUT_DIR]   (default: assets/sounds)

Each sound is synthesized from sine waves, so it is original work that this
repository owns outright. Needs python3 and macOS's afconvert. Re-run it after
changing a note, and commit the new files.
"""
import math
import os
import struct
import subprocess
import sys
import tempfile
import wave

RATE = 44100


def note(freq, dur, decay, partials=((1, 1.0), (2, 0.30), (3, 0.10))):
    """One struck tone: a 4 ms attack, then an exponential fade."""
    out = []
    for i in range(int(RATE * dur)):
        t = i / RATE
        env = min(1.0, t / 0.004) * math.exp(-decay * t)
        out.append(env * sum(a * math.sin(2 * math.pi * freq * k * t) for k, a in partials))
    return out


def mix(parts, total):
    buf = [0.0] * int(RATE * total)
    for start, samples in parts:
        offset = int(RATE * start)
        for i, s in enumerate(samples):
            if offset + i < len(buf):
                buf[offset + i] += s
    return buf


def to_pcm(buf):
    """Normalise to about -3 dB and fade the last 20 ms so it never clicks."""
    gain = 0.7 / max(abs(x) for x in buf)
    fade = int(RATE * 0.02)
    for i in range(fade):
        buf[-1 - i] *= i / fade
    return [int(max(-1.0, min(1.0, x * gain)) * 32767) for x in buf]


C4, E4, C5, A5, G5, E6 = 261.63, 329.63, 523.25, 880.00, 783.99, 1318.51
SOFT = ((1, 1.0), (2, 0.18))  # fewer overtones: a darker, calmer tone

SOUNDS = {
    # Done: two rising notes, a calm resolution.
    "done": mix([(0.00, note(C5, 0.6, 6.0)), (0.16, note(G5, 0.7, 5.5))], 0.9),
    # Failed: two falling, darker notes.
    "fail": mix([(0.00, note(E4, 0.6, 6.0, SOFT)), (0.20, note(C4, 0.8, 5.0, SOFT))], 1.0),
    # Needs you: a bright double tap, then a ring.
    "attention": mix([(0.00, note(A5, 0.25, 14.0)), (0.14, note(A5, 0.25, 14.0)),
                      (0.28, note(E6, 0.40, 9.0))], 0.7),
}


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sounds")
    os.makedirs(out_dir, exist_ok=True)
    for name, buf in SOUNDS.items():
        pcm = to_pcm(buf)
        with tempfile.TemporaryDirectory() as tmp:
            wav_path = os.path.join(tmp, name + ".wav")
            with wave.open(wav_path, "wb") as w:
                w.setnchannels(1)
                w.setsampwidth(2)
                w.setframerate(RATE)
                w.writeframes(struct.pack("<%dh" % len(pcm), *pcm))
            target = os.path.join(out_dir, "termainder-%s.aiff" % name)
            subprocess.run(["afconvert", "-f", "AIFF", "-d", "BEI16", wav_path, target], check=True)
        print("wrote", target)


if __name__ == "__main__":
    main()
