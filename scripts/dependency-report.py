#!/usr/bin/env python3
"""Report Compose build inputs and the license evidence in their Go archives."""

import argparse
import json
from pathlib import Path
import subprocess
import sys


ROOT = Path(__file__).resolve().parents[1]
MODULE = ROOT / "modules/compose"
AUDIT = ROOT / "docs/architecture/dependency-licenses.md"
LICENSE_PREFIXES = ("LICENSE", "LICENCE", "COPYING", "NOTICE", "COPYRIGHT", "UNLICENSE")


def go(*args):
    return subprocess.check_output(["go", "-C", str(MODULE), *args], text=True)


def json_stream(text):
    decoder = json.JSONDecoder()
    index = 0
    while index < len(text):
        if text[index].isspace():
            index += 1
            continue
        value, index = decoder.raw_decode(text, index)
        yield value


def license_files(directory):
    return {
        file for file in directory.iterdir()
        if file.is_file() and file.name.upper().startswith(LICENSE_PREFIXES)
    }


def compiled_modules(*args):
    result = {}
    packages = go("list", "-deps", *args, "-json=Dir,Module,EmbedFiles", "./...")
    for package in json_stream(packages):
        module = package.get("Module", {})
        if not module.get("Version"):
            continue
        selected = module.get("Replace", module)
        directory = Path(package["Dir"])
        source = Path(selected.get("Dir") or module["Dir"])
        key = module["Path"], module["Version"]
        item = result.setdefault(key, {
            "module": key[0],
            "version": key[1],
            "selected_module": selected["Path"],
            "selected_version": selected.get("Version", ""),
            "source": str(source),
            "license_files": set(),
            "embedded_files": set(),
        })
        for parent in [directory, *directory.parents]:
            if not parent.is_relative_to(source):
                break
            item["license_files"].update(str(file.relative_to(source)) for file in license_files(parent))
        item["embedded_files"].update(
            str((directory / file).relative_to(source)) for file in package.get("EmbedFiles", [])
        )
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="fail if a reported module/version has no audit row")
    parser.add_argument("--graph", action="store_true", help="include the full selected graph (may need network)")
    args = parser.parse_args()
    build = compiled_modules()
    tests = compiled_modules("-test")
    audited = set()
    modules = []
    for key, module in sorted((build | tests).items()):
        module["use"] = "helper" if key in build else "test"
        audited.add((module["selected_module"], module["selected_version"]))
        for field in ("license_files", "embedded_files"):
            module[field] = sorted(module[field])
        modules.append(module)
    report = {"toolchain": go("version").strip(), "compiled_modules": modules}
    if args.graph:
        graph = go("list", "-m", "all").splitlines()[1:]
        report["selected_graph"] = graph
        audited.update(tuple(line.split()[-2:]) for line in graph)

    print(json.dumps(report, indent=2))
    if not args.check:
        return 0
    inventory = AUDIT.read_text()
    missing = [
        f"{path} {version}" for path, version in sorted(audited)
        if f"| `{path}` | `{version}` |" not in inventory
    ]
    for module in missing:
        print(f"Missing dependency audit row: {module}", file=sys.stderr)
    return bool(missing)


if __name__ == "__main__":
    sys.exit(main())
