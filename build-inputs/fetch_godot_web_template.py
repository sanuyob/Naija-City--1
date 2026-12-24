#!/usr/bin/env python3
"""Fetch only Godot 4.8's Web no-threads template using HTTP byte ranges."""
import struct
import urllib.request
import zlib
from pathlib import Path

URL = "https://godot-releases.nbg1.your-objectstorage.com/4.8-stable/Godot_v4.8-stable_export_templates.tpz"

def request(url, method="GET", byte_range=None):
    headers = {"User-Agent": "UrbanStrike-CI/1.0"}
    if byte_range:
        headers["Range"] = f"bytes={byte_range[0]}-{byte_range[1]}"
    req = urllib.request.Request(url, headers=headers, method=method)
    with urllib.request.urlopen(req, timeout=90) as response:
        data = response.read() if method != "HEAD" else b""
        normalized = {key.lower(): value for key, value in response.headers.items()}
        return response.status, normalized, data

def fetch_range(url, start, end, total):
    status, headers, data = request(url, byte_range=(start, end))
    if status != 206:
        raise RuntimeError(f"Expected HTTP 206 for range {start}-{end}; got {status}")
    expected = f"bytes {start}-{end}/{total}"
    if headers.get("content-range", "") != expected:
        raise RuntimeError(f"Unexpected Content-Range: {headers.get('content-range')!r}")
    if len(data) != end - start + 1:
        raise RuntimeError(f"Short range response: {len(data)} bytes")
    return data

def extract_entry(tail, filename, total):
    pos = 0
    while True:
        pos = tail.find(b"PK\x01\x02", pos)
        if pos < 0:
            break
        if pos + 46 > len(tail):
            break
        fields = struct.unpack("<IHHHHHHIIIHHHHHII", tail[pos:pos + 46])
        name_len, extra_len, comment_len = fields[10:13]
        name = tail[pos + 46:pos + 46 + name_len].decode("utf-8", "replace")
        if name == filename:
            compressed_size, uncompressed_size = fields[8], fields[9]
            local_offset, method = fields[16], fields[4]
            local_header = fetch_range(URL, local_offset, local_offset + 29, total)
            local = struct.unpack("<IHHHHHIIIHH", local_header)
            if local[0] != 0x04034B50:
                raise RuntimeError(f"Invalid local ZIP header for {filename}")
            data_start = local_offset + 30 + local[9] + local[10]
            compressed = fetch_range(URL, data_start, data_start + compressed_size - 1, total)
            if method == 0:
                result = compressed
            elif method == 8:
                result = zlib.decompress(compressed, -15)
            else:
                raise RuntimeError(f"Unsupported ZIP compression method {method}")
            if len(result) != uncompressed_size:
                raise RuntimeError(f"Size mismatch for {filename}")
            return result
        pos += 46 + name_len + extra_len + comment_len
    raise RuntimeError(f"Could not find {filename} in the TPZ central directory")

def main():
    status, headers, _ = request(URL, method="HEAD")
    if status != 200:
        raise RuntimeError(f"Godot template archive returned HTTP {status}")
    total = int(headers.get("content-length", "0"))
    if total < 100_000_000:
        raise RuntimeError(f"Unexpected archive size: {total}")
    tail_size = min(131072, total)
    tail = fetch_range(URL, total - tail_size, total - 1, total)
    web_template = extract_entry(tail, "templates/web_nothreads_release.zip", total)
    version = extract_entry(tail, "templates/version.txt", total)
    destination = Path.home() / ".local/share/godot/export_templates/4.8.stable"
    destination.mkdir(parents=True, exist_ok=True)
    (destination / "web_nothreads_release.zip").write_bytes(web_template)
    (destination / "version.txt").write_bytes(version)
    print(f"Installed Godot {version.decode().strip()} Web template ({len(web_template):,} bytes)")
    print(f"Fetched only about {len(tail) + len(web_template) + len(version):,} bytes from the {total:,}-byte TPZ")

if __name__ == "__main__":
    main()
