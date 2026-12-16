#!/usr/bin/env python3
"""Relocate TDDUP's ASM references to the ASM package shaded by ZombieBuddy 2.3.4.

The bridge was compiled against org.objectweb.asm, but the repository's
ZombieBuddy JAR contains net.bytebuddy.jar.asm. This rewrites only class-file
CONSTANT_Utf8 entries, updating their encoded lengths, and preserves all
other class-file structures and JAR entries.
"""
from __future__ import annotations

import argparse
import os
import struct
import tempfile
import zipfile

OLD_INTERNAL = b"org/objectweb/asm"
NEW_INTERNAL = b"net/bytebuddy/jar/asm"
OLD_BINARY = b"org.objectweb.asm"
NEW_BINARY = b"net.bytebuddy.jar.asm"
MAGIC = b"\xca\xfe\xba\xbe"


def patch_class(data: bytes) -> tuple[bytes, int]:
    if len(data) < 10 or data[:4] != MAGIC:
        raise ValueError("invalid Java class file")
    cp_count = struct.unpack_from(">H", data, 8)[0]
    pos = 10
    entries = bytearray()
    index = 1
    replacements = 0

    while index < cp_count:
        if pos >= len(data):
            raise ValueError("truncated constant pool")
        tag = data[pos]
        entries.append(tag)
        pos += 1

        if tag == 1:  # CONSTANT_Utf8
            if pos + 2 > len(data):
                raise ValueError("truncated UTF-8 length")
            length = struct.unpack_from(">H", data, pos)[0]
            pos += 2
            raw = data[pos:pos + length]
            if len(raw) != length:
                raise ValueError("truncated UTF-8 constant")
            patched = raw.replace(OLD_INTERNAL, NEW_INTERNAL).replace(OLD_BINARY, NEW_BINARY)
            replacements += (patched != raw)
            if len(patched) > 65535:
                raise ValueError("rewritten UTF-8 constant exceeds class-file limit")
            entries.extend(struct.pack(">H", len(patched)))
            entries.extend(patched)
            pos += length
        elif tag in (3, 4):  # Integer, Float
            entries.extend(data[pos:pos + 4]); pos += 4
        elif tag in (5, 6):  # Long, Double (consume two constant-pool slots)
            entries.extend(data[pos:pos + 8]); pos += 8
            index += 1
        elif tag in (7, 8, 16, 19, 20):  # Class, String, MethodType, Module, Package
            entries.extend(data[pos:pos + 2]); pos += 2
        elif tag in (9, 10, 11, 12, 17, 18):  # refs, NameAndType, Dynamic, InvokeDynamic
            entries.extend(data[pos:pos + 4]); pos += 4
        elif tag == 15:  # MethodHandle
            entries.extend(data[pos:pos + 3]); pos += 3
        else:
            raise ValueError(f"unsupported constant-pool tag {tag}")

        if pos > len(data):
            raise ValueError("constant pool extends beyond class file")
        index += 1

    return data[:8] + struct.pack(">H", cp_count) + bytes(entries) + data[pos:], replacements


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("jar")
    parser.add_argument("--output")
    args = parser.parse_args()
    source = os.path.abspath(args.jar)
    output = os.path.abspath(args.output or args.jar)
    total = 0

    fd, temp_path = tempfile.mkstemp(suffix=".jar", dir=os.path.dirname(output))
    os.close(fd)
    try:
        with zipfile.ZipFile(source, "r") as zin, zipfile.ZipFile(temp_path, "w") as zout:
            for info in zin.infolist():
                payload = zin.read(info.filename)
                if info.filename.endswith(".class"):
                    payload, changed = patch_class(payload)
                    total += changed
                zout.writestr(info, payload)

        if total == 0:
            with zipfile.ZipFile(source, "r") as existing:
                already_relocated = any(
                    name.endswith(".class")
                    and (NEW_INTERNAL in existing.read(name) or NEW_BINARY in existing.read(name))
                    for name in existing.namelist()
                )
            if already_relocated:
                print("ASM_ALREADY_RELOCATED=1")
                return
            raise SystemExit("No ASM references found; refusing to emit an unverified JAR.")
        with zipfile.ZipFile(temp_path, "r") as check:
            bad = []
            for name in check.namelist():
                if name.endswith(".class"):
                    raw = check.read(name)
                    if OLD_INTERNAL in raw or OLD_BINARY in raw:
                        bad.append(name)
            if bad:
                raise SystemExit("Unpatched ASM references remain: " + ", ".join(bad))
            broken = check.testzip()
            if broken:
                raise SystemExit("Corrupt JAR entry: " + broken)
        os.replace(temp_path, output)
        print(f"ASM_RELOCATED_CLASS_CONSTANTS={total}")
        print(f"PATCHED_JAR={output}")
    finally:
        if os.path.exists(temp_path):
            os.unlink(temp_path)


if __name__ == "__main__":
    main()
