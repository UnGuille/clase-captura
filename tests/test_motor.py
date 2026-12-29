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
from types import SimpleNamespace

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import motor

# El registro global de las pruebas no debe mezclarse con el del usuario.
motor.DATA = Path(tempfile.mkdtemp(prefix="captura-pruebas-"))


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
            import xml.etree.ElementTree as ET
            from zipfile import ZipFile
            with ZipFile(folder / "clase.docx") as package:
                document = ET.fromstring(package.read("word/document.xml"))
                self.assertIn("México", " ".join(document.itertext()))
                self.assertIn("[Content_Types].xml", package.namelist())
                for name in package.namelist():
                    ET.fromstring(package.read(name))


class RecognitionTests(unittest.TestCase):
    def test_vad_retry_distinguishes_continuous_audio_from_silence_and_short_clips(self):
        import numpy as np
        continuous = np.full(60 * 16000, .02, dtype="float32")
        self.assertTrue(motor.needs_unfiltered_retry(continuous, 60, 2))
        self.assertFalse(motor.needs_unfiltered_retry(continuous, 60, 40))
        self.assertFalse(motor.needs_unfiltered_retry(continuous[:160000], 10, 0))
        self.assertFalse(motor.needs_unfiltered_retry(np.zeros_like(continuous), 60, 0))
        sparse = np.zeros_like(continuous)
        sparse[:5*16000] = .1
        self.assertFalse(motor.needs_unfiltered_retry(sparse, 60, 5))

    def test_decode_retries_overfiltered_audio_and_preserves_late_segments(self):
        import numpy as np
        with tempfile.TemporaryDirectory() as directory:
            folder = Path(directory)
            obj = mock.Mock(directory=folder, args={"project": str(folder), "audio_pcm": "unused", "model": "small"})
            first = SimpleNamespace(duration_after_vad=2, language="en")
            complete = SimpleNamespace(duration_after_vad=90, language="en")
            late = [SimpleNamespace(start=0, end=5, text="First requirement."),
                    SimpleNamespace(start=80, end=89, text="Final decision.")]
            model = mock.Mock()
            model.transcribe.side_effect = [((s for s in []), first), ((s for s in late), complete)]
            with mock.patch("faster_whisper.WhisperModel", return_value=model), mock.patch.object(motor, "local_model", return_value=folder), \
                 mock.patch("numpy.memmap", return_value=np.full(90*16000, .02, dtype="float32")):
                motor.decode(obj, "cpu")
            self.assertEqual(model.transcribe.call_count, 2)
            self.assertTrue(model.transcribe.call_args_list[0].kwargs["vad_filter"])
            self.assertFalse(model.transcribe.call_args_list[1].kwargs["vad_filter"])
            self.assertIsNone(model.transcribe.call_args_list[1].kwargs["language"])
            saved = json.loads((folder / "decodificado.json").read_text(encoding="utf-8"))
            self.assertEqual(saved[-1]["end"], 89)
            report = json.loads((folder / "reconocimiento.json").read_text(encoding="utf-8"))
            self.assertTrue(report["completed"] and report["vad_retried"])
            self.assertEqual(report["processed_audio_seconds"], 90)
            self.assertEqual(report["segment_count"], 2)

    def test_explicitly_disabling_vad_is_respected(self):
        import numpy as np
        with tempfile.TemporaryDirectory() as directory:
            folder = Path(directory)
            obj = mock.Mock(directory=folder, args={"project": str(folder), "audio_pcm": "unused", "model": "small", "language": "en", "vad": "0"})
            model = mock.Mock()
            model.transcribe.return_value = ((s for s in [SimpleNamespace(start=0, end=1, text="Example.")]),
                SimpleNamespace(duration_after_vad=60, language="en"))
            with mock.patch("faster_whisper.WhisperModel", return_value=model), mock.patch.object(motor, "local_model", return_value=folder), \
                 mock.patch("numpy.memmap", return_value=np.zeros(60*16000, dtype="float32")):
                motor.decode(obj, "cpu")
            model.transcribe.assert_called_once()
            self.assertFalse(model.transcribe.call_args.kwargs["vad_filter"])
            self.assertEqual(model.transcribe.call_args.kwargs["language"], "en")


class LongMeetingTests(unittest.TestCase):
    def test_blocks_cover_everything_and_cut_in_silence(self):
        import numpy as np
        audio = np.full(35 * 60 * 16000, .05, dtype="float32")
        quiet = (10 * 60 - 12) * 16000
        audio[quiet:quiet + 8000] = 0  # medio segundo de silencio dentro de la ventana de búsqueda
        bounds = motor.block_bounds(audio)
        self.assertEqual(bounds[0][0], 0)
        self.assertEqual(bounds[-1][1], len(audio))
        self.assertTrue(all(a[1] == b[0] for a, b in zip(bounds, bounds[1:])))
        self.assertTrue(quiet <= bounds[0][1] <= quiet + 8000, bounds[0])
        self.assertTrue(all(b - a <= (motor.BLOCK_SECONDS + motor.BLOCK_SEARCH_SECONDS) * 16000 for a, b in bounds))
        self.assertEqual(motor.block_bounds(audio), bounds)  # determinista para reanudar
        self.assertEqual(motor.block_bounds(audio[:5 * 60 * 16000]), [(0, 5 * 60 * 16000)])

    def run_decode(self, folder, audio, transcribe, language="auto"):
        obj = mock.Mock(directory=folder, args={"project": str(folder), "audio_pcm": "unused", "model": "small", "language": language})
        model = mock.Mock()
        model.transcribe.side_effect = transcribe
        with mock.patch("faster_whisper.WhisperModel", return_value=model), mock.patch.object(motor, "local_model", return_value=folder), \
             mock.patch("numpy.memmap", return_value=audio):
            motor.decode(obj, "cpu")
        return model

    def test_decode_by_blocks_offsets_times_keeps_language_and_resumes(self):
        import numpy as np
        audio = np.full(25 * 60 * 16000, .02, dtype="float32")
        calls = []

        def transcribe(piece, **kwargs):
            calls.append(kwargs["language"])
            return (s for s in [SimpleNamespace(start=1, end=2, text=f"Frase {len(calls)}.")]), \
                SimpleNamespace(duration_after_vad=len(piece) / 16000, language="es")

        with tempfile.TemporaryDirectory() as directory:
            folder = Path(directory)
            self.run_decode(folder, audio, transcribe)
            bounds = motor.block_bounds(audio)
            self.assertEqual(len(calls), len(bounds))
            self.assertEqual(calls, [None] + ["es"] * (len(bounds) - 1))
            saved = json.loads((folder / "decodificado.json").read_text(encoding="utf-8"))
            self.assertEqual([s["start"] for s in saved], [round(a / 16000 + 1, 3) for a, _ in bounds])
            report = json.loads((folder / "reconocimiento.json").read_text(encoding="utf-8"))
            self.assertEqual((report["blocks"], report["language"], report["segment_count"]), (len(bounds), "es", len(bounds)))

            # Simular un cierre tras el primer bloque: el siguiente intento no lo repite.
            checkpoint = folder / "bloques.jsonl"
            first = checkpoint.read_text(encoding="utf-8").splitlines()[0]
            checkpoint.write_text(first + "\n{\"index\": 1, \"bounds\": [roto", encoding="utf-8")
            calls.clear()
            self.run_decode(folder, audio, transcribe)
            self.assertEqual(calls, ["es"] * (len(bounds) - 1))
            self.assertEqual(len(json.loads((folder / "decodificado.json").read_text(encoding="utf-8"))), len(bounds))

    def test_checkpoint_from_other_settings_is_ignored(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "bloques.jsonl"
            item = {"index": 0, "bounds": [0, 10], "total": 10, "settings": {"model": "tiny"}, "segments": []}
            path.write_text(json.dumps(item) + "\n", encoding="utf-8")
            self.assertEqual(motor.load_checkpoint(path, 10, {"model": "small"}), [])
            self.assertEqual(path.read_text(encoding="utf-8"), "")  # no se mezcla con los bloques nuevos
            path.write_text(json.dumps(item) + "\n", encoding="utf-8")
            self.assertEqual(motor.load_checkpoint(path, 10, {"model": "tiny"}), [item])

    def heartbeat_job(self, folder, action):
        obj = object.__new__(motor.Job)
        obj.directory, obj.args, obj.child = folder, {"action": action}, False
        obj._beat, obj._quiet, obj._seen, obj._orphan_logged = None, 0.0, None, False
        (folder / "latido").touch()
        return obj

    def test_sleep_does_not_look_like_a_closed_interface(self):
        with tempfile.TemporaryDirectory() as directory:
            obj = self.heartbeat_job(Path(directory), "capture")
            clock = [1000.0]
            with mock.patch.object(motor.time, "time", side_effect=lambda: clock[0]):
                self.assertFalse(obj.cancelled())
                clock[0] += 4 * 3600  # el equipo estuvo suspendido
                self.assertFalse(obj.cancelled())
                for _ in range(int(motor.HEARTBEAT_LIMIT / .5) + 2):
                    clock[0] += .5  # despierto, y la interfaz ya no renueva el latido
                    stopped = obj.cancelled()
                self.assertTrue(stopped)

    def test_busy_interface_does_not_cut_a_recording_but_a_closed_one_saves_it(self):
        with tempfile.TemporaryDirectory() as directory:
            obj = self.heartbeat_job(Path(directory), "capture")
            obj.args["ui_pid"] = "123"
            clock = [1000.0]
            with mock.patch.object(motor.time, "time", side_effect=lambda: clock[0]), \
                    mock.patch.object(motor, "process_alive", return_value=True) as alive:
                for _ in range(int(motor.HEARTBEAT_LIMIT / .5) + 2):
                    clock[0] += .5
                    self.assertFalse(obj.cancelled())
                alive.return_value = False
                self.assertTrue(obj.cancelled())
                obj.saving = True  # al guardar una junta larga ya nada debe cancelarla
                self.assertFalse(obj.cancelled())

    def test_transcription_continues_if_interface_disappears(self):
        with tempfile.TemporaryDirectory() as directory:
            obj = self.heartbeat_job(Path(directory), "transcribe")
            clock = [1000.0]
            with mock.patch.object(motor.time, "time", side_effect=lambda: clock[0]):
                for _ in range(int(motor.HEARTBEAT_LIMIT / .5) + 2):
                    clock[0] += .5
                    self.assertFalse(obj.cancelled())
                obj.child = True
                self.assertTrue(obj.cancelled())
            self.assertIn("continúa", (Path(directory) / "diagnostico.log").read_text(encoding="utf-8"))

    def test_exit_codes_are_explained(self):
        self.assertIn("0xC0000005", motor.describe_exit(-1073741819))
        self.assertIn("memoria", motor.describe_exit(0xC000012D))
        self.assertIn("sin código", motor.describe_exit(None))


class ResourceTests(unittest.TestCase):
    def word(self, start, end, text):
        return SimpleNamespace(start=start, end=end, word=text)

    def test_levels_use_more_or_less_of_the_computer(self):
        self.assertEqual(motor.resource_plan("low", 8, 16), (2, 0))
        self.assertEqual(motor.resource_plan("normal", 8, 16), (4, 0))
        self.assertEqual(motor.resource_plan("high", 8, 16), (8, motor.BATCH_SIZE))
        self.assertEqual(motor.resource_plan("low", 1, 16)[0], 1)
        # Sin memoria libre, con NVIDIA o sin filtro de silencios no se procesan varios tramos a la vez.
        self.assertEqual(motor.resource_plan("high", 2, 1.2), (2, 0))
        self.assertEqual(motor.resource_plan("high", 8, 16, "cuda")[1], 0)
        self.assertEqual(motor.resource_plan("high", 8, 16, "cpu", False)[1], 0)
        self.assertGreaterEqual(motor.physical_cores(), 1)

    def test_level_can_change_while_transcribing(self):
        with tempfile.TemporaryDirectory() as directory:
            folder = Path(directory)
            main = SimpleNamespace(directory=folder, args={"power": "low"}, child=False)
            child = SimpleNamespace(directory=folder / "cpu", args={"power": "low"}, child=True)
            self.assertEqual(motor.chosen_power(main), "low")
            (folder / "potencia").write_text("high", encoding="utf-8")
            self.assertEqual((motor.chosen_power(main), motor.chosen_power(child)), ("high", "high"))
            (folder / "potencia").write_text("otra cosa", encoding="utf-8")
            self.assertEqual(motor.chosen_power(main), "normal")

    def test_long_segments_become_sentences_without_losing_words(self):
        words = [self.word(0, 1, " Hola"), self.word(1, 2, " a todos."), self.word(2, 3, " Empezamos"), self.word(5, 6, " la junta.")]
        pieces = motor.split_sentences(SimpleNamespace(start=0, end=6, text="", words=words))
        self.assertEqual([p[2].strip() for p in pieces], ["Hola a todos.", "Empezamos", "la junta."])
        self.assertEqual((pieces[0][:2], pieces[-1][:2]), ((0, 2), (5, 6)))
        self.assertEqual(motor.split_sentences(SimpleNamespace(start=1, end=2, text="Sí.", words=None)), [(1, 2, "Sí.")])

    def test_repeated_text_is_redone_the_careful_way(self):
        import numpy as np
        good = SimpleNamespace(start=0, end=2, text=" Bien.", words=None, compression_ratio=1.2, avg_logprob=-.2)
        loop = SimpleNamespace(start=30, end=40, text=" no no no", words=None, compression_ratio=9, avg_logprob=-.2)
        info = SimpleNamespace(language="es")
        model = mock.Mock()
        model.transcribe.return_value = (iter([SimpleNamespace(start=1, end=3, text=" Corregido.")]), info)
        with mock.patch("faster_whisper.BatchedInferencePipeline") as pipeline:
            pipeline.return_value.transcribe.return_value = (iter([good, loop]), info)
            result, _ = motor.batched_segments(model, np.zeros(60 * 16000, dtype="float32"), "es", {}, 4)
            segments = list(result)
        self.assertEqual([(s.start, s.end, s.text) for s in segments], [(0, 2, " Bien."), (31, 33, " Corregido.")])
        self.assertEqual(len(model.transcribe.call_args.args[0]), 10 * 16000)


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
