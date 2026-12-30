"""Generate Mia pose clips (mia-point, mia-think, mia-cheer) with VP9 alpha."""

from __future__ import annotations

import json
import math
import shutil
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
MIA_DIR = ROOT / "assets" / "mia"
INPUT_WEBM = MIA_DIR / "mia-talk.webm"


def probe_video(path: Path) -> tuple[int, int, str]:
    cmd = [
        "ffprobe",
        "-v",
        "error",
        "-select_streams",
        "v:0",
        "-show_entries",
        "stream=width,height,r_frame_rate",
        "-of",
        "json",
        str(path),
    ]
    out = subprocess.check_output(cmd, text=True)
    stream = json.loads(out)["streams"][0]
    return int(stream["width"]), int(stream["height"]), str(stream["r_frame_rate"])


def extract_frames(webm_path: Path, out_dir: Path) -> list[Image.Image]:
    out_dir.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        [
            "ffmpeg",
            "-y",
            "-v",
            "error",
            "-c:v",
            "libvpx-vp9",
            "-i",
            str(webm_path),
            str(out_dir / "frame_%04d.png"),
        ],
        check=True,
    )
    paths = sorted(out_dir.glob("frame_*.png"))
    if not paths:
        raise RuntimeError(f"No frames extracted from {webm_path}")
    return [Image.open(p).convert("RGBA") for p in paths]


def transform_rgba(
    img: Image.Image,
    *,
    angle_deg: float = 0.0,
    dx: float = 0.0,
    dy: float = 0.0,
    scale: float = 1.0,
    pivot: tuple[float, float] | None = None,
) -> Image.Image:
    """Premultiplied-alpha affine warp to prevent dark halos on edges."""
    w, h = img.size
    cx, cy = pivot if pivot is not None else (w * 0.5, h * 0.88)

    arr = np.asarray(img, dtype=np.float32)
    alpha = arr[:, :, 3:4] / 255.0
    premult = np.concatenate([arr[:, :, :3] * alpha, arr[:, :, 3:4]], axis=2)

    theta = math.radians(-angle_deg)
    cos_t = math.cos(theta) / scale
    sin_t = math.sin(theta) / scale

    # Map output (x, y) -> input (u, v)
    # Output point around (cx + dx, cy + dy) maps back to (cx, cy)
    ox, oy = cx + dx, cy + dy
    a = cos_t
    b = sin_t
    c = cx - a * ox - b * oy
    d = -sin_t
    e = cos_t
    f = cy - d * ox - e * oy

    channels = []
    for ch in range(4):
        ch_img = Image.fromarray(premult[:, :, ch], mode="F")
        warped = ch_img.transform(
            (w, h),
            Image.Transform.AFFINE,
            (a, b, c, d, e, f),
            resample=Image.Resampling.BICUBIC,
        )
        channels.append(np.asarray(warped, dtype=np.float32))

    out_a = np.clip(channels[3], 0.0, 255.0)
    denom = np.maximum(out_a / 255.0, 1e-4)
    rgb = [np.where(out_a > 0.5, np.clip(channels[i] / denom, 0.0, 255.0), 0.0) for i in range(3)]
    out = np.stack([rgb[0], rgb[1], rgb[2], out_a], axis=2).astype(np.uint8)
    return Image.fromarray(out, mode="RGBA")


def draw_star(
    overlay: Image.Image,
    cx: float,
    cy: float,
    radius: float,
    color: tuple[int, int, int, int],
    glow_alpha: int = 90,
) -> None:
    """Draw a soft 4-point sparkle with glow onto an RGBA overlay."""
    if radius <= 1.0 or color[3] <= 0:
        return
    scale = 3
    pad = int(radius * 2.5) + 6
    box = pad * 2
    hi = Image.new("RGBA", (box * scale, box * scale), (0, 0, 0, 0))
    d = ImageDraw.Draw(hi)
    mcx = mcy = pad * scale
    r_out = radius * scale
    r_in = radius * 0.28 * scale

    pts = []
    for k in range(8):
        ang = k * math.pi / 4.0
        r = r_out if k % 2 == 0 else r_in
        pts.append((mcx + r * math.cos(ang), mcy + r * math.sin(ang)))

    glow_layer = Image.new("RGBA", hi.size, (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow_layer)
    gd.ellipse(
        (mcx - r_out * 0.9, mcy - r_out * 0.9, mcx + r_out * 0.9, mcy + r_out * 0.9),
        fill=(color[0], color[1], color[2], int(glow_alpha * color[3] / 255)),
    )
    glow_layer = glow_layer.filter(ImageFilter.GaussianBlur(radius=scale * max(2.0, radius * 0.35)))
    hi = Image.alpha_composite(hi, glow_layer)
    d = ImageDraw.Draw(hi)
    d.polygon(pts, fill=color)
    d.ellipse(
        (mcx - r_in * 0.7, mcy - r_in * 0.7, mcx + r_in * 0.7, mcy + r_in * 0.7),
        fill=(255, 255, 255, color[3]),
    )

    lo = hi.resize((box, box), resample=Image.Resampling.LANCZOS)
    overlay.alpha_composite(lo, (int(round(cx - pad)), int(round(cy - pad))))


def make_point_frames(src: list[Image.Image], n: int = 17) -> list[Image.Image]:
    # Frames 0..5 keep Mia's raised left arm gesturing toward the blackboard on the left
    indices = [0, 1, 2, 3, 4, 5, 4, 3, 2, 1, 0, 1, 2, 3, 4, 2, 1][:n]
    out: list[Image.Image] = []
    for i in range(n):
        t = i / n
        wave = 0.5 - 0.5 * math.cos(2.0 * math.pi * t)  # 0 -> 1 -> 0 smoothly
        base = src[indices[i]]
        frame = transform_rgba(
            base,
            angle_deg=2.6 * wave,
            dx=-6.0 * wave,
            dy=1.5 * math.sin(2.0 * math.pi * t),
            scale=0.955,
        )
        overlay = Image.new("RGBA", frame.size, (0, 0, 0, 0))
        pulse = 0.68 + 0.32 * math.sin(2.0 * math.pi * t - 0.4)
        sx = 44.0 - 7.0 * wave
        sy = 104.0 - 3.0 * wave
        draw_star(overlay, sx, sy, 14.0 * pulse, (255, 205, 55, int(245 * pulse)), glow_alpha=125)
        draw_star(overlay, sx - 12.0, sy + 16.0, 7.0 * pulse, (255, 222, 105, int(210 * pulse)), glow_alpha=80)
        # Discreet leftward pointer chevron glow
        d = ImageDraw.Draw(overlay)
        chev_a = int(205 * (0.5 + 0.5 * wave))
        cx, cy = sx - 16.0, sy - 1.0
        d.line([(cx + 7, cy - 6), (cx, cy), (cx + 7, cy + 6)], fill=(255, 195, 45, chev_a), width=3)

        comp = Image.alpha_composite(frame, overlay)
        comp.putpixel((0, 0), (0, 0, 0, 0))
        out.append(comp)
    return out


def load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    for candidate in (
        "C:/Windows/Fonts/segoeuib.ttf",
        "C:/Windows/Fonts/arialbd.ttf",
        "C:/Windows/Fonts/calibrib.ttf",
    ):
        if Path(candidate).exists():
            return ImageFont.truetype(candidate, size=size)
    return ImageFont.load_default()


def make_think_frames(src: list[Image.Image], n: int = 17) -> list[Image.Image]:
    # Frames 8..16 show Mia's thoughtful hand-near-chest/chin pose
    indices = [8, 9, 10, 11, 12, 13, 14, 15, 16, 16, 15, 14, 13, 12, 11, 10, 9][:n]
    font = load_font(34)
    out: list[Image.Image] = []
    for i in range(n):
        t = i / n
        wave = math.sin(2.0 * math.pi * t)
        bob = 0.5 - 0.5 * math.cos(2.0 * math.pi * t)
        base = src[indices[i]]
        frame = transform_rgba(
            base,
            angle_deg=-2.4 * bob + 0.5 * wave,
            dx=2.5 * bob,
            dy=2.0 * wave,
            scale=0.945,
        )

        # Draw thought bubbles + '?' on 2x canvas for crisp anti-aliasing
        w, h = frame.size
        hi = Image.new("RGBA", (w * 2, h * 2), (0, 0, 0, 0))
        hd = ImageDraw.Draw(hi)

        bubbles = [
            (248, 92 - 2.5 * wave, 6, int(195 + 45 * bob)),
            (262, 70 - 3.5 * wave, 9, int(210 + 40 * bob)),
            (280, 44 - 4.5 * wave, 18, int(230 + 20 * bob)),
        ]
        for bx, by, br, ba in bubbles:
            x0, y0, x1, y1 = (bx - br) * 2, (by - br) * 2, (bx + br) * 2, (by + br) * 2
            hd.ellipse((x0, y0, x1, y1), fill=(255, 250, 255, ba), outline=(205, 175, 230, ba), width=3)

        qx, qy = 280 * 2, int((44 - 4.5 * wave) * 2)
        hd.text((qx, qy), "?", font=font, fill=(145, 92, 185, 235), anchor="mm")

        overlay = hi.resize((w, h), resample=Image.Resampling.LANCZOS)
        comp = Image.alpha_composite(frame, overlay)
        comp.putpixel((0, 0), (0, 0, 0, 0))
        out.append(comp)
    return out


def make_cheer_frames(src: list[Image.Image], n: int = 17) -> list[Image.Image]:
    # Frames 0..6 keep both arms joyfully raised
    indices = [0, 1, 2, 3, 4, 5, 4, 3, 2, 1, 0, 1, 2, 3, 4, 2, 1][:n]
    sparkles = [
        (46, 86, 12.0, 0.0),
        (290, 80, 13.0, 0.35),
        (34, 205, 9.5, 0.65),
        (304, 198, 10.0, 0.18),
        (56, 330, 8.5, 0.5),
        (282, 324, 9.0, 0.82),
    ]
    out: list[Image.Image] = []
    for i in range(n):
        t = i / n
        bounce = abs(math.sin(2.0 * math.pi * t))  # 2 rhythmic bounces per loop
        sway = math.sin(2.0 * math.pi * t)
        base = src[indices[i]]
        frame = transform_rgba(
            base,
            angle_deg=1.8 * sway,
            dx=2.0 * sway,
            dy=-8.5 * bounce,
            scale=0.945,
        )
        overlay = Image.new("RGBA", frame.size, (0, 0, 0, 0))
        for sx, sy, sr, phase in sparkles:
            twinkle = 0.45 + 0.55 * (0.5 + 0.5 * math.sin(2.0 * math.pi * (t * 2.0 + phase)))
            drift_y = -4.0 * math.sin(2.0 * math.pi * (t + phase))
            draw_star(
                overlay,
                sx,
                sy + drift_y,
                sr * twinkle,
                (255, 222, 102, int(245 * twinkle)),
                glow_alpha=120,
            )

        comp = Image.alpha_composite(frame, overlay)
        comp.putpixel((0, 0), (0, 0, 0, 0))
        out.append(comp)
    return out


def encode_webm(frames: list[Image.Image], out_path: Path, fps: str, work_dir: Path) -> None:
    if work_dir.exists():
        shutil.rmtree(work_dir)
    work_dir.mkdir(parents=True, exist_ok=True)
    for idx, frame in enumerate(frames):
        frame.save(work_dir / f"frame_{idx:04d}.png")

    subprocess.run(
        [
            "ffmpeg",
            "-y",
            "-v",
            "error",
            "-framerate",
            fps,
            "-i",
            str(work_dir / "frame_%04d.png"),
            "-c:v",
            "libvpx-vp9",
            "-pix_fmt",
            "yuva420p",
            "-auto-alt-ref",
            "0",
            "-b:v",
            "350k",
            "-an",
            str(out_path),
        ],
        check=True,
    )


def validate_output(out_path: Path, tmp_dir: Path) -> dict[str, object]:
    size = out_path.stat().st_size
    if not (5 * 1024 < size < 400 * 1024):
        raise RuntimeError(f"{out_path.name} size {size} out of expected (5KB, 400KB)")

    probe = json.loads(
        subprocess.check_output(
            [
                "ffprobe",
                "-v",
                "error",
                "-select_streams",
                "v:0",
                "-show_entries",
                "stream=codec_name,width,height,r_frame_rate,duration",
                "-of",
                "json",
                str(out_path),
            ],
            text=True,
        )
    )["streams"][0]
    if probe["codec_name"] != "vp9":
        raise RuntimeError(f"{out_path.name} codec_name={probe['codec_name']} != vp9")

    val_png = tmp_dir / f"val_{out_path.stem}.png"
    subprocess.run(
        [
            "ffmpeg",
            "-y",
            "-v",
            "error",
            "-c:v",
            "libvpx-vp9",
            "-i",
            str(out_path),
            "-vframes",
            "1",
            str(val_png),
        ],
        check=True,
    )
    im = Image.open(val_png).convert("RGBA")
    corner_alpha = im.getpixel((0, 0))[3]
    center_alpha = im.getpixel((im.width // 2, im.height // 2))[3]
    if corner_alpha != 0 or center_alpha <= 200:
        raise RuntimeError(
            f"{out_path.name} alpha check failed: corner={corner_alpha}, center={center_alpha}"
        )
    return {
        "file": out_path.name,
        "bytes": size,
        "codec": probe["codec_name"],
        "size": f"{probe['width']}x{probe['height']}",
        "fps": probe["r_frame_rate"],
        "corner_alpha": corner_alpha,
        "center_alpha": center_alpha,
    }


def main() -> None:
    width, height, fps = probe_video(INPUT_WEBM)
    with tempfile.TemporaryDirectory(prefix="mia_poses_") as tmp_str:
        tmp = Path(tmp_str)
        src_frames = extract_frames(INPUT_WEBM, tmp / "src")
        if src_frames[0].size != (width, height):
            raise RuntimeError("Frame size mismatch")

        poses = {
            MIA_DIR / "mia-point.webm": make_point_frames(src_frames, 17),
            MIA_DIR / "mia-think.webm": make_think_frames(src_frames, 17),
            MIA_DIR / "mia-cheer.webm": make_cheer_frames(src_frames, 17),
        }

        results = []
        for out_path, frames in poses.items():
            encode_webm(frames, out_path, fps, tmp / f"enc_{out_path.stem}")
            results.append(validate_output(out_path, tmp))

        print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
