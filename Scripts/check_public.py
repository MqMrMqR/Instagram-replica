#!/usr/bin/env python3
"""Check the source tree and Git index for files and settings outside this demo."""
from pathlib import Path
import os
import plistlib
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
PROJECT = "InstagramLike.xcodeproj/project.pbxproj"
SCHEME = "InstagramLike.xcodeproj/xcshareddata/xcschemes/InstagramLike.xcscheme"
INFO = "InstagramLike/Info.plist"
REQUIRED = {
    PROJECT, SCHEME, INFO, ".gitignore", ".gitattributes", "LICENSE", "README.md", "PULL_REQUEST_TEMPLATE.md",
    "CODE_OF_CONDUCT.md", "CONTRIBUTING.md", "SECURITY.md", "ACCESSIBILITY.md",
    ".github/ISSUE_TEMPLATE/bug.yml", ".github/ISSUE_TEMPLATE/feature.yml",
    ".github/ISSUE_TEMPLATE/accessibility.yml", ".github/ISSUE_TEMPLATE/config.yml",
    "Scripts/profile_bridge.py", "ASSET_SOURCES.md", "Scripts/test.sh", "Scripts/check_public.py", "Scripts/package_ipa.py",
    "Tests/OfflineTests.swift", "Tests/ProfileBridgeTests.py", "Tests/SimulatorTests.swift",
    "InstagramLike/App/LaunchScreen.storyboard",
    "InstagramLike/Media/world.map", "InstagramLike/Media/cities.tsv",
    "InstagramLike/Media/PreviewClip01.mp4", "InstagramLike/Media/PreviewClip02.mp4",
    "InstagramLike/Assets.xcassets/Contents.json", "InstagramLike/App/InstagramLikeApp.swift",
}
SOURCE = re.compile(r"InstagramLike/(App|Screens|Models|Components)/[A-Za-z0-9_]+\.swift")
ASSET = re.compile(r"InstagramLike/Assets\.xcassets/[\w-]+\.(imageset|appiconset|colorset)/"
                   r"(Contents\.json|[\w@.-]+\.(png|jpg|svg))")
PERSONAL = re.compile(
    rb"/Users/" rb"[^/\s]+/|/var/" rb"folders/|/private/" rb"var/|[A-Z0-9._%+-]+@(?![123]x\.png\b)[A-Z0-9.-]+\.[A-Z]{2,}\b"
    rb"|-----BEGIN [A-Z ]*PRIVATE KEY-----|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}"
    rb"|(?:client_secret|access_token|api_key|app_secret|refresh_token)\s*[=:]\s*['\"][^'\"]+",
    re.I,
)
REMOTE = re.compile(rb"\b(?:URLSession\w*|URLRequest|AsyncImage|WKWebView|ASWebAuthenticationSession"
                    rb"|MKLocalSearch|MapKit|CLLocationManager|NWConnection|AuthenticationServices)\b"
                    rb"|https?://(?!example\.com\b)[A-Za-z0-9_-]", re.I)
errors = []


def git(*args):
    return subprocess.check_output(["git", "-C", str(ROOT), *args])


def names(raw):
    return {os.fsdecode(name) for name in raw.split(b"\x00") if name}


def inspect(name, data, source):
    def flag(message):
        errors.append(f"{source} — {name} — {message}")

    previews = {
        "Preview/Demo.webp", "Preview/Home.png", "Preview/Inbox.png", "Preview/Profile.png",
        "Preview/Explore.webp", "Preview/InboxScroll.webp", "Preview/ReelComments.webp",
    }
    if name not in REQUIRED and name not in previews and not (SOURCE.fullmatch(name) or ASSET.fullmatch(name)):
        flag("unexpected file for this demo")
        return
    if len(data) >= 25_000_000:
        flag("large file, review before publishing")
    if name.endswith((".png", ".jpg", ".mp4", ".webp")):
        if any(tag in data for tag in (b"FBMD", b"dc:creator", b"com.apple.quicktime.location", b"/Users/")):
            flag("review media metadata")
        return
    if PERSONAL.search(data):
        flag("possible local path, email or credential")
    if name.startswith("InstagramLike/") and name.endswith((".swift", ".plist", ".storyboard")):
        # The explicit, one-time import is isolated from feed, chat and account storage.
        if name == "InstagramLike/Models/InstagramLogin.swift":
            if re.search(rb"https?://", data):
                flag("do not bundle a bridge URL or remote credentials")
        elif REMOTE.search(data.replace(b"http://www.apple.com/DTDs/PropertyList-1.0.dtd", b"")):
            flag("network service or remote asset loader")
    if name == PROJECT:
        if re.search(rb"DEVELOPMENT_TEAM|PROVISIONING_PROFILE|DevelopmentTeam|CODE_SIGN_IDENTITY|"
                     rb"PBXShellScriptBuildPhase|XCRemoteSwiftPackageReference", data):
            flag("review signing, dependencies or build scripts")
        if data.count(b"PRODUCT_BUNDLE_IDENTIFIER = com.example.InstagramLike;") != 2:
            flag("restore the example bundle identifier before sharing")
        if data.count(b"INFOPLIST_KEY_CFBundleDisplayName = Instagram;") != 2:
            flag("unexpected display name")
    if name == INFO:
        settings = plistlib.loads(data)
        # The staged revision can predate the Files transfer folder.
        if source != "index" or "UIFileSharingEnabled" in settings or "LSSupportsOpeningDocumentsInPlace" in settings:
            if (settings.pop("UIFileSharingEnabled", None) is not True or
                    settings.pop("LSSupportsOpeningDocumentsInPlace", None) is not True):
                flag("review Files transfer settings")
        if settings != {"CFBundleURLTypes": [{"CFBundleURLName": "Instagram-replica local links",
                                            "CFBundleURLSchemes": ["instagramlike"]}]}:
            flag("review application configuration")


def main():
    if (ROOT / ".git").exists():
        indexed = names(git("ls-files", "--cached", "-z"))
        files = indexed | names(git("ls-files", "--others", "--exclude-standard", "-z"))
        for name in sorted(indexed):
            inspect(name, git("show", ":" + name), "index")
        if indexed and REQUIRED - indexed:
            errors.append("Git index is missing required files. Stage the complete source before sharing.")
    else:
        files = {p.relative_to(ROOT).as_posix() for p in ROOT.rglob("*") if p.is_file() or p.is_symlink()}
    for name in sorted(REQUIRED - files):
        errors.append("Missing " + name)
    for name in sorted(files):
        path = ROOT / name
        if path.is_symlink() or not path.is_file() or ROOT not in path.resolve().parents:
            errors.append("Unexpected link or missing file — " + name)
            continue
        inspect(name, path.read_bytes(), "working tree")
    if errors:
        print("\n".join(errors), file=sys.stderr)
        sys.exit(1)
    print(f"PASS  Reviewed {len(files)} files in the public demo.")
    print("This checks the source and index only. Separately review Git history, author identity and media rights.")


if __name__ == "__main__":
    main()
