Captura 0.3.0 estrena un diseño que se entiende a simple vista y grabaciones largas que no se pierden aunque algo falle a media junta.

**[Descargar el instalador de Windows](https://github.com/UnGuille/clase-captura/releases/latest/download/Captura-Setup-x64.exe)**. Si ya tienes Captura 0.2.0 o posterior instalado, se actualiza solo cuando la app está oculta y libre. Para tenerla ya, ve a Ajustes → Más → Actualizaciones → **Buscar ahora**. Si tienes 0.1.x, descarga e instala esta versión encima.

- **Tres pasos a la vista:** graba o abre un archivo, pásalo a texto, lee y comparte. El botón rojo siempre es lo que sigue y todo tiene su ícono.
- **Grabar sin configurar:** sólo preguntamos qué quieres: la reunión, tu voz o tu pantalla.
- **Siempre sabes qué pasa:** tiempo y niveles mientras grabas; porcentaje y cuánto falta mientras se pasa a texto. Con la ventana oculta queda una píldora con el tiempo y el botón de detener.
- **No te interrumpe al escribir:** al abrirse o terminar una tarea, Captura ya no toma el teclado; sólo si haces clic o pasas el mouse por su ventana.
- **Una desconexión ya no arruina la junta:** si se desconecta un audífono o el micrófono, la grabación sigue y se reconecta sola. Si Windows bloquea la pantalla, el audio continúa.
- **Lo grabado no se pierde:** ante un fallo, poco espacio en disco o el cierre de la app, se guarda lo capturado. Si se apaga la PC, al volver aparece **Recuperar grabación**.
- **La transcripción continúa donde se quedó** al volver a intentar, y usa prioridad baja para no trabar el equipo.
- **Hasta 10 horas** de grabación (4 horas de inicio; se cambia en Ajustes → Más).

Tus sesiones, modelos y preferencias se conservan. El instalador no tiene firma comercial; no desactives las protecciones de Windows para usar archivos bloqueados.

Validación: 48 regresiones Python (incluye desconexiones, pantalla bloqueada, disco lleno y apagón simulados), una grabación real de 18 minutos del sonido del equipo y 3 horas de voz sintética continua en CPU con un tope de 2 GB de memoria por proceso: 28 minutos de trabajo, 1,43 GB de pico y ningún cierre. Se probó en un equipo con 24 GB de RAM; todavía no en uno físico de 8 GB.

[Guía de instalación y ayuda con IA](https://github.com/UnGuille/clase-captura/blob/main/docs/INSTALAR.md).
