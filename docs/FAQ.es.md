# Preguntas frecuentes y problemas

[English](FAQ.md) | **Español**

Antes que nada: envía **`/estado`** al bot. En un mensaje te dice qué responde y qué no, y suele señalar directamente el problema. Si el bot no contesta ni a eso, mira el primer apartado.

## El bot no contesta

1. **¿Está en marcha?** Entra en el deco por SSH y ejecuta:

   ```bash
   /etc/init.d/botikor status
   ```

   Si dice que no está en marcha, arráncalo con `/etc/init.d/botikor start`.
2. **Mira el final del log:**

   ```bash
   tail -30 /home/root/botikor/botikor.log
   ```

   - **`ERROR: no existe .../botikor.conf`:** el bot no está configurado. Lánzalo a mano una vez, desde una terminal: `/usr/script/botikor.sh`.
   - **`getUpdates sin respuesta valida`:** el deco no tiene Internet.
   - **`Telegram rechaza el TOKEN`:** el token ya no vale (por ejemplo, porque lo regeneraste en @BotFather). Para cambiar el token, sigue estos pasos:
     1. para el bot con `/etc/init.d/botikor stop`;
     2. lanza `/usr/script/botikor.sh --configurar`.
3. **¿Le escribes desde el chat correcto?** El bot sólo obedece al chat que se configuró y no contesta a nadie más. Si cambiaste de cuenta de Telegram, vuelve a configurarlo.
4. **¿Hay dos bots usando el mismo token?** Por ejemplo, otra copia del script en otro deco. Telegram reparte los mensajes entre los dos y cada uno ve sólo una parte. El bot te avisa («otro programa está leyendo los mensajes de este bot»). Usa un bot distinto para cada deco. En un mismo deco no pasa: si ya hay un BOTikor en marcha, no arranca otro.

## `/zap` dice que el deco no ha cambiado de canal

Después de cada `/zap` el bot pregunta a OpenWebIF en qué canal está el deco. Si te contesta «He pedido el zap a X, pero el deco está en Y», faltan los dos ajustes de «zap» (ver la [guía de instalación](INSTALACION.md), pasos 1 y 2):

- en el **usuario de ghostreamy**: «Forzar zap antes de reproducir un canal»;
- en **OpenWebIF**: «Saltar antes del Stream» (*Zap before streaming*).

Hacen falta **los dos**.

Si contesta que ghostreamy «ya no tiene ese canal (HTTP 404)», la lista que tiene cargada el bot es vieja: manda `/actualizar_canales`.

Si contesta que ghostreamy «no deja cambiar de canal mientras está dando …», alguien está viendo otro canal por ghostreamy: la versión gratuita sólo admite un cliente a la vez. Prueba otra vez cuando termine (o con `/parar_stream`).

## `/lista` dice que no hay canales, o `/actualizar_canales` falla

- `/estado` te dice si **ghostreamy responde** y si **el enlace de la lista funciona**.
- **«ghostreamy rechaza el enlace de la lista (HTTP 401)»:** la «m3u URL» ya no vale. Pasa si borraste el usuario de ghostreamy o lo volviste a crear (cada usuario tiene su código; cambiarle la contraseña no lo cambia). Cópiala otra vez de ghostreamy → Listas y vuelve a configurar el bot.
- **«la lista llega vacía»:** esa lista ya no existe en ghostreamy, o no tiene canales. Pasa si la borraste o si creaste otra (cada lista tiene su propio enlace). Haz lo mismo: copia la «m3u URL» de la lista buena y vuelve a configurar el bot.
- **«ghostreamy no responde en el puerto …»:** ghostreamy no está en marcha, o escucha en otro puerto.

Si `/actualizar_canales` falla, el bot sigue usando la lista anterior.

## `/actualizar_canales` no trae los cambios que he hecho en ghostreamy

El bot te dice siempre qué lista ha descargado (el nombre que tiene en ghostreamy, por ejemplo «Vk») y qué ha cambiado. Si te contesta «Sin cambios», seguramente has editado **otra** de tus listas: el bot sólo descarga la de su «m3u URL». O haces los cambios en la lista que te nombra, o copias la «m3u URL» de la otra en ghostreamy → Listas y vuelves a configurar el bot.

Al arrancar, el bot vuelve a descargar la lista por su cuenta y te avisa si ha cambiado.

## El enlace de `/canal` no funciona fuera de casa

- **¿Está abierto el puerto en el router?** Hace falta una redirección del puerto externo (`GHOST_PORT_EXT`) al puerto de ghostreamy en el deco. Ver la [guía](INSTALACION.md), paso 8.
- **¿Tienes CG-NAT?** Si tu operador no te da una IP pública propia, no se puede entrar desde fuera.
- **¿Ha cambiado tu IP?** El enlace lleva la IP pública del momento en que lo pediste. Pídelo otra vez.
- **¿Alguien más está viendo algo?** La versión gratuita de ghostreamy sólo admite un cliente a la vez.

## `/canal_local` da una dirección que no funciona en casa

- **¿Es la red buena?** El deco puede tener varias (cable, wifi, una VPN…). Envía `/lan` para ver sus IP locales y toca la de tu red de casa (`/lan_N`). Se guarda en `botikor.conf` (`INTERFAZ_LAN=`); con `/lan_auto` el bot vuelve a elegirla él (prefiere las `192.168.x.x`).
- **¿El aparato está en la misma red que el deco?** Una wifi de invitados no suele ver al resto.
- **¿Alguien más está viendo algo?** La versión gratuita de ghostreamy sólo admite un cliente a la vez.

## `/estado` dice que OSCam tiene PROBLEMAS

Significa que en los últimos 5 minutos muchos descifrados han fallado («timeout», «not found»…) o que un lector no consigue conectar con su servidor. Normalmente es un problema de tu servidor de claves, no del deco ni del bot. Mira en la web de OSCam el estado de tus lectores.

Si dice que **no encuentra el log de OSCam**, actívalo (`logfile` en `oscam.conf`) o pon su ruta en `OSCAM_LOG=` dentro de `botikor.conf`. Si no usas OSCam, deja `OSCAM_LOG=` vacío.

## No me avisa de las grabaciones

El bot mira la carpeta `GRABACIONES` de `botikor.conf`, que por defecto es `/hdd/movie`. Si tu deco graba en otro sitio (un USB, un disco de red…), cambia esa línea y reinicia el bot. `/estado` te dice si la carpeta existe.

## ¿Cómo cambio la configuración?

Con el bot parado:

```bash
/etc/init.d/botikor stop
```

```bash
/usr/script/botikor.sh --configurar
```

Te vuelve a hacer las preguntas, con tus valores actuales por defecto. También puedes editar `/home/root/botikor/botikor.conf` a mano y reiniciar el bot. El formato y el significado de cada línea están en [`botikor.conf.ejemplo`](../botikor.conf.ejemplo).

## ¿Cómo cambio el idioma del bot?

Envía `/idioma es` (español) o `/idioma en` (inglés) al bot. Cambia al momento, sin reiniciarse, y se guarda en `botikor.conf`, así que se mantiene aunque reinicies el deco. El arranque del deco también pasa al idioma nuevo. `/idioma` a secas te dice cuál tiene.

También puedes hacerlo con `--configurar` (ver la pregunta anterior), cuya primera pregunta es el idioma, o cambiando la línea `IDIOMA=` de `botikor.conf` (`es` o `en`) y reiniciando el bot con `/reiniciar_bot`.

Los comandos se entienden en los dos idiomas sea cual sea el elegido: `/lista` y `/list` hacen lo mismo.

## ¿Puedo usar el bot desde varios chats o con varias personas?

No: obedece a un único chat, el tuyo. Los mensajes de cualquier otro chat se ignoran (y quedan anotados en el log).

## ¿Puedo volver a una versión anterior?

Sí: `/downgrade` te dice qué versiones hay publicadas, y `/downgrade v1.0.0` instala esa. Además, cada actualización deja la versión anterior en `/usr/script/botikor.sh.anterior`. La v1.0.0 sólo habla español.

## ¿Qué pasa si se va la luz o reinicio el deco?

El bot arranca solo con el deco. Recuerda por dónde iba leyendo los mensajes, así que no repite órdenes viejas (por ejemplo, un «apagar» que ya cumplió).
