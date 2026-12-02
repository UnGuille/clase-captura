import configparser
import hashlib
import json
from pathlib import Path
import sys
import tempfile
import threading
import ctypes
import unittest
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import motor


class PersistenceTests(unittest.TestCase):
    @unittest.skipUnless(sys.platform == "win32", "Prueba de compartición de Windows")
    def test_real_windows_reader_lock(self):
        from ctypes import wintypes as w
        kernel = ctypes.WinDLL("kernel32", use_last_error=True)
        kernel.CreateFileW.argtypes = [w.LPCWSTR, w.DWORD, w.DWORD, ctypes.c_void_p, w.DWORD, w.DWORD, w.HANDLE]
        kernel.CreateFileW.restype = w.HANDLE
        kernel.CloseHandle.argtypes = [w.HANDLE]
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "estado.ini"
            path.write_text("anterior")
            handle = kernel.CreateFileW(str(path), 0x80000000, 1, None, 3, 0, None)
            self.assertNotEqual(handle, ctypes.c_void_p(-1).value)
            releaser = threading.Timer(.15, lambda: kernel.CloseHandle(handle))
            releaser.start()
            try:
                motor.atomic_text(path, "nuevo")
                self.assertEqual(path.read_text(), "nuevo")
            finally:
                releaser.join()

    def test_windows_reader_lock_is_retried_without_losing_previous_text(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "estado.ini"
            path.write_text("anterior")
            real_replace = motor.os.replace
            attempts = []

            def locked_then_free(source, destination):
                attempts.append(1)
                if len(attempts) <= 2:
                    self.assertEqual(path.read_text(), "anterior")
                    raise PermissionError("lector de estado ocupado")
                real_replace(source, destination)

            with mock.patch.object(motor.os, "replace", side_effect=locked_then_free), mock.patch.object(motor.time, "sleep"):
                motor.atomic_text(path, "nuevo")
            self.assertEqual(path.read_text(), "nuevo")
            self.assertEqual(len(attempts), 3)
            self.assertFalse(list(Path(directory).glob("*.tmp")))

    def test_status_lock_does_not_stop_recording_but_final_failure_is_reported(self):
        obj = object.__new__(motor.Job)
        obj.directory = Path("unused")
        obj.values = {"state": "recording"}
        with mock.patch.object(motor, "ini_write", side_effect=PermissionError("ocupado")):
            obj.publish(seconds=3)
            self.assertIn("status_warning", obj.values)
            with self.assertRaises(PermissionError):
                obj.publish(state="done")

    def test_unicode_status_is_readable_by_ini_clients(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "estado.ini"
            motor.ini_write(path, {"state": "error", "message": "México · grabación", "progress": 0})
            cp = configparser.ConfigParser(interpolation=None)
            cp.read(path, encoding="utf-16")
            self.assertEqual(cp["estado"]["message"], "México · grabación")

    def test_cancelled_request_does_not_continue(self):
        with tempfile.TemporaryDirectory() as directory:
            folder = Path(directory)
            cp = configparser.ConfigParser(interpolation=None)
            cp["trabajo"] = {"action": "capture"}
            request = folder / "peticion.ini"
            with request.open("w", encoding="utf-16") as stream:
                cp.write(stream)
            obj = motor.Job(request)
            (folder / "cancelar").touch()
            with self.assertRaises(motor.Cancelled):
                obj.check()


class ExportTests(unittest.TestCase):
    def test_exports_preserve_spanish_and_subtitle_times(self):
        with tempfile.TemporaryDirectory() as directory:
            folder = Path(directory)
            segments = [{"start": 59.999, "end": 61.5, "text": "La capital de México."}]
            motor.export_project(folder, segments)
            self.assertIn("00:00:59,999 --> 00:01:01,500", (folder / "transcripcion.srt").read_text(encoding="utf-8"))
            self.assertEqual(json.loads((folder / "transcripcion.json").read_text(encoding="utf-8")), segments)
            from docx import Document
            self.assertTrue(any("México" in p.text for p in Document(folder / "clase.docx").paragraphs))


class ReviewTests(unittest.TestCase):
    def project_job(self, directory):
        folder = Path(directory)
        obj = mock.Mock(args={"context": "Matemáticas", "vocabulary": "México"})
        obj.project.return_value = folder
        return obj, folder

    def test_review_guards_numbers_negations_and_large_inventions(self):
        cases = [("Son 25 alumnos.", "Son 26 alumnos."),
                 ("No lo borres.", "Lo borres."),
                 ("El ejercicio termina aquí.", "La respuesta correcta es París, capital de Francia.")]
        for before, after in cases:
            self.assertEqual(motor.validate_correction(before, after), before)
        self.assertEqual(motor.validate_correction("hola mexico", "Hola, México."), "Hola, México.")

    def test_review_is_a_proposal_and_applying_preserves_original_and_times(self):
        with tempfile.TemporaryDirectory() as directory:
            obj, folder = self.project_job(directory)
            original = [{"start": 1.0, "end": 3.5, "text": "hola mexico"}]
            motor.export_project(folder, original)
            before = (folder / "transcripcion.json").read_bytes()
            reply = json.dumps({"segments": [{"id": 0, "text": "Hola, México."}]})
            with mock.patch.object(motor, "local_ollama", return_value="modelo-local"), mock.patch.object(motor, "generate", return_value=reply):
                motor.polish(obj)
            self.assertEqual((folder / "transcripcion.json").read_bytes(), before)
            self.assertIn("Hola, México.", (folder / "revision-ia.tsv").read_text(encoding="utf-8"))
            (folder / "apuntes.md").write_text("Apuntes previos", encoding="utf-8")
            motor.apply_polish(obj)
            actual = json.loads((folder / "transcripcion.json").read_text(encoding="utf-8"))
            self.assertEqual(actual, [{**original[0], "text": "Hola, México."}])
            self.assertEqual(json.loads((folder / "transcripcion-original.json").read_text(encoding="utf-8")), original)
            self.assertIn("Regenera", (folder / "apuntes.md").read_text(encoding="utf-8"))
            motor.save_original(folder, actual)
            self.assertEqual(json.loads((folder / "transcripcion-original.json").read_text(encoding="utf-8")), original)

    def test_stale_proposal_cannot_overwrite_a_new_edit(self):
        with tempfile.TemporaryDirectory() as directory:
            obj, folder = self.project_job(directory)
            before = [{"start": 0, "end": 1, "text": "original"}]
            motor.export_project(folder, before)
            candidate = {"basis_hash": hashlib.sha256((folder / "transcripcion.json").read_bytes()).hexdigest(), "segments": before}
            (folder / "revision-ia.json").write_text(json.dumps(candidate), encoding="utf-8")
            motor.export_project(folder, [{**before[0], "text": "Edición posterior"}])
            edited = (folder / "transcripcion.json").read_bytes()
            with self.assertRaisesRegex(ValueError, "Editaste"):
                motor.apply_polish(obj)
            self.assertEqual((folder / "transcripcion.json").read_bytes(), edited)

    def test_invalid_ids_do_not_modify_the_transcript(self):
        with tempfile.TemporaryDirectory() as directory:
            obj, folder = self.project_job(directory)
            motor.export_project(folder, [{"start": 0, "end": 1, "text": "Hola"}])
            before = (folder / "transcripcion.json").read_bytes()
            with mock.patch.object(motor, "local_ollama", return_value="modelo-local"), mock.patch.object(motor, "generate", return_value='{"segments":[{"id":9,"text":"Hola."}]}'):
                with self.assertRaisesRegex(ValueError, "estructura"):
                    motor.polish(obj)
            self.assertEqual((folder / "transcripcion.json").read_bytes(), before)


if __name__ == "__main__":
    unittest.main()
