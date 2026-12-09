# Changelog

**English** first, then **Español**.

## v1.0.3 — December 2026

**English**

- **`/update_channels` tells you which list it has downloaded and what has changed**: the name of the list in ghostreamy (for example «Vk»), the new and removed channels, whether the channel numbers have changed, and whether it is a different list from the one you had. If nothing has changed, it suggests you may have edited another of your lists.
- **Clear errors when the list link stops working**, and how to fix it: ghostreamy rejects the link (the user was deleted or created again), the list arrives empty (it was deleted), or ghostreamy doesn't answer. The bot keeps the previous list.
- **At startup**, the bot downloads the list again after a minute (ghostreamy starts later than the bot) and tells you if it has changed. The start-up message says how many channels there are and from which list, and warns you if there is no list or the recordings folder doesn't exist.
- **`/status`** shows the channel and the programme being watched (before, it showed the programme as if it were the channel) and whether the list link works.
- **`/zap` checks with OpenWebIF that the box has changed channel** and tells you if it hasn't (and which settings to check), if it was already on that channel, if the box is in standby, if ghostreamy no longer has that channel (old list), or if ghostreamy doesn't let it change because someone else is watching another channel (the free version only allows one client at a time).
- **New version notice**: at startup, once a day at 12:00 and in `/status` (in a separate message, so the summary doesn't wait). It only checks; to install it, `/update_botikor`.
- The bot answers straight away: it no longer waits up to 5 seconds between checks.
- Switching on, standby, power off and reboot tell you if OpenWebIF hasn't accepted the order, and why.
- It tells you if Telegram has not delivered the whole channel list or the log, and how long it was without a connection to Telegram after an outage of 5 minutes or more.
- A second BOTikor doesn't start on the same box if one is already running. If another program reads the messages of the same bot (for example, another box with the same token), the bot tells you. If Telegram stops accepting the token, the log explains how to set the new one.
- Fixed: `/zap 0`, `/channel 0` and `/lan_0` went to the first channel or interface instead of saying it doesn't exist.
- `/channel X` says so when it can't build the public URL, instead of sending one that wouldn't work.

**Español**

- **`/actualizar_canales` te dice qué lista ha descargado y qué ha cambiado**: el nombre de la lista en ghostreamy (por ejemplo «Vk»), los canales nuevos y los quitados, si han cambiado los números de canal y si es una lista distinta de la que tenías. Si no ha cambiado nada, te sugiere que quizá has editado otra de tus listas.
- **Errores claros cuando el enlace de la lista deja de funcionar**, y cómo arreglarlo: ghostreamy rechaza el enlace (se ha borrado el usuario o se ha vuelto a crear), la lista llega vacía (se ha borrado) o ghostreamy no responde. El bot se queda con la lista anterior.
- **Al arrancar**, el bot vuelve a descargar la lista pasado un minuto (ghostreamy arranca después que el bot) y te avisa si ha cambiado. El aviso de arranque dice cuántos canales hay y de qué lista, y avisa si no hay lista o si no existe la carpeta de grabaciones.
- **`/estado`** muestra el canal y el programa que se ven (antes enseñaba el programa como si fuera el canal) y si el enlace de la lista funciona.
- **`/zap` comprueba con OpenWebIF que el deco ha cambiado de canal** y te dice si no lo ha hecho (y qué ajustes revisar), si ya estaba en ese canal, si el deco está en standby, si ghostreamy ya no tiene ese canal (lista vieja) o si ghostreamy no deja cambiar porque otro cliente está viendo otro canal (la versión gratuita sólo admite uno a la vez).
- **Aviso de versión nueva**: al arrancar, una vez al día a las 12:00 y en `/estado` (en un mensaje aparte, para que el resumen no espere). Sólo avisa; para instalarla, `/actualizar_botikor`.
- El bot contesta al momento: ya no espera hasta 5 segundos entre consulta y consulta.
- Encender, suspender, apagar y reiniciar te dicen si OpenWebIF no ha aceptado la orden, y por qué.
- Te avisa si Telegram no ha entregado entera la lista de canales o el log, y de cuánto tiempo ha estado sin conexión con Telegram tras un corte de 5 minutos o más.
- No arranca un segundo BOTikor en el mismo deco si ya hay uno en marcha. Si otro programa lee los mensajes del mismo bot (por ejemplo, otro deco con el mismo token), el bot te avisa. Si Telegram deja de aceptar el token, el log explica cómo poner el nuevo.
- Corregido: `/zap 0`, `/canal 0` y `/lan_0` iban al primer canal o interfaz en vez de decir que no existe.
- `/canal X` avisa cuando no puede montar la URL pública, en vez de mandar una que no funcionaría.

## v1.0.2 — November 2026

**English**

- New command **`/channel_local X`** (`/canal_local X`): the same two links as `/channel X` (normal and transcoded, in separate messages), but with the box's address in your home network and ghostreamy's internal port, to watch the channel at home without going through the router.
- The bot finds out the box's local IP every time it starts, so nothing is asked during installation and it keeps up with changes. It prefers the `192.168.x.x` addresses; if there are several that could do (for example, cable and Wi-Fi), it asks you in Telegram which one to use and saves your answer as `INTERFAZ_LAN=` in `botikor.conf`. Installations updated from an earlier version don't need to change anything.
- New command **`/lan`**: the box's local IPs and which one is in use. `/lan_N` chooses another one, and `/lan_auto` lets the bot choose again.
- The start-up message now shows the public IP (WAN), the local IP (LAN) in use and, if there are several, every interface. `/status` shows the local IP too.

**Español**

- Comando nuevo **`/canal_local X`** (`/channel_local X`): los mismos dos enlaces que `/canal X` (normal y transcodificado, en mensajes separados), pero con la dirección del deco en la red de casa y el puerto interno de ghostreamy, para ver el canal en casa sin pasar por el router.
- El bot averigua la IP local del deco cada vez que arranca, así que no se pregunta nada en la instalación y sigue los cambios. Prefiere las direcciones `192.168.x.x`; si hay varias que pueden valer (por ejemplo, cable y wifi), te pregunta por Telegram cuál usar y guarda tu respuesta como `INTERFAZ_LAN=` en `botikor.conf`. Las instalaciones que actualicen desde una versión anterior no tienen que cambiar nada.
- Comando nuevo **`/lan`**: las IP locales del deco y cuál está en uso. `/lan_N` elige otra y `/lan_auto` deja que el bot vuelva a elegirla.
- El aviso de arranque muestra ahora la IP pública (WAN), la IP local (LAN) en uso y, si hay varias, todas las interfaces. `/estado` muestra también la IP local.

## v1.0.1 — November 2026

**English**

- The bot now speaks **English or Spanish**. The installation starts by asking for the language (Spanish by default), and everything the bot says follows it: the questions in the terminal, the Telegram messages, the log and the box's startup script. It is saved as `IDIOMA=` in `botikor.conf`; installations that don't have that line keep Spanish.
- New command **`/language X`** (`/idioma X`) to change the language at any time from Telegram: `/language en` or `/language es`. It changes right away, without restarting, and is saved in `botikor.conf`.
- Every command has an English name as well (`/list`, `/channel X`, `/status`, `/power_off`…). Both names work whichever the language; the help shows the ones of the chosen language.
- `--setup` and `--install` work as well as `--configurar` and `--instalar`.
- Versions are written with a `v` in front everywhere (`v1.0.1`), as in the release tags: in `/downgrade` and in the release titles.
- The start-up message shows the day of the week in the bot's language.
- README, installation guide, FAQ and security policy in English and Spanish.

**Español**

- El bot habla ahora **español o inglés**. La instalación empieza preguntando el idioma (español por defecto) y todo lo que dice el bot lo sigue: las preguntas de la terminal, los mensajes de Telegram, el log y el arranque del deco. Se guarda como `IDIOMA=` en `botikor.conf`; las instalaciones que no tienen esa línea siguen en español.
- Comando nuevo **`/idioma X`** (`/language X`) para cambiar el idioma cuando quieras desde Telegram: `/idioma es` o `/idioma en`. Cambia al momento, sin reiniciar, y se guarda en `botikor.conf`.
- Cada comando tiene también un nombre en inglés (`/list`, `/channel X`, `/status`, `/power_off`…). Los dos nombres funcionan sea cual sea el idioma; la ayuda muestra los del idioma elegido.
- `--setup` e `--install` funcionan igual que `--configurar` e `--instalar`.
- Las versiones se escriben con `v` delante en todas partes (`v1.0.1`), como las etiquetas de las releases: en `/downgrade` y en el título de las releases.
- El aviso de arranque pone el día de la semana en el idioma del bot.
- README, guía de instalación, preguntas frecuentes y política de seguridad en inglés y en español.

## v1.0.0 — November 2026

**English**

First public version (beta), in Spanish only.

**Español**

Primera versión pública (beta), sólo en español.
