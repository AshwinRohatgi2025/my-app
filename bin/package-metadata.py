#!/usr/bin/env python3
"""Place app notices and reproducible build information alongside the runtime."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("destination", type=Path)
parser.add_argument("--arch", required=True)
parser.add_argument("--qmake", default="qmake")
args = parser.parse_args()
root = Path(__file__).resolve().parent.parent
args.destination.mkdir(parents=True, exist_ok=True)
for source in (root / "LICENSE", root / "README.md", root / "packaging/THIRD_PARTY_NOTICES.md"):
    shutil.copy2(source, args.destination / source.name)
qt_version = subprocess.check_output([args.qmake, "-query", "QT_VERSION"], text=True).strip()
qt_prefix = Path(subprocess.check_output([args.qmake, "-query", "QT_INSTALL_PREFIX"], text=True).strip())
version = next(line.split("=", 1)[1].strip() for line in (root / "lazycord.pro").read_text().splitlines() if line.startswith("VERSION ="))
try:
    revision = subprocess.check_output(["git", "-C", str(root), "rev-parse", "HEAD"], text=True, stderr=subprocess.DEVNULL).strip()
except (FileNotFoundError, subprocess.CalledProcessError):
    revision = None
major_minor = ".".join(qt_version.split(".")[:2])
info = {"application": "lazycord", "version": version, "qt_version": qt_version,
        "architecture": args.arch, "source_revision": revision,
        "qt_source": f"https://download.qt.io/archive/qt/{major_minor}/{qt_version}/single/qt-everywhere-src-{qt_version}.tar.xz",
        "signing": "development (not publicly signed or notarized)"}
(args.destination / "BUILD-INFO.json").write_text(json.dumps(info, indent=2) + "\n", encoding="utf-8")
shutil.copytree(root / "packaging/licenses", args.destination / "licenses", dirs_exist_ok=True)
for parent_index, parent in enumerate((qt_prefix, *list(qt_prefix.parents)[:2])):
    for name in ("LICENSES", "Licenses", "licenses"):
        source = parent / name
        if source.is_dir():
            shutil.copytree(source, args.destination / "licenses" / f"sdk-{parent_index}-{name}", dirs_exist_ok=True)
