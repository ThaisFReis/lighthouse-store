#!/usr/bin/env python3
"""Generates the audio kit of The Lighthouse Store into game/assets/audio/.

Everything is synthesised here from sine partials and filtered noise with a fixed seed, so the
files are original, reproducible and carry no third-party license. Requires numpy, scipy and an
ffmpeg with libvorbis.

    python3 scripts/make_audio.py            # writes game/assets/audio/*.ogg
    python3 scripts/make_audio.py --check    # also prints the level and loop-seam report

Loops are periodic by construction: tonal parts use frequencies that fit a whole number of cycles
in the loop, notes wrap around the loop end, and noise beds are cross-faded at the seam.
"""
import argparse
import os
import subprocess
import sys
import tempfile

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, lfilter

SR = 44100
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "game", "assets", "audio")


# ---------------------------------------------------------------- helpers
def t_axis(seconds):
    return np.arange(int(round(seconds * SR))) / SR


def midi(n):
    return 440.0 * 2.0 ** ((n - 69) / 12.0)


def lowpass(x, fc, order=2):
    b, a = butter(order, fc / (SR / 2), btype="low")
    return lfilter(b, a, x, axis=0)


def highpass(x, fc, order=2):
    b, a = butter(order, fc / (SR / 2), btype="high")
    return lfilter(b, a, x, axis=0)


def bandpass(x, lo, hi, order=2):
    b, a = butter(order, [lo / (SR / 2), hi / (SR / 2)], btype="band")
    return lfilter(b, a, x, axis=0)


def decay_env(n, attack=0.004, tau=0.2):
    t = np.arange(n) / SR
    env = np.exp(-t / tau)
    a = max(1, int(attack * SR))
    env[:a] *= np.linspace(0.0, 1.0, a)
    return env


def bell(freq, dur, tau=0.35, bright=1.0):
    """A music-box / glass tone: a few inharmonic partials with faster decay up the series."""
    t = t_axis(dur)
    out = np.zeros_like(t)
    partials = [(1.0, 1.0, 1.0), (2.0, 0.34 * bright, 0.6), (3.01, 0.16 * bright, 0.4), (4.2, 0.08 * bright, 0.25)]
    for ratio, amp, tau_mul in partials:
        f = freq * ratio
        if f < SR / 2.2:
            out += amp * np.sin(2 * np.pi * f * t) * np.exp(-t / (tau * tau_mul))
    a = int(0.003 * SR)
    out[:a] *= np.linspace(0, 1, a)
    return out


def soft_tone(freq, dur, attack=0.25, release=0.5, harmonics=(1.0, 0.3, 0.1)):
    t = t_axis(dur)
    out = np.zeros_like(t)
    for i, amp in enumerate(harmonics, start=1):
        out += amp * np.sin(2 * np.pi * freq * i * t)
    env = np.ones_like(t)
    a, r = int(attack * SR), int(release * SR)
    env[:a] = np.linspace(0, 1, a)
    env[-r:] *= np.linspace(1, 0, r)
    return out * env


def mix(out, sig, start_s=0.0, gain=1.0):
    """Adds sig into out at start_s, clipping whatever runs past the end of out."""
    s0 = int(round(start_s * SR))
    n = max(0, min(len(sig), len(out) - s0))
    out[s0:s0 + n] += gain * sig[:n]


def normalise(x, peak=None, rms=None, cap=0.89):
    x = x - np.mean(x, axis=0)
    if rms is not None:
        cur = np.sqrt(np.mean(x ** 2))
        x = x * (rms / max(cur, 1e-9))
    elif peak is not None:
        x = x * (peak / max(np.max(np.abs(x)), 1e-9))
    m = np.max(np.abs(x))
    if m > cap:
        x = x * (cap / m)
    return x


def fade_edges(x, ms_in=2, ms_out=8):
    x = x.copy()
    a, b = int(ms_in / 1000 * SR), int(ms_out / 1000 * SR)
    x[:a] *= np.linspace(0, 1, a).reshape(-1, *([1] * (x.ndim - 1)))
    x[-b:] *= np.linspace(1, 0, b).reshape(-1, *([1] * (x.ndim - 1)))
    return x


def make_loop(raw, loop_seconds, xfade=2.0):
    """Turns a longer noise recording into a seamless loop by cross-fading the tail into the head."""
    n, xf = int(loop_seconds * SR), int(xfade * SR)
    assert len(raw) >= n + xf
    head, tail = raw[:n].copy(), raw[n:n + xf]
    w = np.linspace(0, np.pi / 2, xf)
    fade_in, fade_out = np.sin(w), np.cos(w)
    shape = (-1,) + (1,) * (raw.ndim - 1)
    head[:xf] = head[:xf] * fade_in.reshape(shape) + tail * fade_out.reshape(shape)
    return head


def add_wrapped(buf, start_s, sig, gain=1.0, pan=0.0):
    """Mixes a mono signal into a stereo loop buffer, wrapping the tail around the loop end."""
    n = len(buf)
    left = gain * np.sqrt(0.5 * (1 - pan))
    right = gain * np.sqrt(0.5 * (1 + pan))
    start = int(round(start_s * SR)) % n
    idx = (start + np.arange(len(sig))) % n
    np.add.at(buf[:, 0], idx, sig * left)
    np.add.at(buf[:, 1], idx, sig * right)


def quantise_freq(f, loop_seconds):
    return max(1, round(f * loop_seconds)) / loop_seconds


# ---------------------------------------------------------------- sound effects (mono)
def sfx_click(rng):
    """A soft wooden tap: a low knock with a rounded start and only a breath of noise."""
    n = int(0.09 * SR)
    t = np.arange(n) / SR
    knock = np.sin(2 * np.pi * 240 * t) * np.exp(-t / 0.022) + 0.35 * np.sin(2 * np.pi * 520 * t) * np.exp(-t / 0.012)
    breath = lowpass(rng.standard_normal(n), 1600) * decay_env(n, 0.004, 0.01)
    out = knock + 0.25 * breath / max(np.max(np.abs(breath)), 1e-9)
    a = int(0.006 * SR)
    out[:a] *= np.linspace(0, 1, a)
    return out


def sfx_coin(rng):
    a = bell(midi(88), 0.55, tau=0.16)  # E6
    b = bell(midi(93), 0.7, tau=0.2)  # A6
    out = np.zeros(int(0.8 * SR))
    mix(out, a, 0.0, 0.8)
    mix(out, b, 0.075)
    return out


def sfx_buy(rng):
    a = bell(midi(79), 0.4, tau=0.1)  # G5
    b = bell(midi(74), 0.5, tau=0.14)  # D5
    out = np.zeros(int(0.6 * SR))
    mix(out, a, 0.0, 0.7)
    mix(out, b, 0.11)
    return lowpass(out, 5200)


def sfx_error(rng):
    out = np.zeros(int(0.5 * SR))
    for start, note in ((0.0, 57), (0.16, 53)):  # A3 then F3
        d = soft_tone(midi(note), 0.28, attack=0.01, release=0.2, harmonics=(1.0, 0.45, 0.2, 0.1))
        mix(out, d, start)
    return lowpass(out, 1400)


def sfx_chime(rng):
    out = np.zeros(int(1.6 * SR))
    for i, note in enumerate((72, 76, 79, 83)):  # C5 E5 G5 B5 (midi 72 = C5)
        d = bell(midi(note), 1.2, tau=0.4)
        mix(out, d, i * 0.13, 0.6)
    return out


def sfx_swish(rng):
    n = int(0.28 * SR)
    x = rng.standard_normal(n)
    sweep = np.zeros(n)
    # a band that opens and closes: three overlapping bands cross-faded
    for lo, hi, centre in ((500, 1200, 0.3), (1200, 2600, 0.5), (2600, 5200, 0.7)):
        band = bandpass(x, lo, hi)
        env = np.exp(-((np.arange(n) / n - centre) ** 2) / (2 * 0.12 ** 2))
        sweep += band * env
    return sweep * decay_env(n, 0.02, 0.2)


def sfx_night(rng):
    dur = 2.6
    t = t_axis(dur)
    out = np.zeros_like(t)
    for f, amp in ((midi(45), 0.7), (midi(52), 0.45), (midi(57), 0.3)):  # A2 E3 A3
        swell = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 2
        out += amp * np.sin(2 * np.pi * f * t) * swell
    toll = bell(midi(69), 2.2, tau=0.9, bright=0.6)  # a distant bell, A4
    mix(out, toll, 0.35, 0.35)
    return lowpass(out, 2200)


def sfx_heart(rng):
    out = np.zeros(int(0.9 * SR))
    for i, note in enumerate((84, 88)):  # C6 then E6
        d = bell(midi(note), 0.7, tau=0.22, bright=0.7)
        mix(out, d, i * 0.1, 0.7)
    return out


def gull_cry(rng, pitch=1.0, dur=0.42):
    """One cry: a nasal tone that rises quickly and falls away, with a little hoarseness."""
    t = t_axis(dur)
    f = pitch * (980.0 + 620.0 * np.sin(np.pi * np.clip(t / dur, 0, 1) ** 0.55))
    f = f * (1.0 + 0.018 * np.sin(2 * np.pi * 31.0 * t))
    phase = 2 * np.pi * np.cumsum(f) / SR
    tone = np.sin(phase) + 0.55 * np.sin(2 * phase) + 0.3 * np.sin(3 * phase) + 0.12 * np.sin(4 * phase)
    breath = bandpass(rng.standard_normal(len(t)), 1800, 4200)
    env = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 0.8
    return lowpass((tone + 0.35 * breath) * env, 3600)


def gull_call(rng, pitch=1.0, cries=3):
    out = np.zeros(int((0.36 * cries + 0.6) * SR))
    for i in range(cries):
        mix(out, gull_cry(rng, pitch * (1.0 - 0.05 * i), 0.46 - 0.05 * i), 0.34 * i, 1.0 - 0.2 * i)
    return out / max(np.max(np.abs(out)), 1e-9)


def sfx_gull(rng):
    out = np.zeros(int(2.6 * SR))
    mix(out, gull_call(rng, 1.0, 3), 0.0, 1.0)
    mix(out, gull_call(rng, 1.16, 2), 1.25, 0.45)   # a second bird answers, farther off
    return out


SFX = {
    "click": sfx_click,
    "coin": sfx_coin,
    "buy": sfx_buy,
    "error": sfx_error,
    "chime": sfx_chime,
    "swish": sfx_swish,
    "night": sfx_night,
    "heart": sfx_heart,
    "gull": sfx_gull,
}


# ---------------------------------------------------------------- loops (stereo)
def amb_sea(rng, loop=28.0, xfade=2.5):
    n = int((loop + xfade) * SR)
    t = np.arange(n) / SR
    chans = []
    for _ in range(2):
        body = lowpass(rng.standard_normal(n), 700)
        foam = highpass(rng.standard_normal(n), 2600)
        swell = (0.55 + 0.30 * np.sin(2 * np.pi * t / 7.0) + 0.15 * np.sin(2 * np.pi * t / 4.0 + 1.3))
        swell = np.clip(swell, 0.05, 1.0)
        chans.append(body * swell + 0.16 * foam * swell ** 3)
    out = make_loop(np.stack(chans, axis=1), loop, xfade)
    out = out / max(np.sqrt(np.mean(out ** 2)), 1e-9)
    # gulls now and then, small against the surf, each from its own side
    for start, pitch, cries, gain, pan in ((5.5, 1.0, 3, 0.9, -0.5), (15.0, 1.18, 2, 0.45, 0.6), (22.5, 0.92, 3, 0.6, 0.2)):
        add_wrapped(out, start, gull_call(rng, pitch, cries), gain=gain, pan=pan)
    return out


def amb_night(rng, loop=28.0, xfade=2.5):
    n = int((loop + xfade) * SR)
    t = np.arange(n) / SR
    chans = []
    for _ in range(2):
        wind = bandpass(rng.standard_normal(n), 220, 520)
        gust = 0.45 + 0.35 * np.sin(2 * np.pi * t / 14.0) + 0.2 * np.sin(2 * np.pi * t / 5.6 + 0.7)
        low_sea = lowpass(rng.standard_normal(n), 260) * (0.5 + 0.3 * np.sin(2 * np.pi * t / 7.0 + 2.0))
        chans.append(wind * np.clip(gust, 0.05, 1.0) * 1.3 + 0.8 * low_sea)
    raw = np.stack(chans, axis=1)
    out = make_loop(raw, loop, xfade)
    tt = t_axis(loop)
    drone = np.zeros_like(tt)
    for f, amp in ((55.0, 0.5), (82.5, 0.3), (110.0, 0.12)):
        fq = quantise_freq(f, loop)
        drone += amp * np.sin(2 * np.pi * fq * tt)
    drone *= 0.55 + 0.25 * np.sin(2 * np.pi * tt / 14.0 + 1.0)
    out = out / max(np.sqrt(np.mean(out ** 2)), 1e-9)
    out += 0.45 * drone.reshape(-1, 1) * np.array([[1.0, 0.92]])
    toll = bell(midi(57), 7.0, tau=2.2, bright=0.5)  # a far bell once per loop, A3
    return out + _stereo(toll, loop, 11.0, 0.6)


def _stereo(sig, loop, start, gain):
    buf = np.zeros((int(loop * SR), 2))
    add_wrapped(buf, start, sig, gain=gain, pan=0.0)
    return buf


def music(rng, loop, beat, chords, melody_pool, density, arp_pattern, pad_gain, mel_gain, mel_octave_down=0):
    n = int(loop * SR)
    buf = np.zeros((n, 2))
    beats = int(round(loop / beat))
    per_chord = beats // len(chords)
    for ci, chord in enumerate(chords):
        start_beat = ci * per_chord
        # pad: slow triangle-ish voices spanning the whole chord, overlapping into the next
        for k, note in enumerate(chord["pad"]):
            f = midi(note)
            d = per_chord * beat + 1.6
            tone = soft_tone(f, d, attack=1.3, release=1.6, harmonics=(1.0, 0.22, 0.08))
            add_wrapped(buf, start_beat * beat - 0.3, tone, gain=pad_gain, pan=(-0.35, 0.0, 0.35, 0.15)[k % 4])
        # arpeggio in music-box voice
        for b in range(per_chord):
            step = arp_pattern[b % len(arp_pattern)]
            if step is None:
                continue
            note = chord["arp"][step % len(chord["arp"])]
            tone = bell(midi(note), 2.2, tau=0.55)
            add_wrapped(buf, (start_beat + b) * beat, tone, gain=0.16, pan=-0.25 + 0.5 * ((b % 4) / 3.0))
        # melody
        for b in range(per_chord):
            if rng.random() > density:
                continue
            note = int(rng.choice(chord["melody"] if "melody" in chord else melody_pool)) - 12 * mel_octave_down
            hold = float(rng.choice([1.0, 1.5, 2.0])) * beat
            tone = bell(midi(note), hold + 1.8, tau=0.7)
            add_wrapped(buf, (start_beat + b) * beat + float(rng.uniform(0, 0.03)), tone, gain=mel_gain, pan=float(rng.uniform(-0.2, 0.4)))
    return buf


def music_day(rng):
    C, A, F, G = 0, 9, 5, 7
    chords = [
        {"pad": [48, 55, 59, 64], "arp": [60, 64, 67, 71, 72, 71, 67, 64], "melody": [72, 74, 76, 79, 81]},  # Cmaj7
        {"pad": [45, 52, 55, 60], "arp": [57, 60, 64, 67, 69, 67, 64, 60], "melody": [72, 76, 79, 81, 84]},  # Am7
        {"pad": [41, 48, 52, 57], "arp": [57, 60, 64, 65, 69, 65, 64, 60], "melody": [72, 76, 77, 81, 84]},  # Fmaj7
        {"pad": [43, 50, 55, 59], "arp": [55, 59, 62, 67, 71, 67, 62, 59], "melody": [71, 74, 76, 79, 83]},  # G
    ]
    pool = [72, 74, 76, 79, 81]
    return music(rng, 32.0, 32.0 / 48.0 * 1.0, chords, pool, density=0.38,
                 arp_pattern=[0, 2, 3, 1, 4, 2, 5, 1, 3, 2, 1, None], pad_gain=0.2, mel_gain=0.22)


def music_night(rng):
    chords = [
        {"pad": [45, 52, 57, 59], "arp": [57, 60, 64, 67, 64, 60], "melody": [69, 72, 76, 71]},  # Am(add9)
        {"pad": [41, 48, 52, 57], "arp": [57, 60, 65, 64, 60, 57], "melody": [69, 72, 77, 76]},  # Fmaj7
        {"pad": [38, 45, 50, 53], "arp": [57, 62, 65, 69, 65, 62], "melody": [69, 74, 77, 72]},  # Dm7
        {"pad": [40, 47, 52, 56], "arp": [56, 59, 64, 68, 64, 59], "melody": [68, 71, 76, 74]},  # E (G# leading tone)
    ]
    pool = [69, 72, 76]
    return music(rng, 32.0, 1.0, chords, pool, density=0.22,
                 arp_pattern=[0, None, 2, None, 1, None, 3, None], pad_gain=0.24, mel_gain=0.24, mel_octave_down=0)


LOOPS = {
    "amb_sea": (amb_sea, dict(rms=0.055)),
    "amb_night": (amb_night, dict(rms=0.055)),
    "music_day": (music_day, dict(rms=0.07)),
    "music_night": (music_night, dict(rms=0.07)),
}


# ---------------------------------------------------------------- output
def encode(name, data, quality=4):
    pcm = np.clip(data, -1.0, 1.0)
    pcm = (pcm * 32767).astype(np.int16)
    with tempfile.TemporaryDirectory() as d:
        wav = os.path.join(d, name + ".wav")
        wavfile.write(wav, SR, pcm)
        dst = os.path.join(OUT, name + ".ogg")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", str(quality), dst], check=True)
    return dst


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    os.makedirs(OUT, exist_ok=True)
    report = []
    for i, (name, fn) in enumerate(SFX.items()):
        rng = np.random.default_rng(1000 + i)
        x = normalise(fade_edges(fn(rng)), peak=0.72)
        path = encode(name, x)
        report.append((name, "sfx", len(x) / SR, float(np.max(np.abs(x))), float(np.sqrt(np.mean(x ** 2))), os.path.getsize(path)))
    for i, (name, (fn, norm)) in enumerate(LOOPS.items()):
        rng = np.random.default_rng(2000 + i)
        x = normalise(fn(rng), **norm)
        path = encode(name, x)
        seam = float(np.max(np.abs(x[0] - x[-1])))
        typical = float(np.mean(np.abs(np.diff(x, axis=0))))
        report.append((name, "loop", len(x) / SR, float(np.max(np.abs(x))), float(np.sqrt(np.mean(x ** 2))), os.path.getsize(path), seam, typical))
    if args.check:
        print(f"{'file':14} {'kind':5} {'sec':>6} {'peak':>6} {'rms':>7} {'bytes':>8}  seam/typical")
        for r in report:
            extra = f"  {r[6]:.4f}/{r[7]:.4f}" if len(r) > 6 else ""
            print(f"{r[0]:14} {r[1]:5} {r[2]:6.2f} {r[3]:6.3f} {r[4]:7.4f} {r[5]:8d}{extra}")
    total = sum(r[5] for r in report)
    print(f"wrote {len(report)} files to {os.path.relpath(OUT, ROOT)} ({total / 1024:.0f} KiB)")


if __name__ == "__main__":
    sys.exit(main())
