"""Horas de voz continua con un tope de memoria por proceso, como en un equipo de 8 GB ocupado.

A diferencia de reunion_tres_horas.py (casi todo silencio), aquí se habla de principio a fin.
"""
import argparse
import configparser
import ctypes
import json
import os
from pathlib import Path
import subprocess
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import motor
import numpy as np


def limit_memory(gigabytes):
    """Los procesos hijos heredan el tope; superarlo falla igual que quedarse sin RAM."""
    from ctypes import wintypes as w

    class Limits(ctypes.Structure):
        _fields_ = [("times", ctypes.c_int64 * 2), ("flags", w.DWORD), ("working", ctypes.c_size_t * 2), ("active", w.DWORD),
                    ("affinity", ctypes.c_size_t), ("priority", w.DWORD), ("scheduling", w.DWORD), ("io", ctypes.c_uint64 * 6),
                    ("process", ctypes.c_size_t), ("job", ctypes.c_size_t), ("peak_process", ctypes.c_size_t), ("peak_job", ctypes.c_size_t)]

    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    kernel.CreateJobObjectW.restype = w.HANDLE
    kernel.SetInformationJobObject.argtypes = [w.HANDLE, ctypes.c_int, ctypes.c_void_p, w.DWORD]
    kernel.GetCurrentProcess.restype = w.HANDLE
    kernel.AssignProcessToJobObject.argtypes = [w.HANDLE, w.HANDLE]
    handle = kernel.CreateJobObjectW(None, None)
    limits = Limits(flags=0x100, process=int(gigabytes * 1024 ** 3))  # JOB_OBJECT_LIMIT_PROCESS_MEMORY
    if not kernel.SetInformationJobObject(handle, 9, ctypes.byref(limits), ctypes.sizeof(limits)) or \
            not kernel.AssignProcessToJobObject(handle, kernel.GetCurrentProcess()):
        raise ctypes.WinError(ctypes.get_last_error())
    return handle


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--voces", type=Path, required=True, help="Carpeta creada por CrearReunionLarga.ps1")
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--models", type=Path, required=True)
    parser.add_argument("--horas", type=float, default=3)
    parser.add_argument("--memoria", type=float, default=2.0, help="GB como máximo por proceso")
    args = parser.parse_args()
    work = args.work.resolve()
    (work / "trabajo").mkdir(parents=True)
    pieces = []
    for phrase in json.loads((args.voces / "frases.json").read_text(encoding="utf-8-sig")):
        raw = subprocess.check_output([motor.ffmpeg(), "-v", "error", "-i", str(args.voces / phrase["file"]),
                                       "-ac", "1", "-ar", "16000", "-f", "s16le", "pipe:1"], creationflags=motor.HIDDEN)
        pieces += [np.frombuffer(raw, dtype="<i2"), np.zeros(6400, dtype="<i2")]
    lap = np.concatenate(pieces)
    laps = max(1, round(args.horas * 3600 * 16000 / len(lap)))
    source = work / "junta.flac"
    encoder = subprocess.Popen([motor.ffmpeg(), "-v", "error", "-y", "-f", "s16le", "-ar", "16000", "-ac", "1", "-i", "pipe:0", str(source)],
                               stdin=subprocess.PIPE, creationflags=motor.HIDDEN)
    for _ in range(laps):
        encoder.stdin.write(lap.tobytes())
    encoder.stdin.close()
    assert encoder.wait() == 0
    request = work / "trabajo" / "peticion.ini"
    cp = configparser.ConfigParser(interpolation=None)
    cp["trabajo"] = {"action": "transcribe", "source": str(source), "project": "", "output": str(work / "sesiones"),
                     "model": "small", "device": "cpu", "language": "auto", "vad": "1"}
    with request.open("w", encoding="utf-16") as stream:
        cp.write(stream)
    environment = dict(os.environ, CLASE_CAPTURA_DATA=str(work / "datos"), CLASE_CAPTURA_MODELS=str(args.models.resolve()))
    handle = limit_memory(args.memoria)
    began = time.monotonic()
    process = subprocess.Popen([sys.executable, str(Path(motor.__file__)), str(request)], env=environment, creationflags=motor.HIDDEN)
    while process.poll() is None:
        (work / "trabajo" / "latido").touch()
        time.sleep(1)
    status = configparser.ConfigParser(interpolation=None)
    status.read(work / "trabajo" / "estado.ini", encoding="utf-16")
    status = dict(status["estado"])
    assert status["state"] == "done", status
    folder = Path(status["project"])
    text = (folder / "transcripcion.txt").read_text(encoding="utf-8").lower()
    report = json.loads((folder / "reconocimiento.json").read_text(encoding="utf-8"))
    found = text.count("facturas")
    result = {"horas_audio": round(report["audio_seconds"] / 3600, 2), "minutos_reales": round((time.monotonic() - began) / 60, 1),
              "bloques": report["blocks"], "frases": report["segment_count"], "repeticiones": laps, "frase_final_encontrada": found,
              "ultimo_texto_segundos_antes_del_final": round(report["audio_seconds"] - report["last_text_end"], 1)}
    print(json.dumps(result, ensure_ascii=False), flush=True)
    assert found >= laps * .95 and result["ultimo_texto_segundos_antes_del_final"] < 10, result
    del handle


if __name__ == "__main__":
    main()
