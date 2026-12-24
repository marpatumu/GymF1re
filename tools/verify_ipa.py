"""Verify the slim unsigned GymF1re IPA layout, arm64 binaries, Dynamic Island extension, ExerciseCatalog, MediaManifest, posters, and zero bundled MP4s."""
import argparse
import plistlib
import re
import struct
import sys
import zipfile
from pathlib import Path

if __package__:
    from .verify_media import verify_bundled_posters, verify_catalog, verify_manifest
else:
    from verify_media import verify_bundled_posters, verify_catalog, verify_manifest

ROOT = Path(__file__).resolve().parents[1]


def expected_version() -> str:
    gen = (ROOT / "tools" / "generate_project.py").read_text(encoding="utf-8")
    m = re.search(r'^APP_VERSION\s*=\s*"([^"]+)"', gen, re.M)
    assert m, "Could not read APP_VERSION from tools/generate_project.py"
    return m.group(1)


def assert_arm64(exe: bytes, label: str) -> None:
    magic, cputype = struct.unpack("<II", exe[:8])
    assert magic == 0xFEEDFACF and cputype == 0x0100000C, (
        f"{label} is not arm64 Mach-O: magic={hex(magic)} cpu={hex(cputype)}"
    )


def verify(ipa_path: Path, require_media_key: bool = False) -> None:
    assert ipa_path.exists(), f"IPA not found: {ipa_path}"
    want_ver = expected_version()
    ipa_size = ipa_path.stat().st_size

    with zipfile.ZipFile(ipa_path) as zf:
        names = set(zf.namelist())
        prefix = "Payload/GymF1re.app/"
        info_name = prefix + "Info.plist"
        assert info_name in names, f"Missing {info_name}"
        info = plistlib.loads(zf.read(info_name))
        assert info.get("CFBundleIdentifier") == "com.gymf1re.app", f"Unexpected bundle ID: {info.get('CFBundleIdentifier')}"
        assert info.get("CFBundleDisplayName") == "训记FIRE", f"Unexpected display name: {info.get('CFBundleDisplayName')}"
        assert info.get("CFBundleShortVersionString") == want_ver, (
            f"Unexpected version: {info.get('CFBundleShortVersionString')} != {want_ver}"
        )
        icon = info.get("CFBundleIcons", {}).get("CFBundlePrimaryIcon", {})
        assert icon.get("CFBundleIconName") == "AppIcon", "Missing primary AppIcon"
        assert prefix + "Assets.car" in names, "Missing compiled assets"
        assert info.get("UILaunchStoryboardName") == "LaunchScreen", "Missing launch screen reference"
        assert any(name.startswith(prefix + "LaunchScreen.storyboardc/") and name.endswith(".nib") for name in names), "Missing compiled launch screen"
        assert info.get("DTPlatformName") == "iphoneos", f"Unexpected platform: {info.get('DTPlatformName')}"
        assert info.get("NSSupportsLiveActivities") is True, "Missing NSSupportsLiveActivities=true in main Info.plist"
        assert str(info.get("NSPhotoLibraryAddUsageDescription") or "").strip(), "Missing NSPhotoLibraryAddUsageDescription in main Info.plist"

        if require_media_key:
            media_key = str(info.get("GymF1reMediaAccessKey") or "").strip()
            assert media_key.startswith("gf1m_") and len(media_key) >= 32 and "$(" not in media_key, (
                "Missing or invalid build-injected GymF1reMediaAccessKey in Info.plist"
            )
            print(f"Verified injected GymF1reMediaAccessKey (length {len(media_key)}, masked).")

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

        # Verify 10 offline share art PNGs + rest-day D-edition poster + 17 share WOFF fonts (13 original + 4 CJK supplements)
        for art in (
            "titan", "noir", "club", "summit", "atlas", "dusk", "plates",
            "lettering", "lettering-chest", "lettering-back",
        ):
            data = zf.read(prefix + f"{art}.png")
            assert data.startswith(b"\x89PNG\r\n\x1a\n") and len(data) > 100_000, art
        rest_poster = zf.read(prefix + "rest_day_poster.png")
        assert rest_poster.startswith(b"\x89PNG\r\n\x1a\n") and len(rest_poster) > 1_000_000, "rest_day_poster.png"
        for font in (
            "BarlowI", "Bodoni", "BodoniI", "Caveat", "DMi", "Han", "HanB",
            "HanExt", "HanBExt", "InterI", "Mono", "Oswald",
            "Song", "SongB", "SongExt", "SongBExt", "Space",
        ):
            data = zf.read(prefix + f"{font}.woff")
            assert data.startswith(b"wOFF") and len(data) > 5_000, font

        # Verify ZERO MP4s are bundled in the slim IPA
        mp4s = [n for n in names if n.lower().endswith(".mp4")]
        assert not mp4s, f"Slim IPA must not contain MP4 files, found: {mp4s}"

        bundle = zipfile.Path(zf, prefix)
        exercise_ids = verify_catalog(bundle / "ExerciseCatalog.json")
        entries = verify_manifest(bundle / "MediaManifest.json", exercise_ids)
        poster_count, poster_bytes = verify_bundled_posters(entries, bundle)

        # Ensure slim IPA stays lean (< 35 MB even with all 8 verbatim 1440x1920 share PNGs + 78 offline posters)
        assert ipa_size < 35 * 1024 * 1024, f"Slim IPA unexpectedly large: {ipa_size} bytes"

        print(f"Verified slim GymF1re IPA: {info['CFBundleDisplayName']} {info['CFBundleShortVersionString']} ({info['CFBundleIdentifier']}), arm64 iPhoneOS.")
        print(f"Verified IPA size: {ipa_size} bytes ({ipa_size / (1024 * 1024):.2f} MiB), 0 bundled MP4s.")
        print(f"Verified Dynamic Island Live Activity extension: {ext_info['CFBundleIdentifier']} ({ext_point}), arm64.")
        print(f"Verified {len(exercise_ids)} catalog exercises, {len(entries)} manifest entries, and {poster_count} posters ({poster_bytes} bytes).")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Verify slim unsigned GymF1re IPA.")
    parser.add_argument("ipa", type=Path, help="Path to the .ipa file")
    parser.add_argument(
        "--require-media-key",
        action="store_true",
        help="Require non-empty build-injected GymF1reMediaAccessKey in Info.plist",
    )
    args = parser.parse_args()
    verify(args.ipa, require_media_key=args.require_media_key)
