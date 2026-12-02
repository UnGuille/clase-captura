import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import preparar


class PreparationTests(unittest.TestCase):
    def test_missing_component_is_actionable_without_trying_to_download(self):
        def load(name):
            if name == "soundcard":
                raise ModuleNotFoundError("soundcard")
        with mock.patch.object(preparar.importlib, "import_module", side_effect=load):
            result = preparar.check("small", Path("unused"))
        self.assertFalse(result["core_ready"])
        self.assertEqual(result["code"], "dependencies_missing")
        self.assertEqual(result["missing"][0]["module"], "soundcard")

    def test_missing_voice_is_separate_from_broken_components_and_is_offline(self):
        with mock.patch("faster_whisper.utils.download_model", side_effect=FileNotFoundError) as download, \
             mock.patch("imageio_ffmpeg.get_ffmpeg_exe", return_value="ffmpeg.exe"), \
             mock.patch.object(preparar.importlib, "import_module"), \
             mock.patch.object(preparar.subprocess, "run"):
            result = preparar.check("small", Path("empty-model-cache"))
        self.assertTrue(result["core_ready"])
        self.assertFalse(result["model_ready"])
        self.assertEqual(result["code"], "model_missing")
        self.assertTrue(download.call_args.kwargs["local_files_only"])

    def test_partial_voice_does_not_pass_as_ready(self):
        with tempfile.TemporaryDirectory() as directory:
            folder = Path(directory)
            (folder / "model.bin").write_bytes(b"model")
            with mock.patch("faster_whisper.utils.download_model", return_value=str(folder)), \
                 mock.patch("imageio_ffmpeg.get_ffmpeg_exe", return_value="ffmpeg.exe"), \
                 mock.patch.object(preparar.importlib, "import_module"), \
                 mock.patch.object(preparar.subprocess, "run"):
                result = preparar.check("small", folder)
        self.assertEqual(result["code"], "model_missing")

    def test_components_and_complete_cached_voice_are_ready(self):
        with tempfile.TemporaryDirectory() as directory:
            folder = Path(directory)
            for name in ("model.bin", "config.json", "tokenizer.json"):
                (folder / name).write_bytes(b"available")
            with mock.patch("faster_whisper.utils.download_model", return_value=str(folder)), \
                 mock.patch("imageio_ffmpeg.get_ffmpeg_exe", return_value="ffmpeg.exe"), \
                 mock.patch.object(preparar.importlib, "import_module"), \
                 mock.patch.object(preparar.subprocess, "run"):
                result = preparar.check("small", folder)
        self.assertEqual(result["code"], "ready")
        self.assertTrue(result["core_ready"] and result["model_ready"])

    def test_blocked_media_reader_does_not_claim_success(self):
        with mock.patch("imageio_ffmpeg.get_ffmpeg_exe", return_value="ffmpeg.exe"), \
             mock.patch.object(preparar.importlib, "import_module"), \
             mock.patch.object(preparar.subprocess, "run", side_effect=PermissionError("blocked")):
            result = preparar.check()
        self.assertFalse(result["core_ready"])
        self.assertEqual(result["code"], "ffmpeg_unavailable")


if __name__ == "__main__":
    unittest.main()
