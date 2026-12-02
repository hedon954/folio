"""Cut the flat backdrop out of a source image and write Folio's macOS app icon sizes.

Usage: python3 scripts/make-app-icon.py [source-image] [AppIcon.appiconset]
"""

import struct
import subprocess
import sys
import tempfile
import zlib
from pathlib import Path

SIZES = (16, 32, 64, 128, 256, 512, 1024)
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


def main():
    if len(sys.argv) > 1 and sys.argv[1] == "--fill":
        fill_existing(Path(sys.argv[2]), Path(sys.argv[3]) if len(sys.argv) > 3 else None)
        return
    source = resolve_source()
    output = resolve_output()
    width, height, pixels = load_rgba(source)
    cleared = remove_backdrop(width, height, pixels)
    master = encode_png(width, height, cleared)
    with tempfile.TemporaryDirectory() as temporary:
        master_path = Path(temporary) / "icon-master.png"
        master_path.write_bytes(master)
        for size in SIZES:
            destination = output / f"icon_{size}.png"
            if size == width == height:
                destination.write_bytes(master)
            else:
                run_sips("-z", str(size), str(size), str(master_path), "--out", str(destination))
    print(f"Wrote {len(SIZES)} icons to {output}")


def resolve_source():
    if len(sys.argv) > 1:
        return Path(sys.argv[1]).expanduser().resolve()
    home = Path.home()
    candidates = [
        home / directory / name
        for directory in ("Downloads", "Download")
        for name in ("folio-icon.jpeg", "folio-icon.jpg", "folio-icon.png")
    ]
    match = next((path for path in candidates if path.is_file()), None)
    if match is None:
        fail("Pass a source image. Looked for folio-icon.jpeg, .jpg, and .png in ~/Downloads.")
    return match


def resolve_output():
    if len(sys.argv) > 2:
        return Path(sys.argv[2]).expanduser().resolve()
    directory = Path.cwd() / "Resources/Assets.xcassets/AppIcon.appiconset"
    if not directory.is_dir():
        fail("Run from the repository root, or pass the AppIcon.appiconset directory.")
    return directory


def load_rgba(path):
    if not path.is_file():
        fail(f"Could not read {path}.")
    with tempfile.TemporaryDirectory() as temporary:
        png = Path(temporary) / "source.png"
        run_sips("-s", "format", "png", str(path), "--out", str(png))
        return decode_png(png.read_bytes())


def fill_existing(source, output):
    destination = output or source.parent
    width, height, pixels = decode_png(source.read_bytes())
    filled = expand_to_fill(width, height, pixels)
    master = encode_png(width, height, filled)
    with tempfile.TemporaryDirectory() as temporary:
        master_path = Path(temporary) / "icon-master.png"
        master_path.write_bytes(master)
        for size in SIZES:
            icon = destination / f"icon_{size}.png"
            if size == width == height:
                icon.write_bytes(master)
            else:
                run_sips("-z", str(size), str(size), str(master_path), "--out", str(icon))
    print(f"Filled {len(SIZES)} icons in {destination}")


def expand_to_fill(width, height, pixels):
    min_x, min_y, max_x, max_y = width, height, 0, 0
    found = False
    for y in range(height):
        for x in range(width):
            if pixels[(y * width + x) * 4 + 3] < 240:
                continue
            found = True
            min_x = min(min_x, x)
            min_y = min(min_y, y)
            max_x = max(max_x, x)
            max_y = max(max_y, y)
    if not found:
        return pixels
    inset = max(2, min(max_x - min_x, max_y - min_y) // 180)
    min_x += inset
    max_x -= inset
    min_y += inset
    max_y -= inset
    content_width = max_x - min_x + 1
    content_height = max_y - min_y + 1
    scale_x = width / content_width
    scale_y = height / content_height
    output = bytearray(width * height * 4)
    for y in range(height):
        source_y = min_y + (y + 0.5) / scale_y - 0.5
        for x in range(width):
            source_x = min_x + (x + 0.5) / scale_x - 0.5
            write_pixel(output, (y * width + x) * 4, sample(pixels, width, height, source_x, source_y))
    fill_transparent_corners(width, height, output)
    return output


def fill_transparent_corners(width, height, pixels):
    mid_y = height // 2
    for x in range(width):
        first_solid = None
        for y in range(height):
            if pixels[(y * width + x) * 4 + 3] >= 245:
                first_solid = y
                break
        last_solid = None
        for y in range(height - 1, -1, -1):
            if pixels[(y * width + x) * 4 + 3] >= 245:
                last_solid = y
                break
        if first_solid is None or last_solid is None:
            continue
        top_y = min(mid_y, first_solid + 32)
        bot_y = max(mid_y, last_solid - 32)
        top_color = tuple(pixels[(top_y * width + x) * 4 : (top_y * width + x) * 4 + 3]) + (255,)
        bot_color = tuple(pixels[(bot_y * width + x) * 4 : (bot_y * width + x) * 4 + 3]) + (255,)
        for y in range(height):
            offset = (y * width + x) * 4
            alpha = pixels[offset + 3]
            if alpha >= 250:
                pixels[offset + 3] = 255
            else:
                fill = top_color if y < mid_y else bot_color
                t = alpha / 255.0
                blended = (
                    clamp(round_half_up(pixels[offset] * t + fill[0] * (1 - t))),
                    clamp(round_half_up(pixels[offset + 1] * t + fill[1] * (1 - t))),
                    clamp(round_half_up(pixels[offset + 2] * t + fill[2] * (1 - t))),
                    255,
                )
                write_pixel(pixels, offset, blended)
    # Handle any leftmost/rightmost column that had no opaque pixel at all.
    for x in range(width):
        if pixels[(mid_y * width + x) * 4 + 3] == 255:
            continue
        nearest = None
        for delta in range(1, width):
            for candidate in (x - delta, x + delta):
                if 0 <= candidate < width and pixels[(mid_y * width + candidate) * 4 + 3] == 255:
                    nearest = candidate
                    break
            if nearest is not None:
                break
        if nearest is None:
            continue
        for y in range(height):
            src = (y * width + nearest) * 4
            dst = (y * width + x) * 4
            write_pixel(pixels, dst, (pixels[src], pixels[src + 1], pixels[src + 2], 255))


def sample(pixels, width, height, x, y):
    if x < 0 or y < 0 or x >= width - 1 or y >= height - 1:
        return (0, 0, 0, 0)
    x0 = int(x)
    y0 = int(y)
    tx = x - x0
    ty = y - y0

    def pixel(px, py):
        offset = (py * width + px) * 4
        return pixels[offset : offset + 4]

    def mix(channel):
        value = (
            pixel(x0, y0)[channel] * (1 - tx) * (1 - ty)
            + pixel(x0 + 1, y0)[channel] * tx * (1 - ty)
            + pixel(x0, y0 + 1)[channel] * (1 - tx) * ty
            + pixel(x0 + 1, y0 + 1)[channel] * tx * ty
        )
        return clamp(round_half_up(value))

    return tuple(mix(channel) for channel in range(4))


def remove_backdrop(width, height, pixels):
    count = width * height
    background = background_luma(width, height, pixels)
    foreground = bytearray(count)
    for index in range(count):
        foreground[index] = is_foreground(pixels, index, background[index // width])
    distance = distances(foreground, width, height, 140)
    output = bytearray(pixels)
    for index in range(count):
        if foreground[index]:
            continue
        offset = index * 4
        red, green, blue = output[offset], output[offset + 1], output[offset + 2]
        backdrop = background[index // width]
        chroma = max(red, green, blue) - min(red, green, blue)
        luma = (red + green + blue) // 3
        # The page edge is a low-chroma blend of cream and the contact shadow.
        if distance[index] <= 4 and chroma <= 16 and 96 <= luma < backdrop + 100:
            write_pixel(output, offset, recover_page_edge(red, green, blue))
        elif distance[index] <= 3 and chroma >= 6:
            write_pixel(output, offset, unblend(red, green, blue, backdrop))
        elif distance[index] <= 140 and chroma <= 8 and luma + 8 < backdrop:
            darkness = backdrop - luma
            alpha = min(0.65, darkness / max(backdrop, 1))
            write_pixel(output, offset, (0, 0, 0, clamp(round_half_up(alpha * 255))))
        else:
            write_pixel(output, offset, (0, 0, 0, 0))
    soften_page_rim(output, width, height)
    return output


def soften_page_rim(pixels, width, height):
    count = width * height
    outside = bytearray(count)
    for index in range(count):
        offset = index * 4
        alpha = pixels[offset + 3]
        shadow = pixels[offset] == pixels[offset + 1] == pixels[offset + 2] == 0
        outside[index] = alpha == 0 or (shadow and alpha < 255)
    distance = distances(outside, width, height, 16)
    for index in range(count):
        if not 0 < distance[index] <= 14:
            continue
        offset = index * 4
        if pixels[offset + 3] != 255:
            continue
        red, green, blue = pixels[offset], pixels[offset + 1], pixels[offset + 2]
        chroma = max(red, green, blue) - min(red, green, blue)
        luma = (red + green + blue) // 3
        if red + 2 >= blue and green + 2 >= blue and chroma <= 34 and luma < 222:
            write_pixel(pixels, offset, recover_page_edge(red, green, blue))


def is_foreground(pixels, index, background):
    offset = index * 4
    red, green, blue = pixels[offset], pixels[offset + 1], pixels[offset + 2]
    chroma = max(red, green, blue) - min(red, green, blue)
    luma = (red + green + blue) // 3
    return chroma >= 12 or luma >= background + 100


def background_luma(width, height, pixels):
    rows = []
    for y in range(height):
        samples = []
        for x in range(min(12, width)):
            samples.append(luma_at(pixels, width, x, y))
            samples.append(luma_at(pixels, width, width - 1 - x, y))
        samples.sort()
        rows.append(samples[len(samples) // 2])
    smooth = []
    radius = 16
    for y in range(height):
        lower = max(0, y - radius)
        upper = min(height - 1, y + radius)
        smooth.append(sum(rows[lower : upper + 1]) // (upper - lower + 1))
    return smooth


def luma_at(pixels, width, x, y):
    offset = (y * width + x) * 4
    return (pixels[offset] + pixels[offset + 1] + pixels[offset + 2]) // 3


def distances(seeds, width, height, limit):
    count = width * height
    distance = bytearray(count)
    # 255 means "beyond the limit". The largest limit used here is 140.
    for index in range(count):
        distance[index] = 255
    queue = []
    for index, seed in enumerate(seeds):
        if seed:
            distance[index] = 0
            queue.append(index)
    head = 0
    while head < len(queue):
        index = queue[head]
        head += 1
        current = distance[index]
        if current >= limit:
            continue
        x = index % width
        y = index // width
        for step_y in (-1, 0, 1):
            next_y = y + step_y
            if next_y < 0 or next_y >= height:
                continue
            for step_x in (-1, 0, 1):
                if step_x == 0 and step_y == 0:
                    continue
                next_x = x + step_x
                if next_x < 0 or next_x >= width:
                    continue
                nxt = next_y * width + next_x
                if distance[nxt] > current + 1:
                    distance[nxt] = current + 1
                    queue.append(nxt)
    return distance


def recover_page_edge(red, green, blue):
    luma = (red + green + blue) // 3
    alpha = min(1, luma / 236)
    if alpha <= 0.04:
        return (0, 0, 0, 0)
    return (
        clamp(round_half_up(red / alpha)),
        clamp(round_half_up(green / alpha)),
        clamp(round_half_up(blue / alpha)),
        clamp(round_half_up(alpha * 255)),
    )


def unblend(red, green, blue, background):
    chroma = max(red, green, blue) - min(red, green, blue)
    luma = (red + green + blue) // 3
    alpha = min(1, max(chroma / 18, max(0, luma - background) / 150))
    if alpha <= 0.04:
        return (0, 0, 0, 0)

    def channel(value):
        return clamp(round_half_up((value - background * (1 - alpha)) / alpha))

    return (channel(red), channel(green), channel(blue), clamp(round_half_up(alpha * 255)))


def write_pixel(pixels, offset, color):
    pixels[offset] = color[0]
    pixels[offset + 1] = color[1]
    pixels[offset + 2] = color[2]
    pixels[offset + 3] = color[3]


def decode_png(data):
    if not data.startswith(PNG_SIGNATURE):
        fail("Could not decode the source image.")
    pos = 8
    width = height = color_type = 0
    compressed = bytearray()
    while pos + 8 <= len(data):
        length = int.from_bytes(data[pos : pos + 4], "big")
        kind = data[pos + 4 : pos + 8]
        chunk = data[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if kind == b"IHDR":
            width, height, bit_depth, color_type, _, _, interlace = struct.unpack(">IIBBBBB", chunk)
            if bit_depth != 8 or color_type not in (2, 6) or interlace != 0:
                fail("Could not decode the source image.")
        elif kind == b"IDAT":
            compressed.extend(chunk)
        elif kind == b"IEND":
            break
    raw = zlib.decompress(bytes(compressed))
    channels = 4 if color_type == 6 else 3
    stride = width * channels
    pixels = bytearray(width * height * 4)
    cursor = 0
    previous = bytearray(stride)
    for y in range(height):
        filter_type = raw[cursor]
        cursor += 1
        row = raw[cursor : cursor + stride]
        cursor += stride
        previous = reconstruct(filter_type, row, previous, channels)
        for x in range(width):
            src = x * channels
            dst = (y * width + x) * 4
            pixels[dst : dst + 3] = previous[src : src + 3]
            pixels[dst + 3] = previous[src + 3] if channels == 4 else 255
    return width, height, pixels


def reconstruct(filter_type, row, previous, channels):
    output = bytearray(len(row))
    for index, value in enumerate(row):
        left = output[index - channels] if index >= channels else 0
        up = previous[index]
        upper_left = previous[index - channels] if index >= channels else 0
        if filter_type == 0:
            reconstructed = value
        elif filter_type == 1:
            reconstructed = value + left
        elif filter_type == 2:
            reconstructed = value + up
        elif filter_type == 3:
            reconstructed = value + ((left + up) // 2)
        elif filter_type == 4:
            reconstructed = value + paeth(left, up, upper_left)
        else:
            fail("Could not decode the source image.")
        output[index] = reconstructed & 0xFF
    return output


def paeth(left, up, upper_left):
    estimate = left + up - upper_left
    distance_left = abs(estimate - left)
    distance_up = abs(estimate - up)
    distance_upper_left = abs(estimate - upper_left)
    if distance_left <= distance_up and distance_left <= distance_upper_left:
        return left
    if distance_up <= distance_upper_left:
        return up
    return upper_left


def encode_png(width, height, pixels):
    stride = width * 4
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        start = y * stride
        raw.extend(pixels[start : start + stride])
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    return PNG_SIGNATURE + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")


def chunk(kind, data):
    return len(data).to_bytes(4, "big") + kind + data + zlib.crc32(kind + data).to_bytes(4, "big")


def run_sips(*args):
    result = subprocess.run(["sips", *args], capture_output=True, text=True, check=False)
    if result.returncode != 0:
        message = result.stderr.strip() or result.stdout.strip() or "sips failed"
        fail(message)


def round_half_up(value):
    return int(value + 0.5) if value >= 0 else int(value - 0.5)


def clamp(value):
    return max(0, min(255, value))


def fail(message):
    print(message, file=sys.stderr)
    raise SystemExit(1)


if __name__ == "__main__":
    main()
