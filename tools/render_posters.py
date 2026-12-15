#!/usr/bin/env python3
"""Generate unified obsidian-black & crimson-ember typography posters for GymF1re.

Matches the Round 1 Nano Banana obsidian-crimson aesthetic:
- Deep matte obsidian (#08090B) vignette with moody diagonal crimson-ember haze
  and subtle dark film grain.
- Bold slanted metallic silver-white Chinese athletic display typography
  (NotoSansSC-VF Black 900) with dark micro-bevel and two-layer crimson rim glow.
- Semantic 1-line / 2-line layout with generous safe margins so neither 16:9 hero
  cards nor 4:3 list thumbnails clip characters.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
CATALOG_PATH = ROOT / "Sources" / "Core" / "Resources" / "ExerciseCatalog.json"
MANIFEST_PATH = ROOT / "Resources" / "Media" / "MediaManifest.json"

WIDTH = 960
HEIGHT = 540
JPEG_QUALITY = 86

# Semantic line breaks for exercises with >= 7 characters (and parenthetical subtitles)
SEMANTIC_LINES: dict[str, tuple[str, ...]] = {
    "史密斯平板卧推": ("史密斯", "平板卧推"),
    "器械坐姿上斜推胸": ("器械坐姿", "上斜推胸"),
    "高位绳索向下夹胸": ("高位绳索", "向下夹胸"),
    "宽距正握高位下拉": ("宽距正握", "高位下拉"),
    "窄距对握坐姿绳索划船": ("窄距对握", "坐姿绳索划船"),
    "窄距对握高位下拉": ("窄距对握", "高位下拉"),
    "正握坐姿绳索划船": ("正握坐姿", "绳索划船"),
    "单侧绳索侧平举": ("单侧绳索", "侧平举"),
    "蝴蝶机反向飞鸟": ("蝴蝶机", "反向飞鸟"),
    "单臂绳索肩伸位臂屈伸": ("单臂绳索", "肩伸位臂屈伸"),
    "站姿绳索锤式弯举": ("站姿绳索", "锤式弯举"),
    "坐姿 V 字卷腹": ("坐姿 V 字卷腹",),
    "史密斯上斜卧推": ("史密斯", "上斜卧推"),
    "双杠臂屈伸（前倾练胸）": ("双杠臂屈伸", "（前倾练胸）"),
    "低位绳索向上夹胸": ("低位绳索", "向上夹胸"),
    "宽距正握引体向上": ("宽距正握", "引体向上"),
    "T 杆胸托划船": ("T 杆胸托划船",),
    "史密斯坐姿推肩": ("史密斯", "坐姿推肩"),
    "龙门架 Y 字侧平举": ("龙门架", "Y 字侧平举"),
    "俯身哑铃反向飞鸟": ("俯身哑铃", "反向飞鸟"),
    "过顶绳索臂屈伸": ("过顶绳索", "臂屈伸"),
    "曲杆杠铃仰卧臂屈伸": ("曲杆杠铃", "仰卧臂屈伸"),
    "对握哑铃仰卧臂屈伸": ("对握哑铃", "仰卧臂屈伸"),
    "坐姿单只哑铃过顶臂屈伸": ("坐姿单只哑铃", "过顶臂屈伸"),
    "龙门架低位直杆弯举": ("龙门架低位", "直杆弯举"),
    "单臂身后绳索弯举": ("单臂身后", "绳索弯举"),
    "弹力带绕肩过顶": ("弹力带", "绕肩过顶"),
    "扶架胸大肌动态拉伸": ("扶架胸大肌", "动态拉伸"),
    "侧卧开书式胸椎旋转": ("侧卧开书式", "胸椎旋转"),
    "弹力带水平推胸激活": ("弹力带水平", "推胸激活"),
    "弹力带水平拉开": ("弹力带", "水平拉开"),
    "猫牛式脊柱灵活": ("猫牛式", "脊柱灵活"),
    "四点跪姿穿针胸椎旋转": ("四点跪姿穿针", "胸椎旋转"),
    "单杠悬挂肩胛下拉": ("单杠悬挂", "肩胛下拉"),
    "弹力带直臂背阔激活": ("弹力带直臂", "背阔激活"),
    "弹力带贴体肩外旋": ("弹力带贴体", "肩外旋"),
    "90° 招财猫肩外旋": ("90° 招财猫", "肩外旋"),
    "靠墙天使（Wall Angels）": ("靠墙天使", "（Wall Angels）"),
    "YTWL 肩胛稳定激活": ("YTWL", "肩胛稳定激活"),
    "轻弹力带面拉激活": ("轻弹力带", "面拉激活"),
    "腕关节多向绕环与屈伸": ("腕关节多向", "绕环与屈伸"),
    "死虫式核心激活": ("死虫式", "核心激活"),
    "鸟狗式核心抗旋激活": ("鸟狗式核心", "抗旋激活"),
}


def find_font_path() -> Path:
    candidates = [
        Path(r"C:\Windows\Fonts\NotoSansSC-VF.ttf"),
        Path(r"C:\Windows\Fonts\msyhbd.ttc"),
        Path(r"C:\Windows\Fonts\simhei.ttf"),
        Path("/System/Library/Fonts/PingFang.ttc"),
    ]
    for p in candidates:
        if p.is_file():
            return p
    raise FileNotFoundError("No supported Bold Chinese font found on this system.")


def load_bold_font(font_path: Path, size: int) -> ImageFont.FreeTypeFont:
    font = ImageFont.truetype(str(font_path), size=size)
    try:
        axes = font.get_variation_axes()
        if axes:
            font.set_variation_by_axes([900])
    except Exception:
        pass
    return font


def build_backdrop(width: int = WIDTH, height: int = HEIGHT, seed: int = 2026) -> Image.Image:
    """Synthesize the exact Round 1 Nano Banana obsidian-black + diagonal crimson-ember backdrop."""
    rng = np.random.default_rng(seed)

    yy, xx = np.mgrid[0:height, 0:width].astype(np.float32)
    nx = (xx / (width - 1)) * 2.0 - 1.0  # -1..1
    ny = (yy / (height - 1)) * 2.0 - 1.0  # -1..1
    aspect = width / float(height)

    # 1. Deep obsidian matte base (#08090B)
    r = np.full((height, width), 8.0, dtype=np.float32)
    g = np.full((height, width), 9.0, dtype=np.float32)
    b = np.full((height, width), 11.0, dtype=np.float32)

    # 2. Broad deep-crimson radial ambiance centered slightly behind typography
    rad2 = (nx * 1.05) ** 2 + (ny * 1.05) ** 2
    ambient = np.exp(-rad2 * 1.75)
    r += ambient * 42.0
    g += ambient * 7.5
    b += ambient * 7.0

    # 3. Diagonal crimson energy slash (SW -> NE at ~32 deg) matching Round 1 poster
    theta = math.radians(-32.0)
    u = nx * math.cos(theta) - (ny / aspect) * math.sin(theta) * aspect * 0.85
    v = nx * math.sin(theta) + ny * math.cos(theta)

    # Primary diagonal smoke ribbon
    slash_main = np.exp(-((v + 0.02) ** 2) / 0.068) * np.exp(-(u ** 2) / 0.65)
    # Secondary upper-right crimson wisp
    slash_ur = np.exp(-((v + 0.14) ** 2) / 0.028) * np.exp(-((u - 0.28) ** 2) / 0.18)
    # Lower-left ember echo
    slash_dl = np.exp(-((v - 0.13) ** 2) / 0.034) * np.exp(-((u + 0.26) ** 2) / 0.20)
    # Subtle horizontal ember flare behind text center
    horiz_flare = np.exp(-((ny) ** 2) / 0.022) * np.exp(-((nx) ** 2) / 0.78)

    # Smooth multi-scale organic nebula modulation (no harsh banding)
    noise_lo = rng.normal(0.0, 1.0, (height // 16, width // 16)).astype(np.float32)
    noise_lo_img = Image.fromarray(((noise_lo - noise_lo.min()) / (np.ptp(noise_lo) + 1e-6) * 255).astype(np.uint8))
    noise_lo_img = noise_lo_img.resize((width, height), Image.Resampling.BICUBIC).filter(ImageFilter.GaussianBlur(18))
    nebula = np.asarray(noise_lo_img, dtype=np.float32) / 255.0  # 0..1

    energy = (slash_main * 0.92 + slash_ur * 0.78 + slash_dl * 0.68) * (0.62 + 0.76 * nebula)
    r += energy * 76.0 + horiz_flare * 28.0
    g += energy * 13.0 + horiz_flare * 5.5
    b += energy * 10.5 + horiz_flare * 4.5

    # 4. Outer obsidian vignette to frame cleanly against dark Liquid Glass UI
    vignette = np.clip(1.0 - 0.42 * np.maximum(0.0, (nx ** 2 + ny ** 2) - 0.45), 0.55, 1.0)
    r *= vignette
    g *= vignette
    b *= vignette

    # 5. Subtle fine dark photographic grain (kills 8-bit gradient banding)
    grain = rng.normal(0.0, 1.15, (height, width, 1)).astype(np.float32)
    rgb = np.stack([r, g, b], axis=-1) + grain
    rgb = np.clip(rgb, 0, 255).astype(np.uint8)
    return Image.fromarray(rgb, mode="RGB")


def split_lines(name: str) -> tuple[str, ...]:
    if name in SEMANTIC_LINES:
        return SEMANTIC_LINES[name]
    if "（" in name and name.endswith("）"):
        idx = name.index("（")
        return (name[:idx], name[idx:])
    if len(name) <= 6:
        return (name,)
    mid = (len(name) + 1) // 2
    return (name[:mid], name[mid:])


def measure_text(draw: ImageDraw.ImageDraw, text: str, font: ImageFont.FreeTypeFont, tracking: float) -> tuple[float, float, float]:
    """Return (total_width, ascent_height, top_offset) with custom letter tracking."""
    if not text:
        return 0.0, 0.0, 0.0
    widths = [draw.textlength(ch, font=font) for ch in text]
    total_w = sum(widths) + tracking * max(0, len(text) - 1)
    bbox = draw.textbbox((0, 0), text, font=font)
    return total_w, float(bbox[3] - bbox[1]), float(bbox[1])


def draw_tracked_text(
    draw: ImageDraw.ImageDraw,
    text: str,
    font: ImageFont.FreeTypeFont,
    center_x: float,
    top_y: float,
    tracking: float,
    fill,
) -> None:
    total_w, _, top_off = measure_text(draw, text, font, tracking)
    x = center_x - total_w / 2.0
    y = top_y - top_off
    for ch in text:
        draw.text((x, y), ch, font=font, fill=fill)
        x += draw.textlength(ch, font=font) + tracking


def render_poster(name: str, backdrop: Image.Image, font_path: Path) -> Image.Image:
    """Render one exercise poster onto a copy of the obsidian-crimson backdrop."""
    # Render text on 2x supersampled canvas for razor-sharp edges & smooth italic shear
    scale = 2
    cw, ch = WIDTH * scale, HEIGHT * scale
    lines = split_lines(name)
    has_subtitle = len(lines) == 2 and lines[1].startswith("（")

    # Safe area: keep within middle ~68% width so 4:3 crop (75% of 16:9 width) never clips
    max_text_w = cw * 0.67
    max_text_h = ch * 0.56

    tmp = ImageDraw.Draw(Image.new("L", (16, 16), 0))

    if len(lines) == 1:
        # Target bold, massive hero typography matching Round 1
        base_size = int(ch * 0.255)
        if len(lines[0]) <= 4:
            base_size = int(ch * 0.285)
        elif len(lines[0]) == 5:
            base_size = int(ch * 0.270)
        size = base_size
        while size > 40:
            font = load_bold_font(font_path, size)
            tracking = size * 0.055
            tw, th, _ = measure_text(tmp, lines[0], font, tracking)
            if tw <= max_text_w and th <= max_text_h:
                break
            size -= 4
        line_specs = [(lines[0], load_bold_font(font_path, size), size * 0.055)]
        line_gap = 0.0
    else:
        # 2-line balanced lockup
        base_size = int(ch * 0.195)
        sub_ratio = 0.68 if has_subtitle else 1.0
        size = base_size
        while size > 36:
            f1 = load_bold_font(font_path, size)
            f2 = load_bold_font(font_path, max(32, int(size * sub_ratio)))
            t1, t2 = size * 0.05, int(size * sub_ratio) * 0.045
            w1, h1, _ = measure_text(tmp, lines[0], f1, t1)
            w2, h2, _ = measure_text(tmp, lines[1], f2, t2)
            gap = size * (0.20 if has_subtitle else 0.18)
            if max(w1, w2) <= max_text_w and (h1 + h2 + gap) <= max_text_h:
                break
            size -= 4
        f1 = load_bold_font(font_path, size)
        f2 = load_bold_font(font_path, max(32, int(size * sub_ratio)))
        line_specs = [
            (lines[0], f1, size * 0.05),
            (lines[1], f2, int(size * sub_ratio) * 0.045),
        ]
        line_gap = size * (0.20 if has_subtitle else 0.18)

    # Measure vertical block to center optically
    heights = [measure_text(tmp, txt, f, tr)[1] for txt, f, tr in line_specs]
    total_h = sum(heights) + line_gap * (len(line_specs) - 1)
    start_y = (ch - total_h) / 2.0

    # Build crisp white text mask
    mask = Image.new("L", (cw, ch), 0)
    mdraw = ImageDraw.Draw(mask)
    cur_y = start_y
    for (txt, f, tr), lh in zip(line_specs, heights):
        draw_tracked_text(mdraw, txt, f, cw / 2.0, cur_y, tr, fill=255)
        cur_y += lh + line_gap

    # Apply subtle athletic forward italic shear (matching Round 1 Nano Banana poster)
    shear = 0.145
    # Inverse affine matrix: x_src = x_dst + shear * (y_dst - ch/2)
    x_shift = -shear * (ch / 2.0)
    mask = mask.transform(
        (cw, ch),
        Image.Transform.AFFINE,
        (1.0, shear, x_shift, 0.0, 1.0, 0.0),
        resample=Image.Resampling.BICUBIC,
    )

    # Trim-centered recenter check so italic shear stays optically centered
    bbox = mask.getbbox()
    if bbox:
        bx0, by0, bx1, by1 = bbox
        dx = int(round((cw / 2.0) - ((bx0 + bx1) / 2.0)))
        dy = int(round((ch / 2.0) - ((by0 + by1) / 2.0)))
        if dx != 0 or dy != 0:
            shifted = Image.new("L", (cw, ch), 0)
            shifted.paste(mask, (dx, dy))
            mask = shifted

    # Composite onto 2x backdrop
    canvas = backdrop.resize((cw, ch), Image.Resampling.BICUBIC).convert("RGBA")

    # Layer 1: Wide soft crimson outer aura behind letters
    wide_glow_mask = mask.filter(ImageFilter.GaussianBlur(24))
    wide_glow = Image.new("RGBA", (cw, ch), (225, 28, 22, 0))
    wide_glow.putalpha(wide_glow_mask.point(lambda p: min(255, int(p * 0.72))))
    canvas = Image.alpha_composite(canvas, wide_glow)

    # Layer 2: Tight crisp crimson-ember rim glow hugging every stroke
    tight_glow_mask = mask.filter(ImageFilter.GaussianBlur(7))
    tight_glow = Image.new("RGBA", (cw, ch), (255, 58, 38, 0))
    tight_glow.putalpha(tight_glow_mask.point(lambda p: min(255, int(p * 0.88))))
    canvas = Image.alpha_composite(canvas, tight_glow)

    # Layer 3: Subtle dark grounded drop shadow for razor separation
    shadow_mask = Image.new("L", (cw, ch), 0)
    shadow_mask.paste(mask, (0, 6))
    shadow_mask = shadow_mask.filter(ImageFilter.GaussianBlur(5))
    shadow = Image.new("RGBA", (cw, ch), (10, 4, 4, 0))
    shadow.putalpha(shadow_mask.point(lambda p: min(255, int(p * 0.78))))
    canvas = Image.alpha_composite(canvas, shadow)

    # Layer 4: Crisp metallic silver-white vertical gradient fill inside text mask
    # Top bright pure white (255,255,255) -> gentle metallic cool silver (214,218,226) -> subtle bottom reflection (232,235,240)
    t_bbox = mask.getbbox() or (0, int(ch * 0.3), cw, int(ch * 0.7))
    y0, y1 = t_bbox[1], max(t_bbox[1] + 1, t_bbox[3])
    yy = np.linspace(0.0, 1.0, ch, dtype=np.float32)
    t = np.clip((yy - y0 / ch) / ((y1 - y0) / ch), 0.0, 1.0)
    # Metallic curve: bright top, subtle sheen dip at 62%, slight rim bounce at bottom
    curve = 1.0 - 0.16 * np.sin(t * math.pi * 0.88)
    fr = np.clip(255.0 * curve, 200, 255).astype(np.uint8)
    fg = np.clip(253.0 * curve, 200, 255).astype(np.uint8)
    fb = np.clip(255.0 * (curve * 0.995 + 0.005), 205, 255).astype(np.uint8)
    grad_rgb = np.stack([
        np.repeat(fr[:, None], cw, axis=1),
        np.repeat(fg[:, None], cw, axis=1),
        np.repeat(fb[:, None], cw, axis=1),
    ], axis=-1)
    text_layer = Image.fromarray(grad_rgb, mode="RGB").convert("RGBA")
    text_layer.putalpha(mask)
    canvas = Image.alpha_composite(canvas, text_layer)

    # Downsample cleanly to final 960x540 with Lanczos
    return canvas.convert("RGB").resize((WIDTH, HEIGHT), Image.Resampling.LANCZOS)


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser(description="Render obsidian-crimson exercise posters for GymF1re.")
    parser.add_argument("--samples-dir", type=Path, help="Render 6 calibration samples to this directory and exit.")
    parser.add_argument("--apply", action="store_true", help="Render all 78 active posters, update MediaManifest, bundled posters, and media pack.")
    parser.add_argument("--pack-dir", type=Path, help="Target media pack directory (e.g. D:/Codex/downloads/gymf1re/GymF1re-Media-v4).")
    parser.add_argument("--source-pack-dir", type=Path, help="Existing media pack directory to copy MP4s from (e.g. GymF1re-Media-v3).")
    parser.add_argument("--content-version", type=int, default=4, help="New MediaManifest contentVersion (default: 4).")
    args = parser.parse_args()

    font_path = find_font_path()
    backdrop = build_backdrop()

    if args.samples_dir:
        args.samples_dir.mkdir(parents=True, exist_ok=True)
        samples = [
            ("01_bench.jpg", "杠铃平板卧推"),
            ("02_pullup.jpg", "宽距正握引体向上"),
            ("03_dips.jpg", "双杠臂屈伸（前倾练胸）"),
            ("04_triceps_long.jpg", "坐姿单只哑铃过顶臂屈伸"),
            ("05_wall_angels.jpg", "靠墙天使（Wall Angels）"),
            ("06_tbar.jpg", "T 杆胸托划船"),
        ]
        for fname, title in samples:
            img = render_poster(title, backdrop, font_path)
            out = args.samples_dir / fname
            img.save(out, format="JPEG", quality=JPEG_QUALITY, optimize=True, progressive=True)
            print(f"Sample saved: {out} ({out.stat().st_size} bytes)")
        return

    if not args.apply:
        parser.error("Specify either --samples-dir or --apply.")

    catalog = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
    ex_map = {e["id"]: e for e in catalog["exercises"]}
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))

    posters_dir = ROOT / "Resources" / "Media" / "Posters"
    posters_dir.mkdir(parents=True, exist_ok=True)

    # Remove old poster JPGs from repo Resources/Media/Posters/ before writing new ones
    for old_jpg in posters_dir.glob("*.jpg"):
        old_jpg.unlink()

    pack_p_dir: Path | None = None
    pack_v_dir: Path | None = None
    if args.pack_dir:
        args.pack_dir.mkdir(parents=True, exist_ok=True)
        pack_p_dir = args.pack_dir / "p"
        pack_v_dir = args.pack_dir / "v"
        pack_p_dir.mkdir(parents=True, exist_ok=True)
        pack_v_dir.mkdir(parents=True, exist_ok=True)
        for old_jpg in pack_p_dir.glob("*.jpg"):
            old_jpg.unlink()

    rendered_count = 0
    total_poster_bytes = 0
    copied_videos = 0

    for entry in manifest["entries"]:
        eid = entry["exerciseID"]
        if entry.get("poster") is None:
            # Deprecated tombstone: preserve null poster/video
            continue

        ex = ex_map[eid]
        img = render_poster(ex["name"], backdrop, font_path)

        from io import BytesIO
        buf = BytesIO()
        img.save(buf, format="JPEG", quality=JPEG_QUALITY, optimize=True, progressive=True)
        data = buf.getvalue()
        sha = sha256_bytes(data)
        rel_path = f"p/{sha}.jpg"

        # Bundle ALL 78 active posters in app (total ~2.4 MiB -> instant offline posters everywhere!)
        (posters_dir / f"{sha}.jpg").write_bytes(data)
        if pack_p_dir is not None:
            (pack_p_dir / f"{sha}.jpg").write_bytes(data)

        entry["poster"] = {
            "sha256": sha,
            "byteCount": len(data),
            "path": rel_path,
        }
        rendered_count += 1
        total_poster_bytes += len(data)

        # Ensure MP4 exists in target pack if --source-pack-dir is given
        if pack_v_dir is not None and entry.get("video") and args.source_pack_dir:
            v_sha = entry["video"]["sha256"]
            src_mp4 = args.source_pack_dir / "v" / f"{v_sha}.mp4"
            dst_mp4 = pack_v_dir / f"{v_sha}.mp4"
            if not dst_mp4.exists():
                os.link(src_mp4, dst_mp4) if src_mp4.drive == dst_mp4.drive else dst_mp4.write_bytes(src_mp4.read_bytes())
            copied_videos += 1

    manifest["contentVersion"] = args.content_version
    manifest_text = json.dumps(manifest, ensure_ascii=False, indent=2) + "\n"
    MANIFEST_PATH.write_text(manifest_text, encoding="utf-8")

    if args.pack_dir:
        (args.pack_dir / "MediaManifest.json").write_text(manifest_text, encoding="utf-8")
        (args.pack_dir / "ExerciseCatalog.json").write_bytes(CATALOG_PATH.read_bytes())

    print(
        f"Rendered {rendered_count} obsidian-crimson posters ({total_poster_bytes / (1024 * 1024):.2f} MiB total, "
        f"avg {total_poster_bytes // max(1, rendered_count)} bytes), contentVersion={args.content_version}, "
        f"linked/verified {copied_videos} videos."
    )


if __name__ == "__main__":
    main()
