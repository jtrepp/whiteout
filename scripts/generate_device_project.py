#!/usr/bin/env python3
"""Generate a device project containing the iPhone and Watch apps.

The default project.yml and project-watch.yml, including the Live Activity
extension, remain unchanged for normal and simulator builds.

Examples:
  python3 scripts/generate_device_project.py --team TEAMID --bundle-id com.example.whiteout
  python3 scripts/generate_device_project.py --without-live-activities
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parent.parent


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--without-live-activities", action="store_true",
                        help="leave the WidgetKit Live Activity extension out of this device build")
    parser.add_argument("--team", help="Apple development team for automatic signing")
    parser.add_argument("--bundle-id", help="iPhone bundle identifier; embedded targets use matching suffixes")
    parser.add_argument("--xcodegen", help="path to XcodeGen (default: xcodegen on PATH)")
    args = parser.parse_args()

    converted = subprocess.run(
        ["/usr/bin/ruby", "-ryaml", "-rjson", "-e",
         "puts JSON.generate(YAML.load(File.read(ARGV[0])))", str(ROOT / "project.yml")],
        check=True, capture_output=True, text=True,
    )
    spec = json.loads(converted.stdout)
    targets = spec["targets"]
    app = targets["Whiteout"]
    original = app["settings"]["base"]["PRODUCT_BUNDLE_IDENTIFIER"]

    if not any(d.get("target") == "WhiteoutWatch" for d in app["dependencies"]):
        app["dependencies"].append({"target": "WhiteoutWatch"})

    if args.bundle_id:
        for target in targets.values():
            settings = target.get("settings", {}).get("base", {})
            for key in ("PRODUCT_BUNDLE_IDENTIFIER", "INFOPLIST_KEY_WKCompanionAppBundleIdentifier"):
                value = settings.get(key)
                if value == original or (isinstance(value, str) and value.startswith(original + ".")):
                    settings[key] = args.bundle_id + value[len(original):]
        if "." in args.bundle_id:
            spec["options"]["bundleIdPrefix"] = args.bundle_id.rsplit(".", 1)[0]
        expected = targets["WhiteoutWatch"]["settings"]["base"].get("INFOPLIST_KEY_WKCompanionAppBundleIdentifier")
        if expected != args.bundle_id:
            raise SystemExit("Watch companion bundle identifier does not match the iPhone app")

    if args.team:
        for target in targets.values():
            settings = target.setdefault("settings", {}).setdefault("base", {})
            settings["CODE_SIGN_STYLE"] = "Automatic"
            settings["DEVELOPMENT_TEAM"] = args.team

    if args.without_live_activities:
        targets.pop("WhiteoutWidgets", None)
        for target in targets.values():
            deps = target.get("dependencies", [])
            deps[:] = [d for d in deps if d.get("target") != "WhiteoutWidgets"]
        settings = app["settings"]["base"]
        settings["INFOPLIST_KEY_NSSupportsLiveActivities"] = "NO"
        conditions = settings.get("SWIFT_ACTIVE_COMPILATION_CONDITIONS", "$(inherited)")
        settings["SWIFT_ACTIVE_COMPILATION_CONDITIONS"] = conditions + " WHITEOUT_NO_LIVE_ACTIVITIES"

    schemes = spec.setdefault("schemes", {})
    schemes["Whiteout"] = {
        "build": {"targets": {"Whiteout": "all"}},
        "run": {"config": "Debug"},
    }
    schemes["WhiteoutWatch"] = {
        "build": {"targets": {"WhiteoutWatch": "all"}},
        "run": {"config": "Debug"},
    }

    xcodegen = args.xcodegen or shutil.which("xcodegen")
    if not xcodegen:
        raise SystemExit("XcodeGen was not found; install it or pass --xcodegen")
    fd, name = tempfile.mkstemp(prefix=".project-device-", suffix=".yml", dir=ROOT)
    try:
        with os.fdopen(fd, "w") as f:
            json.dump(spec, f, indent=2)
        subprocess.run([xcodegen, "generate", "--quiet", "--spec", name], check=True, cwd=ROOT)
    finally:
        os.unlink(name)


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as e:
        if e.stderr:
            sys.stderr.write(e.stderr)
        sys.exit(e.returncode or 1)
