# ROBOTICS;NOTES ELITE en castellano

**Traducción no oficial para la versión Steam de Windows.**

## Estado

La versión previa incluye un instalador gráfico en castellano. El ZIP y su suma SHA-256 están en [v1.0.0-rc.2](https://github.com/rubocopter/robotics-notes-elite-es/releases/tag/v1.0.0-rc.2). Queda pendiente la comprobación de esta versión dentro del juego.

## Requisitos para probar el RC

- Una copia legítima de ROBOTICS;NOTES ELITE en Steam para Windows de 64 bits.
- El parche **Committee of Zero 1.1.0**, instalado previamente desde su [página oficial](https://sonome.dareno.me/projects/rne-steam.html).
- El juego cerrado durante la instalación.

## Instalación de prueba

1. Descarga el ZIP de la versión y extrae todo su contenido.
2. Abre `Instalar.cmd`. La ventana busca el juego en las bibliotecas de Steam. Puedes elegir una de las rutas detectadas o pulsar **Examinar…** y seleccionar la carpeta que contiene `Game.exe`.
3. Pulsa **Instalar**. Cuando la ventana confirme la instalación, abre el juego desde Steam.

El instalador comprueba los archivos de CoZ antes de modificarlos y se detiene si detecta cambios incompatibles. Esta versión previa cambia la fuente y el mapa de caracteres. Conserva el ZIP hasta confirmar que todo funciona.

## Restauración y actualizaciones

Abre `Desinstalar.cmd`, confirma la carpeta del juego y pulsa **Desinstalar** para restaurar los archivos originales. El instalador conserva su respaldo en `%LOCALAPPDATA%\Onitaku\RNESteamES\Instalador`.

Para actualizar, cierra el juego, extrae el ZIP nuevo y ejecuta su `Instalar.cmd`. Se mantiene el respaldo original de CoZ.

## Código y derechos

El código fuente del instalador y sus pruebas están en este repositorio, dentro de `installer/` y `tests/`. El generador del paquete y los datos de trabajo permanecen en el proyecto privado.

Consulta [derechos y reutilización](DERECHOS_Y_REUTILIZACION.md). El proyecto no está afiliado ni respaldado por MAGES., Spike Chunsoft o Committee of Zero.
