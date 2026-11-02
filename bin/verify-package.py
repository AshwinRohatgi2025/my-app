#!/usr/bin/env python3
"""Check the deployed runtime and launch its offline demo outside the Qt SDK."""
import argparse
import os
from pathlib import Path
import subprocess
import sys

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("package", type=Path)
parser.add_argument("--screenshot", required=True, type=Path)
parser.add_argument("--qt-prefix", required=True, type=Path)
args = parser.parse_args()
package = args.package.resolve()
files = [p for p in package.rglob("*") if p.is_file()]
names = {p.name for p in files}
required = ["qtwebengine_resources.pak", "en-US.pak"]
if sys.platform == "win32":
    required += ["lazycord.exe", "QtWebEngineProcess.exe", "Qt6WebEngineCore.dll", "Qt6Widgets.dll", "qwindows.dll", "vcruntime140.dll", "msvcp140.dll"]
    executable = package / "lazycord.exe"
elif sys.platform == "darwin":
    required += ["QtWebEngineProcess", "QtWebEngineCore", "libqcocoa.dylib"]
    executable = package / "Contents/MacOS/lazycord"
else:
    parser.error("Run this check on the Windows or macOS package's target OS.")
missing = set(required) - names
if missing:
    raise SystemExit("Deployment is incomplete: " + ", ".join(sorted(missing)))
environment = dict(os.environ)
for key in list(environment):
    if key.startswith(("QT_", "QML_", "QML2_", "QTWEBENGINE", "DYLD_")) or key == "QTDIR":
        environment.pop(key)
prefix = args.qt_prefix.resolve()
def outside_sdk(entry):
    try:
        Path(entry).resolve().relative_to(prefix)
        return False
    except ValueError:
        return True
environment["PATH"] = os.pathsep.join(entry for entry in environment.get("PATH", "").split(os.pathsep) if entry and outside_sdk(entry))
environment["QT_FORCE_STDERR_LOGGING"] = "1"
args.screenshot.parent.mkdir(parents=True, exist_ok=True)
# Remove a prior capture so a failed run cannot pass on an old screenshot.
args.screenshot.unlink(missing_ok=True)
try:
    result = subprocess.run([str(executable), "--demo", "--screenshot", str(args.screenshot.resolve())],
                            env=environment, capture_output=True, text=True, errors="replace", timeout=60)
except subprocess.TimeoutExpired as error:
    raise SystemExit("Offline package launch timed out after 60 seconds.") from error
args.screenshot.with_suffix(".log").write_text(result.stdout + "\n" + result.stderr, encoding="utf-8")
print(result.stdout)
print(result.stderr, file=sys.stderr)
if result.returncode or not args.screenshot.is_file() or args.screenshot.stat().st_size < 1024:
    raise SystemExit(f"Offline package launch failed (exit {result.returncode}).")
print(f"Verified deployed package: {package}")
