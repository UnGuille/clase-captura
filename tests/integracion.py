"""Pruebas reales con medios sintéticos. No graba el escritorio salvo --capture-rect."""
from __future__ import annotations
import argparse
import configparser
import json
import os
from pathlib import Path
import subprocess
import sys
import time
import unicodedata
import uuid

APP = Path(__file__).resolve().parents[1]


def read_status(path):
    cp = configparser.ConfigParser(interpolation=None)
    try:
        cp.read(path, encoding="utf-16")
        return dict(cp["estado"]) if cp.has_section("estado") else {}
    except (OSError, configparser.Error):
        return {}


def job(root, action, fields=None, *, stop_after=None, playback=None, models=None, timeout=240, cancel_after=None):
    directory = root / "trabajos" / (action + "-" + uuid.uuid4().hex[:8])
    directory.mkdir(parents=True)
    cp = configparser.ConfigParser(interpolation=None)
    cp["trabajo"] = {"action": action, "project": "", "source": "", "output": str(root / "proyectos"),
        "model": "small", "device": "auto", "language": "es", "audio": "system", "screen": "0", "fps": "20", "limit": "1"}
    cp["trabajo"].update({k: str(v) for k, v in (fields or {}).items()})
    request = directory / "peticion.ini"
    with request.open("w", encoding="utf-16") as stream:
        cp.write(stream)
    heartbeat = directory / "latido"
    heartbeat.touch()
    env = dict(os.environ, CLASE_CAPTURA_DATA=str(root / "datos"))
    if models:
        env["CLASE_CAPTURA_MODELS"] = str(models)
    log = (directory / "proceso.log").open("wb")
    process = subprocess.Popen([sys.executable, str(APP / "motor.py"), str(request)], env=env,
        stdout=log, stderr=log, creationflags=subprocess.CREATE_NO_WINDOW)
    began = time.monotonic()
    recording = None
    try:
        while process.poll() is None:
            heartbeat.touch()
            status = read_status(directory / "estado.ini")
            if cancel_after is not None and time.monotonic()-began >= cancel_after:
                (directory / "cancelar").touch()
            if status.get("state") == "recording" and recording is None:
                recording = time.monotonic()
                if playback:
                    import winsound
                    winsound.PlaySound(str(playback), winsound.SND_FILENAME | winsound.SND_ASYNC)
            if recording is not None and stop_after is not None and time.monotonic()-recording >= stop_after:
                (directory / "detener").touch()
            if time.monotonic()-began > timeout:
                (directory / "cancelar").touch()
                try:
                    process.wait(15)
                except subprocess.TimeoutExpired:
                    process.kill()
                raise AssertionError(f"Tiempo agotado: {action}, {status}")
            time.sleep(.2)
        process.wait()
    finally:
        if process.poll() is None:
            process.kill()
            process.wait()
        log.close()
        if playback:
            import winsound
            winsound.PlaySound(None, 0)
    status = read_status(directory / "estado.ini")
    assert not list(directory.glob("audio-*.f32")), "El audio temporal no se limpió después del trabajo."
    print(json.dumps({"action": action, "exit": process.returncode, "status": status,
        "elapsed": round(time.monotonic()-began, 2), "job": str(directory)}, ensure_ascii=True), flush=True)
    return status


def verify_exports(folder, expect_voice=True):
    data = json.loads((folder / "transcripcion.json").read_text(encoding="utf-8"))
    assert data and all(s["end"] >= s["start"] >= 0 for s in data)
    for name in ("transcripcion.txt", "transcripcion.srt", "segmentos.tsv", "clase.md", "clase.docx"):
        assert (folder / name).stat().st_size > 0, name
    import xml.etree.ElementTree as ET
    from zipfile import ZipFile
    with ZipFile(folder / "clase.docx") as package:
        assert "Transcripción" in " ".join(ET.fromstring(package.read("word/document.xml")).itertext())
    text = " ".join(s["text"] for s in data)
    normalized = "".join(c for c in unicodedata.normalize("NFD", text.lower()) if unicodedata.category(c) != "Mn")
    if expect_voice:
        assert sum(w in normalized for w in ("prueba", "grabacion", "matematicas", "mexico", "cuatro")) >= 2, text
    print(json.dumps({"transcript": text, "segments": len(data), "exports": "OK"}, ensure_ascii=True), flush=True)
    return data


def main():
    p = argparse.ArgumentParser()
    p.add_argument("case", choices=["transcribe", "audio", "mic", "both", "silence", "screen", "negative"])
    p.add_argument("--work", type=Path, required=True)
    p.add_argument("--voice", type=Path, required=True)
    p.add_argument("--models", type=Path, required=True)
    p.add_argument("--device", default="auto")
    p.add_argument("--capture-rect", help="x,y,width,height, sólo de una tarjeta de prueba visible")
    args = p.parse_args()
    root = args.work.resolve()
    root.mkdir(parents=True, exist_ok=True)
    if args.case == "negative":
        bad = root / "archivo-invalido.mp4"
        bad.write_text("Esto no es una grabación.")
        s = job(root, "transcribe", {"source": bad}, models=args.models)
        assert s.get("state") == "error"
        s = job(root, "transcribe", {"source": args.voice}, models=root / "modelos-vacios")
        assert s.get("code") == "model_missing", s
        import wave
        silent = root / "silencio.wav"
        with wave.open(str(silent), "wb") as stream:
            stream.setnchannels(1)
            stream.setsampwidth(2)
            stream.setframerate(16000)
            stream.writeframes(b"\x00\x00" * 32000)
        s = job(root, "transcribe", {"source": silent}, models=args.models)
        assert s.get("code") == "no_speech", s
        s = job(root, "transcribe", {"source": args.voice}, models=args.models, cancel_after=1)
        assert s.get("state") == "cancelled", s
        import imageio_ffmpeg
        no_audio = root / "sin-audio.mp4"
        subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(), "-v", "error", "-y", "-f", "lavfi", "-i", "color=s=96x64:r=5",
            "-t", "1", "-an", "-c:v", "libx264", str(no_audio)], check=True, creationflags=subprocess.CREATE_NO_WINDOW)
        s = job(root, "transcribe", {"source": no_audio}, models=args.models)
        assert s.get("state") == "error" and "pista de audio" in s.get("message", ""), s
        print("NEGATIVE OK", flush=True)
        return
    if args.case == "transcribe":
        source = args.voice
        project = ""
    else:
        fields = {"audio": {"audio": "system", "mic": "mic", "both": "both", "silence": "system", "screen": "system"}[args.case]}
        if args.case == "screen":
            if not args.capture_rect:
                raise ValueError("La prueba de pantalla requiere la región de una tarjeta de prueba visible.")
            fields.update(dict(zip(("x", "y", "width", "height"), args.capture_rect.split(","))))
            fields["screen"] = "1"
        status = job(root, "capture", fields, stop_after=8,
            playback=None if args.case in ("silence", "mic") else args.voice, models=args.models, timeout=60)
        assert status.get("state") == "done", status
        source = Path(status["source"])
        project = status["project"]
        import av
        import imageio_ffmpeg
        raw = subprocess.check_output([imageio_ffmpeg.get_ffmpeg_exe(), "-v", "error", "-i", str(source),
             "-vn", "-ac", "1", "-ar", "16000", "-f", "f32le", "pipe:1"], creationflags=subprocess.CREATE_NO_WINDOW)
        import numpy as np
        samples = np.frombuffer(raw, dtype="<f4")
        rms = float(np.sqrt(np.mean(samples*samples)))
        with av.open(str(source)) as media:
            types = [s.type for s in media.streams]
            duration = media.duration / av.time_base
            if args.case == "screen":
                frame = next(media.decode(video=0)).to_ndarray(format="rgb24")
                means = frame.mean(axis=(0, 1))
                assert frame.shape[:2] == (int(fields["height"]), int(fields["width"]))
                assert means[2]-means[0] > 20 and float(frame.std()) > 10, "No se capturó la tarjeta de prueba."
        print(json.dumps({"media": str(source), "duration": duration, "streams": types, "rms": rms}), flush=True)
        assert "audio" in types and 5 <= duration <= 20
        if args.case == "screen":
            assert "video" in types
        if args.case in ("audio", "both", "screen"):
            assert rms > .001, "El archivo de captura no contiene la voz de prueba."
        if args.case in ("silence", "mic"):
            print("CAPTURE OK", flush=True)
            return
    status = job(root, "transcribe", {"source": source, "project": project, "device": args.device}, models=args.models)
    assert status.get("state") == "done", status
    verify_exports(Path(status["project"]))
    print("INTEGRATION OK", flush=True)


if __name__ == "__main__":
    main()
