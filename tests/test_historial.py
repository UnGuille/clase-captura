"""Datos sintéticos: nunca modifica grabaciones ni carpetas del usuario."""
import configparser
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import historial as h


class HistoryTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name).resolve()
        self.data = self.root / "datos"
        self.output = self.root / "sesiones"
        self.output.mkdir()

    def tearDown(self):
        self.temp.cleanup()

    def project(self, name="reunión", audio=True, text=True):
        folder = self.output / name
        folder.mkdir()
        self.external = self.root / "original.mp4"
        self.external.write_bytes(b"original externo")
        doc = {"app": "Captura", "schema": 1, "source": str(self.external),
               "title": name, "created_at": "2026-01-01T12:00:00"}
        (folder / "proyecto.json").write_text(json.dumps(doc), encoding="utf-8")
        h.write_metadata(folder, doc)
        if audio:
            (folder / "audio.flac").write_bytes(b"audio de prueba")
            capture = folder / "_captura"
            capture.mkdir()
            (capture / "sistema.wav").write_bytes(b"pista")
        if text:
            (folder / "transcripcion.json").write_text("[]", encoding="utf-8")
            (folder / "transcripcion.txt").write_text("Hola mundo", encoding="utf-8")
            (folder / "clase.docx").write_bytes(b"documento")
        return folder

    def test_discovers_every_session_not_only_twelve_and_previous_roots(self):
        for index in range(25):
            self.project(str(index))
        self.assertEqual(len(h.list_sessions(self.data, [str(self.output)])), 25)
        self.assertEqual(len(h.list_sessions(self.data)), 25)

    def test_migrates_legacy_recent_paths(self):
        folder = self.project()
        config = self.root / "ajustes.ini"
        config.write_text("[recientes]\np17=" + str(folder), encoding="utf-16")
        self.assertEqual(h.key(h.list_sessions(self.data, config=config)[0]["path"]), h.key(folder))

    def test_rename_changes_title_without_moving_or_editing_audio(self):
        folder = self.project()
        h.update_title(folder, self.data, "Requisitos · cliente A")
        self.assertEqual(h.session(folder, self.data)["title"], "Requisitos · cliente A")
        self.assertEqual(h.read_ini(folder / "proyecto.ini")["estado"]["title"], "Requisitos · cliente A")
        self.assertEqual((folder / "audio.flac").read_bytes(), b"audio de prueba")
        for invalid in ("", "a\nb", "x"*161):
            with self.assertRaises(ValueError):
                h.update_title(folder, self.data, invalid)

    def test_delete_text_preserves_audio_and_external_original_and_restore(self):
        folder = self.project()
        trash = h.trash_session(folder, self.data, "text")
        self.assertFalse((folder / "transcripcion.txt").exists())
        self.assertTrue((folder / "audio.flac").is_file())
        self.assertTrue(self.external.is_file())
        rows = h.list_sessions(self.data)
        self.assertEqual(len(rows), 2)
        self.assertEqual(next(r for r in rows if r["deleted_id"])["deleted_kind"], "text")
        self.assertEqual(h.restore_session(trash, self.data), folder)
        self.assertEqual((folder / "transcripcion.txt").read_text(encoding="utf-8"), "Hola mundo")

    def test_delete_audio_preserves_transcription_and_external_original(self):
        folder = self.project()
        trash = h.trash_session(folder, self.data, "audio")
        self.assertTrue((folder / "transcripcion.txt").is_file())
        self.assertEqual(h.session(folder, self.data)["state"], "Texto listo")
        self.assertFalse((folder / "audio.flac").exists())
        self.assertFalse((folder / "_captura").exists())
        self.assertEqual(self.external.read_bytes(), b"original externo")
        h.restore_session(trash, self.data)
        self.assertTrue((folder / "_captura" / "sistema.wav").is_file())

    def test_whole_session_is_recoverable_without_deleting_imported_file(self):
        folder = self.project()
        trash = h.trash_session(folder, self.data)
        self.assertFalse(folder.exists())
        self.assertTrue(self.external.is_file())
        self.assertEqual(h.restore_session(trash, self.data), folder)
        self.assertTrue((folder / "audio.flac").is_file())

    def test_restore_conflict_creates_separate_session_without_overwriting(self):
        folder = self.project()
        trash = h.trash_session(folder, self.data, "text")
        (folder / "transcripcion.txt").write_text("Texto nuevo", encoding="utf-8")
        restored = h.restore_session(trash, self.data)
        self.assertNotEqual(restored, folder)
        self.assertEqual((folder / "transcripcion.txt").read_text(encoding="utf-8"), "Texto nuevo")
        self.assertEqual((restored / "transcripcion.txt").read_text(encoding="utf-8"), "Hola mundo")

    def test_rejects_invalid_and_protected_folders(self):
        with self.assertRaises(ValueError):
            h.trash_session(self.output, self.data)
        folder = self.project()
        (folder / ".git").mkdir()
        with self.assertRaises(ValueError):
            h.trash_session(folder, self.data)
        self.assertTrue((folder / "audio.flac").is_file())

    def test_partial_failure_rolls_back_files(self):
        folder = self.project()
        original = h.move_checked
        count = 0
        def failing(*args):
            nonlocal count
            count += 1
            if count == 2:
                raise PermissionError("archivo ocupado")
            return original(*args)
        with patch.object(h, "move_checked", side_effect=failing):
            with self.assertRaises(PermissionError):
                h.trash_session(folder, self.data, "text")
        self.assertTrue((folder / "transcripcion.json").is_file())
        self.assertTrue((folder / "transcripcion.txt").is_file())

    def test_restore_rejects_tampered_item_paths(self):
        folder = self.project()
        trash = h.trash_session(folder, self.data, "audio")
        path = trash / h.TRASH_INFO
        info = json.loads(path.read_text(encoding="utf-8"))
        info["items"] = ["../original.mp4"]
        path.write_text(json.dumps(info), encoding="utf-8")
        with self.assertRaises(ValueError):
            h.restore_session(trash, self.data)
        self.assertTrue(self.external.is_file())

    def test_restoring_audio_does_not_merge_it_into_an_unrelated_session(self):
        folder = self.project()
        trash = h.trash_session(folder, self.data, "audio")
        doc = json.loads((folder / "proyecto.json").read_text(encoding="utf-8"))
        doc["created_at"] = "2026-02-01T12:00:00"
        h.write_metadata(folder, doc)
        restored = h.restore_session(trash, self.data)
        self.assertNotEqual(restored, folder)
        self.assertFalse((folder / "audio.flac").exists())
        self.assertTrue((restored / "audio.flac").is_file())

    def test_missing_recovery_file_is_reported_without_discarding_other_files(self):
        folder = self.project()
        trash = h.trash_session(folder, self.data, "text")
        (trash / "transcripcion.txt").unlink()
        with self.assertRaises(ValueError):
            h.restore_session(trash, self.data)
        self.assertTrue((trash / "clase.docx").is_file())
        self.assertFalse((folder / "clase.docx").exists())

    def test_deleted_audio_is_not_silently_replaced_by_the_external_original(self):
        folder = self.project()
        trash = h.trash_session(folder, self.data, "audio")
        self.assertTrue(json.loads((folder / "proyecto.json").read_text(encoding="utf-8"))["audio_removed"])
        h.restore_session(trash, self.data)
        self.assertFalse(json.loads((folder / "proyecto.json").read_text(encoding="utf-8"))["audio_removed"])

    def test_cli_writes_unicode_rows_and_terminal_state(self):
        self.project()
        work = self.root / "petición"
        work.mkdir()
        request = work / "peticion.ini"
        request.write_text("[historial]\naction=list\noutput=" + str(self.output), encoding="utf-16")
        h.run(request, self.data)
        self.assertEqual(h.read_ini(work / "estado.ini")["estado"]["state"], "done")
        line = (work / "sesiones.tsv").read_text(encoding="utf-8-sig").strip()
        self.assertEqual(len(line.split("\t")), 9)
        self.assertIn("reunión", line)

    def test_video_without_audio_is_distinguished_in_the_history(self):
        folder = self.project(audio=False, text=False)
        (folder / "grabacion.mp4").write_bytes(b"video sintetico")
        doc = json.loads((folder / "proyecto.json").read_text(encoding="utf-8"))
        doc["recorded_audio"] = False
        h.write_metadata(folder, doc)
        self.assertEqual(h.session(folder, self.data)["state"], "Video sin audio")


if __name__ == "__main__":
    unittest.main()
