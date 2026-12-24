#!/usr/bin/env python3
"""Build an iPhone Release IPA for signing, or check an existing IPA without installing it.

    xcrun python3 Scripts/package_ipa.py build ~/Downloads/Instagram-replica.ipa
    xcrun python3 Scripts/package_ipa.py check ~/Downloads/Instagram-replica.ipa

The checker reads the launch metadata from the packaged app, including the compiled
storyboard entry point. It does not install anything or verify signing identities.
"""

import argparse
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile
from zipfile import ZipFile

PROJECT = Path(__file__).resolve().parents[1] / "InstagramLike.xcodeproj"
BUNDLE_ID = "com.example.InstagramLike"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def check_ipa(path, for_signing=False):
    with ZipFile(path) as package:
        names = set(package.namelist())
        require(len(names) == len(package.infolist()), "Duplicate paths in IPA")
        roots = [name for name in names if name.startswith("Payload/") and
                 name.count("/") == 2 and name.endswith(".app/Info.plist")]
        require(len(roots) == 1, "Expected one iPhone app in Payload")
        root = roots[0][:-len("Info.plist")]

        def read_plist(name):
            info = package.getinfo(root + name)
            require(info.file_size <= 1024 * 1024, "Unusually large property list")
            return plistlib.loads(package.read(info))

        info = read_plist("Info.plist")
        require(info.get("CFBundleIdentifier") == BUNDLE_ID, "Bundle identifier changed")
        require(info.get("CFBundleDisplayName") == "Instagram", "Unexpected home screen name")
        require(info.get("CFBundleURLTypes") == [{"CFBundleURLName": "Instagram-replica local links",
                                                  "CFBundleURLSchemes": ["instagramlike"]}],
                "Unexpected URL scheme")
        if for_signing:
            require(info.get("UIFileSharingEnabled") is True and info.get("LSSupportsOpeningDocumentsInPlace") is True,
                    "Files transfer folder is unavailable")
        require(info.get("CFBundleSupportedPlatforms") == ["iPhoneOS"], "Not an iPhone device build")
        require(1 in info.get("UIDeviceFamily", []), "iPhone device family missing")
        require("UIInterfaceOrientationPortrait" in info.get("UISupportedInterfaceOrientations", []),
                "Portrait orientation is not supported")
        executable = package.getinfo(root + info["CFBundleExecutable"])
        require((executable.external_attr >> 16) & 0o111, "App binary is not executable")
        require(info.get("UILaunchStoryboardName") == "LaunchScreen",
                "Launch storyboard key missing or changed. Keep UILaunchStoryboardName when signing.")
        directory = "LaunchScreen.storyboardc/"
        launch = read_plist(directory + "Info.plist")
        entry = launch.get("UIStoryboardDesignatedEntryPointIdentifier")
        controller = launch.get("UIViewControllerIdentifiersToNibNames", {}).get(entry)
        require(controller and root + directory + controller + ".nib" in names,
                "Launch controller is not in the IPA")
        nibs = [name for name in names if name.startswith(root + directory) and name.endswith(".nib")]
        require(len(nibs) >= 2 and all(package.getinfo(key).file_size for key in nibs),
                "Launch screen resources missing")
        for name in ("Assets.car", "Media/PreviewClip01.mp4", "Media/PreviewClip02.mp4",
                     "Media/world.map", "Media/cities.tsv"):
            require(package.getinfo(root + name).file_size, "Empty resource: " + name)
        if for_signing:
            require(root + "embedded.mobileprovision" not in names, "Unexpected provisioning profile")
            require(not any(name.startswith(root + "_CodeSignature/") for name in names),
                    "Unexpected signature directory")
        require(package.testzip() is None, "Corrupted file in IPA")
        print("PASS", info["CFBundleIdentifier"], "build", info["CFBundleVersion"],
              "iOS", info["MinimumOSVersion"], "LaunchScreen", len(nibs), "NIBs")
        return info


def build(destination):
    require(destination.suffix.lower() == ".ipa", "Choose an .ipa output path")
    destination.parent.mkdir(parents=True, exist_ok=True)
    require(not destination.exists(), "Output already exists, choose another file name")
    with tempfile.TemporaryDirectory(prefix="instagramlike-", dir=destination.parent) as directory:
        stage = Path(directory)
        archive = stage / "InstagramLike.xcarchive"
        subprocess.run([
            "xcodebuild", "-quiet", "-project", str(PROJECT), "-scheme", "InstagramLike",
            "-configuration", "Release", "-destination", "generic/platform=iOS",
            "-derivedDataPath", str(stage / "BuildData"), "-archivePath", str(archive),
            "CODE_SIGNING_ALLOWED=NO", "archive",
        ], check=True)
        app = archive / "Products/Applications/InstagramLike.app"
        subprocess.run(["xcrun", "lipo", str(app / "InstagramLike"), "-verify_arch", "arm64"], check=True)
        (stage / "Payload").mkdir()
        shutil.copytree(app, stage / "Payload/InstagramLike.app", symlinks=True)
        candidate = stage / "candidate.ipa"
        subprocess.run(["ditto", "-c", "-k", "--norsrc", "--keepParent", "Payload",
                        str(candidate)], cwd=stage, check=True)
        check_ipa(candidate, for_signing=True)
        os.link(candidate, destination)
    print("Ready for signing:", destination)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("build", "check"))
    parser.add_argument("file", type=Path)
    args = parser.parse_args()
    try:
        (build if args.action == "build" else check_ipa)(args.file.expanduser().absolute())
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        parser.exit(1, "IPA check failed: " + str(error) + "\n")
