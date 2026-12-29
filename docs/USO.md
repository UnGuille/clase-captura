# Captura

Grabación, transcripción y notas locales para reuniones de requisitos con clientes, entrevistas, conferencias, clases y otros audios en Windows 10/11. Un panel oscuro con íconos en cada acción, y un micrófono flotante de **40 × 40 píxeles lógicos** para tenerlo a mano. Windows adapta su tamaño físico al escalado de pantalla.

## Empezar sin comandos

1. Instala Captura desde [Releases](https://github.com/UnGuille/clase-captura/releases/latest) y ábrelo desde Inicio; con el ZIP, extráelo completo y abre **Iniciar.cmd**. Si ya usas AutoHotkey v2, también puedes abrir **ClaseCaptura.ahk**.
2. La aplicación comprueba los componentes y la voz que necesita, sin conectarse a internet para esa comprobación.
3. Si falta algo, pulsa **Preparar Captura** y después **Preparar y continuar**. El asistente muestra el progreso y permite reintentar o cancelar.
4. Elige **Grabar** o **Abrir archivo**. Después aparecerá la siguiente acción: transcribir, detener y guardar, o ver el resultado.

La preparación puede instalar Python compatible de 64 bits para tu usuario, crear `.venv`, instalar los componentes de audio y descargar el modelo de voz elegido. Reutiliza lo que ya está disponible. Requiere internet si falta una descarga; puede ocupar cientos de MB y, con los modelos grandes, varios GB. Se muestra esa información antes de empezar. No necesitas escribir comandos ni abrir la aplicación como administrador.

Los instaladores se obtienen de los sitios oficiales de Python y Ollama y se verifica su firma antes de ejecutarlos. La preparación no configura CUDA ni cambia la seguridad de Windows: la transcripción funciona con el procesador del equipo. Si Windows o una red administrada impiden instalar algo, el asistente permite consultar los detalles; no puede garantizar resolver restricciones de la organización.

Después de preparar los componentes y la voz puedes transcribir sin conexión. Para volver a comprobar o reparar, entra en **Ajustes → Revisar preparación**. Si ya tienes Python 3.11/3.12 de 64 bits en otra ubicación, **Avanzado: elegir Python** permite indicarlo.

La preparación de **Notas IA** es independiente y opcional. Instala Ollama si falta y reutiliza modelos locales; si no encuentra uno, puede descargar `qwen3.5:4b`. Esta descarga puede ocupar varios GB. Puedes grabar y transcribir sin prepararla.

Para usuarios que prefieran la consola:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Instalar.ps1 -PermitirInstalarPython -Modelo small
```

`-Comprobar` sólo diagnostica y no instala ni descarga. `-Python "C:\ruta\python.exe"` permite indicar una instalación existente. FFmpeg está incluido en imageio-ffmpeg; también puedes proporcionar tu propia compilación en `herramientas\ffmpeg.exe`.

## Una pantalla, un siguiente paso

La pantalla principal tiene dos entradas: **Grabar** y **Abrir archivo**, y debajo los tres pasos: graba o abre, pásalo a texto, lee y comparte. El botón rojo es siempre lo que sigue: **Pasar a texto** cuando hay un audio y **Leer el texto** al terminar, junto a **Copiar**, **Word** y **Carpeta**. Durante una tarea verás el tiempo y los niveles, o el porcentaje y cuánto falta.

Arriba están los iconos de **Tus sesiones**, **Ajustes** y **Ocultar**, con ayuda al pasar el mouse. Tus sesiones permite buscar y gestionar todas las grabaciones y transcripciones encontradas en sus carpetas. **Detalles** conserva los mensajes completos y permite abrir los registros; los avisos técnicos sobre el procesador o NVIDIA no ocupan la pantalla principal.

Los errores habituales proponen un paso concreto: preparar una voz faltante, elegir otro archivo si no tiene audio legible, revisar el micrófono, usar el procesador si falla NVIDIA o consultar los archivos si no se pudo guardar. Los proyectos originales se mantienen al reintentar.

Los ajustes se distribuyen en **Audio**, **Texto**, **Equipo**, **Notas IA** y **Más**. Puedes cambiar de sección sin reconstruir ni cerrar la ventana. Los campos de contexto y glosario son opcionales.

## Micrófono flotante

Al ocultar el panel con **−** queda un micrófono cerca del lateral derecho; un clic vuelve a abrirlo. Las ventanas de Captura aparecen sin quitarte el teclado: sólo lo toman si haces clic o pasas el mouse por ellas. Arrástralo para moverlo: se atrae a los laterales al acercarlo, pero se queda libre cuando lo alejas. Recuerda la posición y se ajusta a una pantalla conectada al volver a mostrarse. La atracción se puede desactivar en Ajustes.

Al grabar se convierte en una píldora con el tiempo y un botón rojo para detener; al pasar a texto muestra el porcentaje. Plegar no interrumpe ninguna tarea. El clic derecho permite abrir el panel, importar archivos, detener y guardar, abrir Ajustes o salir. El tiempo, nivel y estado completo aparecen en el panel expandido y en el menú de bandeja.

| Atajo | Acción |
|---|---|
| Ctrl + Alt + F9 | Grabar o detener |
| Ctrl + Alt + F10 | Plegar o expandir |
| Ctrl + Alt + F11 | Recuperar el panel centrado en la pantalla principal |
| F1 | Ver todas las teclas |
| Ctrl + O · Ctrl + F | En el panel: abrir un archivo · tus sesiones |
| Entrar · F2 · F3 · Suprimir | En tus sesiones: abrir · renombrar · elegir carpeta · eliminar |
| Ctrl + S · Ctrl + Espacio | En el editor: guardar · escuchar la frase |

Las más útiles se ven al pie de cada ventana y se encienden al pulsarlas. Púlsalas con el mouse, o F1, para ver la guía completa. Si ya te las sabes, apaga ahí **Mostrar las teclas en las ventanas**; también está en Ajustes → Más → **Teclas útiles**. Los atajos siguen funcionando.

El panel principal aparece en la barra de tareas; el micrófono es una herramienta flotante sin otra entrada en esa barra. Arrastra el título para mover el panel. Puedes redimensionar el panel principal, Ajustes, el editor y la comparación de IA desde sus bordes o esquinas. El micrófono conserva su tamaño compacto. Los controles se recolocan sobre la misma ventana. Al actualizar este diseño, el panel toma una vez el tamaño inicial de 400 × 430 píxeles lógicos, más 34 de alto si las teclas están a la vista.

Ejecutar de nuevo el mismo archivo muestra la instancia existente sin detener su trabajo. Al actualizar, cierra primero la copia anterior desde **Salir** y vuelve a abrir el archivo; abrirlo dos veces no recarga su código. Si aún graba o guarda, espera a que termine antes de salir. Un fallo al iniciar muestra un aviso y deja `%LOCALAPPDATA%\ClaseCaptura\inicio-error.log`.

## Grabar una reunión o sesión

**Sólo audio por defecto**. Ajustes permite elegir equipo y micrófono, sólo equipo, sólo micrófono o sin audio. Selecciona la salida concreta que quieres capturar, por ejemplo tus auriculares; no se graban todas las salidas simultáneamente.

**Grabar** pregunta qué quieres: **La reunión** (lo que suena), **Mi voz** y **Mi pantalla** (video MP4). Lo habitual funciona sin tocar nada; en **Elegir micrófono, bocina o pantalla** puedes indicar aparatos concretos. **Empezar a grabar** inicia la captura y pliega el panel al micrófono. Ctrl + Alt + F9 permite grabar directamente con las últimas opciones o detener. También puedes detener desde el clic derecho del micrófono o el panel. **Cancelar durante una grabación también detiene y guarda**, sin borrar lo grabado. Salir durante una tarea solicita terminarla: espera y vuelve a pulsar Salir.

El micrófono de Captura se controla independientemente del botón de silencio de la llamada. El sonido del equipo incluye lo que salga por el dispositivo seleccionado, como notificaciones. Si grabas video sin ninguna fuente de audio, la sesión se marca como **Video sin audio** y no se ofrece transcribirla. Para las reuniones se usa captura local; no es una integración oficial con los servidores de sus proveedores. [Instalación y configuración de reuniones](INSTALAR.md).

En el panel expandido aparece el tiempo y un nivel aproximado para la reunión y otro para tu voz, con un aviso si se pierde la conexión. Si permanece en cero mientras hay voz, comprueba las fuentes antes de grabar una conferencia completa. El nivel no representa precisión de reconocimiento.

Puedes activar **Grabar también la pantalla** en Ajustes → Más, elegir monitor o seleccionar una región arrastrando; Esc cancela la selección. También puedes elegir 15/20/30 FPS y un límite de 1 a 600 minutos (240 al inicio). Al actualizar desde la interfaz anterior se desactiva una vez la captura de pantalla; puedes volver a activarla. Las capturas propias se guardan en M4A, o MP4 si activaste pantalla. El menú puede aparecer dentro de un vídeo si está en la región capturada.

## Abrir archivos y arrastrar y soltar

**Abrir archivo** acepta uno o varios medios. También puedes **soltarlos sobre el micrófono o el panel**. Pulsa **Pasar a texto** para procesarlos. Si son varios, pasan a texto uno por uno; **Tus sesiones** permite abrir proyectos anteriores. Soltar archivos mientras se graba o se pasa a texto los agrega a la fila sin interrumpir nada.

## Grabar mientras se pasa a texto

Pasar a texto ocurre en segundo plano: puedes grabar, abrir otra sesión o corregir un texto mientras tanto. El panel muestra una franja con el porcentaje, el nombre, cuántos audios son y cuánto falta. Púlsala para ver la fila completa, agregar otro audio, quitar uno o detener el que está en curso; lo avanzado se conserva. Mientras grabas, la transcripción cede el procesador y avanza más despacio.

Si cierras Captura con audios pendientes, al volver a abrirla aparece **Continuar**. La IA de notas y corrección espera a que termine el audio en curso.

## Cuánto puede usar de tu PC

La primera vez que pasas un audio a texto en una PC sin una NVIDIA que se pueda usar, con 8 GB de memoria o menos, o con 4 núcleos o menos, Captura muestra lo que detectó y te deja elegir:

| Opción | Qué hace |
|---|---|
| **Tranquilo** | Hasta 2 núcleos. Tarda más y casi no se nota. |
| **Equilibrado** | Hasta 4 núcleos. Puedes seguir trabajando. Es lo inicial. |
| **Al máximo** | Todos los núcleos y varios tramos a la vez si hay 2 GB de memoria libre. Conviene cerrar el navegador, juegos y programas pesados, y conectar el cargador. |

Se cambia en **Ajustes → Equipo** o desde la ventana de la fila, también a media transcripción: la prioridad cambia al momento y los núcleos en el siguiente bloque de unos 10 minutos.

El selector incluye MP4, MKV, MOV, AVI, WebM, M4V, MPEG, MPG, MTS, M2TS, TS, WMV, FLV, 3GP, MXF, MP3, WAV, M4A, AAC, FLAC, OGG, Opus, WMA, AIF/AIFF, AMR, M4B, MP2, AC3, CAF y WEBA. Puedes elegir otros con «Todos los archivos»: la compatibilidad real depende de FFmpeg y de que tengan una pista de audio legible. Archivos incompletos, protegidos o sin sonido pueden rechazarse.

Cada importación crea un proyecto con fecha e identificador. Se extrae **sólo la primera pista de audio** en `audio.flac` mono a 16 kHz, preparada para reconocimiento. El vídeo importado **no se copia ni se borra**. La escucha utiliza el audio del proyecto aunque el archivo externo cambie de sitio. Esta conversión no sustituye al original como archivo maestro de calidad.

La preparación temporal float32 evita la incompatibilidad de lectura de faster-whisper 1.2 con PyAV 19. En modo automático se intenta NVIDIA y, si falla, se reinicia la transcripción en CPU reutilizando ese audio. La interfaz muestra el dispositivo, el tiempo procesado y un progreso aproximado. Durante la carga de modelos el porcentaje puede no estar disponible.

NVIDIA requiere CUDA 12/cuBLAS y cuDNN 9 compatibles con CTranslate2. El instalador no modifica drivers ni instala CUDA. Si falta cuBLAS, el modo automático reintenta en CPU. El panel explica que se utilizó CPU, y el detalle técnico queda en los registros del subproceso `cuda`. Ese aviso no significa que la transcripción haya fallado. No se promete una velocidad concreta para sesiones largas.

## Audio largo, idioma y silencios

Se recorre el archivo completo; el límite de minutos de grabación no recorta los archivos importados. El estado muestra tiempo reconocido / duración total, idioma, dispositivo y número de frases al terminar. El informe `reconocimiento.json` registra duración de entrada, procesamiento terminado, idioma, última frase, modelo y si se reintentó sin filtro. Procesar todo el archivo no garantiza reconocer cada palabra.

**Detectar automáticamente** es el idioma inicial. Puedes fijar Español o Inglés en Ajustes cuando lo necesites; se respetan las preferencias de idioma que hayas guardado. En una canción en inglés, forzar Español puede empeorar el resultado.

El [filtro de voz de faster-whisper](https://github.com/SYSTRAN/faster-whisper#vad-filter) descarta partes que considera sin habla. Puede confundir canto o voz difícil con ruido. Ahora, si conserva menos del 15 % de un archivo de al menos 30 segundos pero hay señal audible en buena parte del audio, se reintenta el archivo completo sin ese filtro. El estado indica el reintento y se conserva un aviso para revisar la calidad.

En Ajustes puedes apagar **Saltar los silencios** para música o audio difícil. Eso puede tardar más y reconocer texto incorrecto sobre ruido o silencios: comprueba el resultado contra el audio. Las canciones no son una prueba equivalente a una conversación y no se garantiza exactitud de letras cantadas. Las marcas de tiempo también son aproximadas, aunque se solicita alineación por palabra para mejorarlas.

## Editar y mejorar la transcripción

El editor permite seleccionar una frase, editarla, escuchar 15 segundos desde su tiempo y guardar TXT, SRT, JSON, Markdown y Word. El doble clic lleva al área de edición. Las correcciones conservan los tiempos. Las ediciones pendientes se mantienen al ocultar el editor y se pregunta antes de descartarlas al cambiar de archivo o salir.

En **Ajustes → Texto → ¿De qué tratará?**, escribe el tema, por ejemplo «Reunión de requisitos del portal de pedidos del cliente». En el campo de nombres y palabras, añade productos, términos, siglas o apellidos tal como deben escribirse. Son pistas para el reconocedor, parecidas al vocabulario personalizado de un teclado. Usa pistas breves y relevantes: no completan lo que no se escuchó ni garantizan una palabra correcta.

**Corregir con IA** propone puntuación, tildes y correcciones conservadoras de términos. Necesita Ollama abierto y un modelo local instalado. **Automático (local)** elige el de menor tamaño entre los disponibles; también puedes indicar uno concreto. **Abrir Ollama** en Ajustes abre su aplicación si está instalada. La grabación y la transcripción normal funcionan sin Ollama.

La comparación muestra **texto actual y propuesta** antes de aplicar. Puedes conservar el texto actual o aceptar las sugerencias. Se conservan las frases y sus tiempos; se rechazan cambios de cifras, negaciones, ampliaciones excesivas y respuestas con una estructura incorrecta. Si editaste el texto después de revisar, esa propuesta no puede sobrescribirlo: genera otra revisión.

Estas comprobaciones no garantizan equivalencia de significado. La IA puede cambiar indebidamente una palabra o un nombre; escucha los fragmentos dudosos antes de aceptar. No se usa un autocompletado que invente continuaciones para dar apariencia de coherencia.

**Ver original** abre la transcripción inicial conservada en `transcripcion-original.json` y `.txt`. En proyectos antiguos sin esos archivos se conserva la versión que existía al comenzar la primera revisión o edición con esta versión. Volver a transcribir un audio requiere abrirlo otra vez como archivo para crear otro proyecto, sin sobrescribir ediciones anteriores.

## Notas y acuerdos con Ollama

En **Ajustes → Notas IA**, pulsa **Preparar notas** para instalar lo que falte. También puedes usar una instalación y modelos locales existentes. **Buscar** actualiza la lista. La descarga de modelos sólo empieza al iniciar expresamente la preparación; no se descarga al grabar ni al transcribir.

En el editor, guarda las correcciones y pulsa **Crear resumen**. La transcripción se procesa en bloques para resumir necesidades y requisitos, decisiones y acuerdos, conceptos explicados, preguntas abiertas y pendientes. Los responsables y fechas sólo se incluyen si se mencionaron, y se pide distinguir propuestas de decisiones confirmadas. Las notas se colocan arriba de la transcripción, con referencias horarias. Son contenido generado por IA que debes revisar.

Se utiliza sólo `http://127.0.0.1:11434`, sin proxies ni redirecciones, verificando que el modelo está instalado localmente y rechazando variantes remotas/cloud. Si editas o aplicas una revisión después de generar apuntes, se marca que deben regenerarse.

## Archivos y recuperación

La carpeta inicial es **Documentos\Clase Captura**, que puede estar sincronizada por OneDrive según tu Windows. Puedes elegir otra carpeta local en Ajustes. La aplicación no configura sincronización ni envía grabaciones a un servicio.

| Archivo | Contenido |
|---|---|
| audio.flac | Audio propio del proyecto después de importar/transcribir |
| grabacion.m4a / grabacion.mp4 | Captura propia finalizada; MP4 sólo con pantalla activada |
| proyecto.json / proyecto.ini | Audio del proyecto y referencia al origen |
| transcripcion-original.json / .txt | Texto inicial conservado |
| transcripcion.txt / .srt / .json / segmentos.tsv | Texto actual, subtítulos y frases con sus tiempos |
| revision-ia.json / .tsv | Propuesta de revisión opcional |
| reconocimiento.json | Duración procesada, idioma y diagnóstico del filtro de voz |
| apuntes.md | Apuntes generados si se solicitaron |
| clase.md / clase.docx | Notas y transcripción completa; DOCX generado directamente en Open XML |
| _captura/ | Pistas propias originales para recuperar o rehacer la mezcla |

No se borra automáticamente ningún proyecto ni vídeo externo. Las pistas `_captura` ocupan espacio adicional y se conservan deliberadamente; no son respaldos del código. Si la PC se apagó a media grabación, abre la sesión (aparece como **Por recuperar**) y pulsa **Recuperar grabación**: se rehace con lo que alcanzó a escribirse en el disco. El audio normalizado temporal se limpia al terminar o cancelar normalmente.

Los proyectos anteriores pueden depender de un archivo externo. Las sesiones actuales prefieren su propio `audio.flac`; si mueves la carpeta, agrégala de nuevo al historial. Si Word tiene abierto `clase.docx`, ciérralo antes de exportar otra vez; los archivos de texto pueden haberse guardado aunque Word impida actualizar su documento.

Configuración, modelos y estados: `%LOCALAPPDATA%\ClaseCaptura`. Cada trabajo tiene `estado.ini`; si falla, deja `error.log` y registros de sus subprocesos. **Ver estado completo** en la bandeja permite leer el mensaje entero.

La exportación Word utiliza ZIP y XML incluidos en Python. No necesita `python-docx` ni `lxml`, para evitar que el bloqueo de una DLL de exportación impida guardar toda la transcripción. Sigue la [estructura de documentos Open XML de Microsoft](https://learn.microsoft.com/en-us/office/open-xml/word/structure-of-a-wordprocessingml-document).

Cancelar es cooperativo. Después de 20 segundos el panel puede ofrecer terminar únicamente el motor que inició; sus hijos pertenecen a un Job de Windows para no dejar FFmpeg grabando. Si la interfaz se cierra inesperadamente, el motor detecta la falta de latido e intenta finalizar la captura. Una parada normal es la opción que mejor permite cerrar los archivos.

## Límites y pruebas

- La transcripción es posterior a la grabación, sin subtítulos en vivo ni identificación automática de hablantes.
- La precisión depende del audio, ruido, idioma y modelo; ninguna revisión con IA garantiza exactitud.
- WASAPI depende de los dispositivos, drivers, permisos y salidas activas. Si se desconectan durante una captura se reintenta cada segundo; lo que suene mientras tanto no se graba.
- La captura de pantalla usa CPU; no se promete sincronía exacta con entradas independientes. Vídeo protegido puede verse negro.
- La cancelación de una carga o llamada bloqueada puede tardar.
- Se probaron medios sintéticos, audio de seis minutos, exportaciones, revisión local y la interfaz. Consulta [PRUEBAS.md](../PRUEBAS.md) para resultados y límites; no se transcribieron reuniones privadas ni sesiones de varias horas.

## Componentes

- [AutoHotkey v2](https://www.autohotkey.com/docs/v2/): interfaz, atajos y coordinación.
- [FFmpeg](https://ffmpeg.org/): lectura, extracción, captura y mezcla de medios.
- [SoundCard](https://github.com/bastibe/SoundCard): audio de Windows por WASAPI y loopback.
- [faster-whisper](https://github.com/SYSTRAN/faster-whisper): reconocimiento Python/CTranslate2.
- [Ollama](https://docs.ollama.com/api/generate): revisión y apuntes opcionales con modelos locales.

La interfaz está en AHK, el motor en Python y el procesamiento nativo en sus dependencias. Conserva sus avisos y licencias si redistribuyes binarios; el repositorio incluye nuestro código y la lista de dependencias.

## Historial y eliminación independiente

Abre el icono de historial del panel. Se descubren todas las sesiones en la carpeta de salida, las carpetas anteriores, las rutas de trabajos y los antiguos recientes; ya no hay un límite de doce. Usa **Agregar** para buscar sesiones que hayas movido.

Busca por nombre o fecha y filtra por **Todas**, **Con texto**, **Sólo audio** o **Papelera**. Un doble clic abre el editor si hay texto, o carga el audio para transcribir. **Renombrar** cambia el nombre visible sin mover ni renombrar el archivo original.

### Carpetas con emoji y color

En **Tus sesiones**, elige una o varias (con Ctrl o Mayús) y pulsa **Organizar**, F3 o el clic derecho. Escribe para buscar una carpeta, sin importar los acentos; si no existe, **Crear** la hace en ese momento y te deja ponerle un emoji y un color. Puedes pegar cualquier emoji, y **+** permite elegir cualquier color. El ícono de paleta al pasar el mouse sobre una carpeta, o su clic derecho, permite cambiarla o quitarla.

A la izquierda se filtra por carpeta. La etiqueta junto al título del panel dice en cuál está la sesión abierta; púlsala para cambiarla. Con **Guardar aquí también las próximas** lo que grabes o abras después va solo a esa carpeta, hasta que lo apagues.

Las carpetas son etiquetas dentro de Captura: no mueven archivos en tu disco. Quitar una carpeta conserva sus sesiones. Se guardan en `%LOCALAPPDATA%\ClaseCaptura\carpetas.txt`.

### Eliminar

**Eliminar…** ofrece tres opciones:

- **Sólo la transcripción y sus notas**: conserva el audio de la sesión para transcribirlo otra vez.
- **Sólo el audio y las grabaciones de la sesión**: conserva la transcripción, subtítulos y documentos. Incluye las pistas propias de `_captura`; no elimina el archivo externo que importaste.
- **La sesión completa**: mueve la carpeta del proyecto con su contenido.

Los elementos van a la **Papelera de Captura**, separada de la Papelera de Windows. Cambia al filtro Papelera y pulsa **Restaurar** para recuperarlos. Si ya existe otra versión, se crea una sesión restaurada independiente, sin sobrescribirla. Los archivos siguen ocupando espacio: no se trata de borrado permanente. Desde **Carpeta** puedes inspeccionarlos en el Explorador; tú controlas su eliminación definitiva.

Los archivos externos importados y las copias/exportaciones hechas fuera del proyecto se conservan. Las operaciones de eliminación no se permiten mientras el motor está grabando, transcribiendo o guardando.

## Actualizaciones automáticas

Desde **Ajustes → Más → Actualizaciones** puedes activar o desactivar las búsquedas diarias, buscar ahora o instalar una versión ya preparada. Se verifica el origen de la release y su digest/SHA-256 antes de instalar el paquete, y si algo falla se conserva la versión anterior. Si la app está grabando, procesando, tiene archivos en cola o ediciones sin guardar, la instalación espera. Al estar libre y plegada se cierra, instala en la misma carpeta y vuelve a abrir el micrófono. La conexión se usa para consultar GitHub y descargar el programa; no se envían grabaciones.

Las copias con `.git` se actualizan desde Git para conservar tus cambios. Si vienes de 0.1.x, instala una vez 0.2.0 o posterior para añadir el actualizador. Las versiones anteriores no pueden actualizarse automáticamente por sí mismas.
