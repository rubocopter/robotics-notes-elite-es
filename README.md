# ROBOTICS;NOTES ELITE — traducción al español

Proyecto fan de localización al castellano para **ROBOTICS;NOTES ELITE en Steam**.

## Requisitos

- Una copia legítima de ROBOTICS;NOTES ELITE para Steam.
- Windows de 64 bits.
- **ROBOTICS;NOTES ELITE patch 1.1.0 de Committee of Zero**, instalado previamente. La versión de la traducción debe coincidir con la versión del parche indicada en sus notas de release.

Descarga Committee of Zero desde su [página oficial del parche](https://sonome.dareno.me/projects/rne-steam.html). Este proyecto no incluye ni redistribuye el parche.

## Descarga e instalación

Las descargas se publicarán en [GitHub Releases](https://github.com/rubocopter/robotics-notes-elite-es/releases). Usa el ZIP adjunto a la versión que quieras instalar. La descarga de código fuente de GitHub contiene el instalador para inspección, mientras que el ZIP de la release incluye los datos que permiten aplicar la traducción.

**Aún no hay un paquete público adjunto.** Cuando esté disponible, estos son los pasos de instalación:

1. Instala Committee of Zero 1.1.0 y cierra el juego y su lanzador.
2. Descarga el ZIP de la release y extrae todo su contenido en una carpeta.
3. Ejecuta `Instalar.cmd`. Si Steam tiene varias instalaciones o el instalador no encuentra el juego, indica la carpeta que contiene `Game.exe`. Puedes abrirla desde las propiedades del juego en Steam.
4. Cuando el instalador confirme el resultado, inicia el juego desde Steam. En el primer inicio se regenerará la caché de la fuente.

El instalador aplica las diferencias a los recursos de tu instalación y comprueba la integridad de cada archivo. Si hay un conflicto con otro mod, indica el archivo afectado y se detiene. Si Windows deniega la escritura en la biblioteca de Steam, puedes volver a ejecutar `Instalar.cmd` como administrador desde tu cuenta habitual.

## Actualización y restauración

Para actualizar, cierra el juego, extrae el ZIP nuevo en una carpeta y ejecuta su `Instalar.cmd`. El instalador conserva el respaldo original de CoZ.

Para restaurar la instalación anterior, cierra el juego y ejecuta `Desinstalar.cmd` desde el ZIP extraído. El respaldo local se conserva en `%LOCALAPPDATA%\Onitaku\RNESteamES\Instalador`, vinculado a la carpeta del juego. Conserva el ZIP extraído y ese respaldo hasta verificar la restauración.

## Compatibilidad

La primera versión pública se prepara para la edición Steam y Committee of Zero 1.1.0. No se garantiza compatibilidad con otras ediciones, versiones del juego o versiones del parche.

## Informar de un problema

Abre un [Issue](https://github.com/rubocopter/robotics-notes-elite-es/issues) e indica la edición del juego, la versión de Committee of Zero y los pasos para reproducir el problema. No adjuntes archivos del juego o del parche ni rutas que revelen datos personales.

## Créditos y aviso

- **ROBOTICS;NOTES ELITE:** MAGES. / Spike Chunsoft y sus titulares.
- **ROBOTICS;NOTES ELITE patch:** Committee of Zero.
- **Proyecto de traducción:** rubocopter.

Proyecto fan no oficial. No está afiliado ni respaldado por MAGES., Spike Chunsoft o Committee of Zero. Se requiere una copia legítima del juego. Las marcas y los materiales de terceros pertenecen a sus titulares.

Consulta [derechos y reutilización](DERECHOS_Y_REUTILIZACION.md) y el [historial](CHANGELOG.md).

## Código fuente

Los lanzadores CMD usan Windows PowerShell 5.1. La aplicación de diferencias está en `installer/Codec.cs` y la instalación y restauración en `installer/Distribucion.ps1`. Desde un checkout, las pruebas se ejecutan sin Steam y crean sus propios datos temporales.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tests/Test-Codec.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tests/Test-Distribution.ps1
```
