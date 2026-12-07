"""Verify all 26 offline exercise videos and first-frame posters."""
import hashlib
import json
import sys
from pathlib import Path

root = Path(__file__).resolve().parents[1]
media_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else root / "Resources/Media"

catalog_path = media_dir / "ExerciseVideoCatalog.json"
assert catalog_path.exists(), f"Missing {catalog_path}"
catalog = json.loads(catalog_path.read_text(encoding="utf-8"))
videos = catalog.get("videos", [])
assert len(videos) == 26, f"Expected 26 videos, got {len(videos)}"

total_bytes = 0
for item in videos:
    sha = item["sha256"]
    mp4 = media_dir / f"{sha}.mp4"
    jpg = media_dir / f"{sha}.jpg"
    assert mp4.exists(), f"Missing video {mp4}"
    assert jpg.exists(), f"Missing poster {jpg}"
    data = mp4.read_bytes()
    assert hashlib.sha256(data).hexdigest() == sha, f"SHA-256 mismatch for {item['exerciseID']}"
    assert len(data) == item["byteCount"], f"Size mismatch for {item['exerciseID']}"
    assert jpg.stat().st_size > 1024, f"Poster too small for {item['exerciseID']}"
    total_bytes += len(data)

print(f"Verified GymF1re offline media pack: {len(videos)} videos ({total_bytes} bytes) and 26 posters.")
