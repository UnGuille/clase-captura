Captura 0.2.2 corrige el cierre inesperado al transcribir reuniones largas: ahora se pueden transcribir juntas de 3 horas o más.

**[Descargar el instalador de Windows](https://github.com/UnGuille/clase-captura/releases/latest/download/Captura-Setup-x64.exe)**. Si ya tienes Captura 0.2.0 o posterior instalado, se actualiza solo: busca versiones una vez al día y se instala cuando la app está plegada y libre. Para tenerla ya, ve a Ajustes → Más → Actualizaciones → **Buscar ahora**.

- **Juntas largas sin cierres:** la transcripción avanza en bloques de unos 10 minutos, cortados en los silencios. Antes, preparar el audio de una reunión larga pedía mucha memoria (unos 10 GB para 3 horas) y el programa se cerraba a los pocos minutos. Ahora una junta de 3 horas ocupa alrededor de 1,2 GB.
- **Si algo falla, continúa:** cada bloque terminado se guarda. Si el proceso de transcripción se cierra de golpe, vuelve a empezar solo desde el último bloque, sin perder lo avanzado.
- **Sin suspensión:** el equipo no se suspende mientras grabas o transcribes, y despertar de una suspensión ya no cancela el trabajo. Si la ventana de Captura se cierra o se cuelga, la transcripción continúa y queda guardada en tu historial.
- **Grabaciones de hasta 4 horas** por defecto (antes 2 horas), si no habías cambiado el límite.
- **Para reportar fallos:** cada trabajo deja `diagnostico.log` en su carpeta de `%LOCALAPPDATA%\ClaseCaptura\trabajos`, y `registro-motor.log` reúne todos. Adjunta esos archivos al [informar un fallo](https://github.com/UnGuille/clase-captura/issues/new/choose); no contienen el texto transcrito, pero sí nombres de archivos y carpetas.

Tus sesiones, modelos y preferencias se conservan. El instalador no tiene firma comercial; no desactives las protecciones de Windows para usar archivos bloqueados.

Validación: 39 regresiones Python y una junta sintética de 3 horas transcrita en CPU, con un cierre forzado del proceso de voz a la mitad del trabajo: continuó sola desde el último bloque y reconoció las cuatro frases (inicio, corte entre bloques, mitad y final). Todavía no se probó una junta real de 3 horas con voz continua ni un equipo de 8 GB.

[Guía de instalación y ayuda con IA](https://github.com/UnGuille/clase-captura/blob/main/docs/INSTALAR.md).
