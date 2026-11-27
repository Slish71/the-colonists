"""The Colonists - original background music, written for the game.

A calm, pastoral tune in G major, 4/4, about 96 beats a minute: an A part
and a B part (16 bars, ~40 s), looping. Melody on one AY channel, a walking
bass on another; the third channel stays free for sound effects.

  py -I tools/music.py      -> mockups/music_preview.wav (how it would sound
                                on the CPC's AY chip: square waves with the
                                chip's volume steps) and the note counts.

Notes are written as "G4:q" (pitch, length): lengths w h q e (and dotted:
"h." "q."), or "G4/3" (length in sixteenths); "r" is a rest; flats as "Bb4".
Later the same lists become the game's music data.

  py -I tools/music.py stuart  -> mockups/music_preview_stuart.wav: S. Lishman's
                                  own melody (from his recording, tidied into
                                  bars, an octave lower) with a bass line.
"""
import sys
import math
import os
import struct
import wave

HERE = os.path.dirname(os.path.abspath(__file__))
BPM = 96

MELODY = """
G4:q B4:q D5:h        | E5:q D5:e B4:e A4:h      | G4:q A4:q B4:q D5:q   | A4:h G4:q E4:q
D4:q G4:q B4:q A4:e G4:e | E4:h D4:q E4:q        | G4:q B4:q A4:e G4:e F#4:q | G4:w
B4:q C5:q D5:h        | E5:q F#5:e E5:e D5:h     | C5:q B4:q A4:q G4:q   | A4:h B4:q A4:q
B4:q D5:q G5:q F#5:e E5:e | D5:h B4:q A4:q        | G4:q A4:e B4:e A4:q F#4:q | G4:w
"""

# bass: root then fifth (half notes), one chord a bar
CHORDS = "G Em G D G C D G  G C Am D G D C G".split()
ROOTS = {"G": ("G2", "D3"), "Em": ("E2", "B2"), "D": ("D2", "A2"), "C": ("C3", "G2"),
         "Am": ("A2", "E3")}

NOTE = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6,
        "Gb": 6, "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}

# S. Lishman's melody: 4/4 at 120, nine bars (lengths in sixteenths)
STUART_BPM = 120
STUART_MELODY = """
r/1 E5/1 r/1 F5/2 D5/1 F5/3 Bb4/6 E5/2 | Gb5/3 D5/3 F5/1 r/1 Gb5/1 F5/4 r/2
r/3 E5/1 F5/3 Eb5/1 E5/2 F5/1 Bb4/5    | r/1 Bb4/2 C5/2 D5/1 C5/3 Ab4/3 A4/4
Bb4/1 r/5 E5/4 Db5/1 E5/3 Bb4/5        | r/1 F5/3 Gb5/3 Eb5/3 Gb5/3
Gb5/2 F5/2 r/4 F5/5 E5/3               | r/1 A4/2 Bb4/2 r/1 A4/2 C5/2 Eb5/2 C5/2 r/1 Ab4/1
Ab4/1 r/1 A4/4 Bb4/2 r/8
"""
# its bass: a chord a bar, root then fifth (the last bar holds the root)
STUART_BASS = """
Bb2:h F3:h   | Gb2:h Db3:h | Bb2:h F3:h | F2:h C3:h
Bb2:h F3:h   | Eb2:h Bb2:h | Db2:h Ab2:h | F2:h C3:h
Bb2:w
"""
LEN = {"w": 4, "h": 2, "q": 1, "e": 0.5, "h.": 3, "q.": 1.5}


def parse(text):
    out = []
    for tok in text.replace("|", " ").split():
        if "/" in tok:
            name, ln = tok.split("/")
            out.append((name, int(ln) / 4))
        else:
            name, ln = tok.split(":")
            out.append((name, LEN[ln]))
    return out


def freq(name):
    if name == "r":
        return 0
    n, octave = name[:-1], int(name[-1])
    midi = 12 * (octave + 1) + NOTE[n]
    return 440.0 * 2 ** ((midi - 69) / 12)


def ay_period(f):
    """The AY tone period for frequency f (1 MHz clock on the CPC)."""
    return round(1_000_000 / (16 * f)) if f else 0


# AY volume levels 0-15 (roughly logarithmic)
AY_VOL = [0, 0.0105, 0.015, 0.022, 0.032, 0.046, 0.064, 0.105, 0.13, 0.21, 0.29,
          0.37, 0.49, 0.61, 0.77, 1.0]


def render(voices, path, rate=22050, loops=2, bpm=None):
    beat = 60 / (bpm or BPM)
    total = sum(l for _, l in voices[0][0]) * beat
    n = int(total * rate) * loops
    mix = [0.0] * n
    for notes, top, decay in voices:
        t = 0.0
        for _ in range(loops):
            for name, ln in notes:
                f = freq(name)
                dur = ln * beat
                if f:
                    p = ay_period(f)
                    fq = 1_000_000 / (16 * p)       # what the chip really plays
                    s0, s1 = int(t * rate), int((t + dur * 0.92) * rate)
                    for i in range(s0, min(s1, n)):
                        age = (i - s0) / rate
                        vol = max(top - int(age * decay), 3)
                        sq = 1.0 if (age * fq) % 1.0 < 0.5 else -1.0
                        mix[i] += sq * AY_VOL[vol] * 0.4
                t += dur
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(b"".join(struct.pack("<h", max(-32767, min(32767, int(v * 32767)))) for v in mix))
    return total


def main_stuart():
    melody, bass = parse(STUART_MELODY), parse(STUART_BASS)
    assert sum(l for _, l in melody) == sum(l for _, l in bass) == 36, "9 bars of 4/4"
    out = os.path.join(HERE, "..", "mockups", "music_preview_stuart.wav")
    secs = render([(melody, 13, 8), (bass, 10, 4)], out, loops=3, bpm=STUART_BPM)
    print(out)
    print(f"{len(melody)} melody notes, {len(bass)} bass notes, {secs:.0f} s a loop; "
          f"as game data about {2 * (len(melody) + len(bass))} bytes")


FRAMES_16TH = 6     # frames a sixteenth lasts in the game (50 a second: ~125 bpm)


def asm_channel(label, notes):
    """notes -> db period lo, period hi, frames ... ; 0,0,0 ends (loop)."""
    lines = [f"{label}:"]
    for name, beats in notes:
        p = ay_period(freq(name))
        frames = round(beats * 4 * FRAMES_16TH)
        assert 0 < frames < 256 and p < 4096, (name, beats)
        lines.append(f"        db #{p & 0xFF:02X}, #{p >> 8:02X}, {frames}     ; {name}")
    lines.append("        db 0, 0, 0             ; (back to the start)")
    return lines


def main_asm():
    out = os.path.join(HERE, "..", "src", "data", "music.asm")
    lines = ["; Generated by tools/music.py - do not edit",
             "; S. Lishman's tune for The Colonists: melody (AY channel B) and bass (C)"]
    lines += asm_channel("mus_mel", parse(STUART_MELODY))
    lines += asm_channel("mus_bass", parse(STUART_BASS))
    with open(out, "w") as f:
        f.write("\n".join(lines) + "\n")
    print(out)


def main():
    if sys.argv[1:] == ["stuart"]:
        return main_stuart()
    if sys.argv[1:] == ["asm"]:
        return main_asm()
    melody = parse(MELODY)
    bass = []
    for c in CHORDS:
        r, fifth = ROOTS[c]
        bass += [(r, 2), (fifth, 2)]
    assert sum(l for _, l in melody) == sum(l for _, l in bass) == 64, "16 bars of 4/4"
    out = os.path.join(HERE, "..", "mockups", "music_preview.wav")
    secs = render([(melody, 13, 6), (bass, 11, 4)], out)
    print(f"{out}\n{len(melody)} melody notes, {len(bass)} bass notes, {secs:.0f} s a loop; "
          f"as game data about {2 * (len(melody) + len(bass))} bytes")


if __name__ == "__main__":
    main()
