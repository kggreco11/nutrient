"""Offline macOS meal ASR comparison using synthetic speech only."""

import argparse
import array
import json
import math
import random
import re
import statistics
import subprocess
import tempfile
import time
import wave
from pathlib import Path

CASES = {
    "repeat": (
        "I ate that meal again, but this time I had half the rice.",
        "meal again half rice",
    ),
    "correction": (
        "I ate two eggs. Actually, three eggs.",
        "two eggs actually three eggs",
    ),
    "quantity": (
        "Log one hundred grams of jasmine rice for lunch.",
        "one hundred grams jasmine rice lunch",
    ),
    "fraction": (
        "Add three quarters of a cup of Greek yogurt.",
        "three quarters cup greek yogurt",
    ),
    "choice": ("The second one, with no butter.", "second one no butter"),
    "dinner": (
        "For dinner I had grilled chicken and roasted broccoli.",
        "dinner chicken broccoli",
    ),
}
VOICES = ["Samantha", "Daniel", "Karen"]


def tokens(text):
    text = (
        text.lower().replace("¾", " three quarters ").replace("3/4", " three quarters ")
    )
    text = re.sub(r"\b100\s*g\b", "one hundred grams", text)
    for num, word in [
        ("100", "one hundred"),
        ("1", "one"),
        ("2", "two"),
        ("3", "three"),
        ("2nd", "second"),
    ]:
        text = re.sub(rf"\b{num}\b", word, text)
    return re.findall("[a-z0-9]+", text.replace("yoghurt", "yogurt"))


def errors(ref, actual):
    costs = list(range(len(actual) + 1))
    for i, a in enumerate(ref, 1):
        row = [i]
        for j, b in enumerate(actual, 1):
            row.append(min(row[-1] + 1, costs[j] + 1, costs[j - 1] + (a != b)))
        costs = row
    return costs[-1]


def write_clip(path, samples, noise=0):
    rand = random.Random(27)
    data = array.array(
        "h", (max(-32768, min(32767, round(x + rand.gauss(0, noise)))) for x in samples)
    )
    with wave.open(str(path), "wb") as f:
        f.setparams((1, 2, 16000, 0, "NONE", "not compressed"))
        f.writeframes(data.tobytes())


def clips(directory):
    with tempfile.TemporaryDirectory(dir=directory) as tmp:
        for speaker in VOICES:
            for case, (sentence, keys) in CASES.items():
                base = f"{speaker}-{case}"
                aiff = Path(tmp) / (base + ".aiff")
                wav = directory / (base + "-clean.wav")
                subprocess.run(
                    ["say", "-v", speaker, "-r", "170", "-o", aiff, sentence],
                    check=True,
                )
                subprocess.run(
                    [
                        "afconvert",
                        aiff,
                        "-f",
                        "WAVE",
                        "-d",
                        "LEI16@16000",
                        "-c",
                        "1",
                        wav,
                    ],
                    check=True,
                )
                with wave.open(str(wav)) as f:
                    samples = array.array("h", f.readframes(f.getnframes()))
                rms = math.sqrt(sum(x * x for x in samples) / len(samples))
                assert rms > 0, "empty TTS output"
                write_clip(
                    directory / (base + "-noise.wav"), samples, rms / 10 ** (12 / 20)
                )
                for mode in ["clean", "noise"]:
                    yield dict(
                        file=f"{base}-{mode}.wav",
                        speaker=speaker,
                        case=case,
                        condition=mode,
                        reference=sentence,
                        keys=keys,
                    )
    for name, noise in [("silence", 0), ("noise-only", 350)]:
        write_clip(directory / f"{name}.wav", [0] * 48000, noise)
        yield dict(
            file=f"{name}.wav", case=name, condition="control", reference="", keys=""
        )


def decode(cli, model, path, item, prompt):
    start = time.monotonic()
    out = subprocess.run(
        [
            cli,
            "-m",
            model,
            "-t",
            "3",
            "-bs",
            "1",
            "-sns",
            "-np",
            *(["--prompt", prompt] if prompt else []),
            "-f",
            path / item["file"],
        ],
        text=True,
        capture_output=True,
        check=True,
    )
    elapsed = time.monotonic() - start
    transcript = " ".join(re.sub(r"\[[0-9:. ]+-->[0-9:. ]+\]", "", out.stdout).split())
    actual = tokens(transcript)
    ref = tokens(item["reference"])
    remaining = iter(actual)
    keys_ok = (
        all(word in remaining for word in item["keys"].split()) if ref else not actual
    )
    return dict(
        **item,
        prompt=prompt,
        transcript=transcript,
        seconds=round(elapsed, 3),
        errors=errors(ref, actual),
        words=len(ref),
        keys_ok=keys_ok,
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--cli", type=Path)
    parser.add_argument("--models", type=Path, nargs="+")
    parser.add_argument("--prompt", default="")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    manifest = args.output / "manifest.json"
    if not manifest.exists():
        manifest.write_text(json.dumps(list(clips(args.output)), indent=2))
    if not args.models:
        return
    if not args.cli:
        parser.error("--cli required for decoding")
    for model in args.models:
        rows = []
        for clip in json.loads(manifest.read_text()):
            row = decode(args.cli, model, args.output, clip, args.prompt)
            rows.append(row)
            print(
                model.stem,
                row["file"],
                row["seconds"],
                row["keys_ok"],
                row["transcript"],
                flush=True,
            )
        suffix = "-prompted" if args.prompt else ""
        (args.output / f"{model.stem}{suffix}.json").write_text(
            json.dumps(rows, indent=2)
        )
        for condition in ("clean", "noise", "control", "speech"):
            subset = [
                r
                for r in rows
                if r["condition"] == condition or (condition == "speech" and r["words"])
            ]
            word_count = sum(r["words"] for r in subset)
            wer = sum(r["errors"] for r in subset) / word_count if word_count else None
            print(
                condition,
                sum(r["keys_ok"] for r in subset),
                "/",
                len(subset),
                "exact",
                sum(r["errors"] == 0 for r in subset),
                "WER",
                wer,
                "median s",
                statistics.median(r["seconds"] for r in subset),
                flush=True,
            )


if __name__ == "__main__":
    main()
