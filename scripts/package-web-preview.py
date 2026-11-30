"""Publish the preview shell, WASM, bindings and fonts as one immutable build."""
import gzip
import hashlib
from pathlib import Path
import shutil
import sys

root = Path(__file__).resolve().parents[1]
source = root / "apps/web/www"
public = root / "website/public/stories"

kense_mode = len(sys.argv) == 3 and sys.argv[1] == "--kense"
pkg_dir = Path(sys.argv[2]).resolve() if kense_mode else (source / "pkg")
wasm = pkg_dir / "kui_web_bg.wasm"

# A static host without content negotiation can still serve precompressed bytes.
with wasm.open("rb") as binary, Path(str(wasm) + ".gz").open("wb") as output:
    with gzip.GzipFile(filename="", fileobj=output, mode="wb", compresslevel=6, mtime=0) as compressed:
        shutil.copyfileobj(binary, compressed)

shell_files = [source / name for name in ("index.html", "preview.js", "fonts/KUIInputSans.ttf")]
pkg_files = sorted(
    path for path in pkg_dir.rglob("*") if path.is_file() and not path.name.endswith(".d.ts")
)

entries: list[tuple[str, Path]] = [(p.relative_to(source).as_posix(), p) for p in shell_files]
entries += [(f"pkg/{p.relative_to(pkg_dir).as_posix()}", p) for p in pkg_files]
entries.sort(key=lambda item: item[0])

digest = hashlib.sha256()
for rel, path in entries:
    digest.update(rel.encode() + b"\0")
    digest.update(hashlib.sha256(path.read_bytes()).digest())
revision = digest.hexdigest()[:20]

channel = "kense" if kense_mode else "v"
bundle = public / channel / revision
bundle.parent.mkdir(parents=True, exist_ok=True)
for rel, path in entries:
    target = bundle / rel
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(path, target)

if kense_mode:
    (public / "kense-revision.txt").write_text(revision + "\n")
else:
    # Keep /stories/ usable as a standalone gallery, with the same versioned imports.
    html = (source / "index.html").read_text()
    html = html.replace('src="./preview.js"', f'src="./v/{revision}/preview.js"')
    html = html.replace('href="./preview.js"', f'href="./v/{revision}/preview.js"')
    html = html.replace('href="./pkg/', f'href="./v/{revision}/pkg/')
    (public / "index.html").write_text(html)
    for path in (
        source / "fonts/KUIStorySans-OFL.txt",
        source / "fonts/NotoSans-LICENSE",
        root / "apps/story/assets/Inter-LICENSE",
        root / "apps/story/assets/FiraCode-LICENSE",
    ):
        shutil.copyfile(path, public / path.name)
    (public / "revision.txt").write_text(revision + "\n")
    for name in ("pkg", "fonts", "preview.js"):
        old = public / name
        if old.is_dir():
            shutil.rmtree(old)
        elif old.is_file():
            old.unlink()

# Do not ship duplicate WASM binaries from earlier local builds.
for old in bundle.parent.iterdir():
    if (
        old != bundle
        and old.is_dir()
        and len(old.name) == 20
        and all(c in "0123456789abcdef" for c in old.name)
    ):
        shutil.rmtree(old)
