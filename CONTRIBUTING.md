# Contribuir a Captura

1. Abre un issue con el problema o propuesta y un ejemplo ficticio reproducible.
2. Crea una rama: `git switch -c fix/descripcion-breve`.
3. Implementa el cambio conservando el procesamiento local y la separación entre interfaz y motor.
4. Instala `python -m pip install -r requirements.txt` y ejecuta `python -m unittest discover -s tests -p "test_*.py" -v`.
5. Abre un pull request con el comportamiento resultante, la validación y los límites relevantes.

No añadas audios, transcripciones, modelos, claves ni datos de clientes. Las muestras deben generarse mediante código. Los tests que abren ventanas de Windows están limitados al runner desechable de CI. Las capturas reales de micrófono o escritorio requieren una prueba manual consentida; CI no las simula como si fueran pruebas de hardware.

Usa Python 3.11 o 3.12 de 64 bits y AutoHotkey v2. El motor y el catálogo usan el mismo protocolo de peticiones y estado INI; el detalle está en [Arquitectura](docs/ARQUITECTURA.md). Los `.ahk` y `.ps1` se guardan como UTF-8 con BOM para PowerShell 5 y Windows; `.gitattributes` fija los finales de línea.

Para construir en Windows instala Inno Setup 6 y ejecuta `powershell.exe -NoProfile -File .\tools\build_release.ps1`. El script usa una lista de archivos permitidos; `dist/` y `build/` se ignoran en Git.
