# Clase Captura

Grabación, transcripción y apuntes locales para clases y conferencias en Windows 10/11. Menú oscuro, botones dibujados y panel plegable que se puede arrastrar. Es una aplicación independiente del mostrador de teclas.

## Preparación inicial

Necesitas **AutoHotkey v2**, **Python 3.11 o 3.12 de 64 bits** y conexión durante la instalación y descarga inicial. No hace falta abrir PowerShell como administrador. No hay que cambiar la política de ejecución de Windows permanentemente.

Desde la carpeta del programa:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Instalar.ps1
```

El instalador busca Python 3.12 en su ruta habitual del usuario. Si está en otro lugar:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Instalar.ps1 -Python "C:\ruta\python.exe"
```

Esto crea un entorno `.venv` junto al programa, instala sus dependencias y comprueba que pueden cargarse. No graba, no escucha el micrófono y no descarga modelos de voz. El ejecutable FFmpeg está incluido en la dependencia imageio-ffmpeg; opcionalmente puedes proporcionar tu propia compilación con gdigrab/libx264 en `herramientas\ffmpeg.exe`.

1. Abre **ClaseCaptura.ahk** con AutoHotkey v2.
2. En **Ajustes**, elige el modelo y pulsa **Descargar**. La aplicación pide confirmación antes de acceder a Hugging Face. Los modelos grandes pueden ocupar varios GB.
3. `small` es el valor inicial. Puedes elegir tiny, base, medium, large-v3-turbo o large-v3 según tu memoria y la precisión que necesites.
4. Pulsa **Guardar y detectar fuentes** para listar micrófonos, salidas de audio y modelos locales de Ollama. Esta acción enumera dispositivos; no graba una muestra.

Si falta el modelo o su descarga está incompleta, se detecta antes de iniciar NVIDIA/CPU o crear un proyecto nuevo. El panel muestra un aviso en español y el botón **Descargar modelo**. Pulsa ese botón, confirma la descarga y espera a que termine; después vuelve a pulsar **Transcribir**. También puedes descargarlo desde Ajustes. No se descargan pesos automáticamente al intentar transcribir. Los detalles técnicos de un fallo quedan en el registro del trabajo.

Python: https://www.python.org/downloads/windows/ · AutoHotkey: https://www.autohotkey.com/

## Grabar una clase

En Ajustes puedes elegir:

- Audio del equipo y micrófono, sólo uno de ellos o sin audio.
- La salida concreta que se capturará, por ejemplo tus auriculares; no se graban automáticamente todas las salidas del equipo.
- Pantalla completa de un monitor o una región seleccionada arrastrando. Esc cancela la selección. La región debe estar dentro de una pantalla conectada.
- Sólo audio: desmarca **Grabar pantalla también**.
- 15, 20 o 30 FPS y duración máxima de 1 a 240 minutos.
- Carpeta de proyectos.

**Grabar** inicia una captura visible y pliega el panel. El panel compacto muestra el tiempo y tiene un botón **Detener**. Puedes moverlo desde el título y expandirlo con **Abrir**. La grabación empieza al pulsar Grabar; el menú puede aparecer dentro del vídeo si está en la zona capturada. No se promete exclusión de las ventanas de la aplicación.

En el panel grande aparece un indicador de nivel combinado de audio. Si permanece en cero mientras hay voz, comprueba las fuentes antes de grabar una conferencia completa. El porcentaje representa nivel aproximado, no precisión de transcripción.

**Detener** termina las pistas y combina el resultado en MP4, o M4A si es sólo audio. **Cancelar durante una grabación también la detiene y guarda**, sin borrar lo grabado. Salir durante un trabajo solicita terminarlo: espera a que se guarde y vuelve a pulsar Salir.

| Atajo | Acción |
|---|---|
| Ctrl + Alt + F9 | Grabar o detener |
| Ctrl + Alt + F10 | Plegar o expandir |
| Ctrl + Alt + F11 | Mostrar el panel centrado en la pantalla principal |

El menú del icono de bandeja permite recuperar la ventana. El panel principal y el compacto también aparecen en la barra de tareas. Las posiciones se ajustan al área de una pantalla conectada al abrir el panel.

Si vuelves a ejecutar el mismo archivo cuando ya está abierto, se muestra el panel de la instancia existente: no se inicia otra grabación ni se termina el trabajo actual. También puedes elegir **Mostrar Clase Captura** o **Traer al centro de la pantalla** en el icono de bandeja. Si ambos paneles quedaron ocultos, Ctrl + Alt + F10 recupera el principal.

Al pasar desde una versión anterior sin esta recuperación, puede ser necesario cerrar esa copia desde su icono de bandeja → Salir y volver a abrir el archivo actualizado. Si conserva un diálogo de error, pulsa ExitApp en ese diálogo. No cierres una copia que todavía está grabando o guardando: detén su captura normalmente primero. La aplicación identifica esa situación y muestra instrucciones en lugar de ignorar la nueva ejecución.

Un fallo durante la construcción inicial muestra un aviso y deja su registro en `%LOCALAPPDATA%\ClaseCaptura\inicio-error.log`, para evitar que el arranque falle sin explicación.

## Cambiar el tamaño de las ventanas

Puedes arrastrar cualquier borde o esquina del panel principal, el panel compacto, Ajustes y el editor de transcripción. Las ventanas sin título también muestran los cursores de redimensionado en su perímetro. Para mover los paneles, arrastra su título.

Los controles se recolocan y los botones se redibujan sobre la misma ventana durante el ajuste; no se oculta ni se reconstruye el panel. El mensaje de estado tiene desplazamiento para leerlo completo incluso con la ventana pequeña. Los tamaños se conservan al plegar, volver a abrir y salir normalmente, con un mínimo para mantener accesibles sus controles. Abrir otra pantalla o desconectarla ajusta las ventanas al área disponible al mostrarlas.

## Abrir y transcribir archivos

**Abrir archivo** permite elegir una grabación o arrastrarla sobre el panel. No se sube a un servidor. Después pulsa **Transcribir**. Se crea una carpeta de proyecto con fecha e identificador; el archivo importado permanece en su ubicación original y debe conservarse para escucharlo después.

La transcripción usa únicamente modelos ya descargados; no inicia descargas automáticas. Primero prepara la pista de audio con FFmpeg como onda mono float32 a 16 kHz, evitando la incompatibilidad de lectura de faster-whisper 1.2 con PyAV 19. El modo inicial intenta NVIDIA y, si falla incluso dentro del proceso nativo, reinicia la transcripción desde el principio en CPU, reutilizando el audio preparado. También puedes forzar CPU o NVIDIA. La interfaz muestra el dispositivo, el tiempo procesado y un progreso aproximado; durante carga del modelo o descargas el porcentaje no está disponible.

Para NVIDIA, faster-whisper requiere las bibliotecas CUDA 12/cuBLAS y cuDNN 9 compatibles con CTranslate2. Este instalador no cambia drivers ni instala CUDA. Sin esas bibliotecas se usa CPU en modo automático. En la prueba de esta PC faltó `cublas64_12.dll`; el reintento en CPU completó las transcripciones. No se promete una velocidad concreta para conferencias largas.

Al terminar aparece el editor. Puedes:

- Seleccionar una frase y editar su texto; doble clic lleva al área de edición.
- Escuchar 15 segundos desde el tiempo de la frase mediante la salida predeterminada de Windows.
- Guardar la edición sin alterar sus tiempos; se actualizan todos los formatos.
- Abrir el documento o la carpeta del proyecto.
- Volver a abrir proyectos existentes desde **Abrir proyecto**. Se recuerda el último proyecto al cerrar.

Las ediciones se mantienen en memoria al ocultar el editor. Al cambiar de archivo o salir, se pregunta antes de descartar cambios pendientes. La edición se bloquea mientras se está guardando para evitar perder cambios simultáneos. Una nueva transcripción del mismo audio requiere abrirlo otra vez como archivo, creando otro proyecto; no sobrescribe las correcciones anteriores.

## Apuntes con Ollama

Es opcional: la grabación, transcripción y exportación funcionan sin Ollama.

Instala y abre Ollama y descarga un modelo **local** adecuado para tu memoria. Puedes ver tus modelos en la aplicación de Ollama o con `ollama list`. En Ajustes, pulsa Guardar y detectar fuentes y selecciona o escribe el nombre exacto del modelo instalado. La aplicación no descarga modelos de Ollama por su cuenta.

En el editor, guarda las correcciones y pulsa **Crear apuntes**. Se procesa la transcripción completa en bloques para no enviar una conferencia entera a una ventana de contexto pequeña. Cada bloque produce resumen, conceptos, definiciones, ejemplos, preguntas y pendientes expresamente mencionados, conservando referencias horarias cuando corresponda. Los bloques se reúnen arriba de la transcripción completa en el documento. Los apuntes son generados por IA y deben revisarse.

Se utiliza exclusivamente `http://127.0.0.1:11434`, sin proxies ni redirecciones. Se comprueba la información del modelo y se rechazan variantes remotas/cloud. Si editas la transcripción después de generar apuntes, se añade un aviso para regenerarlos.

## Archivos y recuperación

Los proyectos se guardan por defecto en **Documentos\Clase Captura**; esa carpeta puede estar sincronizada por OneDrive según tu Windows. Puedes cambiarla por una carpeta local sin sincronizar en Ajustes. La aplicación no configura sincronización ni envía tus grabaciones a un servicio.

Cada proyecto contiene:

| Archivo | Contenido |
|---|---|
| grabacion.mp4 / grabacion.m4a | Captura propia finalizada |
| proyecto.json / proyecto.ini | Referencia al archivo de origen |
| transcripcion.txt | Texto con referencias de tiempo |
| transcripcion.srt | Subtítulos |
| transcripcion.json / segmentos.tsv | Frases con sus tiempos para el editor |
| apuntes.md | Apuntes generados, si se solicitaron |
| clase.md / clase.docx | Apuntes arriba y transcripción completa debajo |
| _captura/ | Pistas originales de micrófono, equipo y pantalla para recuperar o rehacer una mezcla |

Las pistas originales ocupan espacio adicional y se conservan deliberadamente; no son respaldos del código. No se elimina automáticamente ningún proyecto. Si se interrumpe la grabación, pueden quedar WAV o MKV parciales en `_captura`; no se garantiza recuperar un archivo cuyo encabezado no llegó a cerrarse. El resultado final sólo se anuncia cuando termina la combinación.

Si importaste un archivo externo, mover la carpeta del proyecto no mueve ese archivo. Si Word tiene abierto `clase.docx`, ciérralo antes de volver a exportar. Los archivos de texto pueden haberse guardado aunque Word impida actualizar el documento.

Configuración, modelos descargados y estados de trabajo: `%LOCALAPPDATA%\ClaseCaptura`. Cada trabajo tiene un `estado.ini` y, si falla, `error.log`; los subprocesos NVIDIA/CPU dejan sus diagnósticos en sus subcarpetas. Puedes leer el mensaje desplazándote dentro de su campo de texto o elegir **Ver estado completo** en el menú del icono de bandeja.

El audio normalizado para Whisper es temporal y se elimina al terminar o cancelar normalmente el trabajo. Un cierre forzado puede dejar ese parcial; las grabaciones de origen y las pistas de `_captura` se conservan.

Cancelar es cooperativo. Si una biblioteca está bloqueada, después de 20 segundos el panel permite terminar únicamente el motor que inició; sus hijos pertenecen a un Job de Windows para evitar dejar FFmpeg grabando. Si se cierra inesperadamente la interfaz, el motor detecta la falta de latido e intenta finalizar la captura. Ninguna de estas vías sustituye una parada normal. Los archivos parciales se conservan.

## Límites de esta entrega

- Es transcripción posterior a la grabación, sin subtítulos en vivo ni identificación automática de hablantes.
- La calidad depende del audio, ruido, idioma y modelo. Whisper puede equivocarse o generar texto incorrecto; revisa antes de compartir.
- WASAPI depende del dispositivo/driver, permisos de micrófono y salidas activas. Cambiar dispositivos durante una captura puede interrumpirla. Algunos equipos tienen problemas con entradas de un solo canal o loopback en silencio.
- La captura usa CPU para codificar pantalla; no se promete sincronía exacta de fotogramas con entradas de audio independientes. Vídeo protegido puede verse negro.
- La UI permanece operativa durante el procesamiento, pero la cancelación durante carga de modelos o una llamada bloqueada puede tardar.
- Se ejecutaron pruebas con voz sintética, captura de una región controlada y uso real de la interfaz. Consulta [PRUEBAS.md](PRUEBAS.md) para los resultados, los límites y los comandos de reproducción. No se transcribieron grabaciones personales ni se validó una clase continua de varias horas.

## Subir el código a GitHub

Desde esta carpeta, para crear un repositorio nuevo:

```powershell
git init
git add -- .gitignore ClaseCaptura.ahk motor.py Instalar.ps1 requirements.txt README.md PRUEBAS.md tests
git commit -m "Añade grabación y transcripción local de clases"
git branch -M main
```

Si tienes GitHub CLI instalado y tu sesión iniciada, puedes crear el repositorio privado y subirlo:

```powershell
gh repo create clase-captura --private --source=. --remote=origin --push
```

Para actualizaciones posteriores usa esos mismos archivos explícitos, `git commit` y `git push`. No publiques grabaciones, transcripciones, modelos, `.venv` ni proyectos personales. No se creó ni publicó un repositorio durante esta entrega.

## Componentes

- [AutoHotkey v2](https://www.autohotkey.com/docs/v2/): interfaz, controles, atajos y coordinación.
- [FFmpeg](https://ffmpeg.org/ffmpeg-devices.html#gdigrab): captura y combinación de medios.
- [SoundCard](https://github.com/bastibe/SoundCard): audio de Windows mediante WASAPI, incluido loopback.
- [faster-whisper](https://github.com/SYSTRAN/faster-whisper): transcripción Python/CTranslate2, con GPU o CPU.
- [Ollama](https://docs.ollama.com/api/generate): generación opcional de apuntes locales.

No es 100% AutoHotkey: la interfaz está en AHK, el motor en Python y el procesamiento nativo en sus dependencias. Conserva los avisos y licencias de esas dependencias si redistribuyes sus binarios; este repositorio sólo incluye nuestro código y la lista de dependencias.
