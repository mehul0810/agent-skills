#!/usr/bin/env python3
"""Estimate logical texture payloads, not physical GPU allocations.

Input is a JSON object with "textures": [{"name", "width", "height", "format",
"firstMip", "lastMip", "copies"}]. Mip indices are zero-based and inclusive.
Count a shared texture once unless the caller knows separate copies are resident.
"""
import argparse
import json
import sys

FORMATS = {
    "RGBA8": (1, 1, 4),
    "BC1": (4, 4, 8),
    "BC3": (4, 4, 16),
    "BC5": (4, 4, 16),
    "BC7": (4, 4, 16),
    "ASTC_4x4": (4, 4, 16),
    "ASTC_5x5": (5, 5, 16),
    "ASTC_6x6": (6, 6, 16),
    "ASTC_8x8": (8, 8, 16),
    "ASTC_10x10": (10, 10, 16),
    "ASTC_12x12": (12, 12, 16),
}
MAX_INPUT_BYTES = 1024 * 1024
MAX_TEXTURES = 128
MAX_DIMENSION = 16384
MAX_COPIES = 65536
MAX_SAFE_BYTES = 2**53 - 1
KEYS = {"name", "width", "height", "format", "firstMip", "lastMip", "copies"}


def require_int(value, name, minimum, maximum):
    if type(value) is not int or not minimum <= value <= maximum:
        raise ValueError(f"{name} must be an integer in [{minimum}, {maximum}]")
    return value


def estimate(document):
    if not isinstance(document, dict) or set(document) != {"textures"}:
        raise ValueError("root must contain only textures")
    textures = document["textures"]
    if not isinstance(textures, list) or not 1 <= len(textures) <= MAX_TEXTURES:
        raise ValueError(f"textures must contain 1 to {MAX_TEXTURES} entries")
    seen = set()
    results = []
    for item in textures:
        if not isinstance(item, dict) or set(item) != KEYS:
            raise ValueError("each texture must contain exactly name, width, height, format, firstMip, lastMip and copies")
        name = item["name"]
        if not isinstance(name, str) or not name.strip() or len(name) > 128 or name in seen:
            raise ValueError("texture names must be unique nonempty strings, at most 128 characters")
        seen.add(name)
        width = require_int(item["width"], "width", 1, MAX_DIMENSION)
        height = require_int(item["height"], "height", 1, MAX_DIMENSION)
        copies = require_int(item["copies"], "copies", 1, MAX_COPIES)
        fmt = item["format"]
        if not isinstance(fmt, str) or fmt not in FORMATS:
            raise ValueError("format must be one of " + ", ".join(FORMATS))
        max_mip = max(width, height).bit_length() - 1
        first = require_int(item["firstMip"], "firstMip", 0, max_mip)
        last = require_int(item["lastMip"], "lastMip", first, max_mip)
        bw, bh, block_bytes = FORMATS[fmt]
        mips = []
        for mip in range(first, last + 1):
            w, h = max(1, width >> mip), max(1, height >> mip)
            byte_count = ((w + bw - 1) // bw) * ((h + bh - 1) // bh) * block_bytes
            mips.append({"level": mip, "width": w, "height": h, "bytesPerCopy": byte_count})
        per_copy = sum(level["bytesPerCopy"] for level in mips)
        results.append({"name": name, "format": fmt, "copies": copies, "mips": mips,
                        "bytesPerCopy": per_copy, "logicalBytes": per_copy * copies})
    total = sum(x["logicalBytes"] for x in results)
    if total > MAX_SAFE_BYTES:
        raise ValueError("logical byte total exceeds interoperable JSON integer range")
    return {"textures": results, "logicalBytes": total,
            "limitations": "Encoded texel blocks for declared resident mips only; excludes GPU alignment, sparse tile allocation, staging, metadata, compression containers, mip tail packing, driver overhead, and other resources. Not measured GPU residency or device support."}


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"duplicate JSON key: {key}")
        result[key] = value
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("file", help="JSON input file, or - for stdin")
    args = parser.parse_args()
    try:
        if args.file == "-":
            payload = sys.stdin.buffer.read(MAX_INPUT_BYTES + 1)
        else:
            with open(args.file, "rb") as stream:
                payload = stream.read(MAX_INPUT_BYTES + 1)
        if len(payload) > MAX_INPUT_BYTES:
            raise ValueError("input exceeds 1 MiB")
        document = json.loads(payload, object_pairs_hook=unique_object,
                              parse_constant=lambda _: (_ for _ in ()).throw(ValueError("non-finite JSON value")))
        print(json.dumps(estimate(document), indent=2))
    except (OSError, UnicodeError, ValueError, json.JSONDecodeError) as error:
        print(f"texture budget: {error}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
