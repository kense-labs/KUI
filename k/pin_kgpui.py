"""Validate or update the public kgpui dependency across K entry points."""
import argparse
from pathlib import Path
import re

HERE = Path(__file__).resolve().parent
IMPORT = re.compile(r'^import kgpui from "github\.com/kense-labs/kgpui@([0-9a-f]{40})";$')


def synchronize(root, revision=None):
    declaration = root / "kgpui.import"
    pin = declaration.read_text().strip()
    match = IMPORT.fullmatch(pin)
    if not match or (revision is not None and not re.fullmatch("[0-9a-f]{40}", revision)):
        raise ValueError("Expected a full lowercase commit SHA for kense-labs/kgpui")
    entries = []
    for path in sorted(root.rglob("*.k")):
        source = path.read_text()
        imports = [line.strip() for line in source.splitlines()
                   if re.match(r"\s*import\s+kgpui\s+from\s+", line)]
        if not imports:
            continue
        if imports != [pin]:
            raise ValueError(f"{path} disagrees with {declaration}")
        entries.append(path)
    if not entries:
        raise ValueError("No kgpui entry points found")
    if revision and revision != match[1]:
        for path in [*entries, root / "README.md", declaration]:
            path.write_text(path.read_text().replace(match[1], revision))
    return len(entries)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("revision", nargs="?", help="omit to check without writing")
    args = parser.parse_args()
    print(synchronize(HERE, args.revision), "kgpui imports synchronized")
