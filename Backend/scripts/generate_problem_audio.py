"""Build public English practice prompts without accessing the application DB."""

import argparse
import hashlib
from pathlib import Path
from tempfile import NamedTemporaryFile

from gtts import gTTS


def generate(source: Path, output: Path) -> str:
    text = source.read_text(encoding="utf-8").strip()
    if not text:
        raise ValueError(f"Empty prompt: {source.name}")
    name = hashlib.sha256(text.encode("utf-8")).hexdigest() + ".mp3"
    output.mkdir(parents=True, exist_ok=True)
    target = output / name
    if not target.exists():
        with NamedTemporaryFile(dir=output, suffix=".tmp", delete=False) as tmp:
            temp = Path(tmp.name)
        try:
            gTTS(text=text, lang="en", timeout=30).save(str(temp))
            if not temp.stat().st_size:
                raise ValueError("Empty audio")
            temp.chmod(0o644)
            temp.replace(target)
        finally:
            temp.unlink(missing_ok=True)
    return "/problem-audio/" + name


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("prompts", type=Path, nargs="+", help="Public UTF-8 text files sent to gTTS")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    for prompt in args.prompts:
        print(prompt.name, generate(prompt, args.output), sep="\t")
