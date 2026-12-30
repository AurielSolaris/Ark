#!/usr/bin/env python3
"""Build the Ark landing page and render the repository documentation."""

import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile


SITE = Path(__file__).resolve().parent


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("-o", "--output", type=Path, default=SITE / "dist")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="ark-site-") as directory:
        staging = Path(directory)
        for name in ("main.rsc", "docs-layout.html", "runescript.web.json"):
            shutil.copy2(SITE / name, staging / name)
        shutil.copytree(SITE / "public", staging / "public")
        shutil.copytree(SITE.parent / "docs", staging / "content" / "docs")
        return subprocess.run(
            ["runescript", "build", "--target", "web", "-o", str(args.output.resolve()), str(staging)],
            check=False,
        ).returncode


if __name__ == "__main__":
    raise SystemExit(main())
