Captura 0.2.0 añade actualizaciones automáticas y un selector de grabación para reuniones.

**[Descargar el instalador de Windows](https://github.com/UnGuille/clase-captura/releases/latest/download/Captura-Setup-x64.exe)**. Instala y abre Captura desde Inicio; en el primer uso pulsa **Preparar**. No necesitas cuenta de GitHub ni instalar Python o AutoHotkey manualmente. La preparación inicial requiere internet.

- **Grabar:** elige pantalla o región, sonido de la reunión y micrófono de forma independiente. Usa la misma salida que en Teams, Google Meet o Zoom. Sin pantalla guarda M4A; con pantalla, MP4. Al terminar puedes transcribir el audio.
- **Actualizar:** desde esta versión se buscan versiones estables una vez al día. Se verifican origen y SHA-256 y se instalan al estar la app plegada y libre, sin tareas, cola o ediciones pendientes. Puedes desactivarlo o comprobar manualmente desde Ajustes → Más → Actualizaciones.
- **Desde 0.1.x:** instala esta versión una vez para recibir el actualizador; las versiones anteriores no pueden añadirlo automáticamente.
- Tus sesiones, modelos, preferencias y entorno se conservan. Los checkouts con Git se administran desde Git y no se sobrescriben.
- El historial conserva la eliminación independiente de transcripción, audio o sesión, con restauración.

Se mantienen el instalador numerado, el ZIP portable y SHA256SUMS. El alias Captura-Setup-x64.exe permite compartir un enlace fijo a la última edición. El instalador no tiene firma comercial; no desactives las protecciones de Windows para usar archivos bloqueados.

Validación: 33 regresiones Python, 21 comprobaciones del actualizador, instalación limpia, transcripción de voz sintética, captura real de una ventana propia con dos audios sintéticos, guardas de tareas/edición y actualización real con conservación de datos en un runner desechable. No se probaron llamadas reales en esas plataformas ni todas las combinaciones de hardware.

[Guía de instalación y ayuda con IA](https://github.com/UnGuille/clase-captura/blob/main/docs/INSTALAR.md).
