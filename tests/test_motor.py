import configparser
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


if __name__ == "__main__":
    unittest.main()
