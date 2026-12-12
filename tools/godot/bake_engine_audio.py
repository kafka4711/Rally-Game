"""Erzeugt die Motorbänke und den Turbolader aus Druckimpulsen. Benötigt NumPy."""
import json
from pathlib import Path
import wave

import numpy as np

OUT = Path(__file__).resolve().parents[2] / "godot/audio"
PROFILES = json.loads((OUT / "engines.json").read_text())
RATE = 32000
CYCLES = 24
TAU = np.pi * 2
FRAMES = round(CYCLES * RATE * 120 / PROFILES["reference_rpm"])


def write(name, signal):
    with wave.open(str(OUT / (name + ".wav")), "wb") as stream:
        stream.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        stream.writeframes(np.rint(np.clip(signal, -1, 1) * 32767).astype("<i2").tobytes())


def band_noise(rng, size, rate, low, high):
    # Periodische Filterung: Der letzte Abtastwert hat denselben Nachbarn wie im Loop.
    f = np.fft.rfftfreq(size, 1 / rate)
    shape = (1 - np.exp(-(f / low)**2)) * np.exp(-(f / high)**4)
    signal = np.fft.irfft(np.fft.rfft(rng.normal(size=size)) * shape, n=size)
    return signal / np.sqrt(np.mean(signal**2))


def exhaust_pulses(profile, rpm, rate, rng):
    n = len(profile["order"])
    impulses = np.zeros(FRAMES)
    valves = np.zeros(FRAMES)
    # Gleiche Verbrennung für alle Lastspuren, kleine Unterschiede je Zylinder und Arbeitsspiel.
    for event in range(n * CYCLES):
        cylinder = profile["order"][event % n] - 1
        runner = profile["runner_ms"][cylinder]
        variance = 1000 / rpm
        jitter = rng.normal() * (0.008 + 0.045 * variance)
        amplitude = (0.82 + 0.28 * np.cos(cylinder * 2.2)) * (1 + variance * rng.uniform(-0.2, 0.2))
        t = (event + jitter) * FRAMES / (n * CYCLES)
        arrival = round(t + runner * 0.001 * rate)
        impulses[arrival % FRAMES] += amplitude
        valves[round(t + FRAMES / CYCLES * 0.48) % FRAMES] += 1 + 0.08 * np.sin(cylinder)
    return np.fft.rfft(impulses), np.fft.rfft(valves)


def pipe_response(f, modes, strengths):
    # Gedämpfte Resonanzen samt Direktanteil, mit Phase für die Auslöschungen im Sammler.
    response = np.full(f.shape, 0.36, dtype=complex)
    for hz, strength in zip(modes, strengths):
        ratio = f / hz
        response += strength * 0.67j * ratio / (1 - ratio**2 + 0.67j * ratio)
    return response


def stem(source, f, rate, modes, strengths, width, noise, breath):
    # Schneller Druckanstieg, langsamer Abfall und anschließende Verdünnungswelle.
    iw = 1j * TAU * f
    pulse = (1 / (1 + iw * width) - 1 / (1 + iw * width * 3.8)) / (1 + iw * 0.00015)
    excitation = np.fft.irfft(source * pulse) * rate * width
    turbulent = excitation * (1 + breath * noise)
    shaped = np.fft.rfft(turbulent) * pipe_response(f, modes, strengths)
    shaped *= (1 - np.exp(-(f / 31)**2)) * np.exp(-(f / min(8500, rate * 0.43))**6)
    return np.fft.irfft(shaped)


def bake_car(name, profile):
    bank = []
    for rpm in profile["rpm"]:
        # Einheitliches Kurbelwinkelraster. Die virtuelle Abtastrate erhält die Rohrresonanzen in Hz.
        rate = RATE * rpm / PROFILES["reference_rpm"]
        f = np.fft.rfftfreq(FRAMES, 1 / rate)
        rng = np.random.default_rng(profile["seed"])
        fire, valve = exhaust_pulses(profile, rpm, rate, rng)
        noise = band_noise(rng, FRAMES, rate, 380, 5400)
        exhaust = profile["exhaust_modes_hz"]
        coast = stem(fire, f, rate, exhaust, [1.9, 1.1, 0.8, 0.4, 0.2], 0.00165, noise, 0.23)
        power = stem(fire, f, rate, exhaust, [1.55, 1.7, 1.3, 1.0, 0.7], 0.00062, noise, 0.39)
        intake = stem(valve, f, rate, profile["intake_modes_hz"], [1.1, 1.6, 1.3, 0.85],
                      0.00053, noise, 0.65)
        # Die Ansaugung enthält auch Strömungsgeräusch zwischen den Ventilöffnungen.
        intake += 0.032 * noise
        for signal, drive in [(coast, 1.25), (power, 1.55), (intake, 1.05)]:
            colored = np.tanh(signal * drive / np.quantile(np.abs(signal), 0.985))
            bank.append(colored * 0.76)
    write(name, np.concatenate(bank))


def bake_turbo():
    rng = np.random.default_rng(907)
    t = np.arange(RATE * 2) / RATE
    hiss = band_noise(rng, len(t), RATE, 1450, 7000)
    # Langsam wandernde Schaufeltöne und breitbandiges Verdichterrauschen.
    phase = TAU * 2140 * t + 2.5 * np.sin(TAU * 3 * t) + 1.1 * np.sin(TAU * 8.5 * t)
    whistle = np.sin(phase) + 0.2 * np.sin(phase * 2)
    write("compressor", 0.29 * whistle + 0.10 * hiss)
    t = np.arange(round(RATE * 0.43)) / RATE
    flow = band_noise(rng, len(t), RATE, 720, 5900)
    envelope = (1 - np.exp(-t / 0.009)) * np.exp(-t / 0.092)
    flutter = 0.74 + 0.26 * np.cos(TAU * (33 * t - 20 * t**2))
    write("relief", 0.67 * np.tanh(flow) * envelope * flutter * np.minimum(1, (t[-1] - t) / 0.025))


if __name__ == "__main__":
    for key in ("groupB", "compact", "wrc", "wrc27"):
        bake_car(key, PROFILES[key])
    bake_turbo()
