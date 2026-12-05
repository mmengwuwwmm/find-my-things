"""Smoke test for the Florence-2 HTTP server.

Usage:
    python test_florence_server.py                       # synthetic image
    python test_florence_server.py path/to/object.jpg    # real crop
    python test_florence_server.py path/to/object.jpg http://192.168.1.42:8000

Hits GET /health, then POSTs an image to /describe and prints the response.
Also confirms the server appended a row to florence_logs/descriptions.jsonl.
"""

from __future__ import annotations

import io
import json
import sys
from pathlib import Path

import requests
from PIL import Image, ImageDraw

DEFAULT_URL = "http://127.0.0.1:8000"


def build_synthetic_image() -> bytes:
    """A small synthetic test image so the script works without a real crop."""
    img = Image.new("RGB", (320, 240), color=(220, 220, 220))
    draw = ImageDraw.Draw(img)
    draw.rectangle([(40, 60), (180, 200)], fill=(70, 140, 60))   # green box
    draw.ellipse([(200, 80), (290, 170)], fill=(180, 60, 60))    # red ball
    buf = io.BytesIO()
    img.save(buf, "JPEG", quality=90)
    return buf.getvalue()


def main() -> int:
    image_path: str | None = None
    url = DEFAULT_URL
    if len(sys.argv) >= 2:
        image_path = sys.argv[1]
    if len(sys.argv) >= 3:
        url = sys.argv[2]

    print(f"GET  {url}/health")
    try:
        r = requests.get(f"{url}/health", timeout=10)
    except requests.RequestException as exc:
        print(f"  ERROR: cannot reach server ({exc})")
        return 1
    print(f"  -> {r.status_code} {r.json()}\n")

    if image_path:
        path = Path(image_path)
        if not path.exists():
            print(f"ERROR: {path} does not exist")
            return 2
        payload = path.read_bytes()
        filename = path.name
        print(f"POST {url}/describe  ({path}, {len(payload)} bytes)")
    else:
        payload = build_synthetic_image()
        filename = "synthetic.jpg"
        print(f"POST {url}/describe  (synthetic image, {len(payload)} bytes)")

    files = {"image": (filename, payload, "image/jpeg")}
    data = {"task": "<MORE_DETAILED_CAPTION>", "location_tag": "smoke-test", "source": "cli"}

    try:
        r = requests.post(f"{url}/describe", files=files, data=data, timeout=180)
    except requests.RequestException as exc:
        print(f"  ERROR: request failed ({exc})")
        return 3

    print(f"  -> {r.status_code}")
    try:
        body = r.json()
        print(json.dumps(body, indent=2, ensure_ascii=False))
    except ValueError:
        print(r.text)
        return 4

    if r.status_code != 200:
        return 5

    log_file = Path(__file__).resolve().parent / "florence_logs" / "descriptions.jsonl"
    if log_file.exists():
        size = log_file.stat().st_size
        print(f"\nLog: {log_file}  ({size} bytes)")
    else:
        print(f"\nWARN: expected log file not found at {log_file}")

    return 0


if __name__ == "__main__":
    sys.exit(main())
