"""Repack only IDAT streams at build time. All other chunks stay byte-identical."""
from pathlib import Path
import struct
import sys
import zlib


def optimize(png):
    if not png.startswith(b"\x89PNG\r\n\x1a\n"):
        return png
    chunks = []
    pos = 8
    while pos < len(png):
        length, tag = struct.unpack_from(">I4s", png, pos)
        chunks.append((tag, png[pos:pos + length + 12]))
        pos += length + 12
    stream = b"".join(c[8:-4] for t, c in chunks if t == b"IDAT")
    source = zlib.decompress(stream)
    packed = zlib.compress(source, 9)
    if len(packed) >= len(stream) or zlib.decompress(packed) != source:
        return png
    data = b"IDAT" + packed
    replacement = struct.pack(">I", len(packed)) + data + struct.pack(">I", zlib.crc32(data))
    out = bytearray(png[:8])
    for tag, chunk in chunks:
        if tag == b"IDAT":
            out.extend(replacement)
            replacement = b""
        else:
            out.extend(chunk)
    return bytes(out)


def main(path):
    icon = path.read_bytes()
    if icon[:4] != b"icns":
        raise ValueError("Expected icns")
    body = bytearray()
    pos = 8
    while pos < len(icon):
        tag, length = struct.unpack_from(">4sI", icon, pos)
        if length < 8 or pos + length > len(icon):
            raise ValueError("Invalid icon size")
        if tag == b"TOC ":
            return  # Do not invalidate an embedded table of contents.
        image = optimize(icon[pos + 8:pos + length])
        body.extend(struct.pack(">4sI", tag, len(image) + 8))
        body.extend(image)
        pos += length
    path.write_bytes(struct.pack(">4sI", b"icns", len(body) + 8) + body)


if __name__ == "__main__":
    main(Path(sys.argv[1]))
