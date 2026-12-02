# Componentes de terceros

La licencia MIT de este repositorio cubre su código propio. Los componentes siguientes mantienen sus licencias y avisos originales; no se incluyen sus ejecutables ni pesos de modelos en el código fuente o el instalador de Captura.

| Componente | Uso | Proyecto y licencia |
|---|---|---|
| AutoHotkey v2 | Ventanas, atajos e integración con Windows | [AutoHotkey · GPL v2](https://github.com/AutoHotkey/AutoHotkey/blob/alpha/license.txt) |
| CPython | Motor y entorno aislado | [Python · PSF](https://docs.python.org/3/license.html) |
| faster-whisper | Reconocimiento de voz | [SYSTRAN · MIT](https://github.com/SYSTRAN/faster-whisper/blob/master/LICENSE) |
| CTranslate2 | Inferencia local | [OpenNMT · MIT](https://github.com/OpenNMT/CTranslate2/blob/master/LICENSE) |
| Whisper y sus conversiones | Pesos del reconocedor | [OpenAI · MIT](https://github.com/openai/whisper/blob/main/LICENSE); cada modelo conserva su ficha y avisos |
| FFmpeg / imageio-ffmpeg | Medios, conversión y grabación | [FFmpeg · LGPL/GPL según compilación](https://ffmpeg.org/legal.html), [imageio-ffmpeg · BSD](https://github.com/imageio/imageio-ffmpeg) |
| PyAV | Dependencia del reconocedor | [PyAV · BSD](https://github.com/PyAV-Org/PyAV) |
| SoundCard | WASAPI y audio del equipo | [SoundCard · BSD](https://github.com/bastibe/SoundCard) |
| NumPy / SoundFile | Procesamiento de audio | [NumPy · BSD](https://numpy.org/doc/stable/license.html), [SoundFile · BSD y libsndfile](https://github.com/bastibe/python-soundfile) |
| Ollama (opcional) | Revisión y notas locales | [Ollama · MIT](https://github.com/ollama/ollama/blob/main/LICENSE); los modelos tienen sus propias licencias |
| Inno Setup | Construcción del instalador | [Inno Setup · licencia propia](https://jrsoftware.org/files/is/license.txt) |

El lanzador descarga AutoHotkey directamente de la release oficial y comprueba el SHA-256 fijado en `runtime.json`. La preparación descarga Python de python.org y verifica su firma, y obtiene las dependencias desde sus distribuidores. No se modifica la seguridad del equipo para cargar componentes bloqueados. Consulta las licencias exactas de las versiones instaladas antes de redistribuirlas junto a una variante de Captura.
