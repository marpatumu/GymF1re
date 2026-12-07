"""Verify the unsigned GymF1re IPA layout, binary architecture, Info.plist, and bundled 26 videos."""
import hashlib
import json
import plistlib
import struct
import sys
import zipfile
from pathlib import Path


def verify(ipa_path: Path) -> None:
    assert ipa_path.exists(), f"IPA not found: {ipa_path}"
    with zipfile.ZipFile(ipa_path) as zf:
        names = set(zf.namelist())
        prefix = "Payload/GymF1re.app/"
        info_name = prefix + "Info.plist"
        assert info_name in names, f"Missing {info_name}"
        info = plistlib.loads(zf.read(info_name))
        assert info.get("CFBundleIdentifier") == "com.gymf1re.app", f"Unexpected bundle ID: {info.get('CFBundleIdentifier')}"
        assert info.get("CFBundleDisplayName") == "GymF1re", f"Unexpected display name: {info.get('CFBundleDisplayName')}"
        assert info.get("CFBundleShortVersionString") == "1.0.0", f"Unexpected version: {info.get('CFBundleShortVersionString')}"
        assert info.get("DTPlatformName") == "iphoneos", f"Unexpected platform: {info.get('DTPlatformName')}"

        exe_name = prefix + info["CFBundleExecutable"]
        assert exe_name in names, f"Missing executable {exe_name}"
        exe = zf.read(exe_name)
        magic, cputype = struct.unpack("<II", exe[:8])
        assert magic == 0xFEEDFACF and cputype == 0x0100000C, f"Not arm64 Mach-O: magic={hex(magic)} cpu={hex(cputype)}"

        # Ensure no paid/incompatible extensions bundled
        assert not any(".appex/" in n for n in names), "Unexpected app extension in IPA"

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
        print(f"Verified {len(videos)} offline action videos ({total_bytes} bytes) and 26 posters inside IPA.")


if __name__ == "__main__":
    assert len(sys.argv) == 2, "Usage: verify_ipa.py <path-to-ipa>"
    verify(Path(sys.argv[1]))
