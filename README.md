# ROBOTICS;NOTES ELITE en castellano

**Traducción no oficial para la versión Steam de Windows.**

## Estado

La distribución está en preparación. La prueba automática confirma que el instalador detecta Committee of Zero 1.1.0, aplica las diferencias y restaura los archivos originales. La revisión visual dentro del juego sigue pendiente, así que todavía no descargues ni instales el candidato.

Cuando se publique, la descarga aparecerá en [Releases](https://github.com/rubocopter/robotics-notes-elite-es/releases). La sección puede mostrar versiones marcadas como borrador o prueba previa. Espera una release estable antes de instalar.

## Requisitos para la futura versión

- Una copia legítima de ROBOTICS;NOTES ELITE en Steam para Windows de 64 bits.
- El parche **Committee of Zero 1.1.0**, instalado previamente desde su [página oficial](https://sonome.dareno.me/projects/rne-steam.html).
- El juego cerrado durante la instalación.

## Instalación

1. Descarga y extrae el ZIP de la release estable.
2. Ejecuta `Instalar.cmd`. Si Steam no encuentra el juego automáticamente, indica la carpeta que contiene `Game.exe`.
3. Espera la confirmación y después inicia el juego desde Steam.

El instalador comprueba los archivos de CoZ antes de modificarlos y se detiene si detecta cambios incompatibles. Conserva el ZIP hasta confirmar que todo funciona.

## Restauración y actualizaciones

Ejecuta `Desinstalar.cmd` desde el mismo ZIP extraído para restaurar los archivos originales. El instalador conserva su respaldo en `%LOCALAPPDATA%\Onitaku\RNESteamES\Instalador`.

Para actualizar, cierra el juego, extrae el ZIP nuevo y ejecuta su `Instalar.cmd`. Se mantiene el respaldo original de CoZ.

## Código y derechos

El código fuente del instalador y sus pruebas están en este repositorio, dentro de `installer/` y `tests/`. El generador del paquete y los datos de trabajo permanecen en el proyecto privado.

Consulta [derechos y reutilización](DERECHOS_Y_REUTILIZACION.md). El proyecto no está afiliado ni respaldado por MAGES., Spike Chunsoft o Committee of Zero.
