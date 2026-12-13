"""Verify the unsigned GymF1re IPA layout, arm64 binaries, Dynamic Island Live Activity extension, and 26 offline videos."""
import hashlib
import json
import plistlib
import struct
import sys
import zipfile
from pathlib import Path


def assert_arm64(exe: bytes, label: str) -> None:
    magic, cputype = struct.unpack("<II", exe[:8])
    assert magic == 0xFEEDFACF and cputype == 0x0100000C, (
        f"{label} is not arm64 Mach-O: magic={hex(magic)} cpu={hex(cputype)}"
    )


def verify(ipa_path: Path) -> None:
    assert ipa_path.exists(), f"IPA not found: {ipa_path}"
    with zipfile.ZipFile(ipa_path) as zf:
        names = set(zf.namelist())
        prefix = "Payload/GymF1re.app/"
        info_name = prefix + "Info.plist"
        assert info_name in names, f"Missing {info_name}"
        info = plistlib.loads(zf.read(info_name))
        assert info.get("CFBundleIdentifier") == "com.gymf1re.app", f"Unexpected bundle ID: {info.get('CFBundleIdentifier')}"
        assert info.get("CFBundleDisplayName") == "训记FIRE", f"Unexpected display name: {info.get('CFBundleDisplayName')}"
        assert info.get("CFBundleShortVersionString") == "1.4.1", f"Unexpected version: {info.get('CFBundleShortVersionString')}"
        icon = info.get("CFBundleIcons", {}).get("CFBundlePrimaryIcon", {})
        assert icon.get("CFBundleIconName") == "AppIcon", "Missing primary AppIcon"
        assert prefix + "Assets.car" in names, "Missing compiled assets"
        assert info.get("UILaunchStoryboardName") == "LaunchScreen", "Missing launch screen reference"
        assert any(name.startswith(prefix + "LaunchScreen.storyboardc/") and name.endswith(".nib") for name in names), "Missing compiled launch screen"
        assert info.get("DTPlatformName") == "iphoneos", f"Unexpected platform: {info.get('DTPlatformName')}"
        assert info.get("NSSupportsLiveActivities") is True, "Missing NSSupportsLiveActivities=true in main Info.plist"

        exe_name = prefix + info["CFBundleExecutable"]
        assert exe_name in names, f"Missing executable {exe_name}"
        assert_arm64(zf.read(exe_name), "GymF1re")

        # Verify ONLY the expected Live Activity widget extension is embedded
        expected_ext = prefix + "PlugIns/GymF1reWidgets.appex/"
        appex_dirs = {n.split(".appex/")[0] + ".appex/" for n in names if ".appex/" in n}
        assert appex_dirs == {expected_ext}, f"Unexpected app extensions: {appex_dirs}"

        ext_info_name = expected_ext + "Info.plist"
        assert ext_info_name in names, f"Missing {ext_info_name}"
        ext_info = plistlib.loads(zf.read(ext_info_name))
        assert ext_info.get("CFBundleDisplayName") == "训记FIRE 灵动岛", "Unexpected Live Activity name"
        assert ext_info.get("CFBundleIdentifier") == "com.gymf1re.app.widgets", (
            f"Unexpected extension bundle ID: {ext_info.get('CFBundleIdentifier')}"
        )
        assert ext_info.get("CFBundleShortVersionString") == info["CFBundleShortVersionString"], (
            f"Extension version mismatch: {ext_info.get('CFBundleShortVersionString')}"
        )
        assert ext_info.get("NSSupportsLiveActivities") is True, "Missing NSSupportsLiveActivities=true in extension Info.plist"
        ext_point = ext_info.get("NSExtension", {}).get("NSExtensionPointIdentifier")
        assert ext_point == "com.apple.widgetkit-extension", f"Unexpected NSExtensionPointIdentifier: {ext_point}"

        ext_exe_name = expected_ext + ext_info["CFBundleExecutable"]
        assert ext_exe_name in names, f"Missing extension executable {ext_exe_name}"
        assert_arm64(zf.read(ext_exe_name), "GymF1reWidgets")

        for style in ("Iron", "Rush", "Summit", "Tide"):
            data = zf.read(prefix + f"Share{style}.jpg")
            assert data.startswith(b"\xff\xd8") and data.endswith(b"\xff\xd9") and len(data) > 10000, style
        print("Verified 4 offline share backgrounds.")

        catalog = json.loads(zf.read(prefix + "ExerciseVideoCatalog.json").decode("utf-8"))
        videos = catalog["videos"]
        assert len(videos) == 26, f"Expected 26 videos in IPA, got {len(videos)}"
        total_bytes = 0
        for item in videos:
            sha = item["sha256"]
            mp4_bytes = zf.read(prefix + f"{sha}.mp4")
            jpg_bytes = zf.read(prefix + f"{sha}.jpg")
            assert hashlib.sha256(mp4_bytes).hexdigest() == sha, f"Corrupt video {item['exerciseID']}"
            assert len(jpg_bytes) > 1024, f"Corrupt poster {item['exerciseID']}"
            total_bytes += len(mp4_bytes)

        print(f"Verified GymF1re IPA: {info['CFBundleDisplayName']} {info['CFBundleShortVersionString']} ({info['CFBundleIdentifier']}), arm64 iPhoneOS.")
        print(f"Verified Dynamic Island Live Activity extension: {ext_info['CFBundleIdentifier']} ({ext_point}), arm64.")
        print(f"Verified {len(videos)} offline action videos ({total_bytes} bytes) and 26 posters inside IPA.")


if __name__ == "__main__":
    assert len(sys.argv) == 2, "Usage: verify_ipa.py <path-to-ipa>"
    verify(Path(sys.argv[1]))
