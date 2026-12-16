"""Junta sintética de 3 horas: memoria acotada por bloques y reanudación tras un cierre del proceso de voz.

Sólo Windows (usa una voz SAPI instalada). Ejemplo:
  .\\.venv\\Scripts\\python.exe .\\tests\\reunion_tres_horas.py --work .\\tests\\artifacts\\tres-horas ^
      --models "$env:LOCALAPPDATA\\ClaseCaptura\\modelos" --matar-una-vez
"""
from __future__ import annotations
import argparse
import json
from pathlib import Path
import re
import subprocess
import threading
import time
import unicodedata
import numpy as np
import imageio_ffmpeg
from integracion import job

FRASES = [
    (12, "Buenos días, empezamos la junta con el presupuesto del cliente."),
    (598, "Esta frase cae justo donde termina el primer bloque de diez minutos."),
    (5400, "A la mitad de la reunión acordamos revisar las facturas."),
    (10740, "Para terminar, la próxima junta será el viernes."),
]
DURACION = 3 * 3600


def normalized(text):
    return "".join(c for c in unicodedata.normalize("NFD", text.lower()) if unicodedata.category(c) != "Mn")


def voz(texto: str, destino: Path):
    script = ("$v = New-Object -ComObject SAPI.SpVoice; foreach ($x in $v.GetVoices()) { "
              "if ($x.GetAttribute('Language') -match '(?i)(40a|80a|c0a)') { $v.Voice = $x } }; "
              "$s = New-Object -ComObject SAPI.SpFileStream; $s.Format.Type = 22; "
              f"$s.Open('{destino}', 3); $v.AudioOutputStream = $s; $v.Rate = -1; [void]$v.Speak('{texto}'); $s.Close()")
    subprocess.run(["powershell.exe", "-NoProfile", "-Command", script], check=True, creationflags=subprocess.CREATE_NO_WINDOW)


def matar_proceso_de_voz(raiz: Path, avisos: list):
    """Cierra a la fuerza el proceso --decode cuando ya guardó dos bloques, como haría un fallo nativo."""
    while True:
        for checkpoint in raiz.glob("trabajos/*/bloques.jsonl"):
            if len(checkpoint.read_text(encoding="utf-8").splitlines()) >= 2:
                salida = subprocess.run(["powershell.exe", "-NoProfile", "-Command",
                    "Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like '*--decode*' -and $_.CommandLine -like '*"
                    + str(checkpoint.parent) + "*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force; $_.ProcessId }"],
                    capture_output=True, text=True, creationflags=subprocess.CREATE_NO_WINDOW)
                if salida.stdout.strip():
                    avisos.append(salida.stdout.strip())
                    return
        time.sleep(1)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--models", type=Path, required=True)
    parser.add_argument("--matar-una-vez", action="store_true", help="Forzar un cierre del proceso de voz a mitad del trabajo")
    args = parser.parse_args()
    root = args.work.resolve()
    root.mkdir(parents=True, exist_ok=True)
    ffmpeg = imageio_ffmpeg.get_ffmpeg_exe()
    rng = np.random.default_rng(7)
    audio = (rng.standard_normal(DURACION * 16000) * .0008).astype("<f4")  # ruido de sala muy bajo
    for i, (inicio, texto) in enumerate(FRASES):
        wav = root / f"frase{i}.wav"
        wav.unlink(missing_ok=True)
        voz(texto, wav)
        raw = subprocess.check_output([ffmpeg, "-v", "error", "-i", str(wav), "-ac", "1", "-ar", "16000", "-f", "f32le", "pipe:1"],
                                      creationflags=subprocess.CREATE_NO_WINDOW)
        muestras = np.frombuffer(raw, dtype="<f4")
        audio[inicio * 16000:inicio * 16000 + len(muestras)] += muestras
    pcm = root / "reunion.f32"
    audio.tofile(pcm)
    del audio
    fuente = root / "junta de tres horas.flac"
    fuente.unlink(missing_ok=True)
    subprocess.run([ffmpeg, "-v", "error", "-f", "f32le", "-ar", "16000", "-ac", "1", "-i", str(pcm), "-sample_fmt", "s16", str(fuente)],
                   check=True, creationflags=subprocess.CREATE_NO_WINDOW)
    pcm.unlink()
    avisos = []
    if args.matar_una_vez:
        threading.Thread(target=matar_proceso_de_voz, args=(root, avisos), daemon=True).start()
    status = job(root, "transcribe", {"source": fuente, "device": "cpu", "language": "auto"}, models=args.models, timeout=3600)
    assert status.get("state") == "done", status
    folder = Path(status["project"])
    segments = json.loads((folder / "transcripcion.json").read_text(encoding="utf-8"))
    report = json.loads((folder / "reconocimiento.json").read_text(encoding="utf-8"))
    texto = normalized(" ".join(s["text"] for s in segments))
    for palabra in ("presupuesto", "bloque", "facturas", "viernes"):
        assert palabra in texto, (palabra, texto)
    tardias = [s for s in segments if s["start"] > 10700]
    assert tardias and abs(tardias[0]["start"] - 10740) < 5, tardias
    assert report["blocks"] >= 17 and report["processed_audio_seconds"] >= DURACION - 1 and report["language"] == "es", report
    trabajo = next(root.glob("trabajos/*/diagnostico.log")).parent
    diagnostico = (trabajo / "diagnostico.log").read_text(encoding="utf-8")
    picos = [float(x) for x in re.findall(r"pico ([\d.]+) GB", diagnostico)]
    if args.matar_una_vez:
        assert avisos, "No se llegó a cerrar el proceso de voz"
        assert "Reanudando en cpu" in diagnostico and "terminó sin resultado" in diagnostico, diagnostico[-2000:]
    print(json.dumps({"tres_horas": "OK", "frases": len(segments), "pico_memoria_gb": max(picos),
                      "proceso_cerrado": avisos, "reporte": report}, ensure_ascii=False), flush=True)


if __name__ == "__main__":
    main()
