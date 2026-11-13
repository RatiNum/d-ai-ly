#!/usr/bin/env python3
"""전시 영상 배경음악을 코드로 만든다(저작권 걱정 없는 자작곡).

  python3 make_bgm.py        # music/bgm.m4a (96초, 끝과 처음이 이어져 build.py 가 되풀이해 깐다)

D장조, 80 BPM, 4/4. 일렉트릭 피아노 화음, 부드러운 패드, 낮은 베이스, 가벼운 아르페지오만 쓰고
드럼과 멜로디는 넣지 않았다. 자막을 읽는 데 방해되지 않게 하려는 것이다.
구성: A(피아노·패드) → A(+베이스) → B(+아르페지오) → A(+아르페지오), 8마디씩 32마디.
numpy, scipy, ffmpeg 가 필요하다.
"""

from __future__ import annotations

import subprocess
import wave
from pathlib import Path

import numpy as np
from scipy.signal import fftconvolve, lfilter

SR = 48000
BPM = 80
BEAT = 60 / BPM
BAR = 4 * BEAT
HERE = Path(__file__).resolve().parent
rng = np.random.default_rng(7)

# (베이스 근음, 피아노 화음) — MIDI 번호
CH = {
    "Dmaj9": (38, [57, 61, 64, 66]),
    "Bm11": (35, [57, 62, 64, 66]),
    "Gmaj7": (43, [55, 59, 62, 66]),
    "Em7": (40, [55, 59, 62, 64]),
    "A": (45, [57, 61, 64, 69]),
    "Asus4": (45, [57, 62, 64, 69]),
    "F#m7": (42, [54, 57, 61, 64]),
    "Bm7": (47, [57, 59, 62, 66]),
}
# 마디마다 화음. 한 마디에 둘이면 반 마디씩
A = ["Dmaj9", "Bm11", "Gmaj7", "A", "Dmaj9", "Bm11", "Em7", ("Asus4", "A")]
B = ["Gmaj7", "A", "F#m7", "Bm7", "Gmaj7", "A", "Bm7", ("Asus4", "A")]
FORM = [(A, dict(bass=False, arp=False)), (A, dict(bass=True, arp=False)),
        (B, dict(bass=True, arp=True)), (A, dict(bass=True, arp=True))]
LOOP = 32 * BAR


def hz(m: float) -> float:
    return 440.0 * 2 ** ((m - 69) / 12)


def place(buf: np.ndarray, start: float, sig: np.ndarray, pan: float = 0.0):
    """신호를 start 초에 얹는다. 길이를 넘는 부분은 처음으로 감아 넣어 반복 이음매를 없앤다."""
    i = int(start * SR) % len(buf)
    l, r = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
    st = np.stack([sig * l, sig * r], axis=1)
    n = len(st)
    while n > 0:
        k = min(n, len(buf) - i)
        buf[i:i + k] += st[len(st) - n:len(st) - n + k]
        n -= k
        i = 0


def ep(m: int, dur: float, vel: float) -> np.ndarray:
    """일렉트릭 피아노: 배음이 빨리 줄어드는 사인 합 + 짧은 쇳소리."""
    n = int((dur + 1.2) * SR)
    t = np.arange(n) / SR
    f = hz(m)
    body = (np.sin(2 * np.pi * f * t) * np.exp(-t / 2.2)
            + 0.35 * np.sin(2 * np.pi * 2 * f * t) * np.exp(-t / 0.9)
            + 0.12 * np.sin(2 * np.pi * 3 * f * t) * np.exp(-t / 0.4)
            + 0.05 * np.sin(2 * np.pi * 7.1 * f * t) * np.exp(-t / 0.05))
    # 0.6 Hz 떨림을 아주 약하게
    body *= 1 + 0.08 * np.sin(2 * np.pi * 0.6 * t)
    env = np.minimum(1, t / 0.004)
    rel = np.clip((dur + 1.2 - t) / 1.2, 0, 1)  # 화음이 바뀌면 1.2초에 걸쳐 놓는다
    return body * env * rel ** 2 * vel


def pad(m: int, dur: float, vel: float) -> np.ndarray:
    """패드: 조금씩 어긋난 톱니파 셋을 낮은 통과 필터로 둥글게."""
    n = int((dur + 1.5) * SR)
    t = np.arange(n) / SR
    sig = np.zeros(n)
    for cents in (-7, 0, 7):
        ph = (hz(m) * 2 ** (cents / 1200) * t + rng.random()) % 1.0
        sig += 2 * ph - 1
    a = np.exp(-2 * np.pi * 900 / SR)
    sig = lfilter([1 - a], [1, -a], sig)
    sig = lfilter([1 - a], [1, -a], sig)
    env = np.minimum(1, t / 1.6) * np.clip((dur + 1.5 - t) / 1.5, 0, 1)
    return sig * env * vel


def bass(m: int, dur: float, vel: float) -> np.ndarray:
    n = int((dur + 0.3) * SR)
    t = np.arange(n) / SR
    f = hz(m)
    sig = np.sin(2 * np.pi * f * t) + 0.15 * np.sin(2 * np.pi * 2 * f * t)
    env = np.minimum(1, t / 0.03) * np.exp(-t / 3.0) * np.clip((dur + 0.3 - t) / 0.3, 0, 1)
    return sig * env * vel


def pluck(m: int, vel: float) -> np.ndarray:
    n = int(0.9 * SR)
    t = np.arange(n) / SR
    f = hz(m)
    tri = 2 * np.abs(2 * ((f * t) % 1.0) - 1) - 1
    sig = 0.7 * np.sin(2 * np.pi * f * t) + 0.3 * tri
    return sig * np.minimum(1, t / 0.003) * np.exp(-t / 0.28) * vel


def reverb(x: np.ndarray, secs: float = 2.8) -> np.ndarray:
    """지수로 줄어드는 잡음 임펄스 응답을 반복 신호에 감아서 컨볼루션(꼬리가 처음으로 이어진다)."""
    n = int(secs * SR)
    t = np.arange(n) / SR
    out = np.zeros_like(x)
    for ch in range(2):
        ir = rng.standard_normal(n) * np.exp(-t / (secs / 6.9))
        a = np.exp(-2 * np.pi * 3500 / SR)
        ir = lfilter([1 - a], [1, -a], ir)
        ir /= np.sqrt(np.sum(ir ** 2))
        wrapped = np.concatenate([x[:, ch], x[:n, ch]])
        y = fftconvolve(wrapped, ir)[: len(wrapped)]
        y[:n] += y[len(x):len(x) + n]
        out[:, ch] = y[: len(x)]
    return out


def render() -> np.ndarray:
    dry = np.zeros((int(LOOP * SR), 2))
    t0 = 0.0
    for sec_i, (bars, opt) in enumerate(FORM):
        for b_i, bar in enumerate(bars):
            parts = bar if isinstance(bar, tuple) else (bar,)
            span = BAR / len(parts)
            for p_i, name in enumerate(parts):
                root, notes = CH[name]
                st = t0 + p_i * span
                # 피아노: 첫 박에 살짝 흩어 치고, 반 마디짜리가 아니면 셋째 박에 위 두 음을 약하게 다시 친다
                for k, m in enumerate(notes):
                    v = 0.16 * (0.9 + 0.2 * rng.random())
                    place(dry, st + k * 0.018 + rng.normal(0, 0.004), ep(m, span, v), pan=-0.25 + 0.17 * k)
                if len(parts) == 1:
                    for k, m in enumerate(notes[-2:]):
                        place(dry, st + 2 * BEAT + k * 0.02, ep(m, 2 * BEAT, 0.07), pan=0.2)
                for m in notes[:3]:
                    place(dry, st, pad(m, span, 0.05), pan=rng.uniform(-0.5, 0.5))
                if opt["bass"]:
                    place(dry, st, bass(root, span * 0.95, 0.30))
                if opt["arp"]:
                    seq = sorted(notes)
                    tones = [seq[0] + 12, seq[1] + 12, seq[2] + 12, seq[3] + 12, seq[2] + 12, seq[1] + 12]
                    steps = int(round(span / (BEAT / 2)))
                    for s in range(steps):
                        v = 0.05 if s % 2 == 0 else 0.035
                        place(dry, st + s * BEAT / 2, pluck(tones[s % len(tones)], v),
                              pan=0.45 if s % 2 else -0.45)
            t0 += BAR
    wet = reverb(dry)
    mix = 0.75 * dry + 0.45 * wet
    # 낮은 쪽 웅웅거림을 덜어 낸다(40Hz 아래)
    a = np.exp(-2 * np.pi * 40 / SR)
    for ch in range(2):
        low = lfilter([1 - a], [1, -a], mix[:, ch])
        mix[:, ch] -= low * 0.5
    return mix / np.max(np.abs(mix)) * 0.89  # 약 -1 dBFS


def main():
    mix = render()
    out = HERE / "music"
    out.mkdir(exist_ok=True)
    wav = out / "bgm.wav"
    pcm = (np.clip(mix, -1, 1) * 32767).astype("<i2")
    with wave.open(str(wav), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    m4a = out / "bgm.m4a"
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(wav), "-c:a", "aac", "-b:a", "192k", str(m4a)], check=True)
    wav.unlink()
    print(f"{m4a.relative_to(HERE)} ({len(mix) / SR:.1f}초)")


if __name__ == "__main__":
    main()
