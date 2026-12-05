"""Local Florence-2 HTTP server for FindMyThings.

The iOS app cannot run Florence-2 natively (the model uses a custom DaViT vision
encoder + a BART-style autoregressive language model loaded via
`trust_remote_code=True`, which does not cleanly convert to Core ML). Instead we
host it here on the dev machine and the Swift `ReasonerService` POSTs cropped
JPEGs to /describe over the local network.

Run:
    pip install -r florence_requirements.txt
    python florence_server.py              # defaults to http://0.0.0.0:8000

Env overrides:
    FLORENCE_MODEL   HuggingFace repo id (default: microsoft/Florence-2-base)
    FLORENCE_TASK    Default task prompt  (default: <MORE_DETAILED_CAPTION>)
    FLORENCE_HOST    Bind host            (default: 0.0.0.0)
    FLORENCE_PORT    Bind port            (default: 8000)
    FLORENCE_DEVICE  Override device      (cpu|mps|cuda, auto-detect if unset)

Logs are written to ./florence_logs/descriptions.jsonl and crop JPEGs to
./florence_logs/crops/ so you can review what the model saw.
"""

from __future__ import annotations

import io
import json
import logging
import os
import time
import uuid
from datetime import datetime
from pathlib import Path
from typing import Any

import torch
import uvicorn
from fastapi import FastAPI, File, Form, UploadFile
from fastapi.responses import JSONResponse
from PIL import Image
from transformers import AutoModelForCausalLM, AutoProcessor

# ---------------------------------------------------------------------------
# Config
# ---------------------------------------------------------------------------
MODEL_NAME = os.getenv("FLORENCE_MODEL", "microsoft/Florence-2-base")
DEFAULT_TASK = os.getenv("FLORENCE_TASK", "<MORE_DETAILED_CAPTION>")
HOST = os.getenv("FLORENCE_HOST", "0.0.0.0")
PORT = int(os.getenv("FLORENCE_PORT", "8000"))

SCRIPT_DIR = Path(__file__).resolve().parent
LOG_DIR = SCRIPT_DIR / "florence_logs"
CROPS_DIR = LOG_DIR / "crops"
LOG_FILE = LOG_DIR / "descriptions.jsonl"
LOG_DIR.mkdir(exist_ok=True)
CROPS_DIR.mkdir(exist_ok=True)

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s | %(levelname)s | %(message)s",
)
log = logging.getLogger("florence-server")

# ---------------------------------------------------------------------------
# Device selection
# ---------------------------------------------------------------------------
def _auto_device() -> str:
    if os.getenv("FLORENCE_DEVICE"):
        return os.environ["FLORENCE_DEVICE"]
    if torch.cuda.is_available():
        return "cuda"
    # MPS works on Apple Silicon but Florence-2 occasionally hits unimplemented
    # ops; we try it first and fall back to CPU at load time if needed.
    if torch.backends.mps.is_available():
        return "mps"
    return "cpu"


DEVICE = _auto_device()
DTYPE = torch.float16 if DEVICE in ("cuda", "mps") else torch.float32

log.info("Loading %s on %s (%s)", MODEL_NAME, DEVICE, DTYPE)

try:
    _model = AutoModelForCausalLM.from_pretrained(
        MODEL_NAME,
        trust_remote_code=True,
        torch_dtype=DTYPE,
    ).to(DEVICE).eval()
except Exception as exc:  # fall back to CPU if the accelerator path blew up
    log.warning("Failed to load on %s (%s). Retrying on CPU.", DEVICE, exc)
    DEVICE = "cpu"
    DTYPE = torch.float32
    _model = AutoModelForCausalLM.from_pretrained(
        MODEL_NAME,
        trust_remote_code=True,
        torch_dtype=DTYPE,
    ).to(DEVICE).eval()

_processor = AutoProcessor.from_pretrained(MODEL_NAME, trust_remote_code=True)
log.info("Model ready.")


# ---------------------------------------------------------------------------
# Inference helpers
# ---------------------------------------------------------------------------
def run_florence(image: Image.Image, task_prompt: str, text_input: str | None = None) -> Any:
    """Run a single Florence-2 task on a PIL image and return the parsed result."""
    prompt = task_prompt if text_input is None else f"{task_prompt}{text_input}"
    inputs = _processor(text=prompt, images=image, return_tensors="pt")
    inputs = {k: v.to(DEVICE, DTYPE if v.dtype == torch.float32 else v.dtype) for k, v in inputs.items()}

    with torch.inference_mode():
        generated_ids = _model.generate(
            input_ids=inputs["input_ids"],
            pixel_values=inputs["pixel_values"],
            max_new_tokens=256,
            num_beams=3,
            do_sample=False,
        )

    generated_text = _processor.batch_decode(generated_ids, skip_special_tokens=False)[0]
    parsed = _processor.post_process_generation(
        generated_text,
        task=task_prompt,
        image_size=(image.width, image.height),
    )
    return parsed


def extract_description(parsed: Any, task: str) -> str:
    """Flatten Florence-2's per-task output into a single human-readable string."""
    if isinstance(parsed, dict):
        value = parsed.get(task, parsed)
        if isinstance(value, str):
            return value.strip()
        # OD / DENSE_REGION_CAPTION etc. return dicts of boxes and labels
        if isinstance(value, dict) and "labels" in value:
            labels = value.get("labels") or []
            if labels:
                return ", ".join(str(x) for x in labels)
        return json.dumps(value, ensure_ascii=False)
    return str(parsed)


def write_log(entry: dict) -> None:
    with LOG_FILE.open("a", encoding="utf-8") as f:
        f.write(json.dumps(entry, ensure_ascii=False) + "\n")


# ---------------------------------------------------------------------------
# FastAPI app
# ---------------------------------------------------------------------------
app = FastAPI(title="Florence-2 Server (FindMyThings)")


@app.get("/health")
def health() -> dict:
    return {
        "status": "ok",
        "model": MODEL_NAME,
        "device": DEVICE,
        "dtype": str(DTYPE),
        "default_task": DEFAULT_TASK,
        "log_file": str(LOG_FILE),
    }


@app.post("/describe")
async def describe(
    image: UploadFile = File(...),
    task: str = Form(DEFAULT_TASK),
    location_tag: str = Form(""),
    source: str = Form("iOS"),
) -> JSONResponse:
    start = time.time()
    raw = await image.read()
    try:
        pil = Image.open(io.BytesIO(raw)).convert("RGB")
    except Exception as exc:
        return JSONResponse({"error": f"bad image: {exc}"}, status_code=400)

    ts = datetime.now().strftime("%Y%m%d-%H%M%S")
    crop_name = f"{ts}_{uuid.uuid4().hex[:8]}.jpg"
    crop_path = CROPS_DIR / crop_name
    pil.save(crop_path, "JPEG", quality=85)

    try:
        parsed = run_florence(pil, task)
        description = extract_description(parsed, task)
    except Exception as exc:
        log.exception("Florence inference failed")
        return JSONResponse({"error": f"inference failed: {exc}"}, status_code=500)

    latency_ms = int((time.time() - start) * 1000)
    entry = {
        "timestamp": datetime.now().isoformat(timespec="seconds"),
        "task": task,
        "description": description,
        "location_tag": location_tag or None,
        "source": source,
        "crop_file": f"crops/{crop_name}",
        "image_size": [pil.width, pil.height],
        "latency_ms": latency_ms,
    }
    write_log(entry)
    log.info("[%s] (%dms) %s", task, latency_ms, description[:100])
    return JSONResponse(entry)


if __name__ == "__main__":
    log.info("Starting Florence-2 server on http://%s:%d", HOST, PORT)
    uvicorn.run(app, host=HOST, port=PORT, log_level="info")
