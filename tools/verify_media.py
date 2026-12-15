"""Verify ExerciseCatalog.json, MediaManifest.json (schema v2), bundled posters, and external media packs."""
from __future__ import annotations

import argparse
import hashlib
import json
import struct
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

LEGACY_26_IDS = {
    "chest-smith-flat-press",
    "chest-dumbbell-incline-press",
    "chest-pec-deck-fly",
    "chest-machine-incline-press",
    "chest-dumbbell-flat-press",
    "chest-high-cable-fly",
    "back-pronated-wide-lat-pulldown",
    "back-neutral-close-cable-row",
    "back-straight-arm-pulldown",
    "back-neutral-close-lat-pulldown",
    "back-pronated-cable-row",
    "shoulder-seated-dumbbell-press",
    "shoulder-dumbbell-lateral-raise",
    "shoulder-single-cable-lateral-raise",
    "shoulder-reverse-pec-deck",
    "shoulder-standing-rope-face-pull",
    "triceps-rope-pushdown",
    "triceps-single-cable-kickback",
    "biceps-seated-dumbbell-curl",
    "biceps-standing-rope-hammer-curl",
    "abs-knee-reach-crunch",
    "abs-hammer-crunch",
    "abs-alternating-heel-touch",
    "abs-seated-v-crunch",
    "abs-supine-leg-raise",
    "abs-bicycle-crunch",
}


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def is_sha256(value: str) -> bool:
    return len(value) == 64 and all(c in "0123456789abcdef" for c in value)


def verify_faststart(path: Path) -> None:
    length = path.stat().st_size
    with path.open("rb") as stream:
        found_moov = False
        while stream.tell() < length:
            offset = stream.tell()
            header = stream.read(8)
            assert len(header) == 8, f"Truncated MP4 box: {path}"
            size, kind = struct.unpack(">I4s", header)
            if size == 1:
                extended = stream.read(8)
                assert len(extended) == 8, f"Truncated extended MP4 size: {path}"
                size = int.from_bytes(extended, "big")
            elif size == 0:
                size = length - offset
            assert stream.tell() <= offset + size <= length, f"Invalid MP4 box size: {path}"
            if kind == b"moov":
                found_moov = True
            if kind == b"mdat":
                assert found_moov, f"Expected moov before mdat: {path}"
                return
            stream.seek(offset + size)
    raise ValueError(f"Missing MP4 mdat: {path}")


def verify_catalog(catalog_path: Path | zipfile.Path) -> set[str]:
    assert catalog_path.is_file(), f"Missing {catalog_path}"
    doc = json.loads(catalog_path.read_text(encoding="utf-8"))
    assert doc.get("format") == "gymf1re-exercise-catalog", f"Unexpected catalog format: {doc.get('format')}"
    assert doc.get("schemaVersion") in (1, 2), f"Unexpected catalog schemaVersion: {doc.get('schemaVersion')}"
    exercises = doc.get("exercises", [])
    assert len(exercises) >= 26, f"Expected >=26 exercises, got {len(exercises)}"

    ids: set[str] = set()
    active_ids: set[str] = set()
    muscles = {"胸", "肩", "背", "三头", "二头", "腹", "热身"}
    for ex in exercises:
        eid = ex["id"]
        assert eid not in ids, f"Duplicate exercise ID: {eid}"
        ids.add(eid)
        status = ex.get("status")
        assert status in ("active", "deprecated"), f"Invalid status on {eid}: {status!r}"
        if status == "active":
            active_ids.add(eid)
        assert ex.get("muscle") in muscles, f"Invalid muscle on {eid}"
        assert all(target in muscles for target in ex.get("warmupForMuscles", [])), f"Invalid warmup target on {eid}"
        assert ex.get("difficulty", "intermediate") in ("beginner", "intermediate", "advanced"), f"Invalid difficulty on {eid}"
        assert ex.get("loadMode") in ("external", "bodyweight"), f"Invalid loadMode on {eid}"
        assert isinstance(ex.get("weightStepHalfKg"), int) and ex["weightStepHalfKg"] >= 1, f"Invalid weightStepHalfKg on {eid}"
        contribs = ex.get("volumeContributions", [])
        assert isinstance(contribs, list) and (contribs or ex["muscle"] == "热身"), f"Missing volumeContributions on {eid}"

    missing_legacy = LEGACY_26_IDS - ids
    assert not missing_legacy, f"Missing frozen legacy IDs: {sorted(missing_legacy)}"
    inactive_legacy = LEGACY_26_IDS - active_ids
    assert not inactive_legacy, f"Frozen legacy IDs must remain active: {sorted(inactive_legacy)}"
    return ids


def verify_manifest(manifest_path: Path | zipfile.Path, exercise_ids: set[str] | None = None) -> list[dict]:
    assert manifest_path.is_file(), f"Missing {manifest_path}"
    doc = json.loads(manifest_path.read_text(encoding="utf-8"))
    assert doc.get("format") == "gymf1re-media-manifest", f"Unexpected manifest format: {doc.get('format')}"
    assert doc.get("schemaVersion") == 2, f"Unexpected manifest schemaVersion: {doc.get('schemaVersion')}"
    entries = doc.get("entries", [])
    assert entries, "Empty media manifest"

    seen: set[str] = set()
    for entry in entries:
        eid = entry["exerciseID"]
        assert eid not in seen, f"Duplicate manifest entry: {eid}"
        seen.add(eid)
        assert exercise_ids is None or eid in exercise_ids, f"Manifest references unknown exerciseID: {eid}"
        # Swift MediaManifestEntry requires non-optional Codable metadata fields even on tombstones.
        assert isinstance(entry.get("author"), str), f"Missing or non-string author for {eid}"
        assert isinstance(entry.get("sourceURL"), str), f"Missing or non-string sourceURL for {eid}"
        for numeric_field in ("sourceStart", "sourceEnd"):
            val = entry.get(numeric_field)
            assert isinstance(val, (int, float)) and not isinstance(val, bool), (
                f"Missing or non-numeric {numeric_field} for {eid}: {val!r}"
            )
        for kind in ("video", "poster"):
            asset = entry.get(kind)
            if asset is None:
                continue
            assert isinstance(asset, dict), f"Invalid {kind} object for {eid}"
            assert is_sha256(asset["sha256"]), f"Invalid {kind} SHA-256 for {eid}"
            assert type(asset["byteCount"]) is int and asset["byteCount"] > 0, f"Invalid {kind} byteCount for {eid}"
            rel = asset["path"]
            assert rel and not rel.startswith("/") and ".." not in rel and "\\" not in rel and ":" not in rel, f"Unsafe path: {rel}"
    return entries


def verify_bundled_posters(entries: list[dict], posters_dir: Path | zipfile.Path) -> tuple[int, int]:
    core = set()
    bundled = {}
    for entry in entries:
        eid = entry["exerciseID"]
        poster = entry.get("poster")
        if poster is None:
            continue
        sha = poster["sha256"]
        path = posters_dir / f"{sha}.jpg"
        if not path.is_file():
            continue
        data = path.read_bytes()
        assert hashlib.sha256(data).hexdigest() == sha, f"Poster SHA mismatch for {eid}"
        assert len(data) == poster["byteCount"], f"Poster size mismatch for {eid}"
        bundled[sha] = len(data)
        if eid in LEGACY_26_IDS:
            core.add(eid)
    assert core == LEGACY_26_IDS, f"Missing bundled core posters: {sorted(LEGACY_26_IDS - core)}"
    assert len(bundled) >= 26, "Expected at least 26 bundled posters"
    return len(bundled), sum(bundled.values())


def verify_client() -> None:
    catalog_path = ROOT / "Sources" / "Core" / "Resources" / "ExerciseCatalog.json"
    manifest_path = ROOT / "Resources" / "Media" / "MediaManifest.json"
    posters_dir = ROOT / "Resources" / "Media" / "Posters"

    # Guarantee no MP4 files remain in Resources/
    stray_mp4s = [path for path in (ROOT / "Resources").rglob("*") if path.suffix.lower() == ".mp4"]
    assert not stray_mp4s, f"Slim repo must not contain MP4 files under Resources/: {stray_mp4s}"

    ex_ids = verify_catalog(catalog_path)
    entries = verify_manifest(manifest_path, ex_ids)

    poster_count, poster_bytes = verify_bundled_posters(entries, posters_dir)

    print(
        f"Verified slim client media setup: {len(ex_ids)} exercises, {len(entries)} manifest entries, "
        f"{poster_count} bundled posters ({poster_bytes} bytes), 0 bundled MP4s."
    )


def verify_pack(pack_dir: Path) -> None:
    catalog = pack_dir / "ExerciseCatalog.json"
    ex_ids = verify_catalog(catalog) if catalog.exists() else None
    entries = verify_manifest(pack_dir / "MediaManifest.json", ex_ids)

    v_bytes = 0
    p_bytes = 0
    v_count = 0
    p_count = 0
    for entry in entries:
        if entry.get("video"):
            v = entry["video"]
            vp = pack_dir / v["path"]
            assert vp.is_file(), f"Missing pack video: {vp}"
            assert vp.stat().st_size == v["byteCount"], f"Video size mismatch: {entry['exerciseID']}"
            assert sha256_file(vp) == v["sha256"], f"Video SHA mismatch: {entry['exerciseID']}"
            verify_faststart(vp)
            v_bytes += v["byteCount"]
            v_count += 1
        if entry.get("poster"):
            p = entry["poster"]
            pp = pack_dir / p["path"]
            assert pp.is_file(), f"Missing pack poster: {pp}"
            assert pp.stat().st_size == p["byteCount"], f"Poster size mismatch: {entry['exerciseID']}"
            assert sha256_file(pp) == p["sha256"], f"Poster SHA mismatch: {entry['exerciseID']}"
            p_bytes += p["byteCount"]
            p_count += 1

    print(
        f"Verified external media pack at {pack_dir}: "
        f"{len(entries)} entries, {v_count} videos ({v_bytes} bytes), {p_count} posters ({p_bytes} bytes)."
    )


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--mode", choices=("client", "pack"), default="client")
    parser.add_argument("pack_dir", nargs="?")
    args = parser.parse_args()
    if args.mode == "pack":
        assert args.pack_dir, "Usage: verify_media.py --mode pack <pack_dir>"
        verify_pack(Path(args.pack_dir))
    else:
        verify_client()


if __name__ == "__main__":
    main()
