# ROBOTICS;NOTES ELITE en castellano

**Traducción no oficial para la versión de Steam en Windows.** Requiere una copia legítima del juego. La versión estable `v1.0.0` incluye un instalador gráfico y se ha confirmado dentro del juego.

## Descargar e instalar

1. Instala **Committee of Zero 1.1.0** desde su [página oficial](https://sonome.dareno.me/projects/rne-steam.html).
2. Descarga [v1.0.0](https://github.com/rubocopter/robotics-notes-elite-es/releases/tag/v1.0.0) y extrae el ZIP completo.
3. Cierra el juego y abre `Instalar.cmd`.
4. El instalador detecta las bibliotecas de Steam. Comprueba la carpeta elegida o pulsa **Examinar…** para seleccionar la carpeta que contiene `Game.exe`.
5. Pulsa **Instalar**. Cuando termine, inicia el juego desde Steam.

El instalador comprueba que los archivos correspondan a Committee of Zero 1.1.0 y se detiene si encuentra cambios incompatibles.

## Desinstalar o actualizar

- Para volver al estado anterior, abre `Desinstalar.cmd`, selecciona la carpeta del juego y pulsa **Desinstalar**. El respaldo se guarda en `%LOCALAPPDATA%\Onitaku\RNESteamES\Instalador`. Windows expande `%LOCALAPPDATA%` al perfil del usuario que ejecutó el instalador en ese equipo; por ejemplo, `C:\Users\Nombre\AppData\Local`. `Onitaku\RNESteamES\Instalador` es el nombre de la carpeta de respaldo, no el nombre de una cuenta.
- Para instalar una versión posterior, cierra el juego, extrae el nuevo ZIP y ejecuta su `Instalar.cmd`. Se conserva el respaldo original de CoZ.

## Código y derechos

El código fuente del instalador y sus pruebas están en `installer/` y `tests/`. El generador del paquete y los datos de trabajo permanecen en el proyecto privado.

Proyecto de **Onitaku (rubocopter)**, con asistencia de IA. Gracias a **[Committee of Zero](https://github.com/CommitteeOfZero/rne-patch)** por el parche base y sus mejoras. Los derechos de ROBOTICS;NOTES ELITE y de los materiales de origen corresponden a sus respectivos titulares. El proyecto no está afiliado ni respaldado por MAGES., Spike Chunsoft o Committee of Zero.

Consulta [derechos, créditos y reutilización](DERECHOS_Y_REUTILIZACION.md) y conserva los avisos de licencia de terceros que acompañan a la distribución oficial.
