"""Build or update a GymF1re media pack from local clips."""
from __future__ import annotations

import argparse
import concurrent.futures
import io
import json
import math
import os
import subprocess
import tempfile
from pathlib import Path

if __package__:
    from .verify_media import sha256_file, verify_catalog, verify_faststart, verify_manifest
else:
    from verify_media import sha256_file, verify_catalog, verify_faststart, verify_manifest


def binary(name: str) -> str:
    if os.name == "nt":
        return str(Path(r"D:\Codex\tools\ffmpeg\bin") / f"{name}.exe")
    return name


def probe(path: Path) -> float:
    result = subprocess.check_output([
        binary("ffprobe"), "-v", "error", "-select_streams", "v:0",
        "-show_entries", "stream=duration:format=duration", "-of", "json", str(path),
    ])
    info = json.loads(result)
    if not info.get("streams"):
        raise ValueError(f"Missing video stream: {path}")
    duration = float(info["streams"][0].get("duration") or info["format"]["duration"])
    if not math.isfinite(duration) or duration <= 0:
        raise ValueError(f"Invalid video duration: {path}")
    return duration


def read_clips(path: Path) -> list[dict]:
    clips = json.loads(path.read_text(encoding="utf-8-sig"))
    if isinstance(clips, dict):
        clips = clips["clips"]
    if not isinstance(clips, list) or not clips:
        raise ValueError("Expected a nonempty JSON array of clips")
    seen = set()
    for clip in clips:
        for field in ("exerciseID", "inputFile", "author", "sourceURL"):
            if not isinstance(clip[field], str) or not clip[field].strip():
                raise ValueError(f"Invalid {field}")
        eid = clip["exerciseID"]
        if eid in seen:
            raise ValueError(f"Duplicate exerciseID: {eid}")
        seen.add(eid)
        source = (path.parent / clip["inputFile"]).resolve(strict=True)
        clip["inputFile"] = source
        duration = probe(source)
        start, end = float(clip["start"]), float(clip["end"])
        if not 0 <= start < end <= duration:
            raise ValueError(f"{eid}: expected 0 <= start < end <= {duration}s")
        if not 0 <= float(clip.get("posterTime", 0)) < end - start:
            raise ValueError(f"{eid}: posterTime must be within the clip")
        clip["start"], clip["end"] = start, end
    return clips


def transcode(clip: dict, video: Path, poster: Path) -> None:
    duration = clip["end"] - clip["start"]
    ffmpeg = [binary("ffmpeg"), "-nostdin", "-v", "error", "-y"]
    subprocess.run(ffmpeg + [
        "-ss", str(clip["start"]), "-i", str(clip["inputFile"]), "-t", str(duration),
        "-map", "0:v:0", "-map", "0:a:0?", "-map_metadata", "-1", "-map_chapters", "-1",
        "-c:v", "libx265", "-tag:v", "hvc1", "-pix_fmt", "yuv420p", "-vf", "scale='min(720,iw)':-2",
        "-crf", "26", "-preset", "medium", "-x265-params", "log-level=error",
        "-c:a", "aac", "-b:a", "96k", "-movflags", "+faststart", str(video),
    ], check=True)
    verify_faststart(video)
    actual_duration = probe(video)
    if abs(actual_duration - duration) > 0.65:
        raise ValueError(f"Unexpected clip duration for {clip['exerciseID']}: {actual_duration:.2f}s vs {duration:.2f}s")

    base_filter = "scale='min(640,iw)':-2"
    filters = base_filter
    if "posterTime" not in clip:
        filters += ",blackframe=amount=0,metadata=mode=select:key=lavfi.blackframe.pblack:value=98:function=less"
    poster_ss = str(float(clip.get("posterTime", min(2.0, duration * 0.25))))
    frame = subprocess.check_output(ffmpeg + [
        "-ss", poster_ss, "-i", str(video), "-vf", filters,
        "-frames:v", "1", "-c:v", "png", "-f", "image2pipe", "pipe:1",
    ])
    if not frame:
        frame = subprocess.check_output(ffmpeg + [
            "-ss", poster_ss, "-i", str(video), "-vf", base_filter,
            "-frames:v", "1", "-c:v", "png", "-f", "image2pipe", "pipe:1",
        ])
    if not frame:
        raise ValueError(f"No clear poster frame for {clip['exerciseID']}; specify posterTime")
    try:
        from PIL import Image
        with Image.open(io.BytesIO(frame)) as image:
            image.convert("RGB").save(poster, quality=85)
    except ImportError:
        subprocess.run(ffmpeg + [
            "-f", "image2pipe", "-vcodec", "png", "-i", "pipe:0",
            "-frames:v", "1", "-q:v", "4", str(poster),
        ], input=frame, check=True)


def install_asset(path: Path, output: Path, folder: str) -> dict:
    sha = sha256_file(path)
    relative = f"{folder}/{sha}{path.suffix}"
    destination = output / relative
    destination.parent.mkdir(parents=True, exist_ok=True)
    size = path.stat().st_size
    path.replace(destination)
    return {"sha256": sha, "byteCount": size, "path": relative}


def build(clips: list[dict], output: Path, workers: int = 1) -> None:
    output.mkdir(parents=True, exist_ok=True)
    catalog = output / "ExerciseCatalog.json"
    ids = verify_catalog(catalog) if catalog.exists() else None
    manifest = output / "MediaManifest.json"
    if manifest.exists():
        verify_manifest(manifest, ids)
        document = json.loads(manifest.read_text(encoding="utf-8"))
    else:
        document = {"format": "gymf1re-media-manifest", "schemaVersion": 2,
                    "contentVersion": 0, "minAppVersion": "1.6.0", "entries": []}
    entries = {item["exerciseID"]: item for item in document["entries"]}
    with tempfile.TemporaryDirectory(dir=output) as temp:
        stage = Path(temp)
        for clip in clips:
            eid = clip["exerciseID"]
            if ids is not None and eid not in ids:
                raise ValueError(f"Unknown exerciseID: {eid}")

        def process_one(idx_clip: tuple[int, dict]) -> tuple[str, dict]:
            idx, clip = idx_clip
            eid = clip["exerciseID"]
            video, poster = stage / f"{idx:03d}.mp4", stage / f"{idx:03d}.jpg"
            transcode(clip, video, poster)
            entry = {
                "exerciseID": eid,
                "video": install_asset(video, output, "v"),
                "poster": install_asset(poster, output, "p"),
                "author": clip["author"], "sourceURL": clip["sourceURL"],
                "sourceStart": clip["start"], "sourceEnd": clip["end"],
            }
            print(f"  [{idx + 1:02d}/{len(clips)}] {eid} -> {entry['video']['byteCount'] // 1024} KB", flush=True)
            return eid, entry

        if workers > 1:
            results: dict[str, dict] = {}
            with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
                for eid, entry in pool.map(process_one, enumerate(clips)):
                    results[eid] = entry
            for clip in clips:
                entries[clip["exerciseID"]] = results[clip["exerciseID"]]
        else:
            for item in enumerate(clips):
                eid, entry = process_one(item)
                entries[eid] = entry

        document["entries"] = list(entries.values())
        document["contentVersion"] += 1
        staged = stage / manifest.name
        staged.write_text(json.dumps(document, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        verify_manifest(staged, ids)
        staged.replace(manifest)
    print(f"Updated {len(clips)} clips; {len(entries)} entries in {manifest}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("list_file", type=Path, help="JSON array or {clips: [...]} with exerciseID, inputFile "
                        "(relative to JSON), start/end in seconds, author, sourceURL, optional posterTime in seconds from clip start")
    parser.add_argument("--output", type=Path, default=Path("GymF1re-Media-v2"), help="pack directory (default: %(default)s)")
    parser.add_argument("--workers", type=int, default=1, help="parallel ffmpeg transcode workers (default: 1)")
    parser.add_argument("--probe-only", action="store_true", help="validate input files and times without writing")
    args = parser.parse_args()
    try:
        clips = read_clips(args.list_file)
        if args.probe_only:
            print(f"Verified {len(clips)} source clips")
        else:
            build(clips, args.output, workers=max(1, args.workers))
    except (AssertionError, ImportError, KeyError, OSError, TypeError, ValueError, subprocess.CalledProcessError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
