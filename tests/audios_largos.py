"""Prueba de seis minutos con voz al principio, en medio y al final.

--problem-audio es opcional, se lee sin modificarlo y nunca imprime su texto.
"""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import unicodedata
import numpy as np
import imageio_ffmpeg
from integracion import job


def normalized(text):
    return "".join(c for c in unicodedata.normalize("NFD", text.lower()) if unicodedata.category(c) != "Mn")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--voices", type=Path, required=True)
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--models", type=Path, required=True)
    parser.add_argument("--problem-audio", type=Path)
    parser.add_argument("--existing-meeting-project", type=Path, help="Volver a comprobar un resultado sintético ya generado")
    args = parser.parse_args()
    root = args.work.resolve()
    root.mkdir(parents=True, exist_ok=True)
    ffmpeg = imageio_ffmpeg.get_ffmpeg_exe()
    audio = np.zeros(360 * 16000, dtype="<f4")
    for phrase in json.loads((args.voices / "frases.json").read_text(encoding="utf-8-sig")):
        raw = subprocess.check_output([ffmpeg, "-v", "error", "-i", str(args.voices / phrase["file"]),
            "-vn", "-ac", "1", "-ar", "16000", "-f", "f32le", "pipe:1"], creationflags=subprocess.CREATE_NO_WINDOW)
        samples = np.frombuffer(raw, dtype="<f4")
        start = int(phrase["offset"] * 16000)
        audio[start:start+len(samples)] = samples
    pcm = root / "reunion.f32"
    audio.tofile(pcm)
    source = root / "reunión de requisitos de seis minutos.mp4"
    subprocess.run([ffmpeg, "-v", "error", "-y", "-f", "f32le", "-ar", "16000", "-ac", "1", "-i", str(pcm),
        "-f", "lavfi", "-i", "color=c=0x0f0f0f:s=192x108:r=1", "-map", "1:v:0", "-map", "0:a:0", "-shortest",
        "-c:v", "libx264", "-c:a", "aac", str(source)], check=True, creationflags=subprocess.CREATE_NO_WINDOW)
    pcm.unlink()
    if args.existing_meeting_project:
        folder = args.existing_meeting_project.resolve()
        status = {}
    else:
        status = job(root / "reunion", "transcribe", {"source": source, "device": "auto", "language": "auto"}, models=args.models, timeout=480)
        assert status.get("state") == "done", status
        folder = Path(status["project"])
    segments = json.loads((folder / "transcripcion.json").read_text(encoding="utf-8"))
    report = json.loads((folder / "reconocimiento.json").read_text(encoding="utf-8"))
    first = normalized(" ".join(s["text"] for s in segments if s["start"] < 30))
    # Un segmento puede comenzar antes de la pausa y abarcar la frase intermedia.
    middle = normalized(" ".join(s["text"] for s in segments if s["end"] >= 140 and s["start"] <= 175))
    last = normalized(" ".join(s["text"] for s in segments if s["start"] >= 325))
    assert "cliente" in first and "presupuesto" in middle and "facturas" in last, (first, middle, last)
    assert report["completed"] and report["processed_audio_seconds"] >= 359
    assert report["last_text_end"] > 335 and report["segment_count"] >= 12
    assert report["language"] == "es"
    assert "cublas64" not in status.get("warning", "")
    for file in ("transcripcion.txt", "transcripcion.srt", "clase.md", "clase.docx", "audio.flac"):
        assert (folder / file).stat().st_size > 0
    print(json.dumps({"six_minute_meeting": "OK", "report": report}, ensure_ascii=True), flush=True)
    if args.problem_audio:
        digest = hashlib.sha256(args.problem_audio.read_bytes()).hexdigest()
        status = job(root / "audio-reportado", "transcribe", {"source": args.problem_audio, "device": "cpu", "language": "auto"}, models=args.models, timeout=480)
        assert status.get("state") == "done", status
        folder = Path(status["project"])
        report = json.loads((folder / "reconocimiento.json").read_text(encoding="utf-8"))
        assert report["vad_retried"] and report["last_text_end"] > report["audio_seconds"] * .7
        assert report["segment_count"] > 1 and report["language"] == "en"
        assert hashlib.sha256(args.problem_audio.read_bytes()).hexdigest() == digest
        print(json.dumps({"reported_audio": "OK", "report": report}, ensure_ascii=True), flush=True)


if __name__ == "__main__":
    main()
