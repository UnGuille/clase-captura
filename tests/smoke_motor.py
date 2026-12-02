"""Transcripción real de voz sintética en una instalación nueva de CI."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys

parser = argparse.ArgumentParser()
parser.add_argument("--app", type=Path, required=True)
parser.add_argument("--work", type=Path, required=True)
parser.add_argument("--models", type=Path, required=True)
args = parser.parse_args()
if os.environ.get("CI") != "true":
    raise RuntimeError("Prueba de instalación sólo para CI.")
sys.path.insert(0, str(args.app))
sys.path.insert(0, str(Path(__file__).resolve().parent))
import motor
from integracion import job, verify_exports

args.work.mkdir(parents=True)
voice = args.work / "voz.wav"
subprocess.run(["powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(Path(__file__).with_name("CrearVoz.ps1")), "-Destino", str(voice)], check=True)
original_hash = hashlib.sha256(voice.read_bytes()).hexdigest()
# El helper usa el motor del paquete instalado.
import integracion
integracion.APP = args.app
result = job(args.work, "transcribe", {"source":voice,"model":"tiny","device":"cpu","language":"auto"}, models=args.models, timeout=240)
assert result.get("state") == "done", result
project = Path(result["project"])
verify_exports(project)
assert hashlib.sha256(voice.read_bytes()).hexdigest() == original_hash
assert (project / "audio.flac").is_file()
(args.work / "resultado.json").write_text(json.dumps({"state":"done","exports":["TXT","SRT","JSON","Markdown","DOCX"],"model":"tiny","device":"cpu","source_unchanged":True}), encoding="utf-8")
