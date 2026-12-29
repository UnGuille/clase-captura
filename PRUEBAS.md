# Pruebas de grabación y transcripción

## Actualizar sin instalador — 0.5.1

- **37 comprobaciones del actualizador**: paquetes con ejecutables, rutas externas, otra versión o incompletos se rechazan sin cambiar nada; un archivo ocupado a media copia devuelve la versión anterior.
- En Windows 11 con el Control inteligente de aplicaciones activado, que había bloqueado el instalador de 0.5.0, una copia de 0.4.0 pasó a 0.5.0 con el paquete público, sin bloqueos.
- Paso manual para quien quedó bloqueado: el ZIP público de 0.5.1, marcado como descargado de internet, se extrajo con el Explorador sobre una copia de 0.4.0; conservó su entorno y abrió sin bloqueos.
- **Sin comprobar:** equipos administrados por una organización.

## Teclas a la vista y carpetas — 0.5.0

- **52 regresiones Python** y **21 comprobaciones del actualizador**, sin cambios en el motor.
- Recorrido en Windows 11 con mouse y teclado simulados sobre la aplicación real y 20 sesiones ficticias: atajos de cada ventana, crear una carpeta con Entrar, emoji, color, rueda, renombrar, filtrar, mover tres sesiones a la vez y borrar letras del buscador con Suprimir sin borrar sesiones.
- Grabación real del sonido del equipo mientras otra se transcribía, con una carpeta fijada: las tres sesiones nuevas quedaron en ella.
- Las carpetas se conservaron al releer su archivo; la instalación limpia repite crear, asignar, filtrar, renombrar, quitar y ocultar las teclas.
- **Sin comprobar:** Windows 10 y pantallas con otro escalado.

## Grabar mientras se transcribe y niveles de recursos — 0.4.0

- **52 regresiones Python**; las nuevas cubren los tres niveles, el cambio a media transcripción, la división en frases y la corrección de tramos repetidos.
- Recorrido real de la aplicación en Windows 11 (8 núcleos, 24 GB, sin CUDA), con voz sintética: fila de tres archivos, uno dañado; grabación del sonido del equipo iniciada y guardada mientras se transcribía; el archivo dañado quedó señalado y los demás terminaron.
- También se comprobó: detener un audio y retomarlo, quitar uno de la fila, cerrar la app a media transcripción y continuar al volver a abrirla.
- Junta sintética de 15 minutos: se empezó en «Al máximo» y se bajó a «Equilibrado» sin reiniciar; la prioridad del proceso cambió al momento, también al ceder ante una grabación.
- Tiempo para 158 s de voz con `small` en CPU: 31,3 s con 4 hilos y 18,4 s con «Al máximo» (1,17 y 1,52 GB de pico). Similitud del texto entre ambos: 0,994.
- **Sin comprobar:** un equipo físico de 8 GB o menos, y una NVIDIA con CUDA utilizable. La ventana para PC modestas se revisó simulando 2 núcleos y 4 GB.

## Actualización automática y selector de reunión — 0.2.0

[La comprobación completa de esta versión pasó en CI](https://github.com/UnGuille/clase-captura/actions/runs/46993014745).

- **33 regresiones Python** en Windows/Linux y **21 comprobaciones PowerShell**: versiones numéricas, origen de assets, releases preliminares, digests, manifiestos ambiguos, instaladores alterados, carpeta de destino y protección del checkout de Git.
- Instalación limpia desde el EXE, preparación de Python/modelo y transcripción real de voz sintética con exportaciones.
- Captura real de una tarjeta propia con contador cambiante en el escritorio del runner. Se verificaron fotogramas, colores, cambios entre imágenes, MP4 con video/audio y transcripción posterior. Las dos pistas son **sintéticas**; este caso no valida hardware WASAPI.
- El selector de reunión se comprobó con pantalla, sonido y micrófono combinados y por separado; se impidió comenzar sin ninguna fuente. Se comprobaron los bloqueos de actualización con grabación, ajustes o texto pendientes.
- Actualización real desde una instalación de prueba 0.0.0 hacia la release pública estable existente: descarga y hash verificados, espera al cierre del proceso padre, instalación en la misma carpeta y conservación de archivos de entorno y datos.
- No se hicieron llamadas reales de Teams, Meet o Zoom ni se controló el escritorio del usuario. Las pruebas de WASAPI anteriores siguen siendo la evidencia de captura por dispositivos; la compatibilidad concreta depende de la salida elegida, drivers y permisos.

`tests/probar_actualizaciones.ps1` se puede ejecutar sin internet ni instalaciones. `tests/probar_actualizacion_real.ps1`, `tests/smoke_pantalla.py` y los recorridos de ventanas están restringidos al runner desechable.

## Historial e instalación distribuible (2 de diciembre de 2026)

- Pasaron **32 pruebas unitarias** en Windows y Linux (Linux omite la comprobación nativa de bloqueo de Windows): las 18 regresiones anteriores y 14 del historial. Se verificaron descubrimiento de 25 sesiones, migración de recientes, nombres con acentos, eliminación independiente de texto/audio, conservación de originales externos, restauración completa, conflictos sin sobrescritura, fallo parcial de movimiento, archivos de recuperación faltantes, sesiones distintas en la misma carpeta y rechazo de rutas manipuladas.
- Todos los scripts PowerShell pasaron el análisis sintáctico; el ZIP por lista de archivos permitidos se construyó con Windows PowerShell 5.1.
- La revisión previa a publicación cubrió los ocho commits anteriores y sus 50 objetos de contenido: no encontró archivos multimedia privados versionados ni coincidencias de los patrones de tokens y claves privadas examinados. Es una comprobación acotada, no una garantía de ausencia de todo dato sensible.
- [La comprobación completa pasó en GitHub Actions](https://github.com/UnGuille/clase-captura/actions/runs/46935313431): compilación e instalación desde cero, descarga verificada de AutoHotkey, instalación por usuario de Python 3.12 y dependencias, descarga de `tiny`, transcripción real en CPU y exportaciones. La voz inglesa sintética produjo cuatro frases en 13,54 segundos de entrada, conservando las ideas principales y la frase final. Se verificó que el WAV original no cambió. Esta ejecución también comprobó el icono propio y las versiones oficiales de Actions con Node 24 fijadas por commit.
- El recorrido de ventanas en ese runner comprobó 20 sesiones ficticias, búsqueda, renombrado, opciones de eliminación, quitar sólo el audio conservando el texto, restaurar, abrir el editor, ajustes, plegar y expandir. También generó las imágenes reales de la interfaz usadas en el README. No utiliza archivos de clientes.
- Las pruebas de ventanas nuevas están restringidas al runner de CI. No se volvió a controlar el escritorio del usuario.

La instalación limpia de CI requiere internet y usa el modelo `tiny` para reducir la descarga. No valida todos los micrófonos, versiones de drivers, aceleración CUDA ni políticas empresariales de Windows. Las pruebas anteriores con hardware se conservan abajo.

## Interfaz y preparación guiada (2 de diciembre de 2026)

- Pantalla principal reducida a 400 × 304 píxeles lógicos: Grabar, Abrir archivo y siguiente acción según el estado. Se comprobó visualmente el inicio limpio, sin Cancelar ni barra de progreso cuando está inactiva, y los iconos dibujados de historial, ajustes y minimizar.
- Ajustes por secciones sobre la misma ventana. Se comprobaron visualmente Audio y Transcripción, con idioma automático y calidad legible sin nombres técnicos.
- La validación visual inicial cubrió el panel y las secciones de ajustes. La instalación desde cero y el historial posterior se verificaron por separado en el runner desechable descrito arriba. Los selectores nativos y las combinaciones de hardware siguen teniendo límites de cobertura manual.
- 18 pruebas automáticas pasaron: 13 regresiones de persistencia, reconocimiento, edición y revisión, y 5 de preparación (componentes faltantes, voz ausente o incompleta, entorno listo y lector bloqueado).
- `tests/probar_preparacion.ps1`: pasaron las comprobaciones de entorno listo, voz faltante, entorno faltante y cancelación. No descargó ni instaló software.
- También se ejecutó la preparación completa con los componentes y la voz ya instalados: terminó como `ready`, reutilizando el entorno existente sin descargarlo otra vez. No se ejecutaron instalaciones nuevas de Python u Ollama en esta PC.
- Transcripción real de la muestra sintética de 14,7 segundos: 4 frases, con TXT, SRT, JSON, Markdown, audio y Word generados correctamente. No se usaron micrófono ni captura de pantalla.
- Se encontró un bloqueo de Windows al importar `lxml.etree`, utilizado por `python-docx`. La exportación Word se sustituyó por DOCX Open XML con ZIP/XML de la biblioteca estándar de Python; esos paquetes ya no son requisitos. No se cambiaron políticas ni se ejecutó el componente bloqueado.
- `tests/probar_word.ps1` abrió el DOCX con `System.IO.Packaging` de Windows y comprobó sus relaciones, tipos y XML. No se abrió Word visualmente después de detenerse las pruebas de interfaz.

Para reproducir las nuevas comprobaciones sin controlar ventanas:

```powershell
.\.venv\Scripts\python.exe -m unittest discover -s .\tests -p "test_*.py" -v
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\probar_preparacion.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\probar_word.ps1 -Documento "C:\ruta\al\proyecto\clase.docx"
```

Las pruebas de preparación requieren que el entorno real y el modelo `small` ya estén disponibles para el caso «listo». Los casos de componentes ausentes se verificaron en aislamiento; no se desinstalaron componentes del usuario para provocarlos. La descarga, firma e instalación nuevas requieren comprobación adicional en un equipo limpio con internet.

## Juntas de tres horas

Comprobación del 16 de diciembre de 2026, modelo `small` en CPU, equipo con 24 GB de RAM:

- **Causa del cierre a los ~14 minutos:** faster-whisper calcula el espectrograma de todo el audio de una vez. Medido: 1,2 GB de pico para 14 min, 3,6 GB para 1 h y 9,9 GB para 3 h, antes de reconocer una sola palabra; en equipos de 8 GB el proceso se quedaba sin memoria. Además, una suspensión del equipo (habitual a los 15 min sin uso) hacía parecer viejo el latido de la interfaz y cancelaba el trabajo al despertar.
- **Corrección:** bloques de ~10 min cortados en el punto más silencioso, punto de control `bloques.jsonl`, reanudación automática tras un cierre, equipo sin suspensión durante el trabajo y registros `diagnostico.log` / `fallo-nativo.log`.
- **Junta sintética de 3:00:00** con frases al inicio, justo en el primer corte (9:58), a la mitad y al final (2:59:00): 19 bloques, las 4 frases completas, idioma español, **pico de 1,16 GB**. Se cerró a la fuerza el proceso de voz en el bloque 2 y continuó solo desde el último bloque guardado. Tardó menos de un minuto porque casi todo es silencio; una junta hablada tarda mucho más en CPU.

```powershell
.\.venv\Scripts\python.exe .\tests\reunion_tres_horas.py --work .\tests\artifacts\tres-horas --models "$env:LOCALAPPDATA\ClaseCaptura\modelos" --matar-una-vez
```

### Voz continua y grabación larga (24 de diciembre de 2026)

- **2 h 59 min de voz sintética sin pausas**, modelo `small` en CPU y tope de 2 GB por proceso: 19 bloques, 2295 frases, las 136 repeticiones de la frase final reconocidas, pico de 1,43 GB, 28 minutos de trabajo y ningún cierre.
- **Grabación real de 18 minutos** del sonido del equipo por WASAPI, sin latido de la interfaz desde el minuto 1: 18,0 minutos guardados, sin avisos.
- `tests/test_captura.py` simula dispositivos: micrófono desconectado y reconectado, PC sin micrófono, audífonos conectados a media junta, pantalla bloqueada, disco casi lleno, apagón con recuperación y suspensión.

```powershell
.\.venv\Scripts\python.exe .\tests\junta_hablada.py --voces .\tests\artifacts\reunion-larga-voces --work .\tests\artifacts\junta-hablada --models "$env:LOCALAPPDATA\ClaseCaptura\modelos"
```

No se probó todavía en un equipo físico de 8 GB, ni una grabación real de varias horas, ni la desconexión de un dispositivo físico.

## Audio largo y micrófono compacto

Comprobación del 1 de diciembre de 2026 con la misma instalación y modelo `small` en CPU:

- **Caso reportado:** un archivo de 164,224 segundos había producido un solo segmento, terminado en 26,42 segundos. La medición del VAD mostró que conservaba únicamente 6,256 segundos (3,8 %); además, el trabajo estaba fijado a español. No había un límite de importación de pocos segundos ni un recorte de FFmpeg.
- **Corrección:** detección automática de idioma como valor inicial, filtro configurable y reintento sin VAD si se descarta casi todo un archivo con señal audible continua. Se solicita alineación por palabra y se registra duración completa, idioma, segmentos y última marca reconocida.
- **Mismo audio con la corrección:** inglés detectado, reintento automático, 22 segmentos y última marca en 164,2 segundos. Se verificó el hash del audio de origen: no cambió. Se creó otro proyecto aislado para la prueba, sin modificar el proyecto original ni imprimir su texto.
- **Reunión sintética de seis minutos en MP4:** 15 segmentos; se comprobaron «cliente» al principio, «presupuesto» en medio y «facturas» en la intervención final. Se recorrieron 360 segundos; la última voz termina en 339,08 segundos y después hay silencio. No se recortó por el límite de grabación. Se verificaron TXT, SRT, Markdown, Word y el audio propio.
- **NVIDIA:** se reprodujo la falta de cuBLAS y el reintento completó la reunión en CPU. La interfaz muestra una explicación breve; el error técnico permanece en el registro CUDA. No se instalaron bibliotecas ni se modificó la seguridad del sistema.
- **Micrófono:** ventana de 32 × 32 píxeles lógicos, visible completa en el lateral; apertura del panel comprobada. El tamaño anterior era 56 × 56.
- **Regresiones:** 13 pruebas automáticas, incluyendo reintento del filtro, respeto del filtro desactivado, idioma automático y conservación de segmentos tardíos.

La prueba de seis minutos tomó unos 26 segundos; la del audio reportado, unos 51 segundos. Estos tiempos no garantizan rendimiento en otras grabaciones. Se comprobó que la transcripción llega al final, no la exactitud palabra por palabra del canto. No se realizó una prueba continua de varias horas. Las marcas de tiempo siguen siendo aproximadas y algunos segmentos pueden abarcar pausas.

Para repetir la prueba larga con voz sintética instalada en Windows:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\CrearReunionLarga.ps1
.\.venv\Scripts\python.exe .\tests\audios_largos.py --voices .\tests\artifacts\reunion-larga-voces --work .\tests\artifacts\larga --models "$env:LOCALAPPDATA\ClaseCaptura\modelos"
```

El generador no sobrescribe las muestras existentes: usa otra ruta con `-Destino` si necesitas regenerarlas. No descarga modelos ni graba el micrófono. `--problem-audio` es opcional para comprobar otro archivo sin imprimir su texto.

## Comprobaciones anteriores

Ejecutadas el 1 de diciembre de 2026 en Windows, con Python 3.12.10, faster-whisper 1.2.1, PyAV 19.0.2, SoundCard 0.4.6 y el modelo `small` ya descargado. Se utilizaron voz sintética en español y una tarjeta visual creada para la prueba. Los proyectos y ajustes de prueba estuvieron separados de los proyectos habituales.

## Fallos reproducidos y corregidos

1. **Lectura de archivos:** faster-whisper 1.2.1 llamaba a `av.open(metadata_errors=...)`, argumento retirado en PyAV 19. Se reprodujo con un WAV válido. El motor ahora prepara el audio mediante FFmpeg como onda mono float32 a 16 kHz y la entrega directamente a Whisper. La preparación se hace una sola vez y se reutiliza si hay que reintentar en CPU.
2. **Grabación interrumpida por estado.ini:** un lector de Windows podía impedir temporalmente sustituir el archivo de estado. Se reprodujo durante una captura de pantalla con voz. La escritura atómica reintenta los bloqueos temporales, y un visor ocupado no aborta una grabación. Una prueba de regresión mantiene un bloqueo real de Windows para comprobar la recuperación.
3. **Resultado al terminar:** la interfaz vuelve a leer el estado final después de que termine el proceso, evitando informar un resultado anterior si el motor acaba entre dos lecturas.
4. **Editor inicialmente vacío:** la primera fila podía estar seleccionada sin emitir un nuevo evento de selección. Ahora se carga su frase explícitamente; cargar el texto desde código no se considera una edición del usuario.
5. **Ventanas y diálogos:** los selectores se abren con la ventana del programa como propietaria. El panel principal aparece en la barra de tareas; el nuevo micrófono es una herramienta flotante.
6. **Primera expansión del micrófono:** consultar una ventana aún oculta con `WinGetMinMax` provocaba un error. Se sustituyó por `IsIconic`; se comprobó abrir, plegar y volver a abrir.
7. **Borde con escalado de Windows:** se mezclaban dimensiones lógicas y físicas al anclar el micrófono. Ahora se usa el rectángulo físico para ajustar posición y contorno. Se verificó que el icono completo queda visible y que arrastrarlo verticalmente conserva la atracción al lateral.

## Resultados

| Prueba | Resultado |
|---|---|
| Suite de 10 regresiones: bloqueo real/simulado, estado, cancelación, exportaciones, propuestas IA, original y edición posterior | Pasó |
| MP4, MKV, WebM, MP3 y M4A sintéticos con rutas que contienen espacios y acentos | Pasó; 4 frases reconocidas en cada formato |
| Sólo audio en proyectos de importación | Pasó; FLAC mono/16 kHz con una pista, sin copiar vídeo ni modificar el original |
| Lectura del audio del proyecto tras cambiar de sitio el archivo externo | Pasó en los cinco formatos |
| Revisión real con Ollama `qwen3.5:4b`, seleccionado automáticamente entre modelos locales | Pasó; propuesta separada y original conservado al aplicar |
| Texto sintético sin puntuación → sugerencia de puntuación y tildes | Pasó; se conservó «25» y «no» |
| Versión instalada: micrófono → editor → revisión IA → comparar → aplicar | Pasó; texto actualizado y original sin modificar |
| Archivo WAV de voz sintética → transcripción completa y exportaciones | Pasó; 4 frases reconocidas |
| Archivo MP3 → transcripción en CPU y exportaciones | Pasó; 4 frases reconocidas |
| Audio del equipo → M4A → transcripción | Pasó |
| Micrófono + audio del equipo → M4A → transcripción | Pasó; voz reproducida reconocida en la mezcla |
| Audio del equipo en silencio → detener/guardar | Pasó |
| Región de tarjeta de prueba + voz → MP4 → transcripción | Pasó; pistas de vídeo y audio, imagen de la tarjeta y señal de audio verificadas |
| Interfaz: abrir WAV, transcribir y ver las frases en el editor | Pasó |
| Interfaz: editar una frase y guardar | Pasó; corrección comprobada en TXT y Word |
| Interfaz: Grabar → compacto → Detener → expandir → Transcribir el MP4 | Pasó; vídeo de unos 16 segundos |
| Archivo inválido o vídeo sin pista de audio | Error explicado, sin anunciar una transcripción correcta |
| Caché de modelos vacía | Aviso de modelo faltante y código `model_missing` |
| Audio silencioso al transcribir | Aviso de voz no detectada y código `no_speech` |
| Cancelación durante una transcripción | Finalizó como `cancelled` |

Las nuevas importaciones se completaron aproximadamente en 10–16 segundos en CPU; la revisión local tomó 5–12 segundos. Esto no es un benchmark de conferencias largas ni una garantía de rendimiento.

## NVIDIA y límites de la comprobación

La GPU fue detectada, pero no se pudo cargar `cublas64_12.dll`. El reintento real en CPU funcionó y produjo las transcripciones verificadas. No se instalaron drivers ni bibliotecas CUDA, ni se modificaron controles de seguridad de Windows. No se certifica aceleración NVIDIA en esta configuración.

No se grabaron otras ventanas para estas pruebas ni se transcribieron clases personales. Se probó la apertura y mezcla de la entrada de micrófono, pero la voz de referencia procedía de la salida del equipo; no se calibró la inteligibilidad de una persona hablando al micrófono. No se realizó una sesión continua de varias horas ni se validaron todos los modelos/controladores de audio. La prueba de IA cubre la revisión, no la generación completa de apuntes. Las salvaguardas de revisión no prueban equivalencia semántica ni exactitud con una clase real. El gesto de arrastrar archivos desde el Explorador y el arrastre del perímetro no pudieron automatizarse con esta herramienta; se implementan mediante los eventos y bordes nativos de AutoHotkey y quedan pendientes de comprobación manual.

## Repetir las pruebas

Desde la carpeta del programa, con las dependencias instaladas:

```powershell
.\.venv\Scripts\python.exe -m unittest discover -s .\tests -p test_motor.py -v
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\CrearVoz.ps1
.\.venv\Scripts\python.exe .\tests\integracion.py transcribe --work .\tests\artifacts\wav --voice .\tests\artifacts\voz.wav --models "$env:LOCALAPPDATA\ClaseCaptura\modelos"
.\.venv\Scripts\python.exe .\tests\integracion.py negative --work .\tests\artifacts\errores --voice .\tests\artifacts\voz.wav --models "$env:LOCALAPPDATA\ClaseCaptura\modelos"
.\.venv\Scripts\python.exe .\tests\medios_revision.py --work .\tests\artifacts\medios --voice .\tests\artifacts\voz.wav --models "$env:LOCALAPPDATA\ClaseCaptura\modelos"
```

`CrearVoz.ps1` utiliza una voz de Windows ya instalada y no sobrescribe un archivo existente. No descarga modelos. `medios_revision.py` convierte esa muestra a cinco formatos y verifica audio propio, exportaciones y originales; añade `--ai` sólo si tienes Ollama abierto y un modelo local instalado. Para comprobar audio del equipo utiliza el caso `audio`, que reproduce la voz y captura unos ocho segundos. El caso `both` abre también el micrófono. El caso `screen` exige `--capture-rect x,y,ancho,alto`: úsalo sólo con una tarjeta de prueba visible cubriendo esa región. Los casos de captura deben ejecutarse uno por uno y sus resultados no deben publicarse en Git.

Para aislar la interfaz se puede establecer `CLASE_CAPTURA_DATA` a una carpeta de pruebas antes de iniciarla. `CLASE_CAPTURA_MODELS` permite reutilizar una caché de modelos existente sin modificar la ubicación de los proyectos normales. Son opciones para desarrollo; el uso normal no las necesita.

`CLASE_CAPTURA_TEST_UI=1` permite localizar por separado el micrófono y las ventanas secundarias en la herramienta de pruebas: les da entrada en la barra de tareas y quita la relación de ventana propietaria. Mantiene los mismos controles, eventos y dibujo; no debe activarse en el uso normal. El orden de ventanas propietarias del uso normal no se verifica con ese modo.
