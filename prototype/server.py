"""Loopback-only dictation prototype, using whisper.cpp for local recognition."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import threading
import wave
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parent
MODEL = Path(os.environ.get("WHISPER_MODEL", ROOT / "models/ggml-base-q5_1.bin"))
SLOTS = threading.BoundedSemaphore(2)


class EditorHandler(SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(ROOT / "static"), **kwargs)

    def do_POST(self):
        if self.path != "/transcribe":
            self.send_error(404)
            return
        origin = self.headers.get("Origin")
        if origin and urlsplit(origin).netloc != self.headers.get("Host"):
            self.send_error(403)
            return
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            length = 0
        if self.headers.get("Content-Type") != "application/octet-stream" or not 0 < length <= 32_000 * 20 or length % 2:
            self.send_error(400)
            return
        if not SLOTS.acquire(timeout=8):
            self.send_error(503)
            return
        try:
            pcm = self.rfile.read(length)
            with tempfile.TemporaryDirectory() as work:
                source = Path(work) / "voice.wav"
                with wave.open(str(source), "wb") as wav:
                    wav.setparams((1, 2, 16_000, 0, "NONE", ""))
                    wav.writeframes(pcm)
                output = subprocess.run(
                    ["whisper-cli", "-m", str(MODEL), "-l", "en", "-ng", "-t", "4", "-nt", "-np",
                     "-bs", "1", "-bo", "1", "-f", str(source)],
                    check=True, capture_output=True, timeout=30, text=True,
                )
                body = json.dumps({"text": " ".join(output.stdout.split())}, ensure_ascii=False).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        except (subprocess.SubprocessError, OSError):
            self.send_error(503, "Transcription unavailable")
        finally:
            SLOTS.release()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=8769)
    args = parser.parse_args()
    if not MODEL.is_file() or not shutil.which("whisper-cli"):
        parser.exit(1, "Install whisper-cli and place the model in prototype/models (see README).\n")
    print(f"http://127.0.0.1:{args.port}", flush=True)
    ThreadingHTTPServer(("127.0.0.1", args.port), EditorHandler).serve_forever()
