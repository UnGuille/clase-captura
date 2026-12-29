# Captura

**Graba, transcribe y encuentra tus reuniones desde un micrófono flotante.**

Aplicación de escritorio para Windows, pensada para reuniones de requisitos, entrevistas, clases y notas de voz. Convierte audio o vídeo en texto con marcas de tiempo, mantiene un historial editable y permite preparar notas con IA local.

[![Pruebas](https://github.com/UnGuille/clase-captura/actions/workflows/ci.yml/badge.svg)](https://github.com/UnGuille/clase-captura/actions/workflows/ci.yml)
[![Versión](https://img.shields.io/github/v/release/UnGuille/clase-captura)](https://github.com/UnGuille/clase-captura/releases/latest)
[![Licencia MIT](https://img.shields.io/badge/licencia-MIT-blue.svg)](LICENSE)
![Windows 10/11 x64](https://img.shields.io/badge/Windows-10%20%2F%2011%20x64-0078D4)

**[Descargar instalador para Windows](https://github.com/UnGuille/clase-captura/releases/latest/download/Captura-Setup-x64.exe)** · [Todas las descargas](https://github.com/UnGuille/clase-captura/releases/latest) · [Guía de uso](docs/USO.md) · [Arquitectura](docs/ARQUITECTURA.md) · [Pruebas](PRUEBAS.md)

![Panel de Captura](docs/images/panel.png) ![Grabando una junta mientras otra pasa a texto](docs/images/grabando.png)

Ventanas reales de la aplicación con datos ficticios.

## Instalar

1. Descarga [**Captura-Setup-x64.exe**](https://github.com/UnGuille/clase-captura/releases/latest/download/Captura-Setup-x64.exe) y ejecútalo. Se instala para tu usuario, con acceso directo en Inicio. No necesitas cuenta de GitHub.
2. Abre **Captura**. Verás el panel con los tres pasos; al ocultarlo queda un micrófono en el borde.
3. En el primer uso pulsa **Preparar**: obtiene lo necesario para grabar y transcribir. No necesitas instalar AutoHotkey ni Python manualmente.
4. Pulsa **Grabar**, elige qué quieres grabar, o suelta un archivo en el panel. Al terminar, pulsa **Pasar a texto**.

La preparación inicial requiere internet, espacio en disco y puede descargar cientos de MB o varios GB según el modelo. Después, el reconocimiento se ejecuta localmente. Las notas con Ollama son opcionales y se preparan por separado.

**Requisitos:** Windows 10 u 11, procesador Intel/AMD de 64 bits y permisos para escribir en la carpeta de instalación. Se recomienda 8 GB de RAM o más para el modelo inicial `small`; los modelos grandes requieren más recursos. NVIDIA es opcional: si no está disponible, se utiliza CPU. No se instalan drivers ni CUDA.

**Alternativa ZIP:** descarga el paquete portable, extráelo completo en una carpeta donde puedas escribir y abre `Iniciar.cmd`. Mantén juntos sus archivos. El instalador de Captura no tiene firma comercial; consulta las [sumas SHA-256 y consideraciones de seguridad](SECURITY.md). No desactives las protecciones de Windows si bloquean un componente.

## Qué puedes hacer

- **Grabar una reunión:** pantalla completa o región, sonido de la reunión y micrófono seleccionables por separado. Con pantalla se guarda MP4; sin ella, M4A.
- **Teams, Google Meet y Zoom:** se captura lo que suena en la salida elegida, incluidos auriculares. Usa el mismo dispositivo que en la reunión; no requiere conectarse a sus cuentas.
- **Aguantar juntas largas:** hasta 10 horas de grabación. Si se desconecta un audífono, se bloquea la pantalla o se apaga la PC, lo grabado se conserva y se puede recuperar.
- **Grabar mientras otra grabación pasa a texto:** una fila muestra cuál va, qué porcentaje lleva, cuánto falta y cuántas son.
- **Elegir cuánto usa de tu PC:** Tranquilo, Equilibrado o Al máximo, con la memoria y el procesador libres a la vista.
- **Importar medios:** MP4, MKV, MOV, WebM, MP3, WAV, M4A, FLAC y otros formatos leídos por FFmpeg. Arrastra uno o varios archivos; sólo se extrae su audio.
- **Transcribir localmente:** faster-whisper, idioma automático, vocabulario contextual, CPU y reintento automático si NVIDIA falla.
- **Revisar y exportar:** editar frases, escuchar fragmentos y guardar TXT, SRT, JSON, Markdown o Word. Los tiempos son aproximados.
- **Gestionar el historial:** buscar todas tus sesiones, renombrarlas y abrirlas desde un mismo lugar.
- **Organizar en carpetas con emoji y color:** varias sesiones a la vez, y una carpeta fija para las próximas. Tus archivos no cambian de lugar.
- **Aprender las teclas con sólo verlas:** aparecen en pequeño al pie de cada ventana y se encienden al pulsarlas. F1 muestra todas; se pueden ocultar.
- **Eliminar por separado:** sólo el texto y notas, sólo el audio propio, o la sesión completa. Papelera de Captura con restauración; los originales importados desde otras carpetas se conservan.
- **Crear notas con IA local:** sugerencias de corrección comparables antes de aceptar y resúmenes de requisitos, decisiones y pendientes con Ollama.
- **Actualizar automáticamente:** las versiones instaladas buscan una edición estable una vez al día y la aplican al quedar plegadas, sin tareas ni ediciones pendientes. Puedes desactivarlo o buscar manualmente en Ajustes → Más → Actualizaciones.

El micrófono se puede arrastrar y plegar sin interrumpir tareas. El panel, el editor y los ajustes se redimensionan desde sus bordes. **Ctrl + Alt + F9** graba/detiene; **F10** con los mismos modificadores pliega; **F11** recupera el panel en el centro.

![Historial: carpetas con emoji y color, buscar, abrir, renombrar y eliminar por separado](docs/images/historial.png)

<details>
<summary>Ver las opciones de grabación y actualizaciones</summary>

![Pantalla, sonido de la reunión y micrófono](docs/images/grabacion.png)

![Emoji y color de una carpeta](docs/images/carpeta.png) ![Teclas útiles](docs/images/teclas.png)

![Fila de audios que pasan a texto](docs/images/fila.png) ![Cuánto puede usar de tu PC](docs/images/recursos.png)

![Control de actualizaciones automáticas](docs/images/actualizaciones.png)

</details>

## Privacidad y límites

El audio y el texto se procesan en tu equipo; no hay claves de API. Los modelos y componentes se descargan de sus distribuidores. Tus carpetas podrían estar sincronizadas por Windows/OneDrive: elige una ubicación local si lo necesitas.

Los elementos de la papelera siguen ocupando espacio y pueden restaurarse. Captura no borra originales externos ni copias que hayas exportado fuera del proyecto. No cifra los archivos guardados. [Detalles de privacidad y eliminación](SECURITY.md).

El resultado depende del audio, el idioma y el modelo: revísalo antes de usarlo como acta. No incluye transcripción en vivo ni identificación automática de hablantes. Los micrófonos y la captura de Windows dependen de sus permisos y drivers. [Casos probados y límites](PRUEBAS.md).

## Compartir y actualizar

Comparte el [enlace fijo al instalador](https://github.com/UnGuille/clase-captura/releases/latest/download/Captura-Setup-x64.exe): siempre descarga la última versión publicada. También puedes compartir la página de [Releases](https://github.com/UnGuille/clase-captura/releases/latest), que incluye ZIP, instaladores numerados y SHA-256.

**Desde 0.1.x:** instala una vez la versión 0.2.0 o posterior para recibir el actualizador; las versiones antiguas no pueden añadirlo por sí solas. Después, la app descarga actualizaciones verificadas y se reinicia al estar libre y plegada. Las preferencias, sesiones y modelos se conservan.

Las copias administradas con Git conservan el control del desarrollador y no se sobrescriben automáticamente. El ZIP sin `.git` también puede actualizarse mediante el instalador sobre esa misma carpeta; para una instalación normal se recomienda el EXE.

Una IA con acceso a tu computadora y herramientas de instalación puede ayudarte a descargarlo e instalarlo. Un chat sin esas herramientas sólo puede darte instrucciones. [Guía breve para instalar con ayuda de una IA](docs/INSTALAR.md).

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
