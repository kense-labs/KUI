"""Compare the K font path to HarfBuzz on the actual Story font files."""
import itertools
import json
from pathlib import Path
import random
import string
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parent / "apps/story/assets"


def compare(program, font, samples):
    path = ASSETS / font
    data = "\n".join(samples) + "\n"
    args = ["hb-shape", path, "--script=latn", "--utf8-clusters", "--cluster-level=1",
            "--no-glyph-names", "--output-format=json"]
    reference = subprocess.check_output(args, input=data, text=True).splitlines()
    trace = subprocess.check_output([program, path], input=data, text=True).splitlines()
    assert len(reference) == len(samples)
    lines = iter(trace)
    for text, row in zip(samples, reference):
        actual = [list(map(int, next(lines).split())) for _ in range(int(next(lines)))]
        expected = [[g[key] for key in ("g", "cl", "ax", "dx", "dy")] for g in json.loads(row)]
        assert actual == expected, (font, text, expected, actual)
    assert next(lines, None) is None
    print(font, len(samples), "HarfBuzz comparisons passed")


def main():
    rng = random.Random(22)
    latin = ["AV -> <= != --> ... 1:2", "office AV To ff fi fl", "Hello World", "Clicks  0", "éÅäÖ"]
    latin.extend("".join(pair) for pair in itertools.product(string.printable[:95], repeat=2))
    latin.extend("".join(rng.choices("abcd0123-=>!<:#/*.@ +", k=16)) for _ in range(2000))
    marks = [base + "".join(accents) for base in "qQxXzZpPrRfF" for depth in range(1, 5)
             for accents in itertools.product("\u0300\u0303\u0304\u0308", repeat=depth)]
    with tempfile.TemporaryDirectory() as tmp:
        program = Path(tmp) / "font_trace"
        subprocess.run(["k", "build", "--debug", "font_trace.k", "-o", program], cwd=HERE, check=True)
        for weight in ("Regular", "Medium", "SemiBold", "Bold"):
            compare(program, f"Latin{weight}.ttf", latin)
        compare(program, "FiraCode-Regular.ttf", marks)


if __name__ == "__main__":
    main()
