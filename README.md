# ROBOTICS;NOTES ELITE en castellano

**Traducción no oficial para la versión Steam de Windows.**

## Estado

Está disponible la versión previa [v1.0.0-rc.1 para pruebas](https://github.com/rubocopter/robotics-notes-elite-es/releases/tag/v1.0.0-rc.1). Requiere Committee of Zero 1.1.0. Oni confirma que su instalación actual aparece en castellano. El RC usa la fuente Noto de CoZ y cambia un punto del mapa de caracteres, así que sigue siendo una versión previa y no una release estable.

La descarga y su suma SHA-256 están en [Releases](https://github.com/rubocopter/robotics-notes-elite-es/releases). Para una prueba previa, conserva tu copia de seguridad de CoZ y utiliza el desinstalador incluido si quieres restaurarla. Una release estable se publicará después de revisar esta versión previa.

## Requisitos para probar el RC

- Una copia legítima de ROBOTICS;NOTES ELITE en Steam para Windows de 64 bits.
- El parche **Committee of Zero 1.1.0**, instalado previamente desde su [página oficial](https://sonome.dareno.me/projects/rne-steam.html).
- El juego cerrado durante la instalación.

## Instalación de prueba

1. Descarga y extrae el ZIP de `v1.0.0-rc.1`.
2. Ejecuta `Instalar.cmd`. Si Steam no encuentra el juego automáticamente, indica la carpeta que contiene `Game.exe`.
3. Espera la confirmación y después inicia el juego desde Steam.

El instalador comprueba los archivos de CoZ antes de modificarlos y se detiene si detecta cambios incompatibles. Esta versión previa cambia la fuente y el mapa de caracteres. Conserva el ZIP hasta confirmar que todo funciona.

## Restauración y actualizaciones

Ejecuta `Desinstalar.cmd` desde el mismo ZIP extraído para restaurar los archivos originales. El instalador conserva su respaldo en `%LOCALAPPDATA%\Onitaku\RNESteamES\Instalador`.

Para actualizar, cierra el juego, extrae el ZIP nuevo y ejecuta su `Instalar.cmd`. Se mantiene el respaldo original de CoZ.

## Código y derechos

El código fuente del instalador y sus pruebas están en este repositorio, dentro de `installer/` y `tests/`. El generador del paquete y los datos de trabajo permanecen en el proyecto privado.

Consulta [derechos y reutilización](DERECHOS_Y_REUTILIZACION.md). El proyecto no está afiliado ni respaldado por MAGES., Spike Chunsoft o Committee of Zero.
