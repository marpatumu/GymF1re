"""Refresh catalog metadata without redrawing the original 训记 icon."""
import hashlib
import json
from pathlib import Path

root = Path(__file__).resolve().parents[1]
assets = root / "Resources/Assets.xcassets"
iconset = assets / "AppIcon.appiconset"
accent = assets / "AccentColor.colorset"

source = iconset / "AppIcon.png"
expected = "6999064338c85384b54c807f4f69ab3ac671d8e50a4ca4eb01e2580f294b0990"
if hashlib.sha256(source.read_bytes()).hexdigest() != expected:
    raise ValueError("Expected the original 1024x1024 训记 AppIcon.png")
accent.mkdir(parents=True, exist_ok=True)

(assets / "Contents.json").write_text(
    json.dumps({"info": {"author": "xcode", "version": 1}}, indent=2) + "\n", encoding="utf-8"
)

(iconset / "Contents.json").write_text(
    json.dumps(
        {
            "images": [
                {"filename": "AppIcon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}
            ],
            "info": {"author": "xcode", "version": 1},
        },
        indent=2,
    )
    + "\n",
    encoding="utf-8",
)

(accent / "Contents.json").write_text(
    json.dumps(
        {
            "colors": [
                {
                    "color": {
                        "color-space": "srgb",
                        "components": {"alpha": "1.000", "blue": "0.122", "green": "0.353", "red": "1.000"},
                    },
                    "idiom": "universal",
                }
            ],
            "info": {"author": "xcode", "version": 1},
        },
        indent=2,
    )
    + "\n",
    encoding="utf-8",
)

print("Verified 训记FIRE AppIcon and refreshed catalog metadata.")
