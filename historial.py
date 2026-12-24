"""Catálogo local de sesiones. Eliminar mueve a una papelera recuperable."""
from __future__ import annotations
from contextlib import contextmanager
import configparser
import datetime as dt
import json
import os
from pathlib import Path
import re
import stat
import sys
import time
import uuid

TRASH = ".papelera-captura"
TRASH_INFO = ".captura-papelera.json"
APP = "Captura"
TEXT_FILES = ("transcripcion.json", "transcripcion.txt", "transcripcion.srt", "segmentos.tsv",
    "transcripcion-original.json", "transcripcion-original.txt", "transcripcion-parcial.jsonl",
    "revision-ia.json", "revision-ia.tsv", "apuntes.md", "apuntes-parciales.md", "clase.md", "clase.docx")
AUDIO_FILES = ("audio.flac", "grabacion.m4a", "grabacion.mp4", "_captura")


def atomic(path: Path, text: str, encoding="utf-8"):
    temporary = path.with_name(path.name + "." + uuid.uuid4().hex + ".tmp")
    try:
        temporary.write_text(text, encoding=encoding)
        deadline = time.monotonic() + 2
        while True:
            try:
                os.replace(temporary, path)
                return
            except PermissionError:
                if time.monotonic() >= deadline:
                    raise
                time.sleep(.05)
    finally:
        temporary.unlink(missing_ok=True)


def key(path):
    return os.path.normcase(str(Path(path).resolve()))


def redirect(path: Path):
    try:
        info = path.lstat()
    except FileNotFoundError:
        return False
    return stat.S_ISLNK(info.st_mode) or getattr(info, "st_reparse_tag", 0) in (0xA0000003, 0xA000000C)


def read_ini(path: Path):
    cp = configparser.ConfigParser(interpolation=None)
    raw = path.read_bytes()
    encoding = "utf-16" if raw.startswith((b"\xff\xfe", b"\xfe\xff")) else "utf-8-sig"
    try:
        text = raw.decode(encoding)
    except UnicodeDecodeError:
        text = raw.decode("mbcs" if os.name == "nt" else "cp1252")
    cp.read_string(text)
    return cp


def forbidden(folder: Path, data: Path):
    home = Path.home().resolve()
    protected = {home, home / "Documents", home / "OneDrive" / "Documents", data.resolve(), Path(__file__).resolve().parent}
    return folder in protected or folder == Path(folder.anchor) or (folder / ".git").exists() or ".git" in folder.parts or ".venv" in folder.parts


def validate_project(path, data: Path, *, in_trash=False):
    candidate = Path(path)
    if redirect(candidate):
        raise ValueError("No se puede modificar una sesión mediante un enlace a otra carpeta.")
    folder = candidate.resolve(strict=True)
    if forbidden(folder, data) or (TRASH in folder.parts and not in_trash):
        raise ValueError("Esta carpeta está protegida y no se puede modificar desde el historial.")
    manifest = folder / "proyecto.json"
    if not folder.is_dir() or not manifest.is_file() or redirect(manifest) or manifest.stat().st_size > 1024 * 1024:
        raise ValueError("La carpeta no contiene una sesión válida de Captura.")
    doc = json.loads(manifest.read_text(encoding="utf-8-sig"))
    if not isinstance(doc, dict) or type(doc.get("schema")) is not int or doc["schema"] != 1 or not isinstance(doc.get("source"), str):
        raise ValueError("La carpeta no contiene una sesión válida de Captura.")
    if doc.get("app", APP) != APP or (doc.get("app") != APP and not (folder / "proyecto.ini").is_file()):
        raise ValueError("No se reconoció esta carpeta como una sesión de Captura.")
    if redirect(folder / "proyecto.ini"):
        raise ValueError("Los datos de esta sesión apuntan a otra carpeta.")
    return folder, doc


@contextmanager
def catalog_lock(data: Path):
    data.mkdir(parents=True, exist_ok=True)
    with (data / "historial.lock").open("a+b") as lock:
        if lock.tell() == 0:
            lock.write(b"0")
            lock.flush()
        deadline = time.monotonic() + 8
        while True:
            try:
                lock.seek(0)
                if os.name == "nt":
                    import msvcrt
                    msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
                else:
                    import fcntl
                    fcntl.flock(lock.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except OSError:
                if time.monotonic() >= deadline:
                    raise OSError("El historial está ocupado. Vuelve a intentarlo en un momento.")
                time.sleep(.05)
        try:
            yield
        finally:
            lock.seek(0)
            if os.name == "nt":
                msvcrt.locking(lock.fileno(), msvcrt.LK_UNLCK, 1)
            else:
                fcntl.flock(lock.fileno(), fcntl.LOCK_UN)


def load_catalog(data: Path):
    path = data / "historial.json"
    if not path.exists():
        return {"schema": 1, "paths": [], "roots": []}
    value = json.loads(path.read_text(encoding="utf-8-sig"))
    if not isinstance(value, dict) or value.get("schema") != 1 or not isinstance(value.get("paths"), list) or not isinstance(value.get("roots"), list):
        raise ValueError("No se pudo leer el catálogo del historial. Consulta los detalles; tus sesiones siguen en sus carpetas.")
    return value


def unique(paths):
    result = {}
    for value in paths:
        if isinstance(value, str) and value:
            result[key(value)] = str(Path(value).resolve())
    return list(result.values())


def remember(data: Path, folder: Path):
    folder, _ = validate_project(folder, data)
    with catalog_lock(data):
        catalog = load_catalog(data)
        catalog["paths"] = unique(catalog["paths"] + [str(folder)])
        catalog["roots"] = unique(catalog["roots"] + [str(folder.parent)])
        atomic(data / "historial.json", json.dumps(catalog, ensure_ascii=False, indent=2))


def creation(folder: Path, doc):
    value = doc.get("created_at", "")
    try:
        return dt.datetime.fromisoformat(value).strftime("%Y-%m-%d %H:%M:%S")
    except (ValueError, TypeError):
        try:
            return dt.datetime.strptime(folder.name[:19], "%Y-%m-%d_%H-%M-%S").strftime("%Y-%m-%d %H:%M:%S")
        except ValueError:
            return dt.datetime.fromtimestamp(folder.stat().st_ctime).strftime("%Y-%m-%d %H:%M:%S")


def session(folder: Path, data: Path, deleted=None):
    folder, doc = validate_project(folder, data, in_trash=bool(deleted))
    created = deleted.get("created") if deleted else None
    created = created or creation(folder, doc)
    title = str(doc.get("title", "")).strip()
    if not title:
        title = "Grabación del " + created[:16] if Path(doc["source"]).name.startswith("grabacion.") else folder.name
    transcript = (folder / "transcripcion.json").is_file() or (folder / "transcripcion.txt").is_file()
    owned_audio = any((folder / name).exists() for name in audio_items(folder, doc))
    recognition = doc.get("recognition", {})
    duration = recognition.get("audio_seconds", 0) if isinstance(recognition, dict) else 0
    state = "Texto listo" if transcript else ("Audio guardado" if owned_audio else "Sin archivos")
    if not transcript and (folder / "_captura" / "captura.json").is_file() and not any(
            (folder / name).exists() for name in ("grabacion.m4a", "grabacion.mp4", "audio.flac")):
        state = "Por recuperar"
    elif not transcript and owned_audio and not doc.get("recorded_audio", True):
        state = "Video sin audio"
    return {"path": str(folder), "title": title, "created": created,
        "state": state, "has_text": transcript,
        "duration": max(0, float(duration or 0)), "deleted_id": deleted["id"] if deleted else "",
        "original_path": deleted["original_path"] if deleted else str(folder),
        "deleted_kind": deleted.get("kind", "session") if deleted else "", "owned_audio": owned_audio}


def trash_entries(base: Path, data: Path):
    if redirect(base) or not (base / "papelera.json").is_file():
        return []
    if json.loads((base / "papelera.json").read_text(encoding="utf-8")).get("app") != APP:
        return []
    rows = []
    for folder in base.iterdir():
        try:
            info = json.loads((folder / TRASH_INFO).read_text(encoding="utf-8"))
            original = Path(info["original_path"])
            if info.get("app") != APP or info.get("id") != folder.name or original.parent.resolve() != base.parent.resolve():
                continue
            rows.append(session(folder, data, info))
        except (OSError, ValueError, KeyError, TypeError):
            continue
    return rows


def list_sessions(data: Path, roots=(), config=None, check=lambda: None):
    with catalog_lock(data):
        catalog = load_catalog(data)
    paths = list(catalog["paths"])
    roots = list(roots) + catalog["roots"]
    if config and Path(config).is_file():
        cp = read_ini(Path(config))
        roots.append(cp.get("ajustes", "output", fallback=""))
        paths.append(cp.get("sesion", "project", fallback=""))
        if cp.has_section("recientes"):
            paths.extend(value for name, value in cp["recientes"].items() if re.fullmatch(r"p\d+", name))
    jobs = data / "trabajos"
    if jobs.is_dir():
        for job in jobs.iterdir():
            check()
            try:
                cp = read_ini(job / "estado.ini")
                paths.append(cp.get("estado", "project", fallback=""))
            except (OSError, configparser.Error, UnicodeError):
                continue
    paths = unique(paths)
    roots = unique(roots + [str(Path(path).parent) for path in paths])
    found, trash_bases = {}, set()
    for path in paths:
        check()
        try:
            row = session(Path(path), data)
            found[key(row["path"])] = row
        except (OSError, ValueError, KeyError, TypeError):
            continue
    for root in roots:
        check()
        if not Path(root).is_dir() or Path(root) == Path(Path(root).anchor):
            continue
        for current, directories, files in os.walk(root, followlinks=False):
            check()
            folder = Path(current)
            if TRASH in directories:
                trash_bases.add(folder / TRASH)
            directories[:] = [name for name in directories if name not in {TRASH,".git",".venv","__pycache__","_captura"} and not redirect(folder / name)]
            if "proyecto.json" not in files:
                continue
            try:
                row = session(folder, data)
                found[key(row["path"])] = row
            except (OSError, ValueError, KeyError, TypeError):
                continue
    for root in roots:
        if (Path(root) / TRASH).is_dir():
            trash_bases.add(Path(root) / TRASH)
    for base in trash_bases:
        check()
        try:
            for row in trash_entries(base, data):
                found["trash:" + row["deleted_id"]] = row
        except (OSError, ValueError):
            continue
    with catalog_lock(data):
        current = load_catalog(data)
        current["roots"] = unique(current["roots"] + roots)
        current["paths"] = unique(current["paths"] + [row["path"] for row in found.values() if not row["deleted_id"]])
        atomic(data / "historial.json", json.dumps(current, ensure_ascii=False, indent=2))
    return sorted(found.values(), key=lambda item: (item["created"], item["path"]), reverse=True)


def write_metadata(folder: Path, doc):
    original = (folder / "proyecto.json").read_text(encoding="utf-8-sig")
    ini_path = folder / "proyecto.ini"
    cp = read_ini(ini_path) if ini_path.exists() else configparser.ConfigParser(interpolation=None)
    if not cp.has_section("estado"):
        cp.add_section("estado")
    cp["estado"]["title"] = doc.get("title", "")
    cp["estado"]["project"] = str(folder)
    for name in ("audio.flac", "grabacion.m4a", "grabacion.mp4"):
        if (folder / name).is_file():
            doc["source"] = str(folder / name)
            break
    cp["estado"]["source"] = doc["source"]
    cp["estado"]["audio_removed"] = str(int(bool(doc.get("audio_removed"))))
    import io
    output = io.StringIO()
    cp.write(output)
    atomic(folder / "proyecto.json", json.dumps(doc, ensure_ascii=False, indent=2))
    try:
        atomic(ini_path, output.getvalue(), "utf-16")
    except Exception:
        atomic(folder / "proyecto.json", original)
        raise
    return folder


def update_title(folder: Path, data: Path, title: str):
    title = title.strip()
    if not title or len(title) > 160 or re.search(r"[\x00-\x1f\x7f]", title):
        raise ValueError("Escribe un nombre de 1 a 160 caracteres, sin saltos de línea.")
    folder, doc = validate_project(folder, data)
    doc["title"] = title
    return write_metadata(folder, doc)


def audio_items(folder, doc):
    names = list(AUDIO_FILES)
    source = Path(doc.get("source", ""))
    if source.is_absolute() and os.path.normcase(str(source.parent)) == os.path.normcase(str(folder)):
        if source.name not in names and source.suffix.lower() in {".wav",".mp3",".flac",".m4a",".mp4",".mkv",".webm",".aac",".ogg",".opus",".wma"}:
            names.append(source.name)
    return names


def move_checked(source: Path, target: Path, source_parent: Path, target_parent: Path):
    source_abs, target_abs = source.resolve(strict=True), target.resolve()
    if source_abs.parent != source_parent.resolve() or target_abs.parent != target_parent.resolve() or redirect(source) or redirect(target):
        raise ValueError("La ubicación de la sesión cambió. Actualiza el historial antes de continuar.")
    if target.exists():
        raise ValueError("Ya existe una carpeta en el destino. No se sobrescribió nada.")
    source_abs.rename(target_abs)


def trash_session(folder: Path, data: Path, kind="session"):
    if kind not in {"session", "text", "audio"}:
        raise ValueError("Elige eliminar la transcripción, el audio o la sesión completa.")
    folder, doc = validate_project(folder, data)
    row = session(folder, data)
    remember(data, folder)
    base = folder.parent / TRASH
    if redirect(base):
        raise ValueError("La papelera apunta a otra carpeta. No se movió la sesión.")
    if base.exists() and not (base / "papelera.json").is_file() and any(base.iterdir()):
        raise ValueError("La carpeta de papelera ya existe y no se reconoce. Consulta Detalles.")
    base.mkdir(exist_ok=True)
    marker = base / "papelera.json"
    if marker.exists() and json.loads(marker.read_text(encoding="utf-8")).get("app") != APP:
        raise ValueError("Esta carpeta no pertenece a la papelera de Captura.")
    atomic(marker, json.dumps({"app": APP, "schema": 1}))
    identity = uuid.uuid4().hex
    info = {"app": APP, "schema": 1, "id": identity, "original_path": str(folder), "kind": kind,
        "created": row["created"], "deleted_at": dt.datetime.now().isoformat(timespec="seconds")}
    if kind != "session":
        names = TEXT_FILES if kind == "text" else audio_items(folder, doc)
        items = [name for name in names if (folder / name).exists()]
        if not items:
            raise ValueError("Esta sesión no tiene " + ("transcripción guardada." if kind == "text" else "audio propio guardado. El archivo externo no se borra desde aquí."))
        for name in items:
            item = folder / name
            if redirect(item) or (name != "_captura" and not item.is_file()):
                raise ValueError("Uno de los archivos apunta a otra ubicación o no es del tipo esperado. No se movió nada.")
        target = base / identity
        target.mkdir()
        info["items"] = items
        atomic(target / "proyecto.json", json.dumps(doc, ensure_ascii=False, indent=2))
        if (folder / "proyecto.ini").is_file():
            import io
            snapshot = io.StringIO()
            read_ini(folder / "proyecto.ini").write(snapshot)
            atomic(target / "proyecto.ini", snapshot.getvalue(), "utf-16")
        atomic(target / TRASH_INFO, json.dumps(info, ensure_ascii=False, indent=2))
        moved = []
        try:
            for name in items:
                move_checked(folder / name, target / name, folder, target)
                moved.append(name)
            if kind == "audio":
                doc["audio_removed"] = True
                write_metadata(folder, doc)
        except Exception:
            for name in reversed(moved):
                move_checked(target / name, folder / name, target, folder)
            for name in ("proyecto.json", "proyecto.ini", TRASH_INFO):
                (target / name).unlink(missing_ok=True)
            target.rmdir()
            raise
        return target
    own_marker = folder / TRASH_INFO
    if own_marker.exists():
        raise ValueError("Esta sesión contiene una marca de recuperación. Revisa la carpeta antes de eliminarla.")
    atomic(own_marker, json.dumps(info, ensure_ascii=False, indent=2))
    try:
        move_checked(folder, base / identity, folder.parent, base)
    except Exception:
        own_marker.unlink(missing_ok=True)
        raise
    return base / identity


def restore_session(folder: Path, data: Path):
    folder, doc = validate_project(folder, data, in_trash=True)
    base = folder.parent
    if base.name != TRASH or redirect(base) or json.loads((base / "papelera.json").read_text(encoding="utf-8")).get("app") != APP:
        raise ValueError("No se reconoció esta sesión en la papelera de Captura.")
    info = json.loads((folder / TRASH_INFO).read_text(encoding="utf-8"))
    target = Path(info["original_path"]).resolve()
    if info.get("app") != APP or info.get("id") != folder.name or target.parent != base.parent.resolve() or forbidden(target, data):
        raise ValueError("Los datos de recuperación no coinciden. No se movió nada.")
    kind = info.get("kind", "session")
    items = info.get("items", [])
    allowed = set(TEXT_FILES if kind == "text" else audio_items(folder, doc))
    # An audio snapshot may still reference its original folder.
    if kind == "audio":
        allowed.update(audio_items(target, doc))
    if kind != "session" and (kind not in {"audio", "text"} or not isinstance(items, list) or not items or any(not isinstance(name, str) or Path(name).name != name or name not in allowed for name in items)):
        raise ValueError("La lista de recuperación no es válida.")
    conflicts = target.exists() if kind == "session" else any((target / name).exists() for name in items)
    if target.exists() and kind != "session":
        try:
            _, existing = validate_project(target, data)
            if doc.get("session_id"):
                same_session = doc["session_id"] == existing.get("session_id")
            else:
                same_session = doc.get("created_at") == existing.get("created_at") and doc["source"] == existing["source"]
            if not same_session:
                conflicts = True
        except (ValueError, OSError):
            conflicts = True
    if kind != "session" and any(not (folder / name).exists() or redirect(folder / name) for name in items):
        raise ValueError("Faltan archivos de recuperación o apuntan a otra ubicación. Revisa la papelera antes de restaurar.")
    if conflicts:
        target = base.parent / ("restaurado-" + dt.datetime.now().strftime("%Y%m%d-%H%M%S") + "-" + uuid.uuid4().hex[:8])
        doc["title"] = str(doc.get("title", "Sesión"))[:140] + " (restaurada)"
    if kind == "session":
        move_checked(folder, target, base, base.parent)
        try:
            write_metadata(target, doc)
        except Exception:
            move_checked(target, folder, base.parent, base)
            raise
        (target / TRASH_INFO).unlink(missing_ok=True)
    else:
        fresh = not target.exists()
        if fresh:
            target.mkdir()
            atomic(target / "proyecto.json", json.dumps(doc, ensure_ascii=False, indent=2))
        moved = []
        try:
            for name in items:
                if (folder / name).exists():
                    move_checked(folder / name, target / name, folder, target)
                    moved.append(name)
            _, current = validate_project(target, data)
            if kind == "audio":
                current["audio_removed"] = False
            write_metadata(target, current)
        except Exception:
            for name in reversed(moved):
                move_checked(target / name, folder / name, target, folder)
            if fresh:
                for name in ("proyecto.json", "proyecto.ini"):
                    (target / name).unlink(missing_ok=True)
                target.rmdir()
            raise
        for name in ("proyecto.json", "proyecto.ini", TRASH_INFO):
            (folder / name).unlink(missing_ok=True)
        try:
            folder.rmdir()
        except OSError:
            pass
    remember(data, target)
    return target


def run(request: Path, data: Path):
    directory = request.resolve().parent
    def publish(**values):
        cp = configparser.ConfigParser(interpolation=None)
        cp["estado"] = {name: str(value).replace("\n", " ").replace("\r", " ") for name, value in values.items()}
        import io
        output = io.StringIO(); cp.write(output)
        atomic(directory / "estado.ini", output.getvalue(), "utf-16")
    def check():
        heartbeat = directory / "latido"
        if (directory / "cancelar").exists() or (heartbeat.exists() and time.time()-heartbeat.stat().st_mtime > 60):
            raise InterruptedError("Actualización cancelada.")
    publish(state="working", message="Buscando tus sesiones…")
    try:
        fields = read_ini(request)["historial"]
        action = fields.get("action", "list")
        project = Path(fields.get("project", ""))
        check()
        if action == "rename":
            update_title(project, data, fields.get("title", ""))
        elif action in {"trash", "trash_text", "trash_audio"}:
            trash_session(project, data, {"trash_text":"text", "trash_audio":"audio"}.get(action,"session"))
        elif action == "restore":
            restore_session(project, data)
        elif action != "list":
            raise ValueError("No se reconoció la acción del historial.")
        roots = [value for value in (fields.get("output", ""), fields.get("extra_root", "")) if value]
        rows = list_sessions(data, roots, fields.get("config"), check)
        clean = lambda value: re.sub(r"[\t\r\n]+", " ", str(value))
        lines = ["\t".join(clean(value) for value in (row["path"], row["title"], row["created"], row["state"], row["duration"], row["deleted_id"], row["original_path"],row["deleted_kind"],int(row["owned_audio"]))) for row in rows]
        atomic(directory / "sesiones.tsv", "\n".join(lines), "utf-8-sig")
        publish(state="done", message={"rename":"Nombre actualizado.","trash":"Sesión enviada a la Papelera de Captura.","trash_text":"Transcripción enviada a la Papelera. Se conserva el audio.","trash_audio":"Audio enviado a la Papelera. Se conserva el texto.","restore":"Elemento restaurado. Si había archivos del mismo tipo se recuperó como otra sesión."}.get(action,"Historial actualizado."), count=len(rows))
    except InterruptedError as exc:
        publish(state="cancelled", message=str(exc))
    except Exception as exc:
        import traceback
        atomic(directory / "error.log", traceback.format_exc())
        message = str(exc) if isinstance(exc, ValueError) else "No se pudo cambiar o leer la sesión. Cierra sus archivos si están abiertos y vuelve a intentarlo."
        publish(state="error", message=message)


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument("request", type=Path)
    parser.add_argument("--data", type=Path, required=True)
    args = parser.parse_args()
    run(args.request, args.data.resolve())
