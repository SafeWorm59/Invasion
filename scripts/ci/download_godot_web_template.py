#!/usr/bin/env python3
"""Extract the Godot Web release template using HTTP range requests."""

from __future__ import annotations

import json
import os
import re
import subprocess
import struct
import sys
import tempfile
import zlib
from pathlib import Path

VERSION = os.environ.get("GODOT_VERSION", "4.7-stable")
VERSION_CONFIG = VERSION.replace("-", ".")
TARGET_NAMES = [
	"templates/web_nothreads_debug.zip",
	"templates/web_nothreads_release.zip",
]
OUTPUT_DIR = Path(sys.argv[1])
MIRRORLIST_URL = f"https://godotengine.org/mirrorlist/{VERSION_CONFIG}.json"
EOCD = b"PK\x05\x06"
CENTRAL = b"PK\x01\x02"
LOCAL = b"PK\x03\x04"


def run_curl(args: list[str]) -> bytes:
	result = subprocess.run(
		["curl", "--fail", "--location", "--silent", "--show-error", "--retry", "3", *args],
		check=True,
		capture_output=True,
		timeout=120,
	)
	return result.stdout


def fetch_range(url: str, start: int, end: int) -> bytes:
	file_descriptor, body_path = tempfile.mkstemp()
	os.close(file_descriptor)
	try:
		status = run_curl([
			"--header", f"Range: bytes={start}-{end}",
			"--output", body_path,
			"--write-out", "%{http_code}",
			url,
		]).decode("ascii")
		if status != "206":
			raise RuntimeError(f"Mirror did not honor byte range {start}-{end} (HTTP {status}).")
		return Path(body_path).read_bytes()
	finally:
		Path(body_path).unlink(missing_ok=True)


def extract_entry(url: str, target_name: str) -> bytes:
	headers = run_curl(["--head", url]).decode("latin-1")
	content_lengths = re.findall(r"(?im)^content-length:\s*(\d+)\s*$", headers)
	if not content_lengths:
		raise RuntimeError("Could not determine the size of the official template archive.")
	archive_size = int(content_lengths[-1])

	tail_start = max(0, archive_size - 65_536)
	tail = fetch_range(url, tail_start, archive_size - 1)
	eocd_position = tail.rfind(EOCD)
	if eocd_position < 0:
		raise RuntimeError("Could not locate the export-template archive directory.")

	(_, disk, cd_disk, disk_entries, entry_count, cd_size, cd_offset, comment_size) = struct.unpack_from(
		"<4s4H2IH", tail, eocd_position
	)
	if disk != 0 or cd_disk != 0 or disk_entries != entry_count:
		raise RuntimeError("Multi-disk export-template ZIP archives are unsupported.")
	if entry_count == 0xFFFF or cd_offset == 0xFFFFFFFF or cd_size == 0xFFFFFFFF:
		raise RuntimeError("ZIP64 export-template archives are unsupported by this downloader.")

	if cd_offset >= tail_start:
		central = tail[cd_offset - tail_start : cd_offset - tail_start + cd_size]
	else:
		central = fetch_range(url, cd_offset, cd_offset + cd_size - 1)

	position = 0
	entry = None
	for _ in range(entry_count):
		if central[position : position + 4] != CENTRAL:
			raise RuntimeError("Invalid central directory entry in the template archive.")
		values = struct.unpack_from("<4s6H3I5H2I", central, position)
		method, crc, compressed_size, uncompressed_size = values[4], values[7], values[8], values[9]
		name_size, extra_size, file_comment_size = values[10], values[11], values[12]
		local_offset = values[16]
		name_start = position + 46
		name = central[name_start : name_start + name_size].decode("utf-8")
		if name == target_name:
			entry = (method, crc, compressed_size, uncompressed_size, local_offset)
			break
		position += 46 + name_size + extra_size + file_comment_size

	if entry is None:
		raise RuntimeError(f"Template entry was not found: {target_name}")
	method, expected_crc, compressed_size, uncompressed_size, local_offset = entry
	local_header = fetch_range(url, local_offset, local_offset + 29)
	if local_header[:4] != LOCAL:
		raise RuntimeError("Invalid local file header for the Web template.")
	name_size, extra_size = struct.unpack_from("<HH", local_header, 26)
	data_start = local_offset + 30 + name_size + extra_size
	compressed = fetch_range(url, data_start, data_start + compressed_size - 1)
	if method == 0:
		content = compressed
	elif method == 8:
		content = zlib.decompress(compressed, -15)
	else:
		raise RuntimeError(f"Unsupported Web template compression method: {method}")
	if len(content) != uncompressed_size or (zlib.crc32(content) & 0xFFFFFFFF) != expected_crc:
		raise RuntimeError("Downloaded Web template failed its ZIP size or CRC check.")
	return content


def main() -> None:
	mirror_data = json.loads(run_curl([MIRRORLIST_URL]).decode("utf-8"))
	mirrors = mirror_data.get("mirrors", [])
	if not mirrors:
		raise RuntimeError(f"No official Godot template mirror is listed for {VERSION_CONFIG}.")

	archive_url = str(mirrors[0]["url"])
	OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
	for target_name in TARGET_NAMES:
		output_path = OUTPUT_DIR / target_name.rsplit("/", 1)[1]
		output_path.write_bytes(extract_entry(archive_url, target_name))
		print(f"Installed {target_name} for Godot {VERSION_CONFIG}: {output_path}")


if __name__ == "__main__":
	main()
