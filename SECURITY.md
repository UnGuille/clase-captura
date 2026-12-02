# Seguridad y privacidad

Captura procesa audio y texto en el equipo. Internet es necesario para obtener componentes y modelos; las funciones de Ollama sólo se comunican con `127.0.0.1:11434`. No hay una API de pago ni claves que configurar.

Las grabaciones y transcripciones no están cifradas por Captura. Se guardan en la carpeta que elijas, que podría estar sincronizada por OneDrive u otro proveedor. El historial almacena rutas locales. Los registros pueden incluir rutas, nombres de archivos o errores: revísalos antes de compartirlos.

Eliminar desde el historial mueve archivos a **Papelera de Captura**, en `.papelera-captura` dentro de la carpeta de sesiones. Se pueden restaurar y siguen ocupando espacio. Esto no es borrado permanente ni la Papelera de Windows. Los originales importados desde otras carpetas no se eliminan; las copias o exportaciones que hayas hecho fuera de la sesión tampoco. El contenido de la papelera puede inspeccionarse desde «Ver archivos»; su eliminación definitiva queda bajo control del usuario en el Explorador.

El instalador de Captura no tiene firma de editor comercial. Cada versión publica sus sumas SHA-256. Windows o un administrador pueden bloquear su ejecución; no desactives esas protecciones para usarlo. El lanzador verifica el archivo oficial de AutoHotkey antes de ejecutarlo. La preparación verifica las firmas de los instaladores de Python y Ollama.

Para informar una vulnerabilidad usa «Report a vulnerability» en la pestaña Security del repositorio cuando esté disponible. Si no lo está, abre un issue sin credenciales, archivos privados ni detalles que permitan explotar un fallo contra otras personas y solicita un canal privado. No adjuntes grabaciones de clientes.
