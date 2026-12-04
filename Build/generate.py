"""Generate an Xcode project for a baseline or capability-enabled personal build."""
import argparse
from pathlib import Path
import subprocess

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument("--enhanced", action="store_true")
args = parser.parse_args()
icon = root / "App/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
if not icon.exists():
    subprocess.run(["swift", str(root / "Build/icon.swift"), str(icon)], cwd=root, check=True)
spec = (root / "project.yml").read_text()
if args.enhanced:
    spec = spec.replace("        INFOPLIST_FILE: Build/App.plist", """
        INFOPLIST_FILE: Build/App.plist
        CODE_SIGN_ENTITLEMENTS: Build/Health.entitlements
        SWIFT_ACTIVE_COMPILATION_CONDITIONS: "$(inherited) HEALTHKIT WORKOUT_LIVE" """.rstrip())
    spec = spec.replace("      - sdk: libsqlite3.tbd", """      - sdk: libsqlite3.tbd
      - target: WorkoutLive
        embed: true""")
path = root / ".project-generated.yml"
path.write_text(spec)
try:
    subprocess.run(["xcodegen", "generate", "--spec", str(path)], cwd=root, check=True)
finally:
    path.unlink(missing_ok=True)
