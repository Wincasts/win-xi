#!/usr/bin/env python3
"""Makes aggro.wav, Target Lines' Enmity Alert Sound (lines_track.lua plays it through winxi.audio).

    python3 make_alert_sound.py

A small glass bell, struck twice a sixteenth of a second apart, the second a fifth above the first,
about a second long: high enough to be heard over a fight, short and soft enough to be heard often.
Made from nothing but sines, so the sound is this script's:

- each strike is a handful of partials of a bell (not whole multiples of its note, which is what makes
  it a bell and not a whistle), the higher ones quieter and dying sooner;
- it swells in over a few hundredths of a second, with no click, and rings away;
- the two sides are a hair apart in pitch, so it shimmers a little on headphones (winxi.audio plays it
  as one channel, where the two beat slowly together);
- a breath of noise at each strike, for the touch of the clapper.

44.1 kHz, 16-bit, stereo; its loudest point is at about a third of full scale, so it sits under the
game's own sounds. Needs numpy.
"""
import os
import wave

import numpy as np

RATE = 44100
LENGTH = 1.0
PEAK = 0.36

# the strikes: when (seconds), the note (Hz) and how loud beside the first
STRIKES = [(0.00, 2217.46, 1.0),    # C#7
           (0.065, 3322.44, 0.8)]   # G#7, a fifth above

# a bell's partials: the multiple of the note, how loud, and how long it rings (seconds to fall to 1/e)
PARTIALS = [(1.000, 1.00, 0.210),
            (1.183, 0.16, 0.150),
            (1.506, 0.22, 0.120),
            (2.000, 0.34, 0.130),
            (2.514, 0.10, 0.070),
            (2.662, 0.07, 0.060),
            (3.011, 0.05, 0.045)]

SWELL = 0.035      # seconds for a strike to reach its loudest
SPREAD = 0.0003    # the two sides' pitches apart, as a share of the note: small, or as one channel the bell wavers
CLAPPER = 0.05     # how loud the breath of noise is, beside the bell


def strike(t, start, note, side):
    """One strike of the bell on one side (side -1 or 1), over the times t."""
    since = np.clip(t - start, 0.0, None)
    sounding = (t >= start).astype(float)
    swell = 0.5 - 0.5 * np.cos(np.pi * np.clip(since / SWELL, 0.0, 1.0))
    out = np.zeros_like(t)
    for index, (multiple, loud, ring) in enumerate(PARTIALS):
        pitch = note * multiple * (1.0 + side * SPREAD * 0.5)
        # each partial starts a little further round, so the strikes do not all peak at once
        out += loud * np.exp(-since / ring) * np.sin(2.0 * np.pi * pitch * since + index * 0.9)
    return out * swell * sounding


def clapper(t, start, seed):
    """The touch at the strike: a few thousandths of a second of noise, high and soft."""
    since = np.clip(t - start, 0.0, None)
    noise = np.random.default_rng(seed).standard_normal(len(t))
    noise = np.diff(noise, prepend=0.0)   # the low part taken out
    shape = (since / 0.004) * np.exp(1.0 - since / 0.004)
    return CLAPPER * noise * shape * (t >= start)


def main():
    t = np.arange(int(RATE * LENGTH)) / RATE
    sides = []
    for side in (-1, 1):
        sound = np.zeros_like(t)
        for number, (start, note, loud) in enumerate(STRIKES):
            sound += loud * (strike(t, start, note, side) + clapper(t, start, 7 + number))
        sides.append(sound)
    both = np.stack(sides, axis=1)
    # the last tenth of a second eased to nothing, so the end is silence and not a cut
    tail = np.clip((LENGTH - t) / 0.1, 0.0, 1.0)
    both *= (tail * tail)[:, None]
    both *= PEAK / np.abs(both).max()
    samples = np.round(both * 32767.0).astype('<i2')

    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'aggro.wav')
    with wave.open(path, 'wb') as out:
        out.setnchannels(2)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(samples.tobytes())
    print('%s: %d frames, peak %d' % (os.path.basename(path), len(samples), np.abs(samples).max()))


if __name__ == '__main__':
    main()
