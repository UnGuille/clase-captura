# Captura

**Graba, transcribe y encuentra tus reuniones desde un micrófono flotante.**

Aplicación de escritorio para Windows, pensada para reuniones de requisitos, entrevistas, clases y notas de voz. Convierte audio o vídeo en texto con marcas de tiempo, mantiene un historial editable y permite preparar notas con IA local.

[![Pruebas](https://github.com/UnGuille/clase-captura/actions/workflows/ci.yml/badge.svg)](https://github.com/UnGuille/clase-captura/actions/workflows/ci.yml)
[![Versión](https://img.shields.io/github/v/release/UnGuille/clase-captura)](https://github.com/UnGuille/clase-captura/releases/latest)
[![Licencia MIT](https://img.shields.io/badge/licencia-MIT-blue.svg)](LICENSE)
![Windows 10/11 x64](https://img.shields.io/badge/Windows-10%20%2F%2011%20x64-0078D4)

**[Descargar e instalar](https://github.com/UnGuille/clase-captura/releases/latest)** · [Guía de uso](docs/USO.md) · [Arquitectura](docs/ARQUITECTURA.md) · [Pruebas](PRUEBAS.md)

![Panel compacto de Captura](docs/images/panel.png)

Ventana real de la aplicación con datos ficticios, capturada en la prueba automatizada de Windows.

## Instalar

1. Descarga **Captura-0.1.0-Setup-x64.exe** desde [Releases](https://github.com/UnGuille/clase-captura/releases/latest) y ejecútalo. Se instala para tu usuario, con acceso directo en Inicio.
2. Abre **Captura**. Pulsa el pequeño micrófono del borde para desplegar el panel.
3. En el primer uso pulsa **Preparar**: obtiene lo necesario para grabar y transcribir. No necesitas instalar AutoHotkey ni Python manualmente.
4. Graba o suelta un archivo en el panel y pulsa **Transcribir**.

La preparación inicial requiere internet, espacio en disco y puede descargar cientos de MB o varios GB según el modelo. Después, el reconocimiento se ejecuta localmente. Las notas con Ollama son opcionales y se preparan por separado.

**Requisitos:** Windows 10 u 11, procesador Intel/AMD de 64 bits y permisos para escribir en la carpeta de instalación. Se recomienda 8 GB de RAM o más para el modelo inicial `small`; los modelos grandes requieren más recursos. NVIDIA es opcional: si no está disponible, se utiliza CPU. No se instalan drivers ni CUDA.

**Alternativa ZIP:** descarga el paquete portable, extráelo completo en una carpeta donde puedas escribir y abre `Iniciar.cmd`. Mantén juntos sus archivos. El instalador de Captura no tiene firma comercial; consulta las [sumas SHA-256 y consideraciones de seguridad](SECURITY.md). No desactives las protecciones de Windows si bloquean un componente.

## Qué puedes hacer

- **Capturar audio:** micrófono, sonido del equipo o ambos. La captura de pantalla es opcional.
- **Importar medios:** MP4, MKV, MOV, WebM, MP3, WAV, M4A, FLAC y otros formatos leídos por FFmpeg. Arrastra uno o varios archivos; sólo se extrae su audio.
- **Transcribir localmente:** faster-whisper, idioma automático, vocabulario contextual, CPU y reintento automático si NVIDIA falla.
- **Revisar y exportar:** editar frases, escuchar fragmentos y guardar TXT, SRT, JSON, Markdown o Word. Los tiempos son aproximados.
- **Gestionar el historial:** buscar todas tus sesiones, renombrarlas y abrirlas desde un mismo lugar.
- **Eliminar por separado:** sólo el texto y notas, sólo el audio propio, o la sesión completa. Papelera de Captura con restauración; los originales importados desde otras carpetas se conservan.
- **Crear notas con IA local:** sugerencias de corrección comparables antes de aceptar y resúmenes de requisitos, decisiones y pendientes con Ollama.

El micrófono se puede arrastrar y plegar sin interrumpir tareas. El panel, el editor y los ajustes se redimensionan desde sus bordes. **Ctrl + Alt + F9** graba/detiene; **F10** con los mismos modificadores pliega; **F11** recupera el panel en el centro.

![Historial: buscar, abrir, renombrar y eliminar por separado](docs/images/historial.png)

## Privacidad y límites

El audio y el texto se procesan en tu equipo; no hay claves de API. Los modelos y componentes se descargan de sus distribuidores. Tus carpetas podrían estar sincronizadas por Windows/OneDrive: elige una ubicación local si lo necesitas.

Los elementos de la papelera siguen ocupando espacio y pueden restaurarse. Captura no borra originales externos ni copias que hayas exportado fuera del proyecto. No cifra los archivos guardados. [Detalles de privacidad y eliminación](SECURITY.md).

El resultado depende del audio, el idioma y el modelo: revísalo antes de usarlo como acta. No incluye transcripción en vivo ni identificación automática de hablantes. Los micrófonos y la captura de Windows dependen de sus permisos y drivers. [Casos probados y límites](PRUEBAS.md).

## Desarrollo

La interfaz está escrita en **AutoHotkey v2**, el motor y catálogo en **Python**, y la preparación/instalación en **PowerShell e Inno Setup**. Las tareas de audio y modelos se ejecutan en procesos separados para mantener la interfaz disponible.

```powershell
git clone https://github.com/UnGuille/clase-captura.git
cd clase-captura
py -3.12 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe -m unittest discover -s tests -p "test_*.py" -v
.\Iniciar.cmd
```

La suite unitaria usa datos sintéticos y las dependencias de `requirements.txt`; no necesita descargar modelos. El catálogo del historial usa sólo la biblioteca estándar. La aplicación prepara las dependencias desde su interfaz. Para construir los paquetes en Windows, instala Inno Setup 6 y ejecuta `powershell.exe -NoProfile -File .\tools\build_release.ps1`.

Este proyecto incluye gestión de errores y cancelación, escritura atómica, catálogo reconstruible, restauración sin sobrescrituras, revisión IA con control de versiones y un empaquetado por lista de archivos permitidos. [Decisiones y estructura](docs/ARQUITECTURA.md).

**GitHub Actions** ejecuta regresiones en Windows y Linux. En un runner desechable de Windows también construye el instalador, prepara componentes desde cero, transcribe voz sintética y comprueba recorridos de la interfaz. Los tags `v*` publican una release sólo después de esas comprobaciones, con instalador, ZIP y SHA-256.

Las acciones de terceros están fijadas a commits concretos para controlar qué código ejecuta la automatización.

[Contribuir](CONTRIBUTING.md) · [Cambios](CHANGELOG.md) · [Informar un fallo](https://github.com/UnGuille/clase-captura/issues/new/choose)

Código propio bajo [MIT](LICENSE). AutoHotkey, Whisper, FFmpeg y demás componentes conservan sus [licencias originales](THIRD_PARTY_NOTICES.md). El repositorio conserva su nombre inicial `clase-captura`; la aplicación se llama **Captura**.
