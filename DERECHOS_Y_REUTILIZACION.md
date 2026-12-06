# Derechos y reutilización

Este repositorio es el canal público de distribución de la traducción española de ROBOTICS;NOTES ELITE. Las aportaciones originales del proyecto, en la medida en que sus derechos correspondan a sus autores, se reservan todos los derechos. Este repositorio no concede una licencia general para copiar, modificar o redistribuir la traducción.

ROBOTICS;NOTES ELITE, sus guiones, gráficos, marcas y demás contenido pertenecen a MAGES., Spike Chunsoft y sus titulares correspondientes. Los componentes y materiales del parche de [Committee of Zero](https://github.com/CommitteeOfZero/rne-patch) conservan sus propios derechos y condiciones. No se extiende la reserva de derechos del proyecto a las dependencias de terceros. La mención de esos nombres identifica los requisitos y el objeto del proyecto; no implica afiliación ni autorización de sus titulares.

El código fuente del instalador se publica para inspección bajo la misma reserva de derechos que las demás aportaciones propias del proyecto. Las descargas de la traducción se distribuyen en GitHub Releases y se aplican sobre los recursos del juego y del parche de Committee of Zero que el usuario ya tiene instalados.

## Uso, permisos y contacto

Proyecto independiente de **Onitaku (rubocopter)**, realizado con asistencia de IA. La descarga oficial permite instalar y utilizar las aportaciones propias del proyecto en una copia legítima y compatible del juego para uso personal, en la medida en que el responsable pueda conceder ese permiso. No supone autorización para redistribuir, vender o incorporar esas aportaciones a otros parches. Puedes compartir el enlace al repositorio o a sus publicaciones oficiales. Para otros usos, contacta con [Onitaku](https://github.com/rubocopter); puede ser necesaria también la autorización de los titulares de los materiales de origen.

La traducción deriva de una obra comercial y del parche de Committee of Zero. El uso de diferencias binarias y la necesidad de poseer el juego reducen la redistribución de recursos originales, pero no constituyen por sí solos autorización de los titulares. No se afirma que exista tal autorización. Se respetan las excepciones legales aplicables y las licencias independientes de terceros; ninguna reserva de derechos de este proyecto las limita.

Para comunicar una cuestión de derechos o atribución, utiliza los canales del [perfil del proyecto](https://github.com/rubocopter) o una [incidencia](https://github.com/rubocopter/robotics-notes-elite-es/issues) sin adjuntar materiales protegidos ni datos personales. Los avisos y licencias de las dependencias deben conservarse al utilizar o redistribuir componentes conforme a sus propios términos.

Consulta las licencias y avisos que acompañan al paquete de la release; la publicación del instalador para inspección no modifica las licencias de sus dependencias. No se afirma que los recursos traducidos estén bajo una licencia de código abierto.

## Implementación diferencial

El instalador aplica diferencias comprimidas de recursos binarios y gráficos mediante el decodificador C# de `installer/Codec.cs` (`RNEDIFF1` y `RNEPIX01`), sobre una base local verificada. La fuente `noto.ttc` de CoZ se comprueba en la instalación del usuario. Estos componentes no se relicencian por este aviso; cualquier código o recurso de terceros que se distribuya conserva su licencia original.

La consulta y creación de forks dentro de GitHub se rigen por los [términos de GitHub](https://docs.github.com/es/site-policy/github-terms/github-terms-of-service); no constituyen una licencia general de reutilización fuera de los permisos aplicables.
