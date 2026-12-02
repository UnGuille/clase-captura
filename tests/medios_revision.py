"""Importación real de distintos contenedores y revisión opcional con Ollama local.

Usa sólo una muestra sintética; no graba ni importa archivos personales.
"""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import motor
from integracion import job, verify_exports


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--voice", type=Path, required=True)
    parser.add_argument("--models", type=Path, required=True)
    parser.add_argument("--ai", action="store_true", help="Requiere Ollama abierto y un modelo local ya instalado")
    args = parser.parse_args()
    root = args.work.resolve()
    root.mkdir(parents=True, exist_ok=True)
    ffmpeg = motor.ffmpeg()
    samples = [("mp4", "aac"), ("mkv", "flac"), ("webm", "libopus"), ("mp3", "libmp3lame"), ("m4a", "aac")]
    results = []
    for extension, codec in samples:
        source = root / ("Clase con espacios y acentos áé." + extension)
        command = [ffmpeg, "-v", "error", "-y", "-i", str(args.voice.resolve())]
        if extension in ("mp4", "mkv", "webm"):
            command += ["-f", "lavfi", "-i", "color=c=0x272727:s=96x64:r=5", "-map", "1:v:0", "-map", "0:a:0",
                        "-c:v", "libvpx-vp9" if extension == "webm" else "libx264", "-shortest"]
        command += ["-c:a", codec, str(source)]
        subprocess.run(command, check=True, creationflags=subprocess.CREATE_NO_WINDOW)
        digest = hashlib.sha256(source.read_bytes()).hexdigest()
        result = job(root / extension, "transcribe", {"source": source, "device": "cpu", "context": "Clase de matemáticas y geografía",
            "vocabulary": "México, Ciudad de México"}, models=args.models)
        assert result.get("state") == "done", result
        folder = Path(result["project"])
        verify_exports(folder)
        audio = folder / "audio.flac"
        assert Path(result["source"]) == audio and audio.is_file()
        assert not any(folder.glob("*.mp4")) and not any(folder.glob("*.mkv")) and not any(folder.glob("*.webm"))
        assert hashlib.sha256(source.read_bytes()).hexdigest() == digest, "Se modificó el archivo de origen"
        manifest = json.loads((folder / "proyecto.json").read_text(encoding="utf-8"))
        assert Path(manifest["source"]) == audio and manifest["title"] == source.name
        import av
        with av.open(str(audio)) as media:
            assert len(media.streams) == 1 and media.streams[0].type == "audio"
            assert media.streams[0].sample_rate == 16000 and media.streams[0].codec_context.channels == 1
        original = json.loads((folder / "transcripcion-original.json").read_text(encoding="utf-8"))
        assert original == json.loads((folder / "transcripcion.json").read_text(encoding="utf-8"))
        # La escucha usa la copia propia aunque el archivo externo cambie de sitio.
        moved = source.with_name(source.name + ".movido")
        source.rename(moved)
        try:
            check_dir = root / (extension + "-copia-audio")
            check_dir.mkdir()
            request = type("AudioCheck", (), {"directory": check_dir, "args": {}, "publish": lambda *a, **k: None, "check": lambda *a: None})()
            pcm = motor.prepare_audio(request, audio)
            assert pcm.stat().st_size > 3200
            pcm.unlink()
        finally:
            moved.rename(source)
        results.append(folder)
        print("AUDIO AUTÓNOMO OK", extension, flush=True)
    if args.ai:
        folder = results[0]
        before = (folder / "transcripcion.json").read_bytes()
        original = (folder / "transcripcion-original.json").read_bytes()
        result = job(root / "ia", "polish", {"project": folder, "context": "Matemáticas y geografía de México"}, timeout=240)
        assert result.get("state") == "done", result
        assert (folder / "transcripcion.json").read_bytes() == before, "La revisión se aplicó sin aprobación"
        proposal = json.loads((folder / "revision-ia.json").read_text(encoding="utf-8"))
        assert proposal["model"] and "cloud" not in proposal["model"]
        result = job(root / "ia", "apply_polish", {"project": folder})
        assert result.get("state") == "done", result
        assert (folder / "transcripcion-original.json").read_bytes() == original
        assert [(s["start"], s["end"]) for s in json.loads(before)] == [(s["start"], s["end"]) for s in proposal["segments"]]
        print("REVISIÓN LOCAL Y ORIGINAL OK", flush=True)
    print("MEDIOS OK", flush=True)


if __name__ == "__main__":
    main()
