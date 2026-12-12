"""Run the deterministic AI regression suite from the repository root with Luau CLI."""
import argparse
import re
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--luau", default="luau")
args = parser.parse_args()
test = Path("tests/Duelist.luau").read_text(encoding="utf-8")
expanded = re.sub(
    r"^-- MODULE ([A-Za-z0-9_./]+)$",
    lambda m: (Path("src") / m[1]).read_text(encoding="utf-8-sig"),
    test,
    flags=re.MULTILINE,
)
with tempfile.TemporaryDirectory() as tmp:
    path = Path(tmp) / "duelist.luau"
    path.write_text(expanded, encoding="utf-8")
    subprocess.run([args.luau, str(path)], check=True)
