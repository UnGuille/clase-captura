"""Comprobación sin red para el asistente de preparación de Captura."""
from __future__ import annotations
import argparse
import importlib
import json
import os
from pathlib import Path
import struct
import subprocess
import sys

MODULES = ("av", "numpy", "soundcard", "soundfile", "imageio_ffmpeg", "faster_whisper")


def check(model="", models=None):
    result = {"core_ready": False, "model_ready": not bool(model), "missing": [], "model": model}
    if not (3, 11) <= sys.version_info[:2] <= (3, 12) or struct.calcsize("P") != 8:
        return {**result, "code": "python_incompatible", "message": "Hace falta un componente compatible de 64 bits."}
    for name in MODULES:
        try:
            importlib.import_module(name)
        except Exception as exc:
            result["missing"].append({"module": name, "detail": str(exc)})
    if result["missing"]:
        return {**result, "code": "dependencies_missing", "message": "Faltan componentes para grabar o transcribir."}
    try:
        from imageio_ffmpeg import get_ffmpeg_exe
        subprocess.run([get_ffmpeg_exe(), "-version"], check=True, stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL, timeout=15, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    except Exception as exc:
        return {**result, "code": "ffmpeg_unavailable", "message": "No se pudo iniciar el lector de audio y video.", "detail": str(exc)}
    result["core_ready"] = True
    if model:
        try:
            from faster_whisper.utils import download_model
            folder = Path(download_model(model, cache_dir=str(models), local_files_only=True))
            result["model_ready"] = all((folder / name).is_file() and (folder / name).stat().st_size > 0
                for name in ("model.bin", "config.json", "tokenizer.json"))
        except Exception:
            result["model_ready"] = False
    if not result["model_ready"]:
        return {**result, "code": "model_missing", "message": "Sólo falta descargar la voz para transcribir."}
    return {**result, "code": "ready", "message": "Todo listo para grabar y transcribir."}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--model", default="")
    parser.add_argument("--models", type=Path, default=Path(os.environ.get("LOCALAPPDATA", str(Path.home()))) / "ClaseCaptura" / "modelos")
    parser.add_argument("--download", action="store_true")
    args = parser.parse_args()
    allowed = {"tiny", "base", "small", "medium", "large-v3-turbo", "large-v3"}
    if args.model and args.model not in allowed:
        raise ValueError("Elige uno de los modelos de voz disponibles.")
    if args.download:
        if not args.model:
            raise ValueError("Falta el modelo de voz.")
        from faster_whisper.utils import download_model
        folder = download_model(args.model, cache_dir=str(args.models), local_files_only=False)
        if not (Path(folder) / "model.bin").is_file():
            raise RuntimeError("La descarga no quedó completa. Vuelve a intentarlo.")
    print(json.dumps(check(args.model, args.models), ensure_ascii=True), flush=True)


if __name__ == "__main__":
    main()
