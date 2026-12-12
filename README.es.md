# BOTikor

[English](README.md) | **Español**

Bot de Telegram para manejar un decodificador **Enigma2** con el plugin **ghostreamy** desde el móvil, estés donde estés.

Le escribes al bot y él te da los enlaces para ver tus canales fuera de casa, cambia de canal, enciende o apaga el deco y te avisa cuando empieza una grabación o cuando alguien se conecta por streaming.

El bot habla **español o inglés**: lo eliges al instalarlo y lo puedes cambiar cuando quieras con `/idioma`.

> **Estado: beta.** Funciona a diario con OpenSPA 8.3 y ghostreamy 3.1.5. En otros decos e imágenes debería funcionar si cumplen los requisitos, pero no se ha probado.

## Qué hace

- **Lista de canales** (`/lista`) y **enlace para verlos fuera de casa** (`/canal 5`), en VLC o cualquier reproductor similar.
- **Cambia el canal** de la tele de casa (`/zap 5`).
- **Enciende, suspende, apaga o reinicia** el deco.
- **Avisa** cuando empieza una grabación y cuando alguien empieza o deja de ver un stream (con su IP y el canal).
- **Corta los streams** que estén en curso (`/parar_stream`).
- **`/estado`**: de un vistazo, si todo funciona (OpenWebIF, ghostreamy, OSCam, canales, grabaciones…).
- **Se actualiza solo** desde este repositorio cuando se lo pides, y te avisa cuando hay una versión nueva (al arrancar, una vez al día y en `/estado`).

Sólo obedece a **tu** chat de Telegram; los mensajes de cualquier otra persona se ignoran.

## Requisitos

- Un deco con **Enigma2** y acceso de root (SSH o telnet), con `bash`, `curl` y `python3` (las imágenes actuales los traen).
- **ghostreamy** instalado, con **un solo usuario**, y con estos dos ajustes activados (sin ellos `/zap` podría no cambiar el canal):
  - en el usuario de ghostreamy: **«Forzar zap antes de reproducir un canal»**;
  - en OpenWebIF: **«Saltar antes del Stream»** (en inglés, *Zap before streaming*).
- Un **bot de Telegram** propio, creado con [@BotFather](https://t.me/BotFather).
- Opcional: **OSCam** con su log activado, para que `/estado` diga si se está descifrando bien.
- Opcional: abrir en el router el puerto de ghostreamy, para ver los canales fuera de casa con `/canal`. Antes, lee [Seguridad](SECURITY.es.md).

## Instalación rápida

Entra en el deco por SSH y ejecuta:

```bash
curl -fsSLo /tmp/botikor.sh https://github.com/vkthor/botikor/releases/latest/download/botikor.sh && bash /tmp/botikor.sh
```

El propio script te pregunta primero el idioma (español o inglés) y después cinco cosas (token del bot, tu chat, OpenWebIF, lista de canales y puertos). Luego se instala y se pone en marcha. Al acabar, te escribe por Telegram.

Instalación paso a paso: **[guía de instalación](docs/INSTALACION.md)**.

## Comandos

Se pueden escribir con o sin `/`, en mayúsculas o minúsculas. Si le escribes cualquier otra cosa, el bot te contesta con la lista de comandos.

Cada comando tiene un nombre en español y otro en inglés, y el bot acepta los dos sea cual sea el idioma elegido. La ayuda y los mensajes usan los nombres de tu idioma.

| Comando | En inglés | Qué hace |
|---|---|---|
| `/lista` | `/list` | Lista de canales numerada. |
| `/canal X` | `/channel X` | Enlace para ver el canal X fuera de casa (y el transcodificado, si lo hay). |
| `/canal_local X` | `/channel_local X` | Los mismos enlaces con la dirección del deco en la red de casa, para ver el canal X en casa. |
| `/lan` | `/lan` | Las IP locales del deco y cuál usa `/canal_local`; `/lan_N` elige otra. |
| `/zap X` | `/zap X` | Pone el canal X en el deco y comprueba que ha cambiado. |
| `/actualizar_canales` | `/update_channels` | Vuelve a descargar la lista de canales de ghostreamy y te dice qué lista es y qué ha cambiado. |
| `/estado` | `/status` | Resumen de si todo funciona. |
| `/idioma X` | `/language X` | Cambia el idioma del bot al momento: `/idioma es` (español) o `/idioma en` (inglés). |
| `/log` | `/log` | Te envía el registro del bot (para buscar fallos). |
| `/encender` | `/power_on` | Saca el deco de standby. |
| `/suspender` | `/standby` | Pone el deco en standby (el bot sigue funcionando). |
| `/apagar` | `/power_off` | Apagado completo: el bot deja de funcionar hasta que enciendas el deco. |
| `/parar_stream` | `/stop_stream` | Corta los streams que haya en curso. |
| `/reiniciar_deco` | `/reboot_box` | Reinicia el deco. |
| `/reiniciar_bot` | `/restart_bot` | Reinicia sólo el bot. |
| `/actualizar_botikor` | `/update_botikor` | Instala la última versión publicada, si hay una más nueva. |
| `/downgrade X` | `/downgrade X` | Instala una versión concreta, por ejemplo `/downgrade v1.0.0` (sin X, te dice cuáles hay). |
| `/exit` | `/exit` | Cierra el bot. |

## Configuración

Todo lo de tu instalación está en `/home/root/botikor/botikor.conf`, que sólo puede leer root. El idioma es la línea `IDIOMA=` (`es` o `en`); lo más fácil para cambiarlo es `/idioma` en Telegram. Para cambiar cualquier otra cosa:

```bash
/etc/init.d/botikor stop
```

```bash
/usr/script/botikor.sh --configurar
```

Te vuelve a hacer las preguntas, empezando por el idioma, con tus valores actuales por defecto. También puedes editar el fichero a mano y reiniciar el bot. Qué significa cada línea: [`botikor.conf.ejemplo`](botikor.conf.ejemplo).

## Más información

- [Guía de instalación](docs/INSTALACION.md)
- [Preguntas frecuentes y problemas](docs/FAQ.es.md)
- [Seguridad](SECURITY.es.md)
- [Cambios de cada versión](CHANGELOG.md)
- [Cómo está hecho por dentro](ARQUITECTURA.md), para quien quiera tocar el código

## Licencia

BOTikor es software libre bajo la [Licencia Pública General GNU, versión 3 o posterior](LICENSE). Puedes usarlo, estudiarlo, modificarlo y compartirlo; si distribuyes una versión modificada, tiene que seguir siendo libre con la misma licencia. Se ofrece **sin ninguna garantía**.

ghostreamy, OSCam, Enigma2 y OpenWebIF son proyectos de terceros, independientes de este.

© 2026 Víctor Cruz
