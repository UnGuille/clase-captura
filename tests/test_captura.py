"""Grabación con dispositivos simulados: desconexiones, pantalla bloqueada, suspensión y apagones. No usa hardware."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import time
from types import SimpleNamespace
import unittest
from unittest import mock

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import motor

motor.DATA = Path(tempfile.mkdtemp(prefix="captura-pruebas-"))


class Recorder:
    def __init__(self, device):
        self.device = device

    def __enter__(self):
        return self

    def __exit__(self, *_):
        return False

    def record(self, numframes):
        time.sleep(numframes / 48000)
        self.device.check()
        return np.full((numframes, 2), self.device.volume, dtype="float32")


class Device:
    def __init__(self, identity, volume=.1):
        self.id, self.name, self.volume, self.broken = identity, identity, volume, False

    def check(self):
        if self.broken:
            raise RuntimeError("Error 0x88890004")  # AUDCLNT_E_DEVICE_INVALIDATED

    def recorder(self, **_):
        self.check()
        return Recorder(self)


class CaptureTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.speaker, self.mic = Device("bocina"), Device("microfono")
        fake = SimpleNamespace(
            default_speaker=lambda: self.speaker, default_microphone=lambda: self.mic,
            get_speaker=lambda name: self.speaker,
            get_microphone=lambda name, include_loopback=False: self.speaker if include_loopback else self.mic)
        patcher = mock.patch.dict(sys.modules, {"soundcard": fake})
        patcher.start()
        self.addCleanup(patcher.stop)

    def job(self, name="trabajo", **values):
        directory = self.root / name
        directory.mkdir()
        fields = {"action": "capture", "output": str(self.root / "sesiones"), "project": "", "audio": "both", "screen": "0",
                  "limit": "1", "x": "0", "y": "0", "width": "160", "height": "90", **values}
        request = directory / "peticion.ini"
        request.write_text("[trabajo]\n" + "".join(f"{k} = {v}\n" for k, v in fields.items()), encoding="utf-16")
        return motor.Job(request)

    def later(self, seconds, action):
        timer = threading.Timer(seconds, action)
        timer.start()
        self.addCleanup(timer.cancel)

    def stop_after(self, job, seconds):
        self.later(seconds, (job.directory / "detener").touch)

    def duration(self, path):
        raw = subprocess.check_output([motor.ffmpeg(), "-v", "error", "-i", str(path), "-vn", "-ac", "1", "-ar", "8000", "-f", "s16le", "pipe:1"])
        return len(raw) / 16000

    def test_unplugged_device_does_not_end_the_meeting(self):
        job = self.job()
        self.later(1.5, lambda: setattr(self.mic, "broken", True))
        self.later(3, lambda: setattr(self.mic, "broken", False))
        self.stop_after(job, 6)
        motor.capture(job)
        self.assertEqual(job.values["state"], "done")
        import soundfile
        folder = Path(job.values["project"]) / "_captura"
        lengths = [soundfile.info(str(folder / name)).duration for name in ("system.wav", "mic.wav")]
        self.assertAlmostEqual(lengths[0], lengths[1], delta=.6)  # el hueco queda en silencio y no desfasa
        samples, _ = soundfile.read(str(folder / "mic.wav"))
        self.assertLess(np.abs(samples[int(2.1 * 48000):int(2.6 * 48000)]).max(), .001)
        self.assertGreater(np.abs(samples[-24000:]).max(), .05)
        self.assertGreater(self.duration(job.values["source"]), 5)

    def test_computer_without_microphone_still_records_the_meeting(self):
        self.mic = None
        job = self.job()
        self.stop_after(job, 2)
        motor.capture(job)
        self.assertEqual(job.values["state"], "done")
        self.assertIn("micrófono", job.values["warning"])

    def test_no_devices_is_explained(self):
        self.mic = self.speaker = None
        with self.assertRaisesRegex(RuntimeError, "ninguna entrada de audio"):
            motor.capture(self.job())

    def test_headphones_connected_midway_are_followed(self):
        headphones = Device("audifonos", .3)
        job = self.job(audio="system")
        self.later(1, lambda: setattr(self, "speaker", headphones))
        self.stop_after(job, 6)
        motor.capture(job)
        import soundfile
        samples, _ = soundfile.read(str(Path(job.values["project"]) / "_captura" / "system.wav"))
        self.assertAlmostEqual(float(samples[-20000:-16000].mean()), .3, delta=.02)

    def test_locked_screen_keeps_audio_and_resumes_image(self):
        real = motor.ScreenRecorder
        recorders = []

        class Synthetic(real):
            def __init__(self, *args):
                super().__init__(*args)
                self.arguments = [motor.ffmpeg(), "-v", "error", "-re", "-f", "lavfi", "-i", "testsrc=size=160x90:rate=20",
                                  "-c:v", "libx264", "-preset", "ultrafast", "-pix_fmt", "yuv420p"]
                recorders.append(self)

        job = self.job(screen="1")
        self.later(3, lambda: recorders[0].process.kill())
        self.stop_after(job, 10)
        with mock.patch.object(motor, "ScreenRecorder", Synthetic):
            motor.capture(job)
        self.assertEqual(job.values["state"], "done")
        self.assertTrue(job.values["source"].endswith("grabacion.mp4"))
        self.assertGreaterEqual(len(recorders[0].segments), 1)
        self.assertGreater(self.duration(job.values["source"]), 8)
        import av
        with av.open(job.values["source"]) as video:
            last = [frame.time for frame in video.decode(video=0)][-1]
        self.assertAlmostEqual(last, 10, delta=2)

    def test_disk_almost_full_saves_before_failing(self):
        job = self.job()
        with mock.patch("shutil.disk_usage", side_effect=lambda _: SimpleNamespace(free=0 if job.values.get("seconds", 0) else 10**12)), \
                mock.patch.object(motor, "DISK_MARGIN", 1):
            self.stop_after(job, 25)
            motor.capture(job)
        self.assertEqual(job.values["state"], "done")
        self.assertIn("poco espacio", job.values["warning"])

    def test_power_cut_can_be_recovered(self):
        job = self.job()
        self.stop_after(job, 3)
        with mock.patch.object(motor, "build_recording"):
            motor.capture(job)
        folder = Path(job.values["project"])
        self.assertFalse((folder / "grabacion.m4a").exists())
        # Un apagón deja la cabecera WAV con tamaño cero.
        for name in ("system.wav", "mic.wav"):
            with (folder / "_captura" / name).open("r+b") as stream:
                data = stream.read(200).index(b"data")
                stream.seek(data + 4)
                stream.write(b"\0\0\0\0")
        import historial
        self.assertEqual(historial.session(folder, motor.DATA)["state"], "Por recuperar")
        again = self.job("rescate", action="recover", project=str(folder))
        motor.recover(again)
        self.assertEqual(again.values["state"], "done")
        self.assertGreater(self.duration(folder / "grabacion.m4a"), 2)
        self.assertEqual(historial.session(folder, motor.DATA)["state"], "Audio guardado")

    def test_sleep_is_not_counted(self):
        now = [100.0]
        with mock.patch.object(motor.time, "monotonic", side_effect=lambda: now[0]):
            clock = motor.CaptureClock()
            now[0] += 2
            self.assertFalse(clock.tick())
            now[0] += 3600
            self.assertEqual(clock.elapsed(), 2)
            self.assertTrue(clock.tick())
            now[0] += 1
            self.assertEqual(clock.elapsed(), 3)


if __name__ == "__main__":
    unittest.main()
