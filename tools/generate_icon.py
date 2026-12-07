"""Generate the GymF1re 1024x1024 AppIcon and Assets.xcassets metadata."""
import json
import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

root = Path(__file__).resolve().parents[1]
assets = root / "Resources/Assets.xcassets"
iconset = assets / "AppIcon.appiconset"
accent = assets / "AccentColor.colorset"
iconset.mkdir(parents=True, exist_ok=True)
accent.mkdir(parents=True, exist_ok=True)


def generate_app_icon(size: int = 1024) -> Image.Image:
    # 1. Deep obsidian backdrop with warm volcanic ember radial aura
    img = Image.new("RGBA", (size, size), (8, 9, 13, 255))
    px = img.load()
    cx, cy = size * 0.50, size * 0.56
    max_r = size * 0.72
    for y in range(size):
        dy = y - cy
        for x in range(size):
            dx = x - cx
            d = math.hypot(dx, dy) / max_r
            glow = max(0.0, 1.0 - d * d)
            glow = glow ** 2.3
            # Top-left cool titanium specular sheen
            d_top = math.hypot(x - size * 0.28, y - size * 0.18) / (size * 0.65)
            sheen = max(0.0, 1.0 - d_top * d_top) ** 2.6
            r = int(min(255, 9 + glow * 88 + sheen * 22))
            g = int(min(255, 10 + glow * 26 + sheen * 24))
            b = int(min(255, 14 + glow * 10 + sheen * 32))
            px[x, y] = (r, g, b, 255)

    # 2. Subtle frosted glass inner ring
    ring_layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    rd = ImageDraw.Draw(ring_layer)
    margin = int(size * 0.115)
    rd.rounded_rectangle(
        [margin, margin, size - margin, size - margin],
        radius=int(size * 0.22),
        outline=(255, 255, 255, 38),
        width=int(size * 0.006),
        fill=(255, 255, 255, 10),
    )
    img = Image.alpha_composite(img, ring_layer)

    # 3. Sculpted geometric Ember Flame + "1" Lightning Monogram (supersampled 2x)
    s = size * 2
    mark = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    md = ImageDraw.Draw(mark)

    # Dynamic outer flame silhouette (crisp athletic polygon)
    flame_poly = [
        (0.50 * s, 0.16 * s),
        (0.67 * s, 0.36 * s),
        (0.75 * s, 0.54 * s),
        (0.71 * s, 0.72 * s),
        (0.58 * s, 0.83 * s),
        (0.42 * s, 0.83 * s),
        (0.29 * s, 0.72 * s),
        (0.25 * s, 0.54 * s),
        (0.35 * s, 0.35 * s),
        (0.42 * s, 0.43 * s),
        (0.46 * s, 0.27 * s),
    ]

    # Create molten ember gradient mask
    grad = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    gp = grad.load()
    for y in range(s):
        t = min(1.0, max(0.0, (y - 0.16 * s) / (0.68 * s)))
        # Top hot gold-amber (#FFB347) -> mid molten orange (#FF5A1F) -> base deep crimson ember (#D9260B)
        if t < 0.5:
            u = t * 2.0
            r = int(255)
            g = int(178 + (90 - 178) * u)
            b = int(68 + (31 - 68) * u)
        else:
            u = (t - 0.5) * 2.0
            r = int(255 + (214 - 255) * u)
            g = int(90 + (34 - 90) * u)
            b = int(31 + (12 - 31) * u)
        for x in range(s):
            gp[x, y] = (r, g, b, 255)

    mask = Image.new("L", (s, s), 0)
    mask_d = ImageDraw.Draw(mask)
    mask_d.polygon(flame_poly, fill=255)
    # Smooth corner rounding via slight blur + threshold
    mask = mask.filter(ImageFilter.GaussianBlur(radius=18))
    mask = mask.point(lambda v: 255 if v > 120 else 0)
    mask = mask.filter(ImageFilter.GaussianBlur(radius=4))

    # Cutout sharp inner kinetic "1" / lightning core inside the flame
    cut = Image.new("L", (s, s), 0)
    cut_d = ImageDraw.Draw(cut)
    bolt = [
        (0.55 * s, 0.37 * s),
        (0.41 * s, 0.56 * s),
        (0.50 * s, 0.56 * s),
        (0.45 * s, 0.74 * s),
        (0.60 * s, 0.53 * s),
        (0.51 * s, 0.53 * s),
    ]
    cut_d.polygon(bolt, fill=255)
    cut = cut.filter(ImageFilter.GaussianBlur(radius=2))

    # Apply cutout to mask
    final_mask = Image.new("L", (s, s), 0)
    mp, cp, fp = mask.load(), cut.load(), final_mask.load()
    for y in range(s):
        for x in range(s):
            fp[x, y] = max(0, mp[x, y] - cp[x, y])

    mark.paste(grad, (0, 0), final_mask)

    # Ambient bloom behind flame
    bloom = mark.resize((size, size), Image.Resampling.LANCZOS).filter(ImageFilter.GaussianBlur(radius=38))
    bloom_px = bloom.load()
    for y in range(size):
        for x in range(size):
            r, g, b, a = bloom_px[x, y]
            bloom_px[x, y] = (r, g, b, int(a * 0.45))

    mark_small = mark.resize((size, size), Image.Resampling.LANCZOS)
    img = Image.alpha_composite(img, bloom)
    img = Image.alpha_composite(img, mark_small)

    # Crisp glass top-half specular reflection arc
    spec = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    sd = ImageDraw.Draw(spec)
    sd.ellipse([-int(size * 0.15), -int(size * 0.52), int(size * 1.15), int(size * 0.44)], fill=(255, 255, 255, 20))
    spec = spec.filter(ImageFilter.GaussianBlur(radius=16))
    img = Image.alpha_composite(img, spec)

    return img.convert("RGB")


icon = generate_app_icon(1024)
icon.save(iconset / "AppIcon.png", format="PNG", optimize=True)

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

print("Generated GymF1re 1024x1024 AppIcon and Assets.xcassets cleanly.")
