# Cambios

## 0.5.1 — 2026-12-28

- Las actualizaciones ya no dependen de abrir un instalador, que el Control inteligente de aplicaciones de Windows 11 puede bloquear. Captura descarga su paquete oficial, comprueba que sea el publicado y reemplaza sólo sus propios archivos.
- Si algo falla a media actualización, vuelve a la versión que tenías.

## 0.5.0 — 2026-12-28

- Las teclas están a la vista, pequeñas y al pie de cada ventana, y se hunden y se encienden al pulsarlas. **F1** abre la guía completa; ahí mismo se pueden ocultar.
- Atajos nuevos: Ctrl + O abre un archivo y Ctrl + F tus sesiones; en el historial, Entrar, F2, F3 y Suprimir; en el editor, Ctrl + S y Ctrl + Espacio.
- Carpetas para tus sesiones, con emoji y color. Se elige una con buscador, se crea escribiendo su nombre y se pueden mover varias sesiones a la vez. Ningún archivo cambia de lugar.
- **Guardar aquí también las próximas** manda lo nuevo a una carpeta hasta que lo apagues; el panel muestra cuál es.

## 0.4.0 — 2026-12-28

- Ya puedes grabar aunque otra grabación se esté pasando a texto. La grabación tiene preferencia y la transcripción sigue con lo que sobra.
- Fila de audios: cuál se pasa a texto, qué porcentaje lleva, cuánto falta y cuántos son, en el panel y en su propia ventana. Se pueden agregar, quitar o detener; lo avanzado se conserva.
- La fila sobrevive a cerrar la app o a un apagón: al volver se ofrece continuar. Un archivo dañado no detiene a los demás.
- La píldora muestra a la vez el tiempo grabado y el porcentaje del texto.
- Captura revisa tu PC (procesador, memoria y tarjeta gráfica) y, si puede tardar, te deja elegir cuánto usar: **Tranquilo**, **Equilibrado** o **Al máximo**, con consejos y la memoria y el procesador libres en vivo. Se cambia cuando quieras en Ajustes → Equipo, incluso a media transcripción.
- «Al máximo» procesa varios tramos a la vez en el procesador: cerca de 40 % menos tiempo en nuestras mediciones. Si falta memoria, baja solo y continúa.

## 0.3.0 — 2026-12-24

- Nuevo diseño con los colores de Galia Studio: íconos en todas las acciones, tres pasos a la vista (graba, pásalo a texto, lee y comparte), panel en vivo con tiempo y niveles, y porcentaje con el tiempo que falta.
- Al abrir la app se ve el panel, no sólo el micrófono. Al grabar, el micrófono se vuelve una píldora con el tiempo y un botón para detener.
- Captura ya no te quita el teclado mientras escribes en otro programa: sus ventanas sólo toman el foco si haces clic o pasas el mouse por ellas.
- Grabar pregunta sólo tres cosas (la reunión, mi voz, mi pantalla); elegir aparatos queda en opciones. Botones para copiar el texto, abrirlo en Word o ver la carpeta.
- Una junta ya no se pierde si se desconecta un audífono o micrófono: la pista se reconecta y el hueco queda en silencio, sin desfase. Si conectas audífonos a media junta, los sigue.
- Si Windows bloquea la pantalla, el audio continúa y la imagen se retoma después.
- Una PC sin micrófono graba el sonido de la reunión en lugar de fallar.
- Ante cualquier fallo, poco disco o el cierre de la app se guarda lo grabado. Tras un apagón aparece «Recuperar grabación».
- Una interfaz ocupada ya no corta la grabación al minuto, y cerrarla ya no cancela el guardado de una junta larga.
- «Volver a intentar» continúa la transcripción donde se quedó. Si el proceso de voz se cuelga, se reinicia solo.
- La transcripción corre con prioridad baja para no trabar la PC. El límite de grabación llega a 10 horas.

## 0.2.2 — 2026-12-16

- Juntas de hasta 3 horas o más: la transcripción avanza por bloques de unos 10 minutos cortados en silencios. La memoria ya no crece con la duración (antes 3 h pedían ~10 GB sólo para preparar el audio y el proceso se cerraba).
- Si el proceso de voz se cierra de golpe, se reanuda solo desde el último bloque guardado (hasta dos veces) en lugar de perder todo.
- El equipo no entra en suspensión mientras graba o transcribe, y despertar de una suspensión ya no cancela el trabajo.
- Si la interfaz se cierra o se cuelga, la transcripción continúa y se guarda en el proyecto.
- Registro para depurar: `diagnostico.log` (y `fallo-nativo.log` ante un fallo nativo) en la carpeta de cada trabajo, y `registro-motor.log` en `%LOCALAPPDATA%\ClaseCaptura`, con memoria libre, bloques y el motivo de cada cierre.
- El límite de grabación por defecto pasa de 2 a 4 horas (si no se había cambiado).

## 0.2.0 — 2026-12-02

- Actualizaciones automáticas de versiones estables, con verificación de origen y SHA-256, espera a que la app esté libre y protección de ediciones y checkouts de Git.
- Panel de grabación con pantalla o región, sonido del equipo y micrófono independientes, y selección de dispositivos para reuniones.
- Distinción de videos sin audio, conservación de nombres al transcribir y mejor información sobre lo que se guardará.
- Enlace fijo al instalador más reciente y guía para compartir o instalar con ayuda de una IA.
- Comprobaciones del actualizador, actualización real con conservación de datos y captura de una tarjeta propia con dos pistas de audio sintéticas en CI.

## 0.1.0 — 2026-12-02

Primera distribución pública versionada de Captura.

- Historial completo con búsqueda, filtros, renombrado y acceso directo al editor.
- Eliminación independiente de transcripción, audio o sesión completa; papelera propia con restauración y protección de originales externos.
- Instalador por usuario, acceso directo y lanzador que prepara AutoHotkey con descarga verificada.
- Preparación guiada de Python, componentes y voz; grabación y transcripción locales con recuperación en CPU.
- Micrófono flotante, importación de audio/vídeo por arrastrar y soltar, exportación TXT/SRT/JSON/Markdown/DOCX y revisión opcional con Ollama.
- GitHub Actions en Windows y Linux, pruebas de instalación en Windows y releases con SHA-256.

Las iteraciones anteriores están en el historial de commits. El nombre del archivo principal y del repositorio se conserva para facilitar la actualización.
