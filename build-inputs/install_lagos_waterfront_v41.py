#!/usr/bin/env python3
"""Rebuild the compressed Lagos Waterfront GLB parts into the Godot project.

Run from the repository root:
    python build-inputs/install_lagos_waterfront_v41.py
"""
from __future__ import annotations

import argparse
import gzip
import hashlib
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PARTS_DIR = ROOT / "build-inputs" / "lagos-waterfront-v41" / "parts"
OUTPUT = ROOT / "godot-project" / "assets" / "environment" / "LagosWaterfront_v41.glb"
EXPECTED_SIZE = 94_773_944
EXPECTED_SHA256 = "496aa4691bad62b32e2166eb745d70da3a65d2b7e864454ba3c9619e23aea824"
EXPECTED_PARTS = 31


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(8 * 1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--force", action="store_true", help="replace an existing output file")
    args = parser.parse_args()

    parts = sorted(PARTS_DIR.glob("part_*"))
    if len(parts) != EXPECTED_PARTS:
        raise SystemExit(
            f"Expected {EXPECTED_PARTS} archive parts in {PARTS_DIR}, found {len(parts)}."
        )

    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    if OUTPUT.exists() and not args.force:
        existing_size = OUTPUT.stat().st_size
        existing_hash = sha256_file(OUTPUT)
        if existing_size == EXPECTED_SIZE and existing_hash == EXPECTED_SHA256:
            print(f"Already installed and verified: {OUTPUT}")
            return 0
        raise SystemExit(
            f"{OUTPUT} already exists but does not match the expected checksum. "
            "Use --force to replace it."
        )

    compressed_tmp = OUTPUT.with_suffix(".glb.gz.tmp")
    output_tmp = OUTPUT.with_suffix(".glb.tmp")
    try:
        with compressed_tmp.open("wb") as archive:
            for part in parts:
                with part.open("rb") as source:
                    shutil.copyfileobj(source, archive, length=1024 * 1024)

        with gzip.open(compressed_tmp, "rb") as source, output_tmp.open("wb") as target:
            shutil.copyfileobj(source, target, length=8 * 1024 * 1024)

        actual_size = output_tmp.stat().st_size
        actual_hash = sha256_file(output_tmp)
        if actual_size != EXPECTED_SIZE or actual_hash != EXPECTED_SHA256:
            raise RuntimeError(
                "Reconstructed GLB failed verification: "
                f"size={actual_size}, sha256={actual_hash}"
            )

        output_tmp.replace(OUTPUT)
        print(f"Installed and verified: {OUTPUT}")
        print(f"Size: {actual_size:,} bytes")
        print(f"SHA-256: {actual_hash}")
        print("Open scenes/lagos_waterfront_environment.tscn in Godot.")
        return 0
    finally:
        compressed_tmp.unlink(missing_ok=True)
        output_tmp.unlink(missing_ok=True)


if __name__ == "__main__":
    sys.exit(main())
