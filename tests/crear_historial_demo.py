"""Sesiones ficticias para la interfaz en CI, sin datos personales."""
import json
from pathlib import Path
import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import motor

data = Path(sys.argv[1]).resolve()
for index in range(20):
    folder = data / "sesiones" / f"demo-{index:02}"
    folder.mkdir(parents=True)
    (folder / "proyecto.json").write_text(json.dumps({"app": "Captura", "schema": 1, "source": str(folder / "audio.flac"), "title": f"Cliente {index:02} · requisitos", "created_at": "2026-01-01T12:00:00"}), encoding="utf-8")
    (folder / "audio.flac").write_bytes(b"Fixture de historial. No es audio reproducible.")
    (folder / "transcripcion.txt").write_text("Definimos los requisitos del proyecto.", encoding="utf-8")
    (folder / "transcripcion.json").write_text('[{"start":0,"end":2,"text":"Definimos los requisitos del proyecto."}]', encoding="utf-8")
    (folder / "segmentos.tsv").write_text("0\t2\tDefinimos los requisitos del proyecto.\n", encoding="utf-8-sig")
    motor.manifest(folder)

# Evitar que el asistente pida una voz distinta de la que preparó este runner.
data.mkdir(parents=True, exist_ok=True)
(data / "ajustes.ini").write_text("[ajustes]\nmodel=tiny\n", encoding="utf-16")
