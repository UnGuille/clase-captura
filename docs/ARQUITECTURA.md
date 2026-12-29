# Arquitectura

Captura es una aplicación de escritorio para Windows. La interfaz en AutoHotkey permanece disponible mientras procesos Python separados graban o transcriben. El historial usa sólo la biblioteca estándar, por lo que no carga el reconocedor para buscar o renombrar una sesión.

```mermaid
flowchart LR
  A[Micrófono flotante · AutoHotkey] -->|Petición INI| B[Motor · Python]
  A -->|Catálogo asíncrono| C[Historial · Python stdlib]
  B --> D[WASAPI / FFmpeg]
  D --> E[Audio local mono 16 kHz]
  E --> F[faster-whisper · CPU / NVIDIA]
  F --> G[TXT · SRT · JSON · Markdown · DOCX]
  B -. Opcional .-> H[Ollama local]
  C --> I[Sesiones y papelera recuperable]
  B -->|Estado y latido| A
```

## Decisiones de diseño

| Decisión | Motivo y coste |
|---|---|
| Procesos separados y estado INI atómico | Evita bloquear la interfaz; exige coordinar cancelación, errores y latidos. |
| Audio normalizado antes de inferencia | Separa lectura multimedia de Whisper y permite reintentar en CPU. Requiere espacio temporal. |
| Catálogo reconstruible desde las sesiones | Recupera proyectos antiguos sin un límite de doce. Buscar carpetas grandes puede tardar. |
| Papelera por carpeta de sesiones | Permite movimientos dentro del mismo volumen y restauración sin sobrescrituras. No libera espacio hasta el borrado definitivo. |
| Revisión IA como propuesta | El usuario compara y acepta. Se conserva el texto inicial y se invalidan propuestas si la versión cambió. |
| DOCX con ZIP/XML estándar | Evita cargar bibliotecas nativas sólo para exportar. La maquetación es deliberadamente sencilla. |
| Empaquetado por lista de permitidos | Excluye medios, modelos, entornos y credenciales aunque existan en el checkout. |

## Módulos

- `ClaseCaptura.ahk`: ventanas, atajos, estado y coordinación del motor.
- `Diseno.ahk`: colores, íconos de Windows y piezas dibujadas con GDI+ (botones, tarjetas, interruptores, pasos, panel en vivo y píldora).
- `Sesiones.ahk`: búsqueda y gestión visual del historial, con el tema de la aplicación.
- `Grabacion.ahk`: pantalla/región, dispositivos y selección independiente de sonido y micrófono.
- `Recursos.ahk`: detección del equipo y elección de cuánto puede usar la transcripción.
- `Cola.ahk`: transcripción en segundo plano y fila de audios, independiente de la tarea en primer plano.
- `Teclas.ahk`: teclas dibujadas en relieve, su guía y los atajos propios de cada ventana.
- `Carpetas.ahk`: carpetas de sesiones, selector, emojis en color (Direct2D) y cuadrículas dibujadas.
- `Actualizaciones.ahk` / `Actualizar.ps1`: comprobación diaria, descarga verificada y actualización después del cierre seguro de la interfaz.
- `motor.py`: captura, transcripción, edición, exportación y Ollama.
- `historial.py`: descubrimiento, migración de recientes, renombrado, papelera y restauración.
- `preparar.py` / `Instalar.ps1`: diagnóstico e instalación de dependencias.
- `Iniciar.ps1` / `runtime.json`: arranque con AutoHotkey existente o descarga oficial verificada.
- `packaging/` / `tools/`: instalador y construcción de paquetes.
- `.github/workflows/`: regresiones, instalación limpia y publicación de versiones verificadas.

## Persistencia y errores

Cada sesión contiene `proyecto.json` y `proyecto.ini`. Los nombres visibles cambian en esos metadatos, sin renombrar archivos del usuario. El catálogo está en `%LOCALAPPDATA%\ClaseCaptura\historial.json`; se reconstruye a partir de sus raíces, preferencias y trabajos anteriores.

Las carpetas son etiquetas de la interfaz: `carpetas.txt` guarda su nombre, emoji y color, y a cuál pertenece cada sesión según el nombre de su directorio. No mueven archivos ni pasan por Python, y se escriben en un temporal antes de reemplazar el anterior.

Las mutaciones del historial se bloquean durante una grabación o trabajo del motor. Se comprueban las rutas antes de mover archivos y se rechazan enlaces que redirigen los elementos administrados. Una restauración con conflicto crea otra sesión, sin sobrescribir la existente.

El actualizador sólo acepta releases estables y nombres/URLs esperados del mismo repositorio. Contrasta los digests de la API de GitHub, SHA256SUMS y los bytes descargados, repitiendo el hash antes de instalar. Un mutex por carpeta evita instalaciones simultáneas. No fuerza el cierre del proceso padre: la interfaz sólo lo inicia con tareas y ediciones terminadas, y los archivos se reemplazan después de su salida. El ZIP se revisa entero contra una lista de rutas y extensiones permitidas antes de extraerlo; se guarda una copia de lo que cambia para deshacerlo, y `VERSION` se escribe al final para que una interrupción se vuelva a intentar. Los checkouts de Git se excluyen; sesiones, modelos y entorno Python se conservan.

La interfaz renueva un latido; si deja de recibirlo durante 60 s de tiempo despierto (una suspensión del equipo no cuenta), la grabación comprueba si el proceso de la interfaz sigue abierto: si sólo está ocupado, continúa; si se cerró, se guarda y termina, y ya nada cancela ese guardado. Mientras tanto, la transcripción continúa y se guarda en el proyecto. El motor pide a Windows que no suspenda el equipo mientras graba o transcribe.

Cada pista de audio vive en su hilo y sobrevive a desconexiones: reabre el dispositivo cada segundo y rellena con silencio según un reloj común que no cuenta las suspensiones. La pantalla se graba por tramos MKV; si gdigrab falla (pantalla bloqueada) se abre otro y se unen con sus tiempos. `_captura/captura.json` describe pistas y tramos, y es lo que usan tanto el guardado normal como la acción `recover` tras un apagón.

La transcripción procesa el audio en bloques de unos 10 minutos cortados en el punto más silencioso, porque Whisper calcula el espectrograma de todo lo que recibe a la vez (3 h ≈ 10 GB). Cada bloque terminado se anota en `bloques.jsonl`, dentro de la sesión, para que también un nuevo intento continúe ahí; si el proceso de voz se cierra, el supervisor lo relanza hasta dos veces y continúa desde ahí. Cada trabajo deja `diagnostico.log` (memoria, bloques, códigos de salida explicados) y `fallo-nativo.log` (pila de Python ante un fallo nativo); `%LOCALAPPDATA%\ClaseCaptura\registro-motor.log` reúne todos los trabajos. 

La interfaz mantiene dos trabajos independientes: `job` (grabar, guardar, notas…) y `task` (pasar a texto), cada uno con su carpeta. En la carpeta de la transcripción, `ceder` pide prioridad mínima mientras se graba y `potencia` (`low`, `normal` o `high`) cambia el nivel sin reiniciarla. En `high`, `BatchedInferencePipeline` procesa cuatro tramos a la vez; los segmentos se parten en frases con los tiempos de cada palabra, y los tramos repetitivos se rehacen con el método normal. Si el proceso de voz se cierra en ese nivel, continúa en `normal`. La fila pendiente se guarda en la sección `fila` de `ajustes.ini`.

La sustitución de archivos reintenta bloqueos breves de Windows. No equivale a una transacción de disco frente a un apagón: conserva el audio fuente y revisa los archivos parciales tras una interrupción.

## Pruebas y límites

Las pruebas unitarias cubren persistencia, fallos de acceso, revisión IA, exportación, filtrado y operaciones independientes del historial. CI compila el instalador e instala en un directorio temporal del runner, descarga el runtime verificado, prepara Python y un modelo pequeño, transcribe voz sintética y ejecuta recorridos de ventanas en ese escritorio desechable.

Windows Server de CI no demuestra compatibilidad con todos los micrófonos, drivers, políticas corporativas ni hardware de Windows 10/11. Las pruebas reales de WASAPI y grabación se documentan aparte en [PRUEBAS.md](../PRUEBAS.md). No hay transcripción en vivo ni diarización.

La prueba de pantalla 0.2 usa una ventana propia con un contador cambiante y captura real con gdigrab. Sustituye únicamente AudioTrack por dos fuentes sintéticas para comprobar la mezcla y transcripción sin depender de hardware del runner. La actualización real descarga la release estable existente, espera a un proceso padre de prueba y comprueba versión y conservación de archivos; no instala en la PC del desarrollador.
