# Instalar y compartir Captura

## Para quien lo recibe

1. Abre [Descargar Captura para Windows](https://github.com/UnGuille/clase-captura/releases/latest/download/Captura-Setup-x64.exe).
2. Ejecuta el instalador y abre Captura desde Inicio. No hace falta cuenta de GitHub.
3. Pulsa el pequeño micrófono y luego **Preparar** en el primer uso. Se descargan los componentes y la voz; después puedes transcribir localmente.
4. Pulsa **Grabar** para elegir pantalla, sonido de la reunión y micrófono, o abre un archivo existente.

Se necesita Windows 10/11 con Intel o AMD de 64 bits, espacio en disco y conexión para la preparación inicial. El instalador no tiene firma comercial; la release publica sus SHA-256. Si Windows o la organización bloquean su ejecución, revisa el bloqueo con el administrador, sin desactivar las protecciones.

## Compartir el mismo enlace siempre

Puedes mandar el enlace al instalador de arriba o la página de [última versión](https://github.com/UnGuille/clase-captura/releases/latest). Cuando se publica una nueva edición, ambos apuntan a ella. No hace falta mandar toda la carpeta del programa, el entorno Python ni tus grabaciones.

## Instalar con ayuda de una IA

Una IA necesita acceso autorizado a tu PC y herramientas para descargar y ejecutar el instalador. Un chat que sólo recibe el enlace no instala programas por sí solo.

Puedes darle este texto:

> Ayúdame a instalar Captura desde https://github.com/UnGuille/clase-captura/releases/latest. Descarga su instalador de Windows, comprueba el SHA-256 publicado y guíame para instalarlo y completar la preparación inicial. Conserva mis datos y no cambies las protecciones de Windows. Si puedes operar mi computadora, explícame los pasos que requieran mi intervención.

No necesita tus claves de API: el reconocimiento se ejecuta en tu equipo.

## Actualizaciones

Si vienes de 0.1.x, cierra Captura e instala una vez 0.2.0 o posterior. Abre la edición instalada desde Inicio. Desde ahí, la app comprueba versiones nuevas cada día y las descarga en segundo plano. Se instala al quedar plegada y libre, con la cola vacía y los cambios guardados, y vuelve a abrir el micrófono. Puedes desactivar esta opción o instalar manualmente desde **Ajustes → Más → Actualizaciones**.

### Si dice «Una directiva de Control de aplicaciones bloqueó este archivo»

Ocurre en 0.5.0 y anteriores cuando Windows 11 no reconoce el instalador, que no tiene firma comercial. Tus sesiones siguen intactas y puedes seguir usando tu versión. No desactives la protección. Para pasar una vez a la versión nueva:

1. Sal de Captura con el clic derecho del micrófono → **Salir**.
2. Descarga el archivo `portable-x64.zip` de la [última versión](https://github.com/UnGuille/clase-captura/releases/latest).
3. Extrae su contenido en `%LOCALAPPDATA%\Programs\Captura` y acepta reemplazar los archivos. No borres la carpeta: ahí está lo que ya preparaste.
4. Abre Captura desde Inicio.

Las versiones siguientes ya se actualizan sin abrir un instalador. Si Windows también bloquea estos archivos o la PC es de una organización, consulta al administrador.

Si usas directamente el checkout de Git, actualiza ese código con Git; no se sobrescribe automáticamente. Instalar Captura no borra tu repositorio.

## Grabar Teams, Google Meet o Zoom

En Captura pulsa **Grabar**. Activa **Pantalla** si necesitas MP4 y **Sonido de la reunión / del equipo** para escuchar a las otras personas. Selecciona exactamente la salida que usa la llamada, como tus auriculares. Activa **Incluir mi micrófono** si quieres registrar tu voz. Esa captura de micrófono es independiente de estar silenciado dentro de la llamada.

Es captura local del escritorio y del dispositivo de sonido; no es una integración oficial con sus cuentas ni una grabación del servidor. Se incluyen otros sonidos que salgan por ese dispositivo. Prueba una grabación breve y verifica que se oyen ambas partes antes de una reunión importante. Sin ninguna fuente de audio puedes guardar video, pero no obtener su transcripción.

Los dispositivos se seleccionan también desde las propias aplicaciones: [Teams](https://support.microsoft.com/en-us/teams/meetings/manage-audio-settings-in-microsoft-teams-meetings), [Google Meet](https://support.google.com/meet/answer/10409699?co=GENIE.Platform%3DDesktop) y [Zoom](https://support.zoom.com/hc/en/article?id=zm_kb&sysparm_article=KB0060612). Las restricciones del equipo, permisos y drivers siguen aplicándose.
