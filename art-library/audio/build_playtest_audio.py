"""Build the playtest mix from the five source downloads listed in README.md.

Usage: python build_playtest_audio.py DOWNLOAD_DIR
Dependencies: numpy, miniaudio, and either ffmpeg on PATH or imageio-ffmpeg.
"""
from pathlib import Path
import shutil
import subprocess
import sys
import wave
import zipfile

import miniaudio
import numpy as np

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / "assets/audio"
RATE = 32000


def wav(path, samples, rate=RATE):
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as f:
        f.setparams((1, 2, rate, len(samples), "NONE", "not compressed"))
        f.writeframes(np.rint(np.clip(samples, -1, 1) * 32767).astype("<i2").tobytes())


def normalize(samples, peak):
    return samples * (peak / max(1e-10, np.max(np.abs(samples))))


def ogg(path, samples):
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        from imageio_ffmpeg import get_ffmpeg_exe
        ffmpeg = get_ffmpeg_exe()
    path.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run([ffmpeg, "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE),
                    "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "5", str(path)],
                   input=samples.astype("<f4").tobytes(), check=True)


def decode(source, rate):
    audio = miniaudio.decode_file(str(source), output_format=miniaudio.SampleFormat.FLOAT32,
                                  nchannels=1, sample_rate=rate)
    return np.asarray(audio.samples).astype(np.float64)


def synthetic_vocal_cheer(rate=48000):
    """Synthesize a short, voice-only yay/ah cheer with no impact transients."""
    duration = 1.05
    size = round(duration * rate)
    cheer = np.zeros(size)
    # Three slightly offset voices make a small crowd without importing any
    # applause, percussion, or other non-vocal source material.
    for delay, detune, gain in [(0.00, 0.97, 0.62), (0.045, 1.00, 0.54), (0.085, 1.04, 0.45)]:
        start = round(delay * rate)
        t = np.arange(size - start) / rate
        f0 = np.where(t < 0.28, 300.0 + 760.0 * t / 0.28, 535.0 - 55.0 * (t - 0.28)) * detune
        phase = 2 * np.pi * np.cumsum(f0) / rate
        voice = np.zeros_like(t)
        for harmonic in range(1, 19):
            frequency = harmonic * f0
            formants = np.where(t[:, None] < 0.28,
                                np.array([520.0, 1750.0, 2600.0]),
                                np.array([820.0, 1250.0, 2550.0]))
            formant_weight = np.exp(-0.5 * ((frequency[:, None] - formants) / 180.0) ** 2).sum(axis=1)
            voice += (0.035 / np.sqrt(harmonic) + 0.16 * formant_weight) * np.sin(harmonic * phase)
        envelope = np.minimum(1.0, t / 0.055) * np.minimum(1.0, (duration - delay - t) / 0.15)
        envelope = np.clip(envelope, 0.0, 1.0)
        cheer[start:] += gain * voice * envelope
    return cheer


def crowd_reactions(downloads):
    crowd = decode(downloads / "hym-ienba-488472-hq.mp3", 48000)
    for name, start, end, fade, peak in [("gasp", 10.22, 10.94, .07, -4)]:
        clip = crowd[round(start*48000):round(end*48000)].copy()
        clip -= clip.mean()
        clip[:384] *= np.linspace(0, 1, 384)
        tail = round(fade*48000)
        clip[-tail:] *= np.linspace(1, 0, tail)
        wav(OUT / "crowd" / (name+".wav"), normalize(clip, 10**(peak/20)), 48000)
    vocal = synthetic_vocal_cheer(48000)
    wav(OUT / "crowd/vocal-cheer.wav", normalize(vocal, 10**(-3/20)), 48000)


def field_recordings(downloads):
    crowd_reactions(downloads)
    # Overlap the extra second of fountain sound back into the beginning.
    field = decode(downloads / "hym-courtyard-460553.mp3", RATE)[8*RATE:30*RATE]
    ambient = field[:-RATE].copy()
    fade = np.linspace(0, 1, RATE)
    ambient[:RATE] = field[-RATE:] * (1-fade) + ambient[:RATE] * fade
    ogg(OUT / "square.ogg", normalize(ambient, .55))


def pack_sounds(downloads):
    files = {
        "impact": {"impactWood_light_001": "grip", "impactPunch_medium_002": "body-hit",
                   "footstep_carpet_002": "miss",
                   "impactWood_heavy_002": "heavy-hit", "impactSoft_heavy_000": "land",
                   "impactWood_light_004": "roll-tock"},
        "interface": {"drop_003": "crown-drop"},
        "jingles": {"jingles_PIZZA04": "wear", "jingles_PIZZA07": "curtain"},
    }
    action_dir = OUT / "actions"
    action_dir.mkdir(parents=True, exist_ok=True)
    for pack, choices in files.items():
        with zipfile.ZipFile(downloads / ("hym-kenney-"+pack+".zip")) as archive:
            for member in archive.namelist():
                name = Path(member)
                if name.stem in choices and name.suffix.lower() == ".ogg":
                    (action_dir / (choices[name.stem]+".ogg")).write_bytes(archive.read(member))
                if name.name.lower() == "license.txt":
                    (HERE / ("license-kenney-"+pack+".txt")).write_bytes(archive.read(member))
        assert all((action_dir / (clip+".ogg")).is_file() for clip in choices.values())


def paper_swish():
    rng = np.random.default_rng(7321)
    t = np.arange(round(.21*RATE))/RATE
    noise = np.convolve(rng.normal(size=len(t)), np.ones(9)/9, mode="same")
    air = np.diff(noise, prepend=0) + .35*noise
    wav(OUT / "actions/swish.wav", normalize(air * np.sin(np.pi*t/.21)**2, .68))


def square_score():
    # 32 two-beat bars. Both stems share the same sample grid and loop boundary.
    beat = 60 / 112
    size = round(64 * beat * RATE)
    score, drums = np.zeros(size), np.zeros(size)
    rng = np.random.default_rng(577)
    def note(pos, midi, duration, gain, timbre):
        t = np.arange(round(duration*RATE)) / RATE
        phase = 2*np.pi*440*2**((midi-69)/12)*t
        harmonics = (1, .42, .27, .14) if timbre == "pluck" else (1, .09, .31, .04, .12)
        tone = sum(a*np.sin((i+1)*phase) for i,a in enumerate(harmonics))
        attack = .006 if timbre == "pluck" else .035
        envelope = np.minimum(1,t/attack) * np.exp(-t/(duration*.36))
        envelope *= np.minimum(1,(duration-t)/.028)
        np.add.at(score, (round(pos*beat*RATE)+np.arange(len(t))) % size, gain*tone*envelope)
    chords = [(50,54,57), (47,50,54), (43,47,50), (45,49,52)]
    phrases = [(74,78,76), (71,74,73), (71,69,67), (73,76,69),
               (78,81,78), (74,71,69), (67,71,74), (73,69,74)]
    for bar in range(32):
        pos = bar*2
        chord = chords[bar%4]
        note(pos, chord[0], .32, .29, "pluck")
        for n in chord[1:]:
            note(pos+1, n+12, .18, .09, "pluck")
        phrase = phrases[(bar + (4 if bar >= 16 else 0)) % 8]
        for k,offset in enumerate((.5,1.5,1.75)):
            if (bar%4 == 3 and k > 0) or (bar%2 == 0 and k == 2):
                continue
            note(pos+offset, phrase[k], .14 if k==2 else .25, .14 if k==0 else .09,
                 "reed" if (bar//8)%2 and k==0 else "pluck")
        for off in (0,.5,1,1.5):
            t = np.arange(round(.11*RATE))/RATE
            tap = rng.normal(size=len(t))*.18 + np.sin(2*np.pi*(185 if off%1 else 92)*t)
            tick = tap*np.minimum(1,t/.002)*np.exp(-t/.019) * (.7 if off==1 else .34)
            np.add.at(drums,(round((pos+off)*beat*RATE)+np.arange(len(t)))%size,tick)
    ogg(OUT/"promenade.ogg", normalize(score,.80))
    ogg(OUT/"match-point.ogg", normalize(drums,.75))


def ultra_wheel_cues():
    t = np.arange(round(.035 * RATE)) / RATE
    # Short struck-wood click. Its tail clears before the next fast detent.
    click = np.sin(2*np.pi*1450*t) + .5*np.sin(2*np.pi*3020*t)
    wav(OUT / "actions/wheel-click.wav", normalize(click * np.exp(-t/.005), .63))
    t = np.arange(round(.45 * RATE)) / RATE
    chime = np.zeros_like(t)
    for delay, frequency in [(0, 784), (.08, 1174.66)]:
        age = np.maximum(t - delay, 0)
        tone = np.sin(2*np.pi*frequency*age) + .20*np.sin(2*np.pi*frequency*2*age)
        chime += tone * np.minimum(age/.004, 1) * np.exp(-age/.079)
    wav(OUT / "actions/wheel-land.wav", normalize(chime, .70))


if __name__ == "__main__":
    source_dir = Path(sys.argv[1])
    field_recordings(source_dir)
    pack_sounds(source_dir)
    paper_swish()
    ultra_wheel_cues()
    square_score()
