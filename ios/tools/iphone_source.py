#!/usr/bin/env python3
"""Gets an iPhone build ready to post: takes the fanart.tv key out, names the file after its version, and writes
apps.json, the list that SideStore, AltStore and Re:Play itself read to find updates.

  python3 iphone_source.py RePlay.ipa release-notes.md RePlay.entitlements out/ [old apps.json]
"""
import datetime
import hashlib
import json
import os
import plistlib
import sys
import zipfile

HOME = "https://github.com/LowkSyno/replay-releases/releases/download/iphone/"
APP = "com.replay.music"
MAIN = "Payload/RePlay.app/Info.plist"
KEEP = 5


def main(ipa, notes_file, entitlements_file, out, old=None):
    notes = open(notes_file, encoding="utf-8").read().strip()
    if "mochy" not in notes.lower():
        sys.exit("the notes have to credit Mochy Music")
    os.makedirs(out, exist_ok=True)
    privacy = {}
    with zipfile.ZipFile(ipa) as src:
        info = plistlib.loads(src.read(MAIN))
        if info["CFBundleIdentifier"] != APP:
            sys.exit("not Re:Play: " + info["CFBundleIdentifier"])
        version, build = info["CFBundleShortVersionString"], info["CFBundleVersion"]
        name = f"RePlay-{version}-{build}.ipa"
        path = os.path.join(out, name)
        with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as dst:
            for item in src.infolist():
                data = src.read(item)
                if item.filename.endswith(".app/Info.plist") or item.filename.endswith(".appex/Info.plist"):
                    plist = plistlib.loads(data)
                    privacy.update({k: v for k, v in plist.items() if k.endswith("UsageDescription")})
                    # a personal key doesn't belong in a public file; people can still add their own in Settings
                    if plist.get("RPFanartKey"):
                        plist["RPFanartKey"] = ""
                        data = plistlib.dumps(plist, fmt=plistlib.FMT_BINARY)
                dst.writestr(item, data)
    entitlements = sorted(plistlib.load(open(entitlements_file, "rb")))

    before = []
    if old and os.path.exists(old):
        before = json.load(open(old, encoding="utf-8"))["apps"][0]["versions"]
    if any(v["version"] == version and v["buildVersion"] == build for v in before):
        sys.exit(f"Re:Play {version} ({build}) is already out. The version in ios/project.yml needs to go up first.")
    blob = open(path, "rb").read()
    this = {
        "version": version,
        "buildVersion": build,
        "date": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "localizedDescription": notes,
        "downloadURL": HOME + name,
        "size": len(blob),
        "sha256": hashlib.sha256(blob).hexdigest(),
        "minOSVersion": info["MinimumOSVersion"],
    }
    source = {
        "name": "Re:Play",
        "identifier": "com.replay.source",
        "subtitle": "A music app for listening with friends",
        "description": "Re:Play for iPhone. Built on Mochy Music by realidkroo (GPL-3.0): github.com/realidkroo/mochy-music",
        "iconURL": HOME + "icon.png",
        "website": "https://github.com/LowkSyno/replay-releases",
        "apps": [{
            "name": "Re:Play",
            "bundleIdentifier": APP,
            "developerName": "Re:Play, built on Mochy Music",
            "subtitle": "Music with friends",
            "localizedDescription": "A music app for listening with friends. Re:Play is a fork of Mochy Music by realidkroo, "
                                    "free and open source (GPL-3.0): github.com/realidkroo/mochy-music",
            "iconURL": HOME + "icon.png",
            "category": "entertainment",
            "versions": ([this] + before)[:KEEP],
            "appPermissions": {"entitlements": entitlements, "privacy": privacy},
        }],
        "news": [],
    }
    with open(os.path.join(out, "apps.json"), "w", encoding="utf-8") as f:
        json.dump(source, f, ensure_ascii=False, indent=2)
    print(name)


if __name__ == "__main__":
    main(*sys.argv[1:])
