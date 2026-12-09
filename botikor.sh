#!/bin/bash
# BOTikor - bot de Telegram para decodificadores Enigma2 con ghostreamy.
# https://github.com/vkthor/botikor
#
# Copyright (C) 2026 Victor Cruz (VkThor)
# SPDX-License-Identifier: GPL-3.0-or-later
# Este programa es software libre: puedes redistribuirlo y modificarlo bajo
# los terminos de la Licencia Publica General GNU (GPL) version 3 o
# posterior. Se distribuye SIN NINGUNA GARANTIA. Ver el fichero LICENSE.
#
# Corre como root dentro del deco y lo maneja por Telegram, en espanol o en
# ingles (IDIOMA en botikor.conf). Instalacion: docs/INSTALACION.md (espanol) y
# docs/INSTALL.md (ingles). Arquitectura, comandos, convenciones, limitaciones
# y como probarlo: ARQUITECTURA.md.
# Requiere bash (no ash), curl, python3 y awk/sed/grep (busybox vale).
# La configuracion de cada instalacion va aparte, en botikor.conf.

# VERSION: formato X.Y.Z (tres enteros). La leen actualizar_botikor y
# downgrade_botikor con grep '^VERSION=' sobre el fichero descargado y la
# comparan como tupla numerica (1.0.10 es mas nueva que 1.0.9). Por eso esta
# linea debe empezar por VERSION=, ir entre comillas y ser la PRIMERA del
# fichero que lo haga. Los cambios de cada version: CHANGELOG.md. Al mostrarla
# se escribe con v delante (v1.0.1), igual que la etiqueta de la release.
VERSION="1.0.3"
# REPO_GITHUB: repositorio de GitHub donde se publican las versiones. Cada una
# es una "release" con etiqueta vX.Y.Z y dos ficheros: botikor.sh (sin ninguna
# configuracion: esta va en botikor.conf) y botikor.sh.sha256 (su huella). Lo usan
# actualizar_botikor y downgrade_botikor, siempre por HTTPS (ver la nota de
# seguridad junto a descargar_verificado).
REPO_GITHUB="vkthor/botikor"

# Se captura ANTES del cd de más abajo: si $0 se invocó en forma
# relativa (./botikor.sh, bash botikor.sh...), hay que resolverla
# contra el directorio de trabajo original, no contra
# /home/root/botikor, o el auto-update escribiría en el sitio
# equivocado.
case "$0" in
	/*) SCRIPT_PATH="$0" ;;
	*)  SCRIPT_PATH="$(pwd)/$0" ;;
esac

# Directorio de trabajo del bot: aqui viven todos los ficheros relativos que
# usa el script (log, offset, botikor.conf, canales*, listagrabaciones...).
mkdir -p /home/root/botikor
cd /home/root/botikor || exit 1

# Nombre del fichero de log, relativo al directorio de trabajo.
log=botikor.log

# ============================================================

# CONFIGURACION: botikor.conf
#
# La configuracion de cada instalacion vive en $CONF (en el directorio de
# trabajo, solo legible por root), nunca dentro del script: asi el script se
# puede actualizar o publicar tal cual. Formato: una linea CLAVE=valor por
# variable; lineas vacias y las que empiezan por # se ignoran. El valor es
# literal (sin comillas; si va entero entre comillas, se quitan; los espacios
# de alrededor se quitan salvo en WEBIF_CLAVE), asi que una contrasena puede
# llevar $ " ` \ o espacios sin problema. El fichero NUNCA se ejecuta: solo se aceptan las
# claves de esta lista. Ejemplo comentado: botikor.conf.ejemplo.
#
#   IDIOMA             es (espanol) o en (ingles): idioma de todo lo que dice
#                      el bot (terminal, Telegram y log). Sin el: es
#   TOKEN              el que da @BotFather (obligatorio; nunca va al log)
#   ID                 id numerico del unico chat autorizado (obligatorio)
#   WEBIF              direccion de OpenWebIF (http://127.0.0.1)
#   WEBIF_USUARIO      usuario de OpenWebIF, si pide contrasena (vacio: no)
#   WEBIF_CLAVE        su contrasena
#   GHOSTLIST          fichero con la lista de canales (lista.m3u8)
#   GHOSTLIST_URL      su "m3u URL" en ghostreamy (Listas). Si esta puesta,
#                      el bot descarga la lista de ahi (actualizar_canales);
#                      vacia: la persona copia el fichero a mano. Lleva el
#                      codigo de acceso de ghostreamy: nunca va al log
#   GHOST_PORT_INT     puerto donde escucha ghostreamy en el deco; "auto" lo
#                      saca de las URLs de GHOSTLIST (si no puede, 3138)
#   GHOST_PORT_EXT     puerto que el router abre hacia Internet y redirige al
#                      interno; solo lo usa "canal X". Vacio: igual al interno
#   STREAMPORT_NATIVO  puerto de streaming propio de Enigma2 (8001)
#   GRABACIONES        carpeta donde graba el deco (/hdd/movie); el bot avisa
#                      de cada grabacion nueva (*.ts) que aparece en ella
#   OSCAM_LOG          log de OSCam (/tmp/oscam.log); "estado" lo lee para
#                      decir si se esta descifrando bien. Vacio: no se mira
#   INTERFAZ_LAN       interfaz de red cuya IP da "canal_local" (eth0, wlan0...).
#                      "auto" (o sin ella): la elige el bot al arrancar (ver
#                      IP LOCAL); el comando lan la cambia desde Telegram
#
# Si falta el fichero (o el TOKEN o el ID) y el script se lanza a mano desde
# una terminal, pregunta los datos y lo crea (configuracion_inicial). En un
# arranque sin terminal nunca pregunta: lo anota en el log y se cierra. Para
# cambiar la configuracion: "botikor.sh --configurar" (con el bot parado) o
# editar el fichero y reiniciar el bot.
# Al terminar ofrece instalar el arranque automatico (ver "INSTALACION").

# ============================================================

CONF="botikor.conf"

# Valores por defecto (los que no aparezcan en $CONF se quedan asi).
IDIOMA="es"
TOKEN=""
ID=""
WEBIF="http://127.0.0.1"
WEBIF_USUARIO=""
WEBIF_CLAVE=""
GHOSTLIST="$(pwd)/lista.m3u8"
GHOSTLIST_URL=""
GHOST_PORT_INT="auto"
GHOST_PORT_EXT=""
STREAMPORT_NATIVO="8001"
GRABACIONES="/hdd/movie"
OSCAM_LOG="/tmp/oscam.log"
INTERFAZ_LAN="auto"

CLAVES_CONF="IDIOMA TOKEN ID WEBIF WEBIF_USUARIO WEBIF_CLAVE GHOSTLIST GHOSTLIST_URL GHOST_PORT_INT GHOST_PORT_EXT STREAMPORT_NATIVO GRABACIONES OSCAM_LOG INTERFAZ_LAN"

# ============================================================

# IDIOMA: todo lo que el bot dice (en la terminal, por Telegram y en el log)
# esta escrito en los dos idiomas, uno junto al otro, primero en espanol y
# despues en ingles. Segun IDIOMA se usa uno u otro:
#   t "texto en espanol" "text in English"       lo imprime sin salto de linea
#                                                (para meterlo en $(...))
#   decir "texto en espanol" "text in English"   lo imprime con salto de linea
#                                                (para la terminal)
#   registrar "espanol" "English"                al log (ver REGISTRO EN EL LOG)
#   telegram "espanol" "English"                 a Telegram
# Si solo hay un texto (una URL, un nombre de canal...), se usa ese siempre.
# Para anadir un mensaje nuevo, escribirlo siempre en los dos idiomas.

# ============================================================

en_ingles() { [ "$IDIOMA" = "en" ]; }
t() { if en_ingles && [ $# -ge 2 ]; then printf '%s' "$2"; else printf '%s' "$1"; fi; }
decir() { if en_ingles && [ $# -ge 2 ]; then printf '%s\n' "$2"; else printf '%s\n' "$1"; fi; }

# Respuesta afirmativa a una pregunta s/n (o y/n): vale en los dos idiomas.
es_si() {
	case "$1" in
		s|S|si|SI|Si|sí|Sí|SÍ|y|Y|yes|YES|Yes) return 0 ;;
	esac
	return 1
}

# Lee $CONF. Deja en CONF_AVISOS las lineas que no entiende (para el log).
# Al terminar, un IDIOMA que no sea "es" ni "en" se cambia por "es".
leer_conf() {
	CONF_AVISOS=""
	CONF_AVISOS_EN=""
	[ -f "$CONF" ] || return 1
	n=0
	while IFS= read -r linea || [ -n "$linea" ]; do
		n=$((n + 1))
		linea="${linea%$'\r'}"
		# Espacios al principio, fuera (al final no: pueden ser de una contrasena).
		linea="${linea#"${linea%%[![:space:]]*}"}"
		case "$linea" in
			""|\#*) continue ;;
		esac
		case "$linea" in
			*=*) ;;
			*) CONF_AVISOS="$CONF_AVISOS linea $n sin '=';"; CONF_AVISOS_EN="$CONF_AVISOS_EN line $n without '=';"; continue ;;
		esac
		clave="${linea%%=*}"
		clave="${clave//[[:space:]]/}"
		valor="${linea#*=}"
		# Espacios alrededor del valor: fuera, salvo en la contrasena, que es literal.
		if [ "$clave" != "WEBIF_CLAVE" ]; then
			valor="${valor#"${valor%%[![:space:]]*}"}"
			valor="${valor%"${valor##*[![:space:]]}"}"
		fi
		case "$valor" in
			\"*\"|\'*\') [ ${#valor} -ge 2 ] && valor="${valor:1:${#valor}-2}" ;;
		esac
		case " $CLAVES_CONF " in
			*" $clave "*) printf -v "$clave" '%s' "$valor" ;;
			*) CONF_AVISOS="$CONF_AVISOS linea $n: clave desconocida '$clave';"; CONF_AVISOS_EN="$CONF_AVISOS_EN line $n: unknown key '$clave';" ;;
		esac
	done < "$CONF"
	case "$IDIOMA" in
		es|en) ;;
		*)
			CONF_AVISOS="$CONF_AVISOS IDIOMA='$IDIOMA' no es es ni en, se usa es;"
			CONF_AVISOS_EN="$CONF_AVISOS_EN IDIOMA='$IDIOMA' is neither es nor en, using es;"
			IDIOMA="es"
			;;
	esac
	return 0
}

token_valido() { [[ "$1" =~ ^[0-9]+:[A-Za-z0-9_-]{20,}$ ]]; }
id_valido() { [[ "$1" =~ ^-?[0-9]+$ ]]; }
es_puerto() { [[ "$1" =~ ^[0-9]{1,5}$ ]] && [ "$1" -ge 1 ] && [ "$1" -le 65535 ]; }

# Puerto mas repetido en las URLs de la lista de canales ($1), o nada.
detectar_puerto_ghost() {
	[ -f "$1" ] || return 1
	tr -d '\r' < "$1" | sed -nE 's#^https?://([^/@]*@)?[^/:@]+:([0-9]+)/.*#\2#p' \
		| sort | uniq -c | sort -rn | awk 'NR == 1 { print $2 }'
}

# LISTA DE CANALES DESDE GHOSTREAMY
# En la web de ghostreamy (Listas) cada lista tiene su "m3u URL", del tipo
# http://IP:3138/s/<lista>/l/<codigo>/l.m3u8, una por cada IP del deco. El bot
# corre en el propio deco, asi que siempre la pide a 127.0.0.1 (las IPs de la
# web pueden no ser alcanzables) con el mismo puerto y ruta; ghostreamy
# devuelve entonces las URLs de los canales tambien con 127.0.0.1.

# Imprime la URL con el host cambiado por 127.0.0.1, o nada si no es una URL.
url_lista_local() {
	[[ "$1" =~ ^(https?)://([^/@]*@)?([^/:]+|\[[^]]*\])(:[0-9]+)?(/.+)$ ]] || return 1
	printf '%s://127.0.0.1%s%s\n' "${BASH_REMATCH[1]}" "${BASH_REMATCH[4]}" "${BASH_REMATCH[5]}"
}

# Para el log y la pantalla: solo esquema, host y puerto (la ruta lleva el
# codigo de acceso de ghostreamy).
url_lista_segura() {
	printf '%s\n' "$1" | sed -E "s#^(https?://[^/]+)/.*#\\1/... $(t '(ruta oculta)' '(path hidden)')#"
}

# bajar_lista URL FICHERO: descarga la lista en FICHERO y comprueba que sea una
# lista m3u con canales. Si falla, borra FICHERO, deja el motivo en LISTA_ERROR
# (pensado para la persona: dice que pasa y, si se sabe, por que) y devuelve 1.
# ghostreamy contesta 401 si la clave del usuario que va en la URL no vale, y
# 200 con una lista sin canales si la lista no existe (o esta vacia).
bajar_lista() {
	local url="$1" tmp="$2" codigo error n_inf n_url puerto
	LISTA_ERROR=""
	rm -f "$tmp"
	codigo=$(curl -sS --max-time 30 -o "$tmp" -w '%{http_code}' "$url" 2>"$tmp.err")
	error=$(head -n 1 "$tmp.err" 2>/dev/null)
	rm -f "$tmp.err"
	puerto=$(printf '%s' "$url" | sed -nE 's#^https?://[^/]*:([0-9]+)/.*#\1#p')
	# LISTA_FALLO: red (no responde), enlace (el enlace ya no vale: hay que
	# copiarlo otra vez), http (otro error) o formato (no es una lista m3u).
	case "$codigo" in
		200) LISTA_FALLO="" ;;
		""|000) LISTA_FALLO="red" ;;
		401|403|404) LISTA_FALLO="enlace" ;;
		*) LISTA_FALLO="http" ;;
	esac
	case "$codigo" in
		200) ;;
		""|000)
			LISTA_ERROR=$(t "ghostreamy no responde${puerto:+ en el puerto $puerto} (¿está en marcha?)${error:+: $error}" \
				"ghostreamy does not answer${puerto:+ on port $puerto} (is it running?)${error:+: $error}") ;;
		401|403)
			LISTA_ERROR=$(t "ghostreamy rechaza el enlace de la lista (HTTP $codigo): la clave de usuario que lleva ya no vale (¿has cambiado o borrado el usuario de ghostreamy, o su contraseña?)" \
				"ghostreamy rejects the list link (HTTP $codigo): the user key it contains is no longer valid (have you changed or deleted the ghostreamy user, or its password?)") ;;
		404)
			LISTA_ERROR=$(t "ghostreamy no conoce esa dirección (HTTP 404): el enlace de la lista está mal copiado" \
				"ghostreamy does not know that address (HTTP 404): the list link is not copied correctly") ;;
		*)
			LISTA_ERROR=$(t "ghostreamy ha contestado con un error (HTTP $codigo)" "ghostreamy has answered with an error (HTTP $codigo)") ;;
	esac
	if [ -z "$LISTA_ERROR" ]; then
		n_inf=$(grep -c '^#EXTINF' "$tmp" 2>/dev/null)
		n_url=$(grep -cE '^https?://' "$tmp" 2>/dev/null)
		if ! head -n 5 "$tmp" 2>/dev/null | grep -q '#EXTM3U'; then
			LISTA_FALLO="formato"
			LISTA_ERROR=$(t "lo descargado no es una lista m3u" "what was downloaded is not an m3u list")
		elif [ "${n_inf:-0}" -eq 0 ] || [ "${n_url:-0}" -eq 0 ]; then
			LISTA_FALLO="enlace"
			LISTA_ERROR=$(t "la lista llega vacía: en ghostreamy esa lista ya no existe o no tiene canales (¿la has borrado, o has creado otra con otro enlace?)" \
				"the list arrives empty: in ghostreamy that list no longer exists or has no channels (have you deleted it, or created another one with another link?)")
		fi
	fi
	if [ -n "$LISTA_ERROR" ]; then
		rm -f "$tmp"
		return 1
	fi
	return 0
}

# descargar_lista URL FICHERO: baja la lista (bajar_lista) y, si vale, sustituye
# FICHERO (el anterior queda en FICHERO.anterior). Deja en LISTA_CANALES los
# canales distintos (por tvg-name) y en LISTA_ERROR el motivo si falla; en ese
# caso FICHERO no se toca.
descargar_lista() {
	local url="$1" destino="$2" tmp="$2.descarga"
	LISTA_CANALES=0
	bajar_lista "$url" "$tmp" || return 1
	LISTA_CANALES=$(grep -o 'tvg-name="[^"]*"' "$tmp" | sort -u | grep -c .)
	[ "$LISTA_CANALES" -gt 0 ] || LISTA_CANALES=$(grep -c '^#EXTINF' "$tmp")
	mkdir -p "$(dirname "$destino")"
	[ -f "$destino" ] && cp -p "$destino" "$destino.anterior"
	if ! mv "$tmp" "$destino"; then
		LISTA_ERROR=$(t "no se puede escribir $destino" "cannot write $destino")
		rm -f "$tmp"
		return 1
	fi
	return 0
}

# Quita tildes, eñes y los signos de apertura (¿ ¡) de un texto: los mensajes de
# la terminal van sin ellos. Solo se usa en la configuracion inicial.
sin_tildes() {
	python3 -c '
import sys, unicodedata
s = sys.stdin.read().replace("¿", "").replace("¡", "")
sys.stdout.write("".join(c for c in unicodedata.normalize("NFKD", s) if not unicodedata.combining(c)))' 2>/dev/null
}

# LISTAS: lo que se cuenta de una lista de canales a la persona. Lee una lista
# m3u (empieza por #EXTM3U) o un canales.tsv (nombre, URL, URL transcodificada,
# grupo). El grupo (group-title) es el nombre del bouquet de ghostreamy, y es lo
# que permite saber de un vistazo cual de las listas del usuario se ha bajado.
#   listas_info FICHERO           "N<TAB>grupos": canales y grupos ("Vk, Cine")
#   listas_cambios ANTES DESPUES  lineas para Telegram con lo que ha cambiado; la
#                                 primera es una marca: IGUAL, ORDEN (mismos
#                                 canales en otro orden), NUEVA (sin canales
#                                 comunes: otra lista), CAMBIOS (los numeros de
#                                 siempre siguen valiendo) o NUMEROS (cambian los
#                                 numeros de canal)
listas_py() {
	IDIOMA="$IDIOMA" python3 - "$@" 2>/dev/null <<-'PYEOF'
	import os, re, sys

	def T(es, en):
	    return en if os.environ.get("IDIOMA") == "en" else es

	def leer(ruta):
	    """[(nombre, grupo)] en orden, sin repetidos."""
	    try:
	        with open(ruta, encoding="utf-8", errors="replace") as f:
	            lineas = f.read().splitlines()
	    except OSError:
	        return None
	    vistos, canales = set(), []
	    if lineas and lineas[0].lstrip("﻿").startswith("#EXTM3U") or any(l.startswith("#EXTINF") for l in lineas[:5]):
	        for i, l in enumerate(lineas):
	            if not l.startswith("#EXTINF"):
	                continue
	            m = re.search(r'tvg-name="([^"]*)"', l)
	            url = lineas[i + 1].strip() if i + 1 < len(lineas) else ""
	            if not m or not url.startswith("http") or m.group(1) in vistos:
	                continue
	            g = re.search(r'group-title="([^"]*)"', l)
	            vistos.add(m.group(1))
	            canales.append((m.group(1), g.group(1) if g else ""))
	    else:
	        for l in lineas:
	            c = l.split("\t")
	            if c[0] and c[0] not in vistos:
	                vistos.add(c[0])
	                canales.append((c[0], c[3] if len(c) > 3 else ""))
	    return canales

	def grupos(canales):
	    g = []
	    for _, x in canales:
	        if x and x not in g:
	            g.append(x)
	    return g

	def nombres(lista, maximo=8):
	    if len(lista) <= maximo:
	        return ", ".join(lista)
	    return ", ".join(lista[:maximo]) + T(" y %d más", " and %d more") % (len(lista) - maximo)

	modo = sys.argv[1]
	if modo == "info":
	    c = leer(sys.argv[2]) or []
	    print("%d\t%s" % (len(c), ", ".join(grupos(c))))
	    sys.exit(0)

	antes, despues = leer(sys.argv[2]), leer(sys.argv[3])
	if antes is None or despues is None:
	    sys.exit(1)
	n_antes = [n for n, _ in antes]
	n_desp = [n for n, _ in despues]
	g_antes, g_desp = grupos(antes), grupos(despues)
	nuevos = [n for n in n_desp if n not in set(n_antes)]
	quitados = [n for n in n_antes if n not in set(n_desp)]

	if n_antes == n_desp:
	    print("IGUAL")
	    print(T("Sin cambios: son los mismos canales que ya tenía.", "No changes: they are the same channels I already had."))
	elif not nuevos and not quitados:
	    print("ORDEN")
	    print(T("Son los mismos canales, pero en otro orden: los números han cambiado (míralos con /lista).",
	            "They are the same channels, but in another order: the numbers have changed (see them with /list)."))
	elif n_antes and len(quitados) == len(n_antes):
	    print("NUEVA")
	    print(T("Es otra lista: no tiene ningún canal de la anterior%s." % (" (" + ", ".join(g_antes) + ")" if g_antes else ""),
	            "It is a different list: it has none of the channels of the previous one%s." % (" (" + ", ".join(g_antes) + ")" if g_antes else "")))
	else:
	    print("CAMBIOS" if n_desp[:len(n_antes)] == n_antes else "NUMEROS")
	    if nuevos:
	        print(T("Nuevos (%d): %s", "New (%d): %s") % (len(nuevos), nombres(nuevos)))
	    if quitados:
	        print(T("Quitados (%d): %s", "Removed (%d): %s") % (len(quitados), nombres(quitados)))
	    if n_desp[:len(n_antes)] != n_antes:
	        print(T("Los números de canal han cambiado: míralos con /lista.", "The channel numbers have changed: see them with /list."))
	if g_antes and g_desp and g_antes != g_desp and n_antes != n_desp:
	    print(T("Ojo: antes era la lista «%s» y ahora es «%s».", "Note: it was the list «%s» before and now it is «%s».")
	          % (", ".join(g_antes), ", ".join(g_desp)))
	PYEOF
}

# Cambia UNA clave de $CONF (cambiar_clave_conf CLAVE valor) y deja el resto
# del fichero tal cual: comentarios, orden y valores como GHOST_PORT_INT=auto
# (guardar_conf escribiria los valores ya calculados). Si la clave no esta, la
# anade al final. Atomico y con permisos 600. Lo usa el comando "idioma".
cambiar_clave_conf() {
	local clave="$1" valor="$2"
	[ -f "$CONF" ] || return 1
	(
		umask 077
		hecho=0
		while IFS= read -r linea || [ -n "$linea" ]; do
			l="${linea#"${linea%%[![:space:]]*}"}"
			case "$l" in
				\#*) ;;
				*=*)
					k="${l%%=*}"
					k="${k//[[:space:]]/}"
					if [ "$k" = "$clave" ]; then
						[ "$hecho" = 0 ] && printf '%s=%s\n' "$clave" "$valor"
						hecho=1
						continue
					fi
					;;
			esac
			printf '%s\n' "$linea"
		done < "$CONF" > "$CONF.tmp" || exit 1
		[ "$hecho" = 1 ] || printf '%s=%s\n' "$clave" "$valor" >> "$CONF.tmp" || exit 1
		chmod 600 "$CONF.tmp" && mv "$CONF.tmp" "$CONF"
	) || { rm -f "$CONF.tmp"; return 1; }
}

# Escribe $CONF con los valores actuales, de forma atomica y con permisos 600.
guardar_conf() {
	(
		umask 077
		{
			decir "# Configuracion de BOTikor (ver botikor.conf.ejemplo). Generado el $(date '+%d/%m/%Y %H:%M')." \
				"# BOTikor configuration (see botikor.conf.ejemplo). Created on $(date '+%Y-%m-%d %H:%M')."
			decir "# Formato CLAVE=valor, sin comillas. Contiene el token del bot: no compartir." \
				"# Format KEY=value, no quotes. It contains the bot token: do not share it."
			for clave in $CLAVES_CONF; do
				printf '%s=%s\n' "$clave" "${!clave}"
			done
		} > "$CONF.tmp" && chmod 600 "$CONF.tmp" && mv "$CONF.tmp" "$CONF"
	)
}

# read para la configuracion inicial: si se cierra la entrada (Ctrl+D) se
# cancela, en vez de repetir la pregunta sin fin.
leer_cancelado() {
	echo
	decir "Entrada cerrada: configuracion cancelada, no se ha guardado nada." \
		"Input closed: setup cancelled, nothing has been saved."
	exit 1
}
leer() { read -r "$@" || leer_cancelado; }

# Pregunta con valor por defecto: preguntar VARIABLE "texto" "defecto"
preguntar() {
	local respuesta
	if [ -n "$3" ]; then
		leer -p "$2 [$3]: " respuesta
	else
		leer -p "$2: " respuesta
	fi
	printf -v "$1" '%s' "${respuesta:-$3}"
}

# CONFIGURACION INICIAL (interactiva, solo con terminal). Valida el token con
# getMe, averigua el ID pidiendo a la persona que escriba al bot (getUpdates),
# prueba OpenWebIF y la lista de canales, y guarda $CONF. Devuelve 1 si se
# cancela. Corre ANTES de redirigir la salida al log: lo que imprime lo ve
# la persona en la terminal.
configuracion_inicial() {
	local api nombre_bot respuesta datos ultimo intentos chat nombre tipo
	local codigo detectado n_canales tok url url_local defecto grupos_lista

	echo
	echo "=============================================="
	echo " BOTikor v$VERSION"
	echo "=============================================="

	# 0. Idioma. Es lo primero, para que todo lo demas salga ya en el elegido.
	# Por defecto, el que ya hubiera (espanol si es una instalacion nueva).
	echo "Idioma / Language:"
	echo "    1) Espanol"
	echo "    2) English"
	if en_ingles; then defecto=2; else defecto=1; fi
	while :; do
		leer -p "Elige / Choose [$defecto]: " respuesta
		case "${respuesta:-$defecto}" in
			1|es|ES|Es) IDIOMA="es"; break ;;
			2|en|EN|En) IDIOMA="en"; break ;;
			*) echo "    Escribe 1 o 2 / Type 1 or 2" ;;
		esac
	done

	echo
	decir "CONFIGURACION" "SETUP"
	decir "Se guardara en $(pwd)/$CONF (solo lo puede leer root)." \
		"It will be saved in $(pwd)/$CONF (only root can read it)."
	decir "Pulsa Intro para aceptar el valor entre corchetes. Ctrl+C cancela." \
		"Press Enter to accept the value in brackets. Ctrl+C cancels."

	# Otro botikor en marcha se "comeria" los mensajes de Telegram.
	if otro_botikor; then
		echo
		decir "Hay otro BOTikor en marcha (PID $OTRO_PID). Paralo antes de configurar" \
			"Another BOTikor is running (PID $OTRO_PID). Stop it before setting up"
		decir "(por ejemplo: /etc/init.d/botikor stop) y vuelve a lanzar este comando." \
			"(for example: /etc/init.d/botikor stop) and run this command again."
		return 1
	fi

	# 1. Token
	echo
	decir "1/5 TOKEN DEL BOT" "1/5 BOT TOKEN"
	decir "    Te lo da @BotFather en Telegram al crear el bot (/newbot)." \
		"    @BotFather gives it to you in Telegram when you create the bot (/newbot)."
	while :; do
		if [ -n "$TOKEN" ]; then
			leer -s -p "$(t "    Token (no se ve al escribirlo) [Intro = mantener el actual, ${TOKEN%%:*}:...]: " \
				"    Token (hidden while you type) [Enter = keep the current one, ${TOKEN%%:*}:...]: ")" tok
			echo
			tok="${tok:-$TOKEN}"
		else
			leer -s -p "$(t "    Token (no se ve al escribirlo; pegalo y pulsa Intro): " \
				"    Token (hidden while you type; paste it and press Enter): ")" tok
			echo
		fi
		tok="${tok//[[:space:]]/}"
		if ! token_valido "$tok"; then
			decir "    Eso no parece un token (es algo como 123456789:ABCdef...). Prueba otra vez." \
				"    That does not look like a token (it is something like 123456789:ABCdef...). Try again."
			continue
		fi
		api="https://api.telegram.org/bot$tok"
		nombre_bot=$(curl -s --max-time 15 "$api/getMe" | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
    print(d["result"]["username"] if d.get("ok") else "")
except Exception:
    pass' 2>/dev/null)
		if [ -n "$nombre_bot" ]; then
			decir "    Correcto: el bot es @$nombre_bot" "    OK: the bot is @$nombre_bot"
			TOKEN="$tok"
			break
		fi
		decir "    Telegram no acepta ese token (o no hay conexion a Internet). Prueba otra vez." \
			"    Telegram does not accept that token (or there is no Internet connection). Try again."
	done

	# 2. ID del chat
	echo
	decir "2/5 TU CHAT" "2/5 YOUR CHAT"
	decir "    El bot solo obedecera a un chat. Para saber cual es el tuyo:" \
		"    The bot will only obey one chat. To find out which one is yours:"
	decir "    abre Telegram y escribe cualquier cosa a @$nombre_bot (por ejemplo: hola)." \
		"    open Telegram and send anything to @$nombre_bot (for example: hello)."
	if [ -n "$ID" ]; then
		decir "    (Ahora mismo el autorizado es el $ID. Escribe 'mantener' para no cambiarlo.)" \
			"    (The authorized one right now is $ID. Type 'keep' to leave it as it is.)"
	fi
	decir "    Espero hasta 2 minutos. Si prefieres escribir el ID a mano, pulsa Intro." \
		"    I will wait up to 2 minutes. If you prefer to type the ID yourself, press Enter."

	# Se descarta lo que hubiera pendiente: solo cuenta un mensaje nuevo.
	ultimo=$(curl -s --max-time 15 "$api/getUpdates?offset=-1" | python3 -c '
import json, sys
try:
    r = json.load(sys.stdin).get("result", [])
    print(r[-1]["update_id"] if r else 0)
except Exception:
    print(0)' 2>/dev/null)
	ultimo=${ultimo:-0}

	chat=""
	intentos=0
	while [ -z "$chat" ] && [ $intentos -lt 6 ]; do
		intentos=$((intentos + 1))
		# read -t: si la persona pulsa Intro (o escribe algo) se deja de esperar.
		read -r -t 1 respuesta
		rc_read=$?
		if [ $rc_read -eq 0 ]; then
			case "$respuesta" in
				mantener|keep) [ -n "$ID" ] && chat="$ID" ;;
			esac
			break
		elif [ $rc_read -le 128 ]; then
			leer_cancelado
		fi
		datos=$(curl -s --max-time 25 "$api/getUpdates?offset=$((ultimo + 1))&timeout=19" | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(0)
if not d.get("ok"):
    print("ERROR\t%s" % d.get("description", ""))
    sys.exit(0)
for u in d.get("result", []):
    m = u.get("message") or u.get("edited_message")
    if not m:
        continue
    c = m.get("chat", {})
    nombre = c.get("title") or " ".join(x for x in (c.get("first_name"), c.get("last_name")) if x) or ""
    if c.get("username"):
        nombre += " (@%s)" % c["username"]
    print("%s\t%s\t%s\t%s" % (u["update_id"], c.get("id", ""), c.get("type", ""), nombre.replace("\t", " ")))
    break' 2>/dev/null)
		case "$datos" in
			ERROR*)
				decir "    Telegram dice: ${datos#ERROR?}" "    Telegram says: ${datos#ERROR?}"
				decir "    (Si el bot tiene un webhook o hay otro programa usando este token, no puedo leer los mensajes.)" \
					"    (If the bot has a webhook or another program is using this token, I cannot read the messages.)"
				break
				;;
			?*)
				IFS=$'\t' read -r ultimo chat tipo nombre <<< "$datos"
				decir "    Mensaje recibido de: $nombre (chat $chat, tipo $tipo)" \
					"    Message received from: $nombre (chat $chat, type $tipo)"
				leer -p "$(t "    Es tu chat? (s/n) [s]: " "    Is this your chat? (y/n) [y]: ")" respuesta
				es_si "${respuesta:-s}" || chat=""
				;;
		esac
	done

	while ! id_valido "$chat"; do
		preguntar chat "$(t "    ID del chat (un numero; te lo da tambien @userinfobot)" \
			"    Chat ID (a number; @userinfobot also tells you)")" "$ID"
	done
	ID="$chat"
	# El mensaje de prueba ya esta leido: que el bot no lo conteste al arrancar.
	[ "${ultimo:-0}" -gt 0 ] && echo "$((ultimo + 1))" > offset

	# 3. OpenWebIF
	echo
	decir "3/5 OPENWEBIF (la web del deco; el bot la usa para encender, apagar y ver streams)" \
		"3/5 OPENWEBIF (the box's web interface; the bot uses it to power on, power off and see streams)"
	while :; do
		preguntar WEBIF "$(t "    Direccion" "    Address")" "$WEBIF"
		WEBIF_AUTH=()
		[ -n "$WEBIF_USUARIO" ] && WEBIF_AUTH=(-u "$WEBIF_USUARIO:$WEBIF_CLAVE")
		codigo=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "${WEBIF_AUTH[@]}" "$WEBIF/api/statusinfo")
		case "$codigo" in
			200)
				decir "    Correcto: OpenWebIF responde." "    OK: OpenWebIF answers."
				break
				;;
			401)
				decir "    OpenWebIF pide usuario y contrasena." "    OpenWebIF asks for a user name and password."
				preguntar WEBIF_USUARIO "$(t "    Usuario" "    User")" "${WEBIF_USUARIO:-root}"
				leer -s -p "$(t "    Contrasena (no se ve al escribir): " "    Password (hidden while you type): ")" WEBIF_CLAVE
				echo
				;;
			*)
				decir "    No hay respuesta de OpenWebIF en $WEBIF (codigo ${codigo:-ninguno})." \
					"    No answer from OpenWebIF at $WEBIF (code ${codigo:-none})."
				leer -p "$(t "    Guardar de todas formas? (s/n) [n]: " "    Save it anyway? (y/n) [n]: ")" respuesta
				es_si "$respuesta" && break
				;;
		esac
	done

	# 4. Lista de canales
	echo
	decir "4/5 LISTA DE CANALES DE GHOSTREAMY" "4/5 GHOSTREAMY CHANNEL LIST"
	if en_ingles; then
		echo "    In the ghostreamy web page go to Lists and, on the list you want to use,"
		echo "    press the \"m3u URL\" button: copy that address and paste it here (any"
		echo "    of the IPs will do). With it the bot downloads the list by itself, now and"
		echo "    every time you send it /update_channels. That address contains your"
		echo "    ghostreamy code: do not share it."
		echo "    If you prefer to copy the lista.m3u8 file to the box yourself, press Enter."
	else
		echo "    En la web de ghostreamy entra en Listas y, en la lista que quieras usar,"
		echo "    pulsa el boton \"m3u URL\": copia esa direccion y pegala aqui (da igual"
		echo "    cual de las IPs). Con ella el bot descarga la lista el solo, ahora y cada"
		echo "    vez que le envies /actualizar_canales. Esa direccion lleva tu codigo de"
		echo "    ghostreamy: no la compartas."
		echo "    Si prefieres copiar tu el fichero lista.m3u8 al deco, pulsa Intro."
	fi
	while :; do
		if [ -n "$GHOSTLIST_URL" ]; then
			leer -p "$(t "    Direccion m3u [Intro = mantener la actual; 'ninguna' = usar fichero]: " \
				"    m3u address [Enter = keep the current one; 'none' = use a file]: ")" url
			url="${url:-$GHOSTLIST_URL}"
		else
			leer -p "$(t "    Direccion m3u: " "    m3u address: ")" url
		fi
		url="${url//[[:space:]]/}"
		case "$url" in
			ninguna|none) url="" ;;
		esac
		if [ -z "$url" ]; then
			GHOSTLIST_URL=""
			break
		fi
		if ! url_local=$(url_lista_local "$url"); then
			decir "    Eso no parece una direccion (empieza por http://). Prueba otra vez." \
				"    That does not look like an address (it starts with http://). Try again."
			continue
		fi
		if descargar_lista "$url_local" "$GHOSTLIST"; then
			IFS=$'\t' read -r _ grupos_lista <<< "$(listas_py info "$GHOSTLIST")"
			decir "    Correcto: lista descargada, $LISTA_CANALES canales${grupos_lista:+ (grupo $(printf '%s' "$grupos_lista" | sin_tildes))}." \
				"    OK: list downloaded, $LISTA_CANALES channels${grupos_lista:+ (group $grupos_lista)}."
			GHOSTLIST_URL="$url_local"
			break
		fi
		decir "    No funciona: $(printf '%s' "$LISTA_ERROR" | sin_tildes)." "    It does not work: $LISTA_ERROR."
		case "$url" in
			https:*) decir "    Prueba con la direccion que empieza por http:// (sin s)." \
				"    Try the address that starts with http:// (without the s)." ;;
			*) decir "    Esta ghostreamy en marcha? Has copiado la direccion m3u entera?" \
				"    Is ghostreamy running? Did you copy the whole m3u address?" ;;
		esac
	done
	if [ -z "$GHOSTLIST_URL" ]; then
		preguntar GHOSTLIST "$(t "    Ruta del fichero" "    File path")" "$GHOSTLIST"
		if [ -f "$GHOSTLIST" ]; then
			n_canales=$(grep -cE '^https?://' "$GHOSTLIST" 2>/dev/null)
			detectado=$(detectar_puerto_ghost "$GHOSTLIST")
			decir "    Encontrada: $n_canales URLs${detectado:+, puerto de ghostreamy $detectado}." \
				"    Found: $n_canales URLs${detectado:+, ghostreamy port $detectado}."
		else
			decir "    Todavia no existe. El bot arrancara sin canales: cuando la tengas," \
				"    It does not exist yet. The bot will start without channels: when you have it,"
			decir "    copiala ahi y envia /actualizar_canales al bot." \
				"    copy it there and send /update_channels to the bot."
		fi
	fi

	# 5. Puertos de ghostreamy
	echo
	decir "5/5 PUERTOS DE GHOSTREAMY" "5/5 GHOSTREAMY PORTS"
	decir "    Interno: donde escucha ghostreamy en el deco. 'auto' lo saca de la lista." \
		"    Internal: where ghostreamy listens on the box. 'auto' takes it from the list."
	preguntar GHOST_PORT_INT "$(t "    Puerto interno" "    Internal port")" "$GHOST_PORT_INT"
	while [ "$GHOST_PORT_INT" != "auto" ] && ! es_puerto "$GHOST_PORT_INT"; do
		preguntar GHOST_PORT_INT "$(t "    Tiene que ser un numero de 1 a 65535, o auto" \
			"    It must be a number from 1 to 65535, or auto")" "auto"
	done
	decir "    Externo: el que tu router abre hacia Internet y lleva al interno." \
		"    External: the one your router opens to the Internet and forwards to the internal one."
	decir "    Solo lo usa /canal X para darte la URL de fuera de casa. Intro: el mismo que el interno." \
		"    Only /channel X uses it, to give you the URL for outside home. Enter: same as the internal one."
	preguntar GHOST_PORT_EXT "$(t "    Puerto externo" "    External port")" "$GHOST_PORT_EXT"
	while [ -n "$GHOST_PORT_EXT" ] && ! es_puerto "$GHOST_PORT_EXT"; do
		preguntar GHOST_PORT_EXT "$(t "    Tiene que ser un numero de 1 a 65535 (o Intro)" \
			"    It must be a number from 1 to 65535 (or Enter)")" ""
	done

	# Carpeta de grabaciones: solo se pregunta si la de siempre no existe.
	if [ ! -d "$GRABACIONES" ]; then
		echo
		decir "    GRABACIONES: el bot avisa cuando el deco empieza a grabar algo, mirando" \
			"    RECORDINGS: the bot tells you when the box starts recording something, by watching"
		decir "    la carpeta donde graba. $GRABACIONES no existe en este deco." \
			"    the folder it records to. $GRABACIONES does not exist on this box."
		preguntar GRABACIONES "$(t "    Carpeta de grabaciones" "    Recordings folder")" "$GRABACIONES"
		[ -d "$GRABACIONES" ] || decir "    Tampoco existe ahora: se guarda igual (por si es un disco que aun no esta montado)." \
			"    It does not exist either: it is saved anyway (in case it is a disk that is not mounted yet)."
	fi

	if ! guardar_conf; then
		echo
		decir "No he podido escribir $(pwd)/$CONF." "I could not write $(pwd)/$CONF."
		return 1
	fi

	echo
	decir "Guardado en $(pwd)/$CONF:" "Saved in $(pwd)/$CONF:"
	decir "    idioma espanol | bot @$nombre_bot | chat $ID | OpenWebIF $WEBIF${WEBIF_USUARIO:+ (usuario $WEBIF_USUARIO)}" \
		"    language English | bot @$nombre_bot | chat $ID | OpenWebIF $WEBIF${WEBIF_USUARIO:+ (user $WEBIF_USUARIO)}"
	decir "    lista $GHOSTLIST${GHOSTLIST_URL:+ (se descarga de ghostreamy)} | puertos ghostreamy ${GHOST_PORT_INT}->${GHOST_PORT_EXT:-(el mismo)}" \
		"    list $GHOSTLIST${GHOSTLIST_URL:+ (downloaded from ghostreamy)} | ghostreamy ports ${GHOST_PORT_INT}->${GHOST_PORT_EXT:-(the same)}"
	decir "    grabaciones en $GRABACIONES" "    recordings in $GRABACIONES"
	return 0
}

conf_completa() { token_valido "$TOKEN" && id_valido "$ID"; }

# ============================================================

# INSTALACION: arranque automatico con el deco
#
# Al terminar la configuracion inicial (o con "botikor.sh --instalar") se
# ofrece dejar el bot instalado:
#   1. copia este script a $DESTINO_SCRIPT, si no se esta ejecutando ya desde
#      ahi (la version que hubiera queda en .anterior);
#   2. crea $INIT_BOTIKOR, que arranca y para el bot con start-stop-daemon y
#      un fichero de PID, y lo activa en el arranque con update-rc.d (o, si
#      no existe, con los enlaces de /etc/rc?.d a mano);
#   3. arranca el bot en segundo plano.
# Si $INIT_BOTIKOR ya existe y no lo ha creado BOTikor, no se toca. Para
# quitarlo: "$INIT_BOTIKOR stop", "update-rc.d -f botikor remove" y borrar
# $INIT_BOTIKOR.

# ============================================================

DESTINO_SCRIPT="/usr/script/botikor.sh"
INIT_BOTIKOR="/etc/init.d/botikor"

# Texto de $INIT_BOTIKOR. Para parar no se usa --retry de start-stop-daemon (el de
# busybox no lo anuncia en su ayuda, aunque lo acepta): la espera se hace a mano.
# Sus mensajes salen en el IDIOMA de la configuracion (se vuelve a crear al
# instalar, asi que cambiar de idioma y repetir --instalar lo cambia tambien).
script_arranque() {
	local m_desc m_ya m_iniciando m_deteniendo m_en_marcha m_parado m_uso
	m_desc=$(t "BOTikor, bot de Telegram para el deco" "BOTikor, Telegram bot for the box")
	m_ya=$(t "BOTikor ya esta en marcha" "BOTikor is already running")
	m_iniciando=$(t "Iniciando BOTikor..." "Starting BOTikor...")
	m_deteniendo=$(t "Deteniendo BOTikor..." "Stopping BOTikor...")
	m_en_marcha=$(t "BOTikor en marcha" "BOTikor running")
	m_parado=$(t "BOTikor no esta en marcha" "BOTikor is not running")
	m_uso=$(t "Uso" "Usage")
	cat <<-EOF
	#!/bin/sh
	### BEGIN INIT INFO
	# Provides:          botikor
	# Required-Start:    \$network \$remote_fs
	# Required-Stop:
	# Default-Start:     2 3 4 5
	# Default-Stop:      0 1 6
	# Short-Description: $m_desc
	### END INIT INFO
	# Creado por BOTikor / Created by BOTikor (botikor.sh --instalar lo vuelve a crear / recreates it).

	SCRIPT="$DESTINO_SCRIPT"
	PIDFILE="/var/run/botikor.pid"

	en_marcha() {
	    [ -f "\$PIDFILE" ] && kill -0 "\$(cat "\$PIDFILE")" 2>/dev/null
	}

	case "\$1" in
	    start)
	        if en_marcha; then
	            echo "$m_ya (PID \$(cat "\$PIDFILE"))"
	            exit 0
	        fi
	        echo "$m_iniciando"
	        start-stop-daemon -S -b -m -p "\$PIDFILE" -x "\$SCRIPT"
	        ;;
	    stop)
	        echo "$m_deteniendo"
	        if en_marcha; then
	            kill "\$(cat "\$PIDFILE")"
	            for i in 1 2 3 4 5 6 7 8 9 10; do
	                en_marcha || break
	                sleep 1
	            done
	            en_marcha && kill -9 "\$(cat "\$PIDFILE")" 2>/dev/null
	        fi
	        rm -f "\$PIDFILE"
	        ;;
	    restart)
	        "\$0" stop
	        sleep 1
	        "\$0" start
	        ;;
	    status)
	        if en_marcha; then
	            echo "$m_en_marcha (PID \$(cat "\$PIDFILE"))"
	        else
	            echo "$m_parado"
	            exit 3
	        fi
	        ;;
	    *)
	        echo "$m_uso: \$0 {start|stop|restart|status}"
	        exit 1
	        ;;
	esac
	exit 0
	EOF
}

# Pregunta y hace la instalacion. Devuelve 0 si queda instalado.
instalar_arranque() {
	local respuesta

	echo
	decir "INSTALACION" "INSTALLATION"
	decir "    Para que BOTikor arranque solo cada vez que se enciende el deco:" \
		"    So that BOTikor starts by itself every time the box is switched on:"
	[ "$SCRIPT_PATH" != "$DESTINO_SCRIPT" ] && decir "      - se copia a $DESTINO_SCRIPT" "      - it is copied to $DESTINO_SCRIPT"
	decir "      - se crea $INIT_BOTIKOR y se activa en el arranque del deco" \
		"      - $INIT_BOTIKOR is created and enabled at the box's startup"
	decir "      - se pone en marcha ahora, en segundo plano" "      - it starts now, in the background"

	# La marca "Creado por BOTikor" la llevan los init.d de cualquier version;
	# no se traduce (es la forma de reconocerlos).
	if [ -e "$INIT_BOTIKOR" ] && ! grep -q 'Creado por BOTikor' "$INIT_BOTIKOR" 2>/dev/null; then
		decir "    Ya existe $INIT_BOTIKOR y no lo ha creado BOTikor: no lo toco." \
			"    $INIT_BOTIKOR already exists and was not created by BOTikor: I leave it alone."
		decir "    El bot arranca ahora en esta terminal (Ctrl+C lo para)." \
			"    The bot starts now in this terminal (Ctrl+C stops it)."
		return 1
	fi

	leer -p "$(t "    Instalo? (s/n) [s]: " "    Install it? (y/n) [y]: ")" respuesta
	if ! es_si "${respuesta:-s}"; then
		decir "    Sin instalar. El bot arranca ahora en esta terminal (Ctrl+C lo para)." \
			"    Not installed. The bot starts now in this terminal (Ctrl+C stops it)."
		decir "    Para instalarlo mas tarde: $SCRIPT_PATH --instalar" \
			"    To install it later: $SCRIPT_PATH --install"
		return 1
	fi

	# 1. El script, en su sitio (copia y mv: nunca queda a medio escribir).
	if [ "$SCRIPT_PATH" != "$DESTINO_SCRIPT" ]; then
		mkdir -p "$(dirname "$DESTINO_SCRIPT")"
		[ -f "$DESTINO_SCRIPT" ] && cp -p "$DESTINO_SCRIPT" "$DESTINO_SCRIPT.anterior"
		if ! cp "$SCRIPT_PATH" "$DESTINO_SCRIPT.nuevo" || ! chmod 755 "$DESTINO_SCRIPT.nuevo" || ! mv "$DESTINO_SCRIPT.nuevo" "$DESTINO_SCRIPT"; then
			rm -f "$DESTINO_SCRIPT.nuevo"
			decir "    No he podido copiar el script a $DESTINO_SCRIPT." "    I could not copy the script to $DESTINO_SCRIPT."
			return 1
		fi
		decir "    Copiado a $DESTINO_SCRIPT" "    Copied to $DESTINO_SCRIPT"
	fi

	# 2. El arranque automatico.
	if ! script_arranque > "$INIT_BOTIKOR.nuevo" || ! chmod 755 "$INIT_BOTIKOR.nuevo" || ! mv "$INIT_BOTIKOR.nuevo" "$INIT_BOTIKOR"; then
		rm -f "$INIT_BOTIKOR.nuevo"
		decir "    No he podido crear $INIT_BOTIKOR." "    I could not create $INIT_BOTIKOR."
		return 1
	fi

	if command -v update-rc.d >/dev/null 2>&1; then
		update-rc.d botikor defaults 90 10 >/dev/null 2>&1
	fi
	# Sin update-rc.d (o si no ha dejado los enlaces), a mano.
	if ! ls /etc/rc3.d/S*botikor >/dev/null 2>&1; then
		for n in 2 3 4 5; do [ -d "/etc/rc$n.d" ] && ln -sf ../init.d/botikor "/etc/rc$n.d/S90botikor"; done
		for n in 0 1 6; do [ -d "/etc/rc$n.d" ] && ln -sf ../init.d/botikor "/etc/rc$n.d/K10botikor"; done
	fi

	if ls /etc/rc3.d/S*botikor >/dev/null 2>&1; then
		decir "    Creado $INIT_BOTIKOR y activado en el arranque." "    Created $INIT_BOTIKOR and enabled at startup."
	else
		decir "    Creado $INIT_BOTIKOR, pero no he podido activarlo en el arranque" \
			"    Created $INIT_BOTIKOR, but I could not enable it at startup"
		decir "    (no hay /etc/rc3.d). Tendras que hacerlo a mano." \
			"    (there is no /etc/rc3.d). You will have to do it by hand."
	fi
	return 0
}

# Arranca el bot ya instalado, en segundo plano, y explica como manejarlo.
iniciar_instalado() {
	echo
	BOTIKOR_PADRE=$$ "$INIT_BOTIKOR" start
	sleep 2
	"$INIT_BOTIKOR" status
	echo
	if en_ingles; then
		echo "Done. You can close this terminal now: the bot keeps running and"
		echo "will start by itself every time the box is switched on. It has sent"
		echo "you a Telegram message; try sending it /list."
		echo "    Stop / start / restart:   $INIT_BOTIKOR stop | start | restart"
		echo "    Change the settings:      $INIT_BOTIKOR stop; $DESTINO_SCRIPT --setup"
		echo "    Log:                      $(pwd)/$log"
	else
		echo "Listo. Ya puedes cerrar esta terminal: el bot sigue en marcha y"
		echo "arrancara solo cada vez que se encienda el deco. Te ha escrito por"
		echo "Telegram; prueba a enviarle /lista."
		echo "    Parar / arrancar / reiniciar:  $INIT_BOTIKOR stop | start | restart"
		echo "    Cambiar la configuracion:      $INIT_BOTIKOR stop; $DESTINO_SCRIPT --configurar"
		echo "    Log:                           $(pwd)/$log"
	fi
	echo
}

# otro_botikor: si hay otro bot en marcha deja su PID en OTRO_PID. Cuenta
# "sh .../botikor.sh" sin opciones (el bot en marcha; no un editor con el
# fichero abierto, ni un --configurar). Se descartan este proceso ($$ y, si se
# llama desde un subshell, $BASHPID) y el que lanza el servicio al acabar la
# instalacion (BOTIKOR_PADRE, ver iniciar_instalado), que aun no ha terminado.
# El $( ) del for es un hijo con la misma linea de orden, pero cuando se revisa
# la lista ya ha terminado: por eso solo cuentan los PID que siguen vivos.
otro_botikor() {
	local p
	OTRO_PID=""
	for p in $(pgrep -f 'sh ([^ ]*/)?botikor\.sh$' 2>/dev/null); do
		case "$p" in "$$"|"$BASHPID"|"${BOTIKOR_PADRE:-x}") continue ;; esac
		if kill -0 "$p" 2>/dev/null; then
			OTRO_PID=$p
			return 0
		fi
	done
	return 1
}

leer_conf

# Opciones: --configurar (--setup) y --instalar (--install), en los dos idiomas.
case "$1" in
	--instalar|--install)
		if [ ! -t 0 ]; then
			decir "--instalar hace preguntas: lanzalo desde una terminal." \
				"--install asks questions: run it from a terminal."
			exit 1
		fi
		if ! conf_completa; then
			decir "Antes de instalar hay que configurar el bot: lanza $SCRIPT_PATH sin opciones." \
				"The bot has to be set up before installing it: run $SCRIPT_PATH without options."
			exit 1
		fi
		instalar_arranque && iniciar_instalado
		exit $?
		;;
	*)
		if [ "$1" = "--configurar" ] || [ "$1" = "--setup" ] || ! conf_completa; then
			if [ -t 0 ]; then
				configuracion_inicial || exit 1
				leer_conf
				if instalar_arranque; then
					iniciar_instalado
					exit 0
				fi
			fi
		fi
		;;
esac

# ============================================================

# RECORTE DEL LOG
#
# El log crece sin parar, asi que en cada arranque se dejan solo los
# registros de los MAX_ARRANQUES ultimos arranques (contando el que
# empieza ahora). Cada arranque se identifica por su cabecera
# "BOTIKOR vX.Y.Z ..." + "Started on ...", asi que basta con contar
# esas marcas y tirar todo lo anterior a la que toque.
#
# Se hace ANTES del `exec >> "$log"` para no pelearse con el propio
# descriptor de escritura del script.

# ============================================================

MAX_ARRANQUES=3

# Cuenta marcas de arranque en el fichero pasado como $1. Se considera
# marca la linea del banner "BOTIKOR v..." y, si algun arranque no la
# tuviera, su "Started on ..." (el flag banner evita contar dos veces
# el mismo arranque).
contar_arranques() {
	awk '
		{
			if ($0 ~ /^BOTIKOR v/) { n++; banner = 1 }
			else if ($0 ~ /^Started on /) { if (!banner) n++; banner = 0 }
			else { banner = 0 }
		}
		END { print n + 0 }
	' "$1" 2>/dev/null
}

# Deja en RECORTE_INFO un resumen de lo que ha hecho, para poder
# registrarlo en cuanto el log este redirigido (unas lineas mas abajo).
recortar_log() {
	if [ ! -f "$log" ]; then
		RECORTE_INFO=$(t "no habia log previo, se crea uno nuevo" "there was no previous log, a new one is created")
		return 0
	fi

	total=$(contar_arranques "$log")
	total=${total:-0}

	# Se deja hueco para el arranque actual, que todavia no esta escrito.
	conservar=$((MAX_ARRANQUES - 1))

	if [ "$total" -le "$conservar" ]; then
		RECORTE_INFO=$(t "log con $total arranque(s) previo(s), no hace falta recortar (maximo $MAX_ARRANQUES)" \
			"log with $total previous start(s), no need to trim (maximum $MAX_ARRANQUES)")
		return 0
	fi

	saltar=$((total - conservar))

	if awk -v saltar="$saltar" '
		{
			if ($0 ~ /^BOTIKOR v/) { n++; banner = 1 }
			else if ($0 ~ /^Started on /) { if (!banner) n++; banner = 0 }
			else { banner = 0 }
			if (n > saltar) print
		}
	' "$log" > "$log.tmp" 2>/dev/null && mv "$log.tmp" "$log"
	then
		RECORTE_INFO=$(t "log recortado: habia $total arranques previos, se han tirado $saltar y se conservan los $conservar mas recientes" \
			"log trimmed: there were $total previous starts, $saltar have been dropped and the $conservar most recent ones are kept")
	else
		rm -f "$log.tmp"
		RECORTE_INFO=$(t "ATENCION: ha fallado el recorte del log, se deja tal cual estaba" \
			"WARNING: trimming the log has failed, it is left as it was")
	fi
}

# DOS BOTS A LA VEZ: con el mismo token se repartirian los mensajes (y Telegram
# contesta 409 a uno de los dos). Si ya hay otro en marcha, este no arranca. Va
# antes de recortar el log, que es del otro. Los relanzamientos con exec
# (reiniciar_bot, actualizar, idioma) conservan el PID y no cuentan.
if otro_botikor; then
	decir "Ya hay un BOTikor en marcha (PID $OTRO_PID): no arranco otro, porque los dos leerian los mensajes del mismo bot." \
		"A BOTikor is already running (PID $OTRO_PID): I am not starting another one, because both would read the messages of the same bot."
	if [ -t 0 ]; then
		decir "Para verlo en primer plano, paralo antes: /etc/init.d/botikor stop" \
			"To run it in the foreground, stop it first: /etc/init.d/botikor stop"
	fi
	printf '[%s] %s\n' "$(date '+%d/%m %H:%M:%S')" "$(t "Arranque cancelado: ya hay un BOTikor en marcha (PID $OTRO_PID)" \
		"Start cancelled: a BOTikor is already running (PID $OTRO_PID)")" >> "$log"
	exit 1
fi

recortar_log

# A PARTIR DE AQUI toda la salida (stdout y stderr) del script va a $log.
# Consecuencias: un echo suelto acaba en el log SIN hora (por eso se usa
# registrar) y la persona no lo ve (para hablarle se usa telegram).
exec >> "$log" 2>&1

if test -s "$log"; then
printf "\n\n\n\n\n"
fi

fecha=$(date +%a--%d/%m--%H:%M)

# Cabecera de cada arranque. recortar_log() y contar_arranques() (mas arriba)
# cuentan los arranques buscando lineas que empiezan por "BOTIKOR v" y por
# "Started on ": si se cambia el texto de estas dos lineas hay que cambiar
# tambien esos awk, o el recorte del log dejara de funcionar. Por eso estas dos
# lineas son iguales en los dos idiomas.
printf "\nBOTIKOR v%s (version ghostreamy) by VkThor\n" "$VERSION"
echo "Started on $fecha"

# ============================================================

# REGISTRO EN EL LOG
#
# Todo lo que el script escribe por stdout/stderr acaba en $log (por el
# exec de arriba), asi que registrar() solo antepone la hora para que el
# log se pueda leer de un vistazo y se sepa CUANDO paso cada cosa.
#
# Norma: por aqui NUNCA pasa el TOKEN. Los mensajes de Telegram se
# registran recortados a una linea, para no llenar el log con la lista
# de canales entera.
#
# registrar "texto en espanol" "text in English": se escribe el del IDIOMA.

# ============================================================

registrar() {
	local texto="$1"
	en_ingles && [ $# -ge 2 ] && texto="$2"
	printf '[%s] %s\n' "$(date '+%d/%m %H:%M:%S')" "$texto"
}

# Recorta un texto a una sola linea de como mucho 200 caracteres, para
# que las respuestas de curl no revienten el log.
resumir() {
	printf '%s' "$1" | tr '\n\t' '  ' | cut -c1-200
}

registrar "Arranque de BOTikor v$VERSION | PID $$ | script $SCRIPT_PATH | directorio $(pwd) | idioma $IDIOMA" \
	"BOTikor v$VERSION starting | PID $$ | script $SCRIPT_PATH | directory $(pwd) | language $IDIOMA"
registrar "Recorte del log: $RECORTE_INFO" "Log trimming: $RECORTE_INFO"

# GRABACIONES: ESTADO INICIAL
# listagrabaciones guarda los nombres de las grabaciones (*.ts) que ya existian
# al arrancar, mas las que se vayan anunciando: asi solo se avisa de las nuevas.
# Se rehace en cada arranque. Los nombres son los de nombre_grabacion: Enigma2
# llama a los ficheros "AAAAMMDD HHMM - Canal - Titulo.ts" (algunas imagenes,
# con _ en vez de espacios); se quita la carpeta, la fecha, la extension y los _.

# Nombre de una grabacion para mostrar: "Canal - Titulo".
nombre_grabacion() {
	local n="${1##*/}"
	n="${n%.ts}"
	printf '%s\n' "$n" | sed -E 's/^[0-9]{8}[ _][0-9]{4}[ _]-[ _]//; s/_/ /g; s/  +/ /g'
}

# Ruta del *.ts mas reciente de $GRABACIONES, o nada.
ultima_grabacion() {
	ls -t "$GRABACIONES"/*.ts 2>/dev/null | head -n 1
}

rm -f listagrabaciones
for f in "$GRABACIONES"/*.ts; do
	[ -e "$f" ] && nombre_grabacion "$f"
done > listagrabaciones

lastfile=$(ultima_grabacion)
[ -n "$lastfile" ] && lastfile=$(nombre_grabacion "$lastfile")

registrar "Grabaciones existentes en $GRABACIONES: $(grep -c . listagrabaciones 2>/dev/null) | ultima conocida: ${lastfile:-(ninguna)}" \
	"Existing recordings in $GRABACIONES: $(grep -c . listagrabaciones 2>/dev/null) | last known: ${lastfile:-(none)}"

# OFFSET: id del siguiente mensaje de Telegram que se pide (getUpdates?offset=N).
# Telegram descarta lo anterior a N, asi que no hay que borrar nada. Se guarda
# en fichero para sobrevivir a los reinicios: sin el, al volver a arrancar se
# reprocesarian mensajes ya atendidos (por ejemplo, un "apagar" en bucle).
OFFSET_FILE="offset"

if [ -f "$OFFSET_FILE" ]; then
	OFFSET=$(cat "$OFFSET_FILE")
else
	OFFSET=0
fi
OFFSET=${OFFSET:-0}

registrar "Offset de Telegram al arrancar: $OFFSET (fichero ./$OFFSET_FILE)" \
	"Telegram offset at startup: $OFFSET (file ./$OFFSET_FILE)"

# ===================== CONFIGURACION EN USO =====================

# Los valores ya vienen de botikor.conf (ver "CONFIGURACION: botikor.conf" al
# principio del script). Aqui solo se validan, se completan y se calculan los
# derivados. Para cambiar algo se edita botikor.conf, no este bloque.

if [ -n "$CONF_AVISOS" ]; then
	registrar "ATENCION: en $CONF hay lineas que no se entienden y se ignoran:$CONF_AVISOS" \
		"WARNING: $CONF has lines that are not understood and are ignored:$CONF_AVISOS_EN"
fi

if ! conf_completa; then
	if [ -f "$CONF" ]; then
		registrar "ERROR: en $(pwd)/$CONF falta el TOKEN o el ID, o no son validos. Sin ellos el bot no puede funcionar. Para arreglarlo, lanza a mano desde una terminal: $SCRIPT_PATH --configurar" \
			"ERROR: in $(pwd)/$CONF the TOKEN or the ID is missing or not valid. The bot cannot work without them. To fix it, run this by hand from a terminal: $SCRIPT_PATH --setup"
	else
		registrar "ERROR: no existe $(pwd)/$CONF. Para crearlo, lanza a mano desde una terminal: $SCRIPT_PATH" \
			"ERROR: $(pwd)/$CONF does not exist. To create it, run this by hand from a terminal: $SCRIPT_PATH"
	fi
	exit 1
fi

# Lleva el token: que solo lo pueda leer root aunque se haya creado a mano.
chmod 600 "$CONF" 2>/dev/null

if ! es_puerto "$STREAMPORT_NATIVO"; then
	registrar "ATENCION: STREAMPORT_NATIVO='$STREAMPORT_NATIVO' no es un puerto valido; se usa 8001" \
		"WARNING: STREAMPORT_NATIVO='$STREAMPORT_NATIVO' is not a valid port; using 8001"
	STREAMPORT_NATIVO=8001
fi

GRABACIONES="${GRABACIONES%/}"
if [ ! -d "$GRABACIONES" ]; then
	registrar "ATENCION: la carpeta de grabaciones $GRABACIONES no existe (o no esta montada): no se avisara de grabaciones hasta que aparezca" \
		"WARNING: the recordings folder $GRABACIONES does not exist (or is not mounted): there will be no recording alerts until it appears"
fi

# INTERFAZ_LAN: "auto" o un nombre de interfaz (eth0, wlan0, br-lan...).
[ -n "$INTERFAZ_LAN" ] || INTERFAZ_LAN="auto"
if [ "$INTERFAZ_LAN" != "auto" ] && ! [[ "$INTERFAZ_LAN" =~ ^[A-Za-z0-9_.:-]{1,15}$ ]]; then
	registrar "ATENCION: INTERFAZ_LAN='$INTERFAZ_LAN' no es un nombre de interfaz; se usa auto" \
		"WARNING: INTERFAZ_LAN='$INTERFAZ_LAN' is not an interface name; using auto"
	INTERFAZ_LAN="auto"
fi

# Usuario y contrasena de OpenWebIF como argumentos de curl. Es un array para
# que la contrasena llegue entera aunque lleve espacios o simbolos.
WEBIF_AUTH=()
[ -n "$WEBIF_USUARIO" ] && WEBIF_AUTH=(-u "$WEBIF_USUARIO:$WEBIF_CLAVE")

# Lo que dice botikor.conf de los puertos de ghostreamy ("auto" o numero; el
# externo, vacio o numero). GHOST_PORT_INT y GHOST_PORT_EXT son los que se usan.
GHOST_PORT_CONF="$GHOST_PORT_INT"
GHOST_PORT_EXT_CONF="$GHOST_PORT_EXT"

# Fija GHOST_PORT_INT (si es "auto", el puerto mas repetido en las URLs de
# GHOSTLIST; si no se puede, 3138), GHOST_PORT_EXT (vacio: igual al interno) y
# PUERTO_HEX_GHOST. Se llama al arrancar y tras "actualizar_canales", porque
# una lista nueva puede traer otro puerto.
fijar_puerto_ghost() {
	local detectado origen
	if es_puerto "$GHOST_PORT_CONF"; then
		GHOST_PORT_INT="$GHOST_PORT_CONF"
		origen=$(t "fijado en $CONF" "set in $CONF")
	else
		[ "$GHOST_PORT_CONF" != "auto" ] && registrar "ATENCION: GHOST_PORT_INT='$GHOST_PORT_CONF' no es un puerto ni 'auto'; se detecta de la lista" \
			"WARNING: GHOST_PORT_INT='$GHOST_PORT_CONF' is neither a port nor 'auto'; it is detected from the list"
		detectado=$(detectar_puerto_ghost "$GHOSTLIST")
		if es_puerto "$detectado"; then
			GHOST_PORT_INT="$detectado"
			origen=$(t "detectado en las URLs de $GHOSTLIST" "detected in the URLs of $GHOSTLIST")
		else
			GHOST_PORT_INT=3138
			origen=$(t "no se ha podido detectar en $GHOSTLIST, se usa el de fabrica" "could not be detected in $GHOSTLIST, using the default one")
		fi
	fi
	if es_puerto "$GHOST_PORT_EXT_CONF"; then
		GHOST_PORT_EXT="$GHOST_PORT_EXT_CONF"
	else
		[ -n "$GHOST_PORT_EXT_CONF" ] && registrar "ATENCION: GHOST_PORT_EXT='$GHOST_PORT_EXT_CONF' no es un puerto valido; se usa el interno" \
			"WARNING: GHOST_PORT_EXT='$GHOST_PORT_EXT_CONF' is not a valid port; using the internal one"
		GHOST_PORT_EXT="$GHOST_PORT_INT"
	fi
	printf -v PUERTO_HEX_GHOST '%04X' "$GHOST_PORT_INT"
	registrar "Puerto de ghostreamy: $GHOST_PORT_INT ($origen) | externo $GHOST_PORT_EXT" \
		"ghostreamy port: $GHOST_PORT_INT ($origen) | external $GHOST_PORT_EXT"
}

# Puertos en hexadecimal, tal como aparecen en /proc/net/tcp (printf -v no
# lanza ningun proceso). El de ghostreamy lo calcula fijar_puerto_ghost.
printf -v PUERTO_HEX_NATIVO '%04X' "$STREAMPORT_NATIVO"
fijar_puerto_ghost

# Conexiones a ghostreamy que NO tienen un stream detras (alguien navegando
# por su web, bajando la guia o los picons): no se anuncian. Mientras una
# conexion siga viva sin canal asociado se reintenta la resolucion en cada
# ciclo durante ALTA_REINTENTOS ciclos (por si ghostreamy tarda en pedir el
# canal a Enigma2) y despues solo una vez cada ALTA_REINTENTO_LENTO ciclos.
ALTA_REINTENTOS=8
ALTA_REINTENTO_LENTO=12

# ============================================================

URL="https://api.telegram.org/bot$TOKEN/sendMessage"
URL_DOC="https://api.telegram.org/bot$TOKEN/sendDocument"

# Variables de control del bucle principal:
#   errore      bandera del bucle ("while errore == 0"). Nunca se pone a 1: el
#               bot solo se cierra con el comando exit.
#   ciclos      ciclos completados (1 ciclo = ~5 s); solo sirve para el latido.
#   fallos_red  ciclos seguidos sin respuesta valida de Telegram (para no
#               llenar el log si el deco se queda sin Internet).
#   myip, myip_ts, IP_TTL   cache de la IP publica (ver obtener_ip_publica).
errore=0
ciclos=0
fallos_red=0
# IP publica: se consulta una vez al arrancar y despues solo bajo demanda
# (ver obtener_ip_publica())
myip=""
myip_ts=0
IP_TTL=300

registrar "Configuracion ($(pwd)/$CONF): TOKEN presente (${#TOKEN} caracteres, no se registra) | ID $ID | WEBIF $WEBIF${WEBIF_USUARIO:+ (usuario $WEBIF_USUARIO)} | lista $GHOSTLIST${GHOSTLIST_URL:+ (descarga: $(url_lista_segura "$GHOSTLIST_URL"))} | puertos ghostreamy $GHOST_PORT_INT->$GHOST_PORT_EXT | puerto nativo $STREAMPORT_NATIVO | grabaciones $GRABACIONES" \
	"Settings ($(pwd)/$CONF): TOKEN present (${#TOKEN} characters, not logged) | ID $ID | WEBIF $WEBIF${WEBIF_USUARIO:+ (user $WEBIF_USUARIO)} | list $GHOSTLIST${GHOSTLIST_URL:+ (download: $(url_lista_segura "$GHOSTLIST_URL"))} | ghostreamy ports $GHOST_PORT_INT->$GHOST_PORT_EXT | native port $STREAMPORT_NATIVO | recordings $GRABACIONES"

# ============================================================

# FUNCION PARA ENVIAR MENSAJES A TELEGRAM

# ============================================================

# telegram "texto en espanol" "text in English": manda un mensaje de texto
# plano a $ID (puede ser de varias lineas), en el IDIOMA de la configuracion.
# Si Telegram no contesta ok se registra ATENCION, pero no se reintenta ni se
# aborta nada. Para texto con formato ver telegram_html.
# Quita la ruta de las direcciones web de un texto (deja esquema, host y
# puerto). Las URLs de los canales de ghostreamy llevan el codigo de acceso del
# usuario, y lo que se anota en el log no debe llevarlo (el log se envia con
# "log" y se puede compartir para pedir ayuda).
ocultar_rutas() {
	sed -E 's#(https?://[^/[:space:]]+)/[^[:space:]]*#\1/...#g'
}

telegram() {
	local texto="$1"
	en_ingles && [ $# -ge 2 ] && texto="$2"

	respuesta_tg=$(curl -s --max-time 15 -X POST "$URL" -d "chat_id=$ID" --data-urlencode "text=$texto" 2>&1)

	# Solo la primera linea del mensaje, para que "lista" no vuelque los
	# 200 canales en el log.
	resumen_tg=$(printf '%s' "$texto" | head -n 1 | ocultar_rutas | cut -c1-120)

	if printf '%s' "$respuesta_tg" | grep -q '"ok":true'; then
		registrar "Telegram OK -> $resumen_tg"
	else
		registrar "ATENCION: Telegram NO ha aceptado el mensaje -> $resumen_tg | respuesta: $(resumir "$respuesta_tg")" \
			"WARNING: Telegram has NOT accepted the message -> $resumen_tg | answer: $(resumir "$respuesta_tg")"
		return 1
	fi
}

# ============================================================

# VARIANTE EN HTML/MONOESPACIADO (parse_mode=HTML)
#
# Para tablas como la de "lista": en texto normal, Telegram usa una
# fuente proporcional y ni el relleno con espacios ni los tabuladores
# alinean columnas de forma fiable. Envuelto en <pre>...</pre> con
# parse_mode=HTML, Telegram sí lo muestra en monoespaciado y los
# espacios s­í alinean. escapar_html() debe aplicarse SIEMPRE al
# contenido antes de meterlo aqui (nombres de canal, etc.), para que
# un "&", "<" o ">" suelto no rompa el parseo.

# ============================================================

escapar_html() {
	printf '%s' "$1" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'
}

telegram_html() {
	respuesta_tg=$(curl -s --max-time 15 -X POST "$URL" -d "chat_id=$ID" -d "parse_mode=HTML" --data-urlencode "text=$1" 2>&1)

	resumen_tg=$(printf '%s' "$1" | head -n 1 | ocultar_rutas | cut -c1-120)

	if printf '%s' "$respuesta_tg" | grep -q '"ok":true'; then
		registrar "Telegram OK (HTML) -> $resumen_tg"
	else
		registrar "ATENCION: Telegram NO ha aceptado el mensaje HTML -> $resumen_tg | respuesta: $(resumir "$respuesta_tg")" \
			"WARNING: Telegram has NOT accepted the HTML message -> $resumen_tg | answer: $(resumir "$respuesta_tg")"
		return 1
	fi
}

# ============================================================

# ENVIO DE FICHEROS A TELEGRAM (comando "log")
#
# sendDocument, no sendMessage: hace falta multipart/form-data
# (-F en vez de -d) para adjuntar el fichero. filename=log.txt fuerza
# el nombre con el que le llega al usuario, aunque en disco se llame
# botikor.log.

# ============================================================

telegram_documento() {
	ruta="$1"
	nombre="$2"

	if [ ! -s "$ruta" ]; then
		registrar "ATENCION: '$ruta' no existe o esta vacio, no se envia" "WARNING: '$ruta' does not exist or is empty, not sent"
		telegram "El fichero '$ruta' no existe o está vacío" "The file '$ruta' does not exist or is empty"
		return 1
	fi

	respuesta_tg=$(curl -s --max-time 30 -X POST "$URL_DOC" -F "chat_id=$ID" -F "document=@${ruta};filename=${nombre}" 2>&1)

	if printf '%s' "$respuesta_tg" | grep -q '"ok":true'; then
		registrar "Telegram OK -> enviado $ruta como $nombre ($(wc -c < "$ruta" 2>/dev/null) bytes)" \
			"Telegram OK -> sent $ruta as $nombre ($(wc -c < "$ruta" 2>/dev/null) bytes)"
	else
		registrar "ATENCION: Telegram NO ha aceptado el documento $ruta -> $(resumir "$respuesta_tg")" \
			"WARNING: Telegram has NOT accepted the document $ruta -> $(resumir "$respuesta_tg")"
		telegram "No he podido enviarte $nombre: Telegram no lo ha aceptado ($(resumir "$respuesta_tg" | cut -c1-100))." \
			"I could not send you $nombre: Telegram has not accepted it ($(resumir "$respuesta_tg" | cut -c1-100))."
		return 1
	fi
}

# ============================================================

# ORDENES DE ENCENDIDO/APAGADO VIA OPENWEBIF
#
# Centralizadas aqui para que todas registren igual el codigo de salida
# y la respuesta del deco. newstate: 1=apagado profundo, 2=reinicio,
# 3=reinicio de enigma2, 4=salir de standby, 5=standby.

# ============================================================

powerstate() {
	estado="$1"
	descripcion="$2"

	registrar "Enviando a OpenWebIF powerstate=$estado ($descripcion)" "Sending powerstate=$estado to OpenWebIF ($descripcion)"

	respuesta_ws=$(curl -s -S -f --max-time 5 "${WEBIF_AUTH[@]}" "$WEBIF/api/powerstate?newstate=$estado" 2>&1)
	rc_ws=$?

	# OpenWebIF contesta {"result": true, ...}; sin eso la orden no ha valido.
	# (El apagado y el reinicio pueden cortar la respuesta: ahi rc 52/56 vale.)
	if [ "$rc_ws" -eq 0 ] && ! printf '%s' "$respuesta_ws" | grep -Eq '"result": *true'; then
		rc_ws=99
	fi
	case "$estado:$rc_ws" in
		1:52|1:56|2:52|2:56) rc_ws=0 ;;
	esac

	if [ "$rc_ws" -eq 0 ]; then
		registrar "OpenWebIF powerstate=$estado OK -> $(resumir "$respuesta_ws")"
	else
		registrar "ATENCION: OpenWebIF powerstate=$estado ha fallado (curl rc=$rc_ws) -> $(resumir "$respuesta_ws")" \
			"WARNING: OpenWebIF powerstate=$estado has failed (curl rc=$rc_ws) -> $(resumir "$respuesta_ws")"
	fi

	return $rc_ws
}

# Aviso por Telegram de una orden de powerstate que ha fallado ($1 y $2: lo que
# se intentaba, en espanol y en ingles). Usa rc_ws y respuesta_ws de powerstate.
aviso_powerstate_fallido() {
	local motivo
	case "$rc_ws" in
		7|28) motivo=$(t "OpenWebIF no responde en $WEBIF" "OpenWebIF does not answer at $WEBIF") ;;
		22)
			case "$respuesta_ws" in
				*401*) motivo=$(t "OpenWebIF pide usuario y contraseña (revisa WEBIF_USUARIO y WEBIF_CLAVE con --configurar)" \
					"OpenWebIF asks for a user name and password (check WEBIF_USUARIO and WEBIF_CLAVE with --setup)") ;;
				*) motivo=$(t "OpenWebIF ha contestado con un error ($(resumir "$respuesta_ws"))" "OpenWebIF has answered with an error ($(resumir "$respuesta_ws"))") ;;
			esac ;;
		99) motivo=$(t "OpenWebIF no ha aceptado la orden ($(resumir "$respuesta_ws"))" "OpenWebIF has not accepted the order ($(resumir "$respuesta_ws"))") ;;
		*) motivo=$(t "error de curl $rc_ws" "curl error $rc_ws") ;;
	esac
	telegram "No he podido $1: $motivo." "I could not $2: $motivo."
}

# canal_actual: pregunta a OpenWebIF en que canal esta el deco. Deja el nombre
# del canal en CANAL_ACTUAL (currservice_station; currservice_name es el
# programa) y EN_STANDBY (1 o 0). Devuelve 1 si OpenWebIF no contesta.
canal_actual() {
	local datos
	CANAL_ACTUAL=""
	EN_STANDBY=0
	datos=$(curl -s --max-time 5 "${WEBIF_AUTH[@]}" "$WEBIF/api/statusinfo" 2>/dev/null | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(1)
if not isinstance(d, dict):
    sys.exit(1)
print("%d\t%s" % (str(d.get("inStandby", "")).lower() == "true", (d.get("currservice_station") or "").replace("\t", " ")))
' 2>/dev/null) || return 1
	IFS=$'\t' read -r EN_STANDBY CANAL_ACTUAL <<< "$datos"
	return 0
}

# streams_en_curso: canales que OpenWebIF esta emitiendo por streaming
# (Streaming_list, entradas "IP: Canal - Programa"), separados por comas, o nada.
streams_en_curso() {
	curl -s --max-time 5 "${WEBIF_AUTH[@]}" "$WEBIF/api/statusinfo" 2>/dev/null | python3 -c '
import json, sys
try:
    sl = json.load(sys.stdin).get("Streaming_list") or ""
except Exception:
    sys.exit(0)
if isinstance(sl, list):
    sl = "\n".join(str(x) for x in sl)
canales = []
for l in str(sl).splitlines():
    l = l.strip()
    if ": " in l:
        l = l.split(": ", 1)[1]
    c = l.split(" - ", 1)[0].strip()
    if c and c not in canales:
        canales.append(c)
print(", ".join(canales))
' 2>/dev/null
}

# mismo_canal A B: los dos nombres son el mismo canal (sin contar mayusculas,
# espacios ni signos: "M+ Vamos HD" = "m+vamos hd").
mismo_canal() {
	local a b
	[ -n "$1" ] && [ -n "$2" ] || return 1
	a=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | tr -cd '[:alnum:]+')
	b=$(printf '%s' "$2" | tr '[:upper:]' '[:lower:]' | tr -cd '[:alnum:]+')
	[ -n "$a" ] && [ "$a" = "$b" ]
}

# ============================================================

# CORTE DE STREAMS SIN REINICIAR ENIGMA2 ("parar_stream")
#
# OpenWebIF no tiene ninguna llamada para esto: solo LEE los clientes de
# streaming. Cortarlos de verdad (lo que hace el boton azul de "Info de
# streams" del mando) exige llamar a eStreamServer.stopStream() DENTRO
# del proceso de Enigma2, algo a lo que un script externo no llega.
#
# Alternativa sin tocar Enigma2 ni instalar nada en el deco: cerrar la
# conexion TCP por la via de red, mandando un RST falsificado al lado
# SERVIDOR de cada conexion (Enigma2 en el 8001, ghostreamy en el
# 3138), que es el que sigue mandando video. Al morir su socket el
# stream se para, y el cliente se entera porque el kernel del deco le
# contesta con RST a lo que le siga mandando. Se cortan los dos puertos
# a la vez, asi caen tanto los clientes directos como los de ghostreamy.
#
# Detalle clave (RFC 5961, kernel >= 3.6): el kernel solo acepta un RST
# si su seq es EXACTAMENTE el siguiente que espera. Si cae dentro de la
# ventana pero no coincide, lo ignora y contesta con un "challenge ACK"
# (es lo que hacia fallar la version anterior, que se pasaba por 1 en
# los ACK puros). El seq se saca de un paquete esnifado de esa conexion:
#   - de un paquete cliente->servidor: su seq + bytes de datos (un ACK
#     puro ocupa 0; SYN y FIN ocupan 1 cada uno);
#   - de un paquete servidor->cliente: su campo ACK, que es justo el
#     seq que el servidor espera del cliente (el truco de tcpkill).
# Sirve cualquiera de los dos, no hace falta ver los dos sentidos. Y el
# seq del cliente no avanza mientras solo manda ACKs, asi que el RST no
# se queda viejo aunque el video siga fluyendo. Por la misma razon NO
# se manda RST al lado cliente: su seq avanza con cada paquete de video
# y siempre llegaria tarde.
#
# Se reintenta hasta 8s: cada 0,5s se relee /proc/net/tcp y, mientras
# la conexion siga ESTABLISHED, se manda otro RST con el seq del ultimo
# paquete visto. Asi tambien se corta a un cliente que reconecte solo.
#
# Necesita python3 como root con sockets AF_PACKET y raw IP (el bot ya
# corre como root en el deco). No necesita iptables ni deja nada
# instalado ni ninguna regla que haya que quitar despues. Solo IPv4
# (o IPv6 mapeado, que es como aparece el IPv4 en /proc/net/tcp6).
#
# Deja en CORTE_ANTES / CORTE_CORTADAS / CORTE_RST / CORTE_CHALLENGE /
# CORTE_CLIENTES / CORTE_DETALLE / CORTE_ERROR lo que informa el script y
# en RESTANTES las conexiones
# que siguen abiertas pasados unos segundos. OJO: CORTADAS son las
# conexiones que de verdad han desaparecido de /proc/net/tcp, no los RST
# enviados (esos son CORTE_RST). Un solo stream puede ser varias
# conexiones (ghostreamy abre una hacia el cliente y otra, interna, al
# 8001, y si algo reconecta salen mas), asi que a Telegram se le cuentan
# CLIENTES = IPs distintas, no conexiones. CORTE_CHALLENGE es lo que ha subido el
# contador TCPChallengeACK del kernel durante el corte: si sube y no se
# corta nada, los RST llegan pero con un seq que no es el exacto.

# ============================================================

parar_streams() {
	CORTE_ANTES=""
	CORTE_CORTADAS=""
	CORTE_RST=""
	CORTE_CHALLENGE=""
	CORTE_CLIENTES=""
	CORTE_NCLIENTES=0
	CORTE_DETALLE=""
	CORTE_ERROR=""
	RESTANTES=""

	registrar "Cortando streams por RST en los puertos $STREAMPORT_NATIVO y $GHOST_PORT_INT" \
		"Cutting streams with RST on ports $STREAMPORT_NATIVO and $GHOST_PORT_INT"

	resultado=$(IDIOMA="$IDIOMA" python3 - "$STREAMPORT_NATIVO" "$GHOST_PORT_INT" 2>&1 <<-'PYEOF'
	import os
	import socket
	import struct
	import sys
	import time

	# Textos que acaban en Telegram (CORTE_ERROR), en el idioma del bot.
	def T(es, en):
	    return en if os.environ.get("IDIOMA") == "en" else es

	PLAZO = 8.0       # segundos maximos intentando cortar
	PAUSA_RST = 0.3   # minimo entre dos RST a la misma conexion
	CHEQUEO = 0.5     # cada cuanto se relee /proc/net/tcp

	OMITIDAS_IPV6 = []


	def decode_addr(campo):
	    iphex, porthex = campo.split(":")
	    port = int(porthex, 16)
	    if len(iphex) == 8:
	        ip = socket.inet_ntoa(struct.pack("<I", int(iphex, 16)))
	    else:
	        raw = b"".join(bytes.fromhex(iphex[i:i + 8])[::-1] for i in range(0, 32, 8))
	        ip6 = socket.inet_ntop(socket.AF_INET6, raw)
	        ip = ip6.split(":")[-1] if ip6.startswith("::ffff:") else ip6
	    return ip, port


	def leer_conexiones(puertos):
	    """Conexiones ESTABLISHED cuyo puerto local esta en `puertos`, como
	    conjunto de tuplas (ip_local, puerto_local, ip_remota, puerto_remoto)."""
	    conexiones = set()
	    for ruta in ("/proc/net/tcp", "/proc/net/tcp6"):
	        try:
	            with open(ruta) as f:
	                lineas = f.readlines()[1:]
	        except FileNotFoundError:
	            continue
	        for linea in lineas:
	            campos = linea.split()
	            if len(campos) < 4 or campos[3] != "01":  # 01 = ESTABLISHED
	                continue
	            lip, lport = decode_addr(campos[1])
	            rip, rport = decode_addr(campos[2])
	            if lport not in puertos:
	                continue
	            if ":" in lip or ":" in rip:  # IPv6 de verdad: no se sabe cortar
	                OMITIDAS_IPV6.append("%s:%d" % (rip, rport))
	                continue
	            conexiones.add((lip, lport, rip, rport))
	    return conexiones


	def challenge_acks():
	    """Contador del kernel de 'challenge ACK' (RFC 5961). Sube cuando llega
	    un RST con seq dentro de la ventana pero NO exacto: el kernel lo ignora."""
	    try:
	        with open("/proc/net/netstat") as f:
	            lineas = f.read().splitlines()
	    except OSError:
	        return None
	    for i in range(0, len(lineas) - 1, 2):
	        if lineas[i].startswith("TcpExt:"):
	            nombres = lineas[i].split()[1:]
	            valores = lineas[i + 1].split()[1:]
	            if "TCPChallengeACK" in nombres:
	                return int(valores[nombres.index("TCPChallengeACK")])
	    return None


	def checksum(data):
	    if len(data) % 2:
	        data += b"\x00"
	    s = sum(struct.unpack("!%dH" % (len(data) // 2), data))
	    while s >> 16:
	        s = (s & 0xFFFF) + (s >> 16)
	    return (~s) & 0xFFFF


	def build_rst(src_ip, src_port, dst_ip, dst_port, seq):
	    ip_hdr_nocsum = struct.pack(
	        "!BBHHHBBH4s4s", 0x45, 0, 40, 0, 0, 64, socket.IPPROTO_TCP, 0,
	        socket.inet_aton(src_ip), socket.inet_aton(dst_ip),
	    )
	    ip_csum = checksum(ip_hdr_nocsum)
	    ip_hdr = struct.pack(
	        "!BBHHHBBH4s4s", 0x45, 0, 40, 0, 0, 64, socket.IPPROTO_TCP, ip_csum,
	        socket.inet_aton(src_ip), socket.inet_aton(dst_ip),
	    )
	    offset_flags = (5 << 12) | 0x04  # RST
	    tcp_nocsum = struct.pack("!HHIIHHHH", src_port, dst_port, seq, 0, offset_flags, 0, 0, 0)
	    pseudo = struct.pack("!4s4sBBH", socket.inet_aton(src_ip), socket.inet_aton(dst_ip), 0, socket.IPPROTO_TCP, 20)
	    tcp_csum = checksum(pseudo + tcp_nocsum)
	    tcp_hdr = struct.pack("!HHIIHHHH", src_port, dst_port, seq, 0, offset_flags, 0, tcp_csum, 0)
	    return ip_hdr + tcp_hdr


	def parse_ip_tcp(paquete):
	    """Devuelve (src_ip, sport, dst_ip, dport, seq, ack, payload_len, flags) o None."""
	    if len(paquete) < 34:
	        return None
	    if paquete[12:14] != b"\x08\x00":  # solo IPv4
	        return None
	    ip = paquete[14:34]
	    ihl = (ip[0] & 0x0F) * 4
	    if ip[9] != socket.IPPROTO_TCP:
	        return None
	    src_ip = socket.inet_ntoa(ip[12:16])
	    dst_ip = socket.inet_ntoa(ip[16:20])
	    tcp_off = 14 + ihl
	    if len(paquete) < tcp_off + 20:
	        return None
	    tcp = paquete[tcp_off:tcp_off + 20]
	    sport, dport, seq, ack = struct.unpack("!HHII", tcp[0:12])
	    data_off = (tcp[12] >> 4) * 4
	    flags = tcp[13]
	    total_ip_len = struct.unpack("!H", ip[2:4])[0]
	    payload_len = max(total_ip_len - ihl - data_off, 0)
	    return src_ip, sport, dst_ip, dport, seq, ack, payload_len, flags


	def main():
	    puertos = set(int(p) for p in sys.argv[1:])
	    if not puertos:
	        print("0|0|0|?|||uso: PUERTO [PUERTO ...]")
	        sys.exit(1)

	    inicial = leer_conexiones(puertos)
	    if not inicial:
	        extra = T("IPv6 sin soporte: ", "IPv6 not supported: ") + ", ".join(OMITIDAS_IPV6[:3]) if OMITIDAS_IPV6 else ""
	        print("0|0|0|0|||%s" % extra)
	        return

	    try:
	        sniff = socket.socket(socket.AF_PACKET, socket.SOCK_RAW, socket.ntohs(0x0003))
	        sniff.settimeout(0.2)
	        envio = socket.socket(socket.AF_INET, socket.SOCK_RAW, socket.IPPROTO_TCP)
	        envio.setsockopt(socket.IPPROTO_IP, socket.IP_HDRINCL, 1)
	    except OSError as e:
	        print("%d|0|0|?|||%s: %s" % (len(inicial), T("no se pueden abrir sockets AF_PACKET/RAW (hace falta root)",
	                                                     "AF_PACKET/RAW sockets cannot be opened (root is needed)"), e))
	        return

	    challenge_antes = challenge_acks()
	    vivas = set(inicial)
	    vistas = set(inicial)   # todas las conexiones que se han visto, incluidas reconexiones
	    orden = sorted(inicial) # las mismas en orden de aparicion (solo para el log)
	    ultimo_rst = {}
	    rst_enviados = 0
	    proximo_chequeo = 0.0
	    fin = time.time() + PLAZO

	    while time.time() < fin:
	        ahora = time.time()
	        if ahora >= proximo_chequeo:
	            vivas = leer_conexiones(puertos)
	            orden.extend(sorted(vivas - vistas))
	            vistas |= vivas
	            proximo_chequeo = ahora + CHEQUEO
	            if not vivas:
	                break

	        try:
	            paquete = sniff.recv(65535)
	        except socket.timeout:
	            continue
	        info = parse_ip_tcp(paquete)
	        if not info:
	            continue
	        src_ip, sport, dst_ip, dport, seq, ack, plen, flags = info
	        if flags & 0x04:  # ignora RST ajenos
	            continue

	        # clave = (ip_local, puerto_local, ip_remota, puerto_remota), como en /proc.
	        # "Local" es el lado servidor (Enigma2 o ghostreamy); es al que se manda el RST.
	        if (dst_ip, dport, src_ip, sport) in vivas:
	            # cliente -> servidor. El siguiente seq que espera el servidor es
	            # exactamente el seq de este paquete + lo que ocupa (datos, SYN, FIN).
	            clave = (dst_ip, dport, src_ip, sport)
	            seq_rst = seq + plen + (1 if flags & 0x02 else 0) + (1 if flags & 0x01 else 0)
	        elif (src_ip, sport, dst_ip, dport) in vivas:
	            # servidor -> cliente. El campo ACK de este paquete es justo el seq
	            # que el servidor espera del cliente (truco de tcpkill).
	            if not flags & 0x10:
	                continue
	            clave = (src_ip, sport, dst_ip, dport)
	            seq_rst = ack
	        else:
	            continue

	        if ahora - ultimo_rst.get(clave, 0.0) < PAUSA_RST:
	            continue
	        ultimo_rst[clave] = ahora

	        lip, lport, rip, rport = clave
	        # RST que parece venir del cliente, para cerrar el socket del servidor.
	        # El seq tiene que ser EXACTO (RFC 5961): uno solo, sin margenes.
	        envio.sendto(build_rst(rip, rport, lip, lport, seq_rst & 0xFFFFFFFF), (lip, 0))
	        rst_enviados += 1

	    sniff.close()
	    envio.close()

	    finales = leer_conexiones(puertos)
	    cortadas = len(vistas - finales)
	    # Clientes = IPs distintas (no loopback) que se quedan sin ninguna
	    # conexion. Las conexiones internas de ghostreamy (127.0.0.1) y las
	    # reconexiones del mismo cliente NO cuentan como otro stream.
	    ips_vistas = set(c[2] for c in vistas if not c[2].startswith("127."))
	    ips_vivas = set(c[2] for c in finales)
	    clientes = sorted(ips_vistas - ips_vivas)
	    detalle = ",".join("%s:%d>%d" % (c[2], c[3], c[1]) for c in orden)[:300]
	    challenge_despues = challenge_acks()
	    if challenge_antes is None or challenge_despues is None:
	        challenge = "?"
	    else:
	        challenge = str(challenge_despues - challenge_antes)

	    errores = []
	    if OMITIDAS_IPV6:
	        errores.append(T("IPv6 sin soporte: ", "IPv6 not supported: ") + ", ".join(sorted(set(OMITIDAS_IPV6))[:3]))
	    if finales and rst_enviados == 0:
	        errores.append(T("sin trafico visible de la conexion en %.0fs, no se pudo capturar el seq",
	                         "no traffic seen on the connection in %.0fs, the seq could not be captured") % PLAZO)
	    resumen_error = "; ".join(errores)[:200].replace("|", "/").replace("\n", " ")

	    print("%d|%d|%d|%s|%s|%s|%s" % (len(inicial), cortadas, rst_enviados, challenge,
	                                  ",".join(clientes), detalle, resumen_error))


	if __name__ == "__main__":
	    main()
		PYEOF
	)
	rc_python=$?

	if [ "$rc_python" -ne 0 ]; then
		CORTE_ERROR=$(resumir "$resultado")
		registrar "ATENCION: el script de corte ha fallado (rc=$rc_python) -> $CORTE_ERROR" \
			"WARNING: the cutting script has failed (rc=$rc_python) -> $CORTE_ERROR"
		return 2
	fi

	IFS='|' read -r CORTE_ANTES CORTE_CORTADAS CORTE_RST CORTE_CHALLENGE CORTE_CLIENTES CORTE_DETALLE CORTE_ERROR <<-EOF
		$resultado
		EOF

	# Numero de clientes distintos (IPs) cortados, para el mensaje de Telegram.
	if [ -n "$CORTE_CLIENTES" ]; then
		CORTE_NCLIENTES=$(printf '%s' "$CORTE_CLIENTES" | tr ',' '\n' | grep -c .)
	fi

	# Python ya ha comprobado en /proc/net/tcp que las conexiones
	# desaparecen. Este margen es solo para ver si el cliente (o
	# ghostreamy) reconecta por su cuenta.
	if [ "${CORTE_ANTES:-0}" -gt 0 ]; then
		sleep 2
	fi

	RESTANTES=$(cat /proc/net/tcp /proc/net/tcp6 2>/dev/null | awk -v p1=":$(printf '%04X' "$STREAMPORT_NATIVO")" -v p2=":$(printf '%04X' "$GHOST_PORT_INT")" '$4 == "01" && ($2 ~ p1"$" || $2 ~ p2"$")' | grep -c .)
	RESTANTES=${RESTANTES:-0}

	registrar "Corte de streams: antes=${CORTE_ANTES:-?} conexiones_cortadas=${CORTE_CORTADAS:-?} clientes='${CORTE_CLIENTES}' rst=${CORTE_RST:-?} challenge_ack=${CORTE_CHALLENGE:-?} error='${CORTE_ERROR}' detalle=[${CORTE_DETALLE}] | conexiones en los puertos $STREAMPORT_NATIVO/$GHOST_PORT_INT tras 2s: $RESTANTES" \
		"Stream cut: before=${CORTE_ANTES:-?} connections_cut=${CORTE_CORTADAS:-?} clients='${CORTE_CLIENTES}' rst=${CORTE_RST:-?} challenge_ack=${CORTE_CHALLENGE:-?} error='${CORTE_ERROR}' detail=[${CORTE_DETALLE}] | connections on ports $STREAMPORT_NATIVO/$GHOST_PORT_INT after 2s: $RESTANTES"

	return 0
}

# ============================================================

# IP PUBLICA (AL ARRANCAR Y BAJO DEMANDA)
#
# La IP publica solo se necesita para montar las URLs del comando
# "canal N". Se consulta una vez al arrancar (queda en el log, con el
# aviso de cambio si ya habia otra) y luego solo cuando "canal N" la
# pide; NO se consulta en el bucle principal (antes se hacia un curl a
# ipinfo.io en cada ciclo, ~17.000 al dia). Ya no se etiqueta a los
# clientes de ghostreamy como "locales": Streaming_list da el canal
# igualmente y la etiqueta era solo informativa.
#
# Se guarda en $myip con la hora de la consulta ($myip_ts) y se reutiliza
# durante IP_TTL segundos, asi que aunque se llame varias veces seguidas
# solo sale una consulta. Si la consulta falla se conserva la ultima IP
# conocida (si la hay) y devuelve 1; quien llama debe mirar si $myip esta
# vacio antes de usarla.

# ============================================================

obtener_ip_publica() {
	ip_ahora=$(date +%s 2>/dev/null)
	ip_ahora=${ip_ahora:-0}

	# Cache valida: hay IP, la hora es fiable y no ha pasado el TTL (si el
	# reloj ha retrocedido, por un ajuste de NTP, tambien se vuelve a consultar).
	if [ -n "$myip" ] && [ "$ip_ahora" -gt 0 ] && [ "$ip_ahora" -ge "$myip_ts" ] && [ $((ip_ahora - myip_ts)) -lt "$IP_TTL" ]; then
		return 0
	fi

	myip_nueva=$(curl -s --max-time 5 ipinfo.io/ip)

	# Si el servicio devuelve una pagina de error en vez de una IP, se
	# descarta: solo se acepta algo formado por digitos y puntos.
	case "$myip_nueva" in
		""|*[!0-9.]*) myip_nueva="" ;;
	esac

	if [ -z "$myip_nueva" ]; then
		registrar "ATENCION: no se ha podido consultar la IP publica (ipinfo.io). Se mantiene la ultima conocida: ${myip:-(ninguna)}" \
			"WARNING: the public IP could not be checked (ipinfo.io). Keeping the last known one: ${myip:-(none)}"
		return 1
	fi

	if [ "$myip_nueva" != "$myip" ]; then
		registrar "IP publica: ${myip:-(desconocida)} -> $myip_nueva" "Public IP: ${myip:-(unknown)} -> $myip_nueva"
		myip="$myip_nueva"
	fi

	myip_ts=$ip_ahora
	return 0
}

# ============================================================

# IP LOCAL (LAN)
#
# "canal_local X" da las URLs del canal con la IP del deco en la red de casa y
# el puerto interno de ghostreamy, para verlo sin salir a Internet. La IP se
# averigua al arrancar y cada vez que se pide (canal_local, lan, estado): sigue
# los cambios de DHCP y no hay que preguntarla en la instalacion.
#
# detectar_lan deja en LAN_LISTA las interfaces levantadas con IPv4 (sin lo ni
# 169.254.x.x), una linea "interfaz<TAB>ip" por cada una (solo la direccion
# principal de cada interfaz). elegir_lan escoge una (LAN_IFACE, LAN_IP):
#   - INTERFAZ_LAN=nombre (botikor.conf): esa, si existe y tiene IP; si no, auto.
#   - INTERFAZ_LAN=auto: entre las 192.168.x.x; si no hay, entre las otras
#     privadas (10.x, 172.16-31.x); si tampoco, cualquiera. Dentro del grupo, la
#     que ya se estaba usando o, si no, eth* antes que las demas.
# Si en ese grupo hay mas de una, LAN_DUDA=1: al arrancar se pregunta por
# Telegram cual usar (/lan_N, ver el comando lan) y la respuesta se guarda en
# INTERFAZ_LAN, asi que no se vuelve a preguntar.

# ============================================================

LAN_LISTA=""
LAN_IFACE=""
LAN_IP=""
LAN_DUDA=0
LAN_AVISADA=""

detectar_lan() {
	LAN_LISTA=$(python3 - 2>/dev/null <<-'PYEOF'
		import fcntl, socket, struct
		s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
		for _, nombre in socket.if_nameindex():
		    pedido = struct.pack("256s", nombre[:15].encode())
		    try:
		        flags = struct.unpack("H", fcntl.ioctl(s.fileno(), 0x8913, pedido)[16:18])[0]
		        ip = socket.inet_ntoa(fcntl.ioctl(s.fileno(), 0x8915, pedido)[20:24])
		    except OSError:
		        continue
		    if not flags & 1 or flags & 8 or ip.startswith(("127.", "169.254.")):
		        continue
		    print("%s\t%s" % (nombre, ip))
		PYEOF
	)
}

# Grupo de preferencia de una IP (en GRUPO): 1 = 192.168.x.x, 2 = otra privada,
# 3 = el resto.
lan_grupo() {
	case "$1" in
		192.168.*) GRUPO=1 ;;
		10.*|172.1[6-9].*|172.2[0-9].*|172.3[01].*) GRUPO=2 ;;
		*) GRUPO=3 ;;
	esac
}

elegir_lan() {
	local iface ip mejor=4 n=0 prioridad=3 p elegida="" elegida_ip="" motivo motivo_en
	LAN_DUDA=0
	if [ "$INTERFAZ_LAN" != "auto" ]; then
		while IFS=$'\t' read -r iface ip; do
			if [ -n "$ip" ] && [ "$iface" = "$INTERFAZ_LAN" ]; then
				elegida="$iface"
				elegida_ip="$ip"
			fi
		done <<< "$LAN_LISTA"
		motivo="fijada en $CONF"
		motivo_en="set in $CONF"
	fi
	if [ -z "$elegida" ]; then
		while IFS=$'\t' read -r iface ip; do
			[ -n "$ip" ] || continue
			lan_grupo "$ip"
			[ "$GRUPO" -lt "$mejor" ] && mejor=$GRUPO
		done <<< "$LAN_LISTA"
		while IFS=$'\t' read -r iface ip; do
			[ -n "$ip" ] || continue
			lan_grupo "$ip"
			[ "$GRUPO" = "$mejor" ] || continue
			n=$((n + 1))
			if [ "$iface" = "$LAN_IFACE" ]; then
				p=0
			else
				case "$iface" in
					eth*) p=1 ;;
					*) p=2 ;;
				esac
			fi
			if [ "$p" -lt "$prioridad" ]; then
				prioridad=$p
				elegida="$iface"
				elegida_ip="$ip"
			fi
		done <<< "$LAN_LISTA"
		[ "$n" -gt 1 ] && LAN_DUDA=1
		if [ "$INTERFAZ_LAN" != "auto" ]; then
			motivo="INTERFAZ_LAN=$INTERFAZ_LAN no tiene IP ahora; elegida automaticamente"
			motivo_en="INTERFAZ_LAN=$INTERFAZ_LAN has no IP now; chosen automatically"
		else
			motivo="elegida automaticamente entre $n"
			motivo_en="chosen automatically among $n"
		fi
	fi
	if [ "$elegida" != "$LAN_IFACE" ] || [ "$elegida_ip" != "$LAN_IP" ] || [ -z "$LAN_AVISADA" ]; then
		LAN_AVISADA=1
		if [ -n "$elegida" ]; then
			registrar "IP local: $elegida $elegida_ip ($motivo) | interfaces: $(printf '%s' "$LAN_LISTA" | tr '\t\n' ' ,')" \
				"Local IP: $elegida $elegida_ip ($motivo_en) | interfaces: $(printf '%s' "$LAN_LISTA" | tr '\t\n' ' ,')"
		else
			registrar "ATENCION: el deco no tiene ninguna IP local (IPv4) en uso" "WARNING: the box has no local IP (IPv4) in use"
		fi
	fi
	LAN_IFACE="$elegida"
	LAN_IP="$elegida_ip"
	[ -n "$LAN_IP" ]
}

# Lista de interfaces para Telegram, una por linea y marcando la que se usa.
# Con "enlaces", cada una empieza por /lan_N (el comando que la elige).
texto_lan() {
	local iface ip n=0 marca
	while IFS=$'\t' read -r iface ip; do
		[ -n "$ip" ] || continue
		n=$((n + 1))
		marca=""
		[ "$iface" = "$LAN_IFACE" ] && marca=" $(t "(en uso)" "(in use)")"
		if [ "$1" = "enlaces" ]; then
			printf '/lan_%s %s %s%s\n' "$n" "$iface" "$ip" "$marca"
		else
			printf '• %s: %s%s\n' "$iface" "$ip" "$marca"
		fi
	done <<< "$LAN_LISTA"
}

# enviar_canal publica|local NUMERO: lo que hacen "canal X" y "canal_local X".
# Manda en mensajes separados el titulo y la URL del canal NUMERO, y lo mismo
# con la transcodificada si la lista la trae. Las URLs de canalurls vienen con
# 127.0.0.1 (ver LISTA DE CANALES DESDE GHOSTREAMY):
#   publica  "IP:INT" -> "IP-publica:EXT", para fuera de casa. Necesita la IP
#            publica y el puerto abierto en el router.
#   local    "IP:INT" -> "IP-local:INT", para la red de casa (ver IP LOCAL).
# numero_canal N: N sin ceros a la izquierda, o 0 si no es un numero de canal
# posible (0, o mas de 6 cifras). Hace falta porque el sed de busybox con la
# direccion 0 ("0q;d") devuelve la primera linea: "zap 0" iba al canal 1.
numero_canal() {
	local n="${1#"${1%%[!0]*}"}"
	if [ -z "$n" ] || [ ${#n} -gt 6 ]; then echo 0; else echo "$n"; fi
}

enviar_canal() {
	local modo="$1" num="$2" cmd cmd_en nombre urlbase urltrans host puerto prefijo prefijo_en url_final
	if [ "$modo" = "local" ]; then
		cmd="canal_local"; cmd_en="channel_local"
		prefijo="URL local"; prefijo_en="Local URL"
	else
		cmd="canal"; cmd_en="channel"
		prefijo="URL"; prefijo_en="URL"
	fi

	case "$num" in
		""|*[!0-9]*)
			registrar "Comando '$cmd': falta o no es valido el numero de canal ('$num')" \
				"Command '$cmd_en': the channel number is missing or not valid ('$num')"
			telegram "Uso: $cmd X (por ejemplo: $cmd 3). Pide 'lista' para ver los números disponibles" \
				"Usage: $cmd_en X (for example: $cmd_en 3). Send 'list' to see the available numbers"
			return 1
			;;
	esac
	num=$(numero_canal "$num")

	nombre=$(sed "${num}q;d" canalnombres 2>/dev/null)
	urlbase=$(sed "${num}q;d" canalurls 2>/dev/null)
	urltrans=$(sed "${num}q;d" canalurlstrans 2>/dev/null)
	[ "$num" = 0 ] && urlbase=""

	if [ -z "$urlbase" ]; then
		registrar "Comando '$cmd $num': no existe ese numero" "Command '$cmd_en $num': that number does not exist"
		telegram "No existe ese número de canal. Pide 'lista' para ver los disponibles" \
			"That channel number does not exist. Send 'list' to see the available ones"
		return 1
	fi

	registrar "Comando '$cmd $num' -> $nombre (con transcodificada: $([ -n "$urltrans" ] && echo si || echo no))" \
		"Command '$cmd_en $num' -> $nombre (with transcoded: $([ -n "$urltrans" ] && echo yes || echo no))"

	if [ "$modo" = "local" ]; then
		detectar_lan
		if ! elegir_lan; then
			registrar "Comando '$cmd $num': sin IP local, no se puede montar la URL" \
				"Command '$cmd_en $num': no local IP, the URL cannot be built"
			telegram "El deco no tiene ahora ninguna IP local, así que no puedo montar la URL de $nombre" \
				"The box has no local IP right now, so I cannot build the URL of $nombre"
			return 1
		fi
		host="$LAN_IP"
		puerto="$GHOST_PORT_INT"
	else
		obtener_ip_publica
		if [ -z "$myip" ]; then
			registrar "Comando '$cmd $num': sin IP publica, no se puede montar la URL" \
				"Command '$cmd_en $num': no public IP, the URL cannot be built"
			telegram "Ahora mismo no consigo averiguar la IP pública, así que no puedo montar la URL de $nombre. Inténtalo de nuevo en un momento" \
				"I cannot find out the public IP right now, so I cannot build the URL of $nombre. Try again in a moment"
			return 1
		fi
		host="$myip"
		puerto="$GHOST_PORT_EXT"
	fi

	url_final=$(printf '%s' "$urlbase" | sed -E "s#://[0-9.]+:$GHOST_PORT_INT/#://$host:$puerto/#")
	# Si la URL de la lista no lleva una IP numerica con el puerto de ghostreamy
	# no se puede cambiar, y mandarla tal cual (con 127.0.0.1) no serviria.
	if [ "$url_final" = "$urlbase" ] && [ "$host:$puerto" != "$(printf '%s' "$urlbase" | sed -nE 's#^https?://([^/]+)/.*#\1#p')" ]; then
		registrar "ATENCION: '$cmd $num': la URL de la lista no lleva IP:$GHOST_PORT_INT ($(printf '%s' "$urlbase" | ocultar_rutas)), no se puede montar la URL" \
			"WARNING: '$cmd_en $num': the list URL does not contain IP:$GHOST_PORT_INT ($(printf '%s' "$urlbase" | ocultar_rutas)), the URL cannot be built"
		telegram "No puedo montar la URL de $nombre: en la lista, las URLs no van con el puerto de ghostreamy que uso ($GHOST_PORT_INT), sino así: $(printf '%s' "$urlbase" | ocultar_rutas). Revisa GHOST_PORT_INT en $CONF (o ponlo en auto) y manda /actualizar_canales." \
			"I cannot build the URL of $nombre: in the list, the URLs do not use the ghostreamy port I use ($GHOST_PORT_INT), but this: $(printf '%s' "$urlbase" | ocultar_rutas). Check GHOST_PORT_INT in $CONF (or set it to auto) and send /update_channels."
		return 1
	fi

	telegram "$prefijo del canal $nombre:" "$prefijo_en of channel $nombre:"
	telegram "$url_final"

	if [ -n "$urltrans" ]; then
		telegram "$prefijo del canal $nombre transcodificado:" "$prefijo_en of channel $nombre, transcoded:"
		telegram "$(printf '%s' "$urltrans" | sed -E "s#://[0-9.]+:$GHOST_PORT_INT/#://$host:$puerto/#")"
	fi
}

# ============================================================

# ESTADO DE LOS STREAMS: FUNCIONES DE APOYO
#
# El estado se guarda como texto delimitado por tabuladores en variables
# normales (sin arrays ni declare -A), una linea por stream:
#
#   VIVOS    tipo  ip  puerto                     lo que hay conectado ahora
#   PEND     tipo  ip  puerto  ciclos  visto      vistos pero sin confirmar
#   ESTADO   tipo  ip  puerto  canal   inicio     confirmados (anunciados)
#
# "tipo" es "directo" (cliente al puerto nativo) o "ghostreamy" (cliente al
# puerto de ghostreamy); "puerto" es el puerto de ORIGEN del cliente, asi que
# dos ventanas de VLC desde la misma IP son dos streams distintos. "inicio" y
# "visto" son valores de $SECONDS (segundos desde que arranco el script: no
# los afectan los saltos de hora por NTP y no hace falta lanzar `date`).
# Un canal desconocido se guarda como "-" (un campo vacio no vale: el
# tabulador es IFS "blanco" y `read` colapsaria los tabuladores seguidos).
#
# Todas estas funciones trabajan solo con texto y builtins de bash (sin
# lanzar procesos), salvo las dos que llaman a python3, que solo se ejecutan
# cuando hace falta.

# ============================================================

TAB=$'\t'
NL=$'\n'

VIVOS=""
PEND=""
ESTADO=""
N_ESTADO=0
RAW_PREVIO=""
fallos_decod=0

# agregar_linea NOMBRE_VARIABLE "linea": anade una linea al final de la variable.
agregar_linea() {
	if [ -n "${!1}" ]; then
		printf -v "$1" '%s\n%s' "${!1}" "$2"
	else
		printf -v "$1" '%s' "$2"
	fi
}

# contar_lineas "texto": deja en N_LINEAS el numero de lineas no vacias.
contar_lineas() {
	local texto="$1" solo_nl
	if [ -z "$texto" ]; then
		N_LINEAS=0
	else
		solo_nl="${texto//[^$NL]/}"
		N_LINEAS=$(( ${#solo_nl} + 1 ))
	fi
}

# clave_en "lineas" "clave": ¿hay alguna linea que empiece por esa clave
# (tipo TAB ip TAB puerto), sea la linea solo la clave o la clave + mas campos?
clave_en() {
	case "$NL$1$NL" in
		*"$NL$2$TAB"*|*"$NL$2$NL"*) return 0 ;;
	esac
	return 1
}

# duracion_txt SEGUNDOS: deja en DUR_TXT "45 s", "12 min" o "1 h 05 min".
duracion_txt() {
	local s=$1
	[ "$s" -ge 0 ] 2>/dev/null || s=0
	if [ "$s" -lt 60 ]; then
		printf -v DUR_TXT '%d s' "$s"
	elif [ "$s" -lt 3600 ]; then
		printf -v DUR_TXT '%d min' $((s / 60))
	else
		printf -v DUR_TXT '%d h %02d min' $((s / 3600)) $(((s % 3600) / 60))
	fi
}

# lista_activos: deja en LISTA_ACTIVOS el texto con los streams de $ESTADO.
lista_activos() {
	local l_tipo l_ip l_canal
	LISTA_ACTIVOS="$TXT_STREAMS_ACTIVOS"
	# Campos: tipo, IP, puerto, canal, inicio (puerto e inicio no hacen falta aqui).
	while IFS=$'\t' read -r l_tipo l_ip _ l_canal _; do
		[ -n "$l_tipo" ] || continue
		[ "$l_canal" = "-" ] && l_canal=""
		[ "$l_tipo" = "directo" ] && l_tipo="$TXT_DIRECTO"
		LISTA_ACTIVOS="$LISTA_ACTIVOS$NL• $l_ip ($TXT_VIA $l_tipo)${l_canal:+ — $l_canal}"
	done <<< "$ESTADO"
}

# Textos fijos de los avisos de streams, calculados una sola vez (el bucle
# principal no lanza ningun proceso para ellos). "directo" es el nombre interno
# del tipo de stream y no cambia; solo cambia como se muestra.
TXT_STREAMS_ACTIVOS=$(t "Streams activos:" "Active streams:")
TXT_VIA=$(t "vía" "via")
TXT_DIRECTO=$(t "directo" "direct")

# decodificar_conexiones "RAW": convierte las lineas "puertoHEX ipHEX:puertoHEX"
# que saca el awk del bucle en lineas "tipo ip puerto" (una por conexion real).
# Descarta las loopback: son las conexiones internas de ghostreamy al 8001
# (el propio ghostreamy tirando del canal), no un stream en si. Los datos
# entran por variable de entorno porque el stdin de python3 lo ocupa el
# propio codigo del heredoc (un pipe mas heredoc no funciona).
decodificar_conexiones() {
	RAW="$1" P_GHOST="$PUERTO_HEX_GHOST" python3 - <<-'PYEOF'
	import os
	import socket
	import struct
	import ipaddress

	def decode(a):
	    iphex, porthex = a.split(':')
	    puerto = int(porthex, 16)
	    if len(iphex) == 8:
	        ip = socket.inet_ntoa(struct.pack('<I', int(iphex, 16)))
	    else:
	        raw = b''.join(bytes.fromhex(iphex[i:i + 8])[::-1] for i in range(0, 32, 8))
	        ip = socket.inet_ntop(socket.AF_INET6, raw)
	        if ip.startswith('::ffff:'):
	            ip = ip.split(':')[-1]
	    return ip, puerto

	ghost = os.environ.get('P_GHOST', '').upper()
	salida = set()
	for linea in os.environ.get('RAW', '').splitlines():
	    try:
	        local, remoto = linea.split()
	        ip, puerto = decode(remoto)
	        if ipaddress.ip_address(ip).is_loopback:
	            continue
	    except Exception:
	        continue
	    via = 'ghostreamy' if local.upper() == ghost else 'directo'
	    salida.add((via, ip, puerto))

	for via, ip, puerto in sorted(salida):
	    print('%s\t%s\t%d' % (via, ip, puerto))
	PYEOF
}

# resolver_canales "json de statusinfo" "ESTADO actual" "NUEVOS": averigua el
# canal de cada stream recien confirmado con UNA sola consulta a OpenWebIF.
# Streaming_list trae entradas "IP: Canal - Programa":
#   - un cliente directo casa con la entrada de su misma IP;
#   - ghostreamy free solo admite un cliente a la vez y su conexion interna
#     es loopback, asi que cualquier entrada loopback es de un stream
#     ghostreamy.
# Las entradas que ya corresponden a streams anunciados se descuentan
# primero (asi, dos ventanas desde la misma IP no se pisan el canal).
# Entrada: NUEVOS = "tipo ip puerto visto". Salida: "tipo ip puerto canal visto".
# Valor del campo canal en la salida:
#   nombre   el canal que ve ese stream segun Streaming_list;
#   -        canal desconocido: se anuncia el stream sin canal (tambien si
#            OpenWebIF no respondio o no trajo Streaming_list);
#   !        conexion a ghostreamy SIN stream detras (alguien navegando por su
#            web, la guia, los picons...): NO se anuncia; el bucle principal la
#            devuelve a PEND conservando su contador.
# Las entradas de Streaming_list se reparten primero a las conexiones MAS
# RECIENTES (campo "visto" mayor): si hay un navegador abierto desde antes y
# llega un stream, el canal es del stream. Los campos que sobran en la
# entrada (el contador de ciclos) viajan intactos como ultima columna.
resolver_canales() {
	SL_JSON="$1" ESTADO_ACT="$2" NUEVOS="$3" python3 - <<-'PYEOF'
	import os
	import json
	import ipaddress

	def es_loopback(ip):
	    try:
	        return ipaddress.ip_address(ip).is_loopback
	    except ValueError:
	        return False

	def norm(ip):
	    return ip.split(':')[-1] if ip.startswith('::ffff:') else ip

	# leido_ok: OpenWebIF respondio con un JSON que trae Streaming_list. Solo
	# entonces se puede afirmar que una conexion a ghostreamy no tiene stream.
	leido_ok = False
	try:
	    datos = json.loads(os.environ.get('SL_JSON') or '{}')
	    leido_ok = isinstance(datos, dict) and 'Streaming_list' in datos
	    sl = datos.get('Streaming_list') or ''
	except Exception:
	    sl = ''
	if isinstance(sl, list):
	    sl = '\n'.join(str(x) for x in sl)
	if not isinstance(sl, str):
	    sl = ''

	entradas = []  # [ip, canal, usada]
	for l in sl.splitlines():
	    l = l.strip()
	    if not l:
	        continue
	    if ': ' in l:
	        ip, resto = l.split(': ', 1)
	        ip = norm(ip.strip())
	    else:
	        ip, resto = '', l
	    entradas.append([ip, resto.split(' - ', 1)[0].strip(), False])

	# Devuelve el canal (puede ser '') o None si no hay entrada que case.
	def tomar(via, ip, preferido=''):
	    cands = [e for e in entradas if not e[2] and e[0] != ''
	             and (es_loopback(e[0]) if via == 'ghostreamy' else e[0] == ip)]
	    cands += [e for e in entradas if not e[2] and e[0] == '']
	    if preferido:
	        for e in cands:
	            if e[1] == preferido:
	                e[2] = True
	                return e[1]
	    if cands:
	        cands[0][2] = True
	        return cands[0][1]
	    return None

	for l in os.environ.get('ESTADO_ACT', '').splitlines():
	    c = l.split('\t')
	    if len(c) >= 4:
	        tomar(c[0], c[1], '' if c[3] == '-' else c[3])

	nuevos = []
	for l in os.environ.get('NUEVOS', '').splitlines():
	    c = l.split('\t')
	    if len(c) >= 4:
	        nuevos.append(c)

	def visto(c):
	    try:
	        return int(c[3])
	    except ValueError:
	        return 0

	# Las entradas se reparten primero a las conexiones MAS RECIENTES: si hay
	# una conexion vieja (navegador abierto) y otra nueva (el stream real),
	# el canal es de la nueva.
	resultado = {}
	for i in sorted(range(len(nuevos)), key=lambda i: -visto(nuevos[i])):
	    c = nuevos[i]
	    canal = tomar(c[0], c[1])
	    if canal is None:
	        # '!' = conexion a ghostreamy sin stream detras (no anunciar);
	        # '-' = canal desconocido (se anuncia sin canal, como siempre).
	        canal_txt = '!' if (c[0] == 'ghostreamy' and leido_ok) else '-'
	    else:
	        canal_txt = canal or '-'
	    resultado[i] = canal_txt

	# Salida en el orden original: tipo ip puerto canal visto [n]
	for i, c in enumerate(nuevos):
	    extra = '\t' + c[4] if len(c) > 4 else ''
	    print('%s\t%s\t%s\t%s\t%s%s' % (c[0], c[1], c[2], resultado[i], c[3], extra))
	PYEOF
}

# ============================================================

# CARGA DE CANALES DESDE EL M3U8 DE GHOSTREAMY
#
# Cada canal aparece dos veces en el m3u8 (normal y "?t=transcoding"),
# identificable de forma estable por el atributo tvg-name (el texto
# tras la coma en #EXTINF varía: "Canal " vs "Canal transcoding").
# Se genera canales.tsv (nombre / url normal / url transcodificada) y
# de ahí los ficheros canalnombres / canalurls / canalurlstrans, que
# se consultan por número de línea.

# ============================================================

cargar_canales() {
	python3 - "$GHOSTLIST" > canales.tsv.nuevo 2>/dev/null <<-'PYEOF'
		import re, sys

		path = sys.argv[1]

		try:
		    with open(path, encoding="utf-8", errors="replace") as f:
		        lineas = [l.rstrip("\n") for l in f]
		except Exception:
		    sys.exit(1)

		canales = {}
		orden = []
		i = 0
		while i < len(lineas):
		    linea = lineas[i]
		    if linea.startswith("#EXTINF"):
		        m = re.search(r'tvg-name="([^"]*)"', linea)
		        nombre = m.group(1) if m else None
		        url = lineas[i + 1].strip() if i + 1 < len(lineas) else ""
		        if nombre and url.startswith("http"):
		            if nombre not in canales:
		                g = re.search(r'group-title="([^"]*)"', linea)
		                canales[nombre] = {"normal": "", "trans": "", "grupo": g.group(1) if g else ""}
		                orden.append(nombre)
		            if "t=transcoding" in url:
		                canales[nombre]["trans"] = url
		            else:
		                canales[nombre]["normal"] = url
		        i += 2
		    else:
		        i += 1

		# Un canal que solo trae la URL transcodificada usa esa como normal.
		for nombre in orden:
		    c = canales[nombre]
		    if not c["normal"]:
		        c["normal"], c["trans"] = c["trans"], ""
		    print(f"{nombre}\t{c['normal']}\t{c['trans']}\t{c['grupo']}")
		PYEOF

	# Se escribe todo en temporales y despues se mueve: si algo falla, quedan
	# los ficheros de la carga anterior, enteros y coherentes entre si.
	if [ -s canales.tsv.nuevo ] &&
		cut -f1 canales.tsv.nuevo > canalnombres.nuevo &&
		cut -f2 canales.tsv.nuevo > canalurls.nuevo &&
		cut -f3 canales.tsv.nuevo > canalurlstrans.nuevo &&
		mv canales.tsv.nuevo canales.tsv && mv canalnombres.nuevo canalnombres &&
		mv canalurls.nuevo canalurls && mv canalurlstrans.nuevo canalurlstrans
	then
		IFS=$'\t' read -r _ LISTA_GRUPOS <<< "$(listas_py info canales.tsv)"
		registrar "Canales cargados desde $GHOSTLIST: $(grep -c . canalnombres 2>/dev/null)${LISTA_GRUPOS:+ (grupo $LISTA_GRUPOS)}" \
			"Channels loaded from $GHOSTLIST: $(grep -c . canalnombres 2>/dev/null)${LISTA_GRUPOS:+ (group $LISTA_GRUPOS)}"
		return 0
	else
		rm -f canales.tsv.nuevo canalnombres.nuevo canalurls.nuevo canalurlstrans.nuevo
		[ -s canales.tsv ] && IFS=$'\t' read -r _ LISTA_GRUPOS <<< "$(listas_py info canales.tsv)"
		registrar "ATENCION: no se han podido leer canales de $GHOSTLIST (no existe, esta vacio o tiene un formato inesperado)" \
			"WARNING: no channels could be read from $GHOSTLIST (it does not exist, is empty or has an unexpected format)"
		return 1
	fi
}

# refrescar_lista: lo comun de "actualizar_canales" y del refresco del arranque.
# Con GHOSTLIST_URL descarga la lista; despues la vuelve a leer, ajusta el puerto
# (GHOST_PORT_INT=auto) y compara con lo que habia (listas_py cambios). Deja:
#   REFRESCO       ok, descarga (no se pudo bajar: LISTA_ERROR, LISTA_FALLO) o
#                  lectura (no se pudo leer GHOSTLIST); en los dos fallos se
#                  sigue con la lista que habia
#   REFRESCO_MARCA IGUAL, ORDEN, NUEVA, CAMBIOS, NUMEROS o vacio (sin lista previa)
#   REFRESCO_TEXTO las lineas de cambios para Telegram
refrescar_lista() {
	local puerto_antes cambios
	REFRESCO=""
	REFRESCO_MARCA=""
	REFRESCO_TEXTO=""
	rm -f canales.tsv.antes
	[ -s canales.tsv ] && cp -p canales.tsv canales.tsv.antes
	if [ -n "$GHOSTLIST_URL" ]; then
		if descargar_lista "$GHOSTLIST_URL" "$GHOSTLIST"; then
			registrar "Lista de canales descargada de ghostreamy: $LISTA_CANALES canales" \
				"Channel list downloaded from ghostreamy: $LISTA_CANALES channels"
		else
			registrar "ATENCION: no se ha podido descargar la lista de ghostreamy: $LISTA_ERROR" \
				"WARNING: the ghostreamy list could not be downloaded: $LISTA_ERROR"
			REFRESCO="descarga"
			rm -f canales.tsv.antes
			return 1
		fi
	fi
	if ! cargar_canales; then
		REFRESCO="lectura"
		rm -f canales.tsv.antes
		return 1
	fi
	# Con GHOST_PORT_INT=auto, la lista nueva manda.
	puerto_antes="$GHOST_PORT_INT"
	fijar_puerto_ghost
	[ "$GHOST_PORT_INT" != "$puerto_antes" ] && registrar "ATENCION: el puerto de ghostreamy cambia de $puerto_antes a $GHOST_PORT_INT" \
		"WARNING: the ghostreamy port changes from $puerto_antes to $GHOST_PORT_INT"
	if [ -f canales.tsv.antes ] && cambios=$(listas_py cambios canales.tsv.antes canales.tsv) && [ -n "$cambios" ]; then
		REFRESCO_MARCA=$(printf '%s\n' "$cambios" | head -n 1)
		REFRESCO_TEXTO=$(printf '%s\n' "$cambios" | sed 1d)
		registrar "Cambios en la lista: $REFRESCO_MARCA | $(resumir "$REFRESCO_TEXTO")" \
			"Changes in the list: $REFRESCO_MARCA | $(resumir "$REFRESCO_TEXTO")"
	fi
	rm -f canales.tsv.antes
	REFRESCO="ok"
	return 0
}

# Que hacer cuando el enlace de la lista ya no vale (LISTA_FALLO=enlace).
consejo_enlace() {
	t "Para arreglarlo, copia otra vez la «m3u URL» de la lista en ghostreamy → Listas y ponla con $SCRIPT_PATH --configurar (con el bot parado)." \
		"To fix it, copy the «m3u URL» of the list again in ghostreamy → Lists and set it with $SCRIPT_PATH --setup (with the bot stopped)."
}

# Texto corto de la lista cargada para Telegram: "46 canales, lista «Vk»".
texto_lista_cargada() {
	local n
	n=$(grep -c . canalnombres 2>/dev/null)
	if [ "${n:-0}" -eq 0 ]; then
		t "ningún canal" "no channels"
	else
		t "$n canales${LISTA_GRUPOS:+, lista «$LISTA_GRUPOS»}" "$n channels${LISTA_GRUPOS:+, list «$LISTA_GRUPOS»}"
	fi
}

# ============================================================

# AUTO-ACTUALIZACION DEL PROPIO SCRIPT ("actualizar_botikor")
#
# Descarga la última release de $REPO_GITHUB (con su huella SHA-256, ver
# descargar_verificado), lee su VERSION="X.Y.Z" y la compara con la
# local. Si es más nueva: valida sintaxis del fichero descargado,
# sobreescribe SCRIPT_PATH (la ruta real desde la que se lanzó, ver
# captura al principio del fichero) y relanza con exec, de forma que
# el proceso pasa a correr el código nuevo con el mismo PID.
#
# Si la versión no es más nueva, o falla la descarga/lectura de
# versión/sintaxis, no se toca nada y se informa por Telegram.

# ============================================================

# ============================================================

# INSTALACION DE UN SCRIPT YA DESCARGADO (comun a "actualizar_botikor" y
# "downgrade X")
#
# $1 = fichero descargado, $2 = version que contiene, $3 y $4 = verbo para el
# aviso de Telegram, en espanol y en ingles ("Actualizando" "Updating" /
# "Cambiando" "Switching"). Valida sintaxis, guarda
# copia de seguridad de la version actual en SCRIPT_PATH.anterior, instala y
# relanza con exec. La configuracion no se toca: vive en botikor.conf. Si
# algo falla no se toca el script instalado: borra el fichero descargado y
# devuelve 1. Si todo va bien no vuelve (exec).

# ============================================================

instalar_script_descargado() {
	tmp="$1"
	version_remota="$2"
	verbo=$(t "$3" "$4")

	if ! bash -n "$tmp" 2>/dev/null; then
		registrar "ATENCION: el script descargado (v$version_remota) no pasa bash -n, no se instala" \
			"WARNING: the downloaded script (v$version_remota) does not pass bash -n, not installed"
		telegram "El script descargado (v$version_remota) tiene errores de sintaxis, no lo instalo" \
			"The downloaded script (v$version_remota) has syntax errors, I am not installing it"
		rm -f "$tmp"
		return 1
	fi

	if cp "$SCRIPT_PATH" "$SCRIPT_PATH.anterior" 2>/dev/null; then
		registrar "Copia de seguridad de la v$VERSION en $SCRIPT_PATH.anterior" "Backup of v$VERSION in $SCRIPT_PATH.anterior"
	else
		registrar "ATENCION: no se ha podido guardar copia de seguridad de $SCRIPT_PATH" "WARNING: no backup of $SCRIPT_PATH could be saved"
	fi

	# Copia a un temporal junto al destino y mv: el script instalado nunca
	# queda a medio escribir.
	if ! cp "$tmp" "$SCRIPT_PATH.nuevo" || ! chmod +x "$SCRIPT_PATH.nuevo" || ! mv "$SCRIPT_PATH.nuevo" "$SCRIPT_PATH"; then
		registrar "INSTALACION ABORTADA: no se puede escribir $SCRIPT_PATH" "INSTALLATION ABORTED: cannot write $SCRIPT_PATH"
		telegram "No he podido instalar la v$version_remota (no se puede escribir $SCRIPT_PATH). Sigo en v$VERSION" \
			"I could not install v$version_remota ($SCRIPT_PATH cannot be written). Staying on v$VERSION"
		rm -f "$tmp" "$SCRIPT_PATH.nuevo"
		return 1
	fi
	rm -f "$tmp"

	registrar "Instalada v$version_remota en $SCRIPT_PATH. Relanzando con exec (mismo PID $$)" \
		"Installed v$version_remota in $SCRIPT_PATH. Restarting with exec (same PID $$)"

	telegram "$verbo BOTikor de v$VERSION a v$version_remota. Relanzando..." \
		"$verbo BOTikor from v$VERSION to v$version_remota. Restarting..."

	exec "$SCRIPT_PATH"
}

# ============================================================

# DESCARGA VERIFICADA DE UNA VERSION PUBLICADA (comun a "actualizar_botikor"
# y "downgrade X")
#
# $1 = URL base de una release de GitHub (.../releases/latest/download o
# .../releases/download/vX.Y.Z), $2 = fichero de destino. Descarga
# botikor.sh y botikor.sh.sha256 y comprueba que la huella SHA-256 del
# script coincide con la publicada. Si algo falla, borra lo descargado,
# avisa por Telegram y devuelve 1.
#
# SEGURIDAD: todo va por HTTPS y --proto/--proto-redir impiden que ni
# siquiera una redireccion baje a HTTP, asi que nadie en el camino puede
# cambiar el script. La huella detecta descargas cortadas o corruptas.
# Ninguna de las dos cosas protege si alguien entra en la cuenta de GitHub
# que publica las versiones: esa cuenta debe tener verificacion en dos pasos.

# ============================================================

descargar_verificado() {
	base="$1"
	destino="$2"
	huella_tmp="./botikor_nuevo.sha256"

	rm -f "$destino" "$huella_tmp"

	if ! error_curl=$(curl -fsSL --proto '=https' --proto-redir '=https' --max-time 30 -o "$destino" "$base/botikor.sh" 2>&1) || [ ! -s "$destino" ]; then
		registrar "ATENCION: descarga fallida o fichero vacio ($base/botikor.sh) $(resumir "$error_curl")" \
			"WARNING: download failed or empty file ($base/botikor.sh) $(resumir "$error_curl")"
		telegram "No se ha podido descargar el script ($base/botikor.sh)" "The script could not be downloaded ($base/botikor.sh)"
		rm -f "$destino"
		return 1
	fi

	if ! error_curl=$(curl -fsSL --proto '=https' --proto-redir '=https' --max-time 15 -o "$huella_tmp" "$base/botikor.sh.sha256" 2>&1); then
		registrar "ATENCION: descarga fallida de la huella ($base/botikor.sh.sha256) $(resumir "$error_curl")" \
			"WARNING: download of the checksum failed ($base/botikor.sh.sha256) $(resumir "$error_curl")"
		telegram "No se ha podido descargar la huella SHA-256 del script, así que no lo instalo" \
			"The SHA-256 checksum of the script could not be downloaded, so I am not installing it"
		rm -f "$destino" "$huella_tmp"
		return 1
	fi

	# Formato de sha256sum: "<64 cifras hex>  botikor.sh". Solo cuenta el
	# primer campo de la primera linea.
	huella_publicada=$(tr -d '\r' < "$huella_tmp" | awk 'NR == 1 { print tolower($1) }')
	rm -f "$huella_tmp"

	case "$huella_publicada" in
		*[!0-9a-f]*) huella_publicada="" ;;
	esac

	if [ ${#huella_publicada} -ne 64 ]; then
		registrar "ATENCION: el fichero de huella no contiene un SHA-256 valido. No se instala" \
			"WARNING: the checksum file does not contain a valid SHA-256. Not installed"
		telegram "La huella SHA-256 publicada no es válida, así que no instalo nada. Sigo en v$VERSION" \
			"The published SHA-256 checksum is not valid, so I am not installing anything. Staying on v$VERSION"
		rm -f "$destino"
		return 1
	fi

	huella_real=$(python3 -c 'import hashlib, sys; print(hashlib.sha256(open(sys.argv[1], "rb").read()).hexdigest())' "$destino" 2>/dev/null)

	if [ "$huella_real" != "$huella_publicada" ]; then
		registrar "ATENCION: la huella no coincide (publicada $huella_publicada, descargada ${huella_real:-?}). No se instala" \
			"WARNING: the checksum does not match (published $huella_publicada, downloaded ${huella_real:-?}). Not installed"
		telegram "El script descargado no coincide con su huella SHA-256 (descarga corrupta o alterada), así que no lo instalo. Sigo en v$VERSION" \
			"The downloaded script does not match its SHA-256 checksum (corrupt or tampered download), so I am not installing it. Staying on v$VERSION"
		rm -f "$destino"
		return 1
	fi

	registrar "Descargados $(wc -c < "$destino" 2>/dev/null) bytes; huella SHA-256 correcta ($huella_real)" \
		"Downloaded $(wc -c < "$destino" 2>/dev/null) bytes; SHA-256 checksum correct ($huella_real)"
	return 0
}

# Imprime la VERSION="X.Y.Z" que declara el fichero $1, o nada si no declara
# una con ese formato.
version_de() {
	grep -m1 '^VERSION=' "$1" 2>/dev/null | sed -E 's/^VERSION="?([0-9]+\.[0-9]+\.[0-9]+)"?.*/\1/' | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$'
}

# ============================================================

# VERSION PUBLICADA (aviso de version nueva al arrancar y en "estado")
#
# comprobar_version pregunta a GitHub cual es la ultima release de
# REPO_GITHUB: github.com/<repo>/releases/latest redirige (302) a
# .../releases/tag/vX.Y.Z. Asi no se gasta el limite de 60 consultas por hora
# de la API ni hace falta leer JSON. Solo consulta; no descarga ni instala
# nada (eso lo hace "actualizar_botikor"). Deja:
#   VERSION_PUB    la ultima publicada (X.Y.Z, sin v) o nada
#   VERSION_EST    nueva | al_dia | local_nueva | red | error
#   VERSION_ERROR  el motivo, si no se ha podido saber
# texto_version da el aviso de version nueva para Telegram.

# ============================================================

comprobar_version() {
	local salida rc codigo destino
	VERSION_PUB=""; VERSION_ERROR=""
	salida=$(curl -s --proto '=https' --max-time 15 -o /dev/null -w '%{http_code} %{redirect_url}' \
		"https://github.com/$REPO_GITHUB/releases/latest" 2>/dev/null)
	rc=$?
	codigo=${salida%% *}
	destino=${salida#* }
	if [ "$rc" -ne 0 ] || [ "$codigo" = "000" ]; then
		VERSION_EST="red"
		VERSION_ERROR=$(t "no hay conexión con GitHub" "there is no connection with GitHub")
	elif [ "$codigo" != "301" ] && [ "$codigo" != "302" ]; then
		VERSION_EST="error"
		VERSION_ERROR=$(t "GitHub ha contestado HTTP $codigo" "GitHub has answered HTTP $codigo")
	else
		VERSION_PUB=$(printf '%s\n' "$destino" | sed -nE 's#^.*/releases/tag/v?([0-9]+\.[0-9]+\.[0-9]+)$#\1#p')
		if [ -z "$VERSION_PUB" ]; then
			VERSION_EST="error"
			VERSION_ERROR=$(t "GitHub no dice cuál es la última versión" "GitHub does not say which is the latest version")
		else
			VERSION_EST=$(python3 -c '
import sys
p = lambda v: tuple(int(x) for x in v.split("."))
a, b = p(sys.argv[1]), p(sys.argv[2])
print("nueva" if b > a else ("al_dia" if b == a else "local_nueva"))' "$VERSION" "$VERSION_PUB" 2>/dev/null)
			if [ -z "$VERSION_EST" ]; then
				VERSION_EST="error"
				VERSION_ERROR=$(t "no he podido comparar las versiones (python3 ha fallado)" "I could not compare the versions (python3 has failed)")
			fi
		fi
	fi
	registrar "Version publicada en GitHub: ${VERSION_PUB:+v$VERSION_PUB }($VERSION_EST${VERSION_ERROR:+: $(printf "%s" "$VERSION_ERROR" | sin_tildes)}) | instalada v$VERSION" \
		"Version published on GitHub: ${VERSION_PUB:+v$VERSION_PUB }($VERSION_EST${VERSION_ERROR:+: $VERSION_ERROR}) | installed v$VERSION"
	[ -n "$VERSION_PUB" ]
}

# avisar_version_nueva [siempre]: si la ultima comprobacion ha encontrado una
# version nueva, la dice por Telegram. Sin "siempre", solo si no se ha avisado
# ya de esa misma (VERSION_AVISADA): asi el aviso diario no se repite.
avisar_version_nueva() {
	[ "$VERSION_EST" = "nueva" ] || return 0
	[ "$1" = "siempre" ] || [ "$VERSION_PUB" != "$VERSION_AVISADA" ] || return 0
	telegram "$(texto_version)" && VERSION_AVISADA=$VERSION_PUB
}

# hoy_y_hora: HOY (AAAAMMDD) y HORA (HHMM) sin lanzar ningun proceso, porque
# el bucle lo mira en cada ciclo.
hoy_y_hora() {
	printf -v HOY '%(%Y%m%d)T' -1
	printf -v HORA '%(%H%M)T' -1
}

texto_version() {
	t "Hay una versión nueva: v$VERSION_PUB (tienes v$VERSION). Novedades: https://github.com/$REPO_GITHUB/releases/tag/v$VERSION_PUB${NL}Para instalarla, manda /actualizar_botikor." \
		"There is a new version: v$VERSION_PUB (you have v$VERSION). What's new: https://github.com/$REPO_GITHUB/releases/tag/v$VERSION_PUB${NL}To install it, send /update_botikor."
}

actualizar_botikor() {

	tmp="./botikor_nuevo.sh"
	base="https://github.com/$REPO_GITHUB/releases/latest/download"

	registrar "Actualizacion solicitada. Descargando la ultima version de $base" "Update requested. Downloading the latest version from $base"

	descargar_verificado "$base" "$tmp" || return 1

	version_remota=$(version_de "$tmp")

	if [ -z "$version_remota" ]; then
		registrar "ATENCION: el fichero descargado no tiene una linea VERSION=\"X.Y.Z\" legible" \
			"WARNING: the downloaded file has no readable VERSION=\"X.Y.Z\" line"
		telegram "No se ha podido leer la versión del script remoto" "The version of the remote script could not be read"
		rm -f "$tmp"
		return 1
	fi

	es_mas_nueva=$(python3 - "$VERSION" "$version_remota" <<-'PYEOF' 2>/dev/null
		import sys
		def partes(v):
		    return tuple(int(x) for x in v.split("."))
		print("1" if partes(sys.argv[2]) > partes(sys.argv[1]) else "0")
		PYEOF
	)

	registrar "Version local v$VERSION, version remota v$version_remota" "Local version v$VERSION, remote version v$version_remota"

	if [ "$es_mas_nueva" != "1" ] && [ "$es_mas_nueva" != "0" ]; then
		registrar "ATENCION: no se han podido comparar las versiones (python3 ha fallado)" \
			"WARNING: the versions could not be compared (python3 has failed)"
		telegram "No he podido comparar mi versión (v$VERSION) con la publicada (v$version_remota), así que no actualizo nada." \
			"I could not compare my version (v$VERSION) with the published one (v$version_remota), so I am not updating anything."
		rm -f "$tmp"
		return 1
	fi

	if [ "$es_mas_nueva" != "1" ]; then
		registrar "No se actualiza: la version remota no es mas nueva" "Not updating: the remote version is not newer"
		telegram "BOTikor ya está actualizado (v$VERSION, remota v$version_remota)" \
			"BOTikor is already up to date (v$VERSION, remote v$version_remota)"
		rm -f "$tmp"
		return 0
	fi

	instalar_script_descargado "$tmp" "$version_remota" "Actualizando" "Updating"
}

# ============================================================

# CAMBIO A UNA VERSION CONCRETA ("downgrade X")
#
# Cada vez que se lanza el comando se pide a la API de GitHub la lista de
# releases de $REPO_GITHUB (nunca se reutiliza una copia anterior). Solo
# cuentan las publicadas (no borradores) con etiqueta vX.Y.Z. X puede
# escribirse 1.0.1, v1.0.1 o 101; si sin puntos encaja con varias (1.11.1 y
# 11.1.1), se pide que se escriba con puntos. Si existe, se descarga y se
# instala igual que una actualizacion (huella SHA-256, validacion de
# sintaxis, copia en .anterior, exec), sea
# mas vieja o mas nueva que la instalada.
#
# Como red de seguridad, el script descargado debe declarar la VERSION
# pedida: si no, se aborta. Sin parametro, o con una version que no existe,
# se listan las disponibles. Si la pedida ya es la instalada, no se toca
# nada. La API admite 60 consultas por hora y por IP sin identificarse.

# ============================================================

downgrade_botikor() {
	numero_pedido="$1"
	lista_tmp="./botikor_versiones.tmp"
	tmp="./botikor_nuevo.sh"
	api="https://api.github.com/repos/$REPO_GITHUB/releases?per_page=100"

	registrar "Downgrade solicitado (parametro: '${numero_pedido}'). Consultando $api" \
		"Downgrade requested (parameter: '${numero_pedido}'). Querying $api"

	if ! error_curl=$(curl -fsSL --proto '=https' --proto-redir '=https' --max-time 15 -H 'Accept: application/vnd.github+json' -o "$lista_tmp" "$api" 2>&1) || [ ! -s "$lista_tmp" ]; then
		registrar "ATENCION: consulta fallida o respuesta vacia ($api) $(resumir "$error_curl")" \
			"WARNING: query failed or empty answer ($api) $(resumir "$error_curl")"
		telegram "No se ha podido consultar la lista de versiones en GitHub" "The list of versions on GitHub could not be checked"
		rm -f "$lista_tmp"
		return 1
	fi

	# Una version X.Y.Z por linea, de la mas nueva a la mas vieja.
	versiones=$(python3 - "$lista_tmp" <<-'PYEOF' 2>/dev/null
		import json, re, sys
		try:
		    with open(sys.argv[1], encoding="utf-8") as f:
		        releases = json.load(f)
		except Exception:
		    sys.exit(1)
		if not isinstance(releases, list):
		    sys.exit(1)
		lista = []
		for r in releases:
		    if not isinstance(r, dict) or r.get("draft"):
		        continue
		    m = re.fullmatch(r"v(\d+\.\d+\.\d+)", str(r.get("tag_name", "")))
		    if m and m.group(1) not in lista:
		        lista.append(m.group(1))
		lista.sort(key=lambda v: tuple(int(x) for x in v.split(".")), reverse=True)
		for v in lista:
		    print(v)
		PYEOF
	)
	rc_lista=$?
	rm -f "$lista_tmp"

	if [ "$rc_lista" -ne 0 ]; then
		registrar "ATENCION: la respuesta de la API de GitHub no es una lista de releases (¿limite de consultas?)" \
			"WARNING: the GitHub API answer is not a list of releases (rate limit?)"
		telegram "GitHub no ha devuelto la lista de versiones (quizá por el límite de consultas). Prueba dentro de un rato" \
			"GitHub has not returned the list of versions (maybe because of its rate limit). Try again in a while"
		return 1
	fi

	# Con v delante, como las etiquetas de las releases: v1.0.1, v1.0.0
	disponibles=$(printf '%s\n' "$versiones" | awk 'NF { printf "%sv%s", (n++ ? ", " : ""), $0 }')

	case "$numero_pedido" in
		""|"downgrade"|*[!0-9.vV]*)
			registrar "Downgrade: parametro no valido '${numero_pedido}'. Disponibles: ${disponibles:-(ninguna)}" \
				"Downgrade: invalid parameter '${numero_pedido}'. Available: ${disponibles:-(none)}"
			telegram "Uso: downgrade X (por ejemplo: downgrade v1.0.0)
Versiones disponibles: ${disponibles:-(ninguna)}" \
				"Usage: downgrade X (for example: downgrade v1.0.0)
Available versions: ${disponibles:-(none)}"
			return 1
			;;
	esac

	pedido="${numero_pedido#[vV]}"

	case "$pedido" in
		*.*) version_pedida=$(printf '%s\n' "$versiones" | grep -Fx -- "$pedido") ;;
		*)   version_pedida=$(printf '%s\n' "$versiones" | awk -v k="$pedido" '{ c = $0; gsub(/\./, "", c); if (c == k) print }') ;;
	esac

	if [ -z "$version_pedida" ]; then
		registrar "Downgrade: la version '$numero_pedido' no esta publicada. Disponibles: ${disponibles:-(ninguna)}" \
			"Downgrade: version '$numero_pedido' is not published. Available: ${disponibles:-(none)}"
		telegram "La versión $numero_pedido no existe online. Versiones disponibles: ${disponibles:-(ninguna)}" \
			"Version $numero_pedido does not exist online. Available versions: ${disponibles:-(none)}"
		return 1
	fi

	case "$version_pedida" in
		*$'\n'*)
			ambiguas=$(printf '%s\n' "$version_pedida" | awk 'NF { printf "%sv%s", (n++ ? " " : ""), $0 }')
			registrar "Downgrade: '$numero_pedido' es ambiguo ($ambiguas)" "Downgrade: '$numero_pedido' is ambiguous ($ambiguas)"
			telegram "Hay varias versiones que encajan con $numero_pedido: $ambiguas
Escríbela con puntos, por ejemplo: downgrade v$(printf '%s\n' "$version_pedida" | head -n 1)" \
				"Several versions match $numero_pedido: $ambiguas
Write it with dots, for example: downgrade v$(printf '%s\n' "$version_pedida" | head -n 1)"
			return 1
			;;
	esac

	if [ "$version_pedida" = "$VERSION" ]; then
		registrar "Downgrade: ya se esta en la v$VERSION, no se toca nada" "Downgrade: already on v$VERSION, nothing is changed"
		telegram "Ya estoy en la v$VERSION, no hay nada que cambiar" "I am already on v$VERSION, there is nothing to change"
		return 0
	fi

	base="https://github.com/$REPO_GITHUB/releases/download/v$version_pedida"

	registrar "Downgrade: version v$version_pedida. Descargando de $base" "Downgrade: version v$version_pedida. Downloading from $base"

	descargar_verificado "$base" "$tmp" || return 1

	version_remota=$(version_de "$tmp")

	if [ "$version_remota" != "$version_pedida" ]; then
		registrar "ATENCION: se ha pedido la v$version_pedida pero el fichero descargado declara la v${version_remota:-?}. No se instala" \
			"WARNING: v$version_pedida was requested but the downloaded file declares v${version_remota:-?}. Not installed"
		telegram "El fichero de la versión v$version_pedida declara ser la v${version_remota:-?}, así que no lo instalo. Sigo en v$VERSION" \
			"The file of version v$version_pedida declares itself v${version_remota:-?}, so I am not installing it. Staying on v$VERSION"
		rm -f "$tmp"
		return 1
	fi

	instalar_script_descargado "$tmp" "$version_remota" "Cambiando" "Switching"
}

# ============================================================

# ESTADO DEL BOT ("estado")
#
# Resumen de un vistazo para saber si todo funciona: version, tiempo en
# marcha, si responden OpenWebIF y ghostreamy, como va OSCam, canales,
# streams, IP publica y grabaciones. Solo consulta: no cambia nada. Los tiempos salen de
# /proc/uptime (no del reloj, que sincronizar_hora puede mover).

# ============================================================

segundos_encendido() {
	local up
	read -r up _ < /proc/uptime 2>/dev/null
	printf '%s\n' "${up%%.*}"
}

INICIO_UPTIME=$(segundos_encendido)

# Estado de OSCam (el servidor de claves) para "estado", a partir de su log
# ($OSCAM_LOG; cualquier version de OSCam lo escribe igual). Se miran los
# ultimos OSCAM_VENTANA segundos:
#   - ECM: "found" y "cacheN" son descifrados correctos; "not found",
#     "timeout", "rejected"... son fallos;
#   - lectores: "connect failed" o "disconnected" sin un ECM correcto despues
#     del mismo lector = lector caido;
#   - dvbapi "waiting for matching readers" = el deco espera un lector.
# Sin ECM en la ventana (canal en abierto, standby) no hay alarma: se dice
# cuando fue el ultimo. Imprime las lineas para el mensaje; nunca imprime las
# direcciones de los servidores.
OSCAM_VENTANA=300

estado_oscam() {
	local procesos
	if [ -z "$OSCAM_LOG" ]; then
		decir "OSCam: no se comprueba (OSCAM_LOG vacío en botikor.conf)" "OSCam: not checked (OSCAM_LOG empty in botikor.conf)"
		return 0
	fi
	procesos=$(pgrep oscam 2>/dev/null | grep -c .)
	if [ ! -f "$OSCAM_LOG" ]; then
		if [ "$procesos" -gt 0 ]; then
			decir "OSCam: en marcha, pero no encuentro su log en $OSCAM_LOG (mira OSCAM_LOG en botikor.conf)" \
				"OSCam: running, but I cannot find its log at $OSCAM_LOG (check OSCAM_LOG in botikor.conf)"
		else
			decir "OSCam: NO está en marcha (no hay proceso ni log en $OSCAM_LOG)" \
				"OSCam: NOT running (no process and no log at $OSCAM_LOG)"
		fi
		return 0
	fi
	[ "$procesos" -gt 0 ] || decir "OSCam: ATENCIÓN, no veo el proceso de OSCam en marcha" "OSCam: WARNING, I cannot see the OSCam process running"
	python3 - "$OSCAM_LOG" "$OSCAM_VENTANA" "$IDIOMA" <<-'PYEOF' 2>/dev/null || decir "OSCam: no he podido leer $OSCAM_LOG" "OSCam: I could not read $OSCAM_LOG"
		import os, re, sys, time

		ruta, ventana, idioma = sys.argv[1], int(sys.argv[2]), sys.argv[3]

		# Cada texto en los dos idiomas, como en el resto del bot.
		def T(es, en):
		    return en if idioma == "en" else es
		with open(ruta, "rb") as f:
		    f.seek(max(0, os.path.getsize(ruta) - 400000))
		    texto = f.read().decode("utf-8", "replace")

		re_hora = re.compile(r"^\*?\s*(\d{4}/\d\d/\d\d \d\d:\d\d:\d\d) ")
		re_ecm = re.compile(r"\(ecm\) .*?\): ([a-z][a-z0-9 ]*?) \((\d+) ms\) by (\S+)")
		re_lector = re.compile(r"\(reader\) (\S+) \[\w+\] (connect failed|disconnected)")

		ahora = time.time()
		lineas = []
		for l in texto.splitlines():
		    m = re_hora.match(l)
		    if not m:
		        continue
		    try:
		        t = time.mktime(time.strptime(m.group(1), "%Y/%m/%d %H:%M:%S"))
		    except ValueError:
		        continue
		    lineas.append((t, l))
		if not lineas:
		    print(T("OSCam: el log está vacío", "OSCam: the log is empty"))
		    sys.exit(0)
		# Si el reloj del deco va por detras del log, manda el log.
		ahora = max(ahora, lineas[-1][0])
		desde = ahora - ventana

		def hace(t):
		    s = int(ahora - t)
		    if s < 60:
		        return "%d s" % s
		    if s < 3600:
		        return "%d min" % (s // 60)
		    return "%d h %02d min" % (s // 3600, (s % 3600) // 60)

		ok = 0
		tiempos = []
		fallos = {}
		ultimo = None
		ok_lector = {}
		caida_lector = {}
		esperando = 0
		for t, l in lineas:
		    m = re_ecm.search(l)
		    if m:
		        res, ms, lector = m.group(1).strip(), int(m.group(2)), m.group(3)
		        bueno = res == "found" or res.startswith("cache")
		        ultimo = (t, res, lector)
		        if bueno:
		            ok_lector[lector] = t
		        if t >= desde:
		            if bueno:
		                ok += 1
		                tiempos.append(ms)
		            else:
		                fallos[res] = fallos.get(res, 0) + 1
		        continue
		    m = re_lector.search(l)
		    if m and t >= desde:
		        n, _ = caida_lector.get(m.group(1), (0, 0))
		        caida_lector[m.group(1)] = (n + 1, t)
		        continue
		    if t >= desde and "waiting for matching readers" in l:
		        esperando += 1

		n_fallos = sum(fallos.values())
		total = ok + n_fallos
		minutos = ventana // 60
		lectores_caidos = {r: v for r, v in caida_lector.items() if ok_lector.get(r, 0) < v[1]}

		if total == 0:
		    if ultimo:
		        estado = T("sin descifrar nada en los últimos %d min (último: %s por %s, hace %s)",
		                   "nothing decrypted in the last %d min (last one: %s by %s, %s ago)") % (minutos, ultimo[1], ultimo[2], hace(ultimo[0]))
		    else:
		        estado = T("sin descifrar nada en el log", "nothing decrypted in the log")
		    if lectores_caidos or esperando:
		        estado = T("PROBLEMAS: ", "PROBLEMS: ") + estado
		else:
		    media = sum(tiempos) // len(tiempos) if tiempos else 0
		    fallos_txt = T("%d fallo%s", "%d failure%s") % (n_fallos, "" if n_fallos == 1 else "s")
		    detalle = ", ".join("%s %d" % (k, v) for k, v in sorted(fallos.items(), key=lambda x: -x[1]))
		    if n_fallos == 0 and not lectores_caidos:
		        estado = T("bien (%d descifrados correctos en %d min, media %d ms)",
		                   "fine (%d successful decryptions in %d min, average %d ms)") % (ok, minutos, media)
		    elif ok / total >= 0.8 and ultimo and (ultimo[1] == "found" or ultimo[1].startswith("cache")) and not lectores_caidos:
		        estado = T("bien, con algún fallo (%d correctos y %s en %d min: %s)",
		                   "fine, with some failures (%d successful and %s in %d min: %s)") % (ok, fallos_txt, minutos, detalle)
		    else:
		        estado = T("PROBLEMAS (%d correctos y %s en %d min%s)",
		                   "PROBLEMS (%d successful and %s in %d min%s)") % (ok, fallos_txt, minutos, ": " + detalle if detalle else "")
		        if ultimo:
		            estado += T("; último: %s por %s, hace %s", "; last one: %s by %s, %s ago") % (ultimo[1], ultimo[2], hace(ultimo[0]))
		print("OSCam: " + estado)
		for r, (n, t) in sorted(lectores_caidos.items()):
		    print(T("  Lector %s: no conecta (%d fallo%s de conexión en %d min, el último hace %s)",
		            "  Reader %s: cannot connect (%d connection failure%s in %d min, the last one %s ago)") % (r, n, "" if n == 1 else "s", minutos, hace(t)))
		if esperando:
		    print(T("  El deco está esperando un lector que le dé las claves",
		            "  The box is waiting for a reader to give it the keys"))
		PYEOF
}

# Lista de comandos, en el idioma del bot. Es la unica que ve la persona:
# mantenerla igual que el case del bucle principal y que ARQUITECTURA.md.
enviar_ayuda() {
	telegram "Comandos disponibles:
/lista
/canal X
/canal_local X
/lan
/zap X
/actualizar_canales
/actualizar_botikor
/downgrade X
/log
/estado
/idioma X
/encender
/suspender
/apagar
/parar_stream
/reiniciar_deco
/reiniciar_bot
/exit" \
		"Available commands:
/list
/channel X
/channel_local X
/lan
/zap X
/update_channels
/update_botikor
/downgrade X
/log
/status
/language X
/power_on
/standby
/power_off
/stop_stream
/reboot_box
/restart_bot
/exit"
}

enviar_estado() {
	local ahora txt json estado_webif codigo_ghost n_can origen fecha_lista n_grab libre f
	local n_prueba grupos_prueba marca_prueba

	ahora=$(segundos_encendido)
	duracion_txt $(( ${ahora:-0} - ${INICIO_UPTIME:-0} ))
	txt="BOTikor v$VERSION
$(t "En marcha desde hace $DUR_TXT" "Running for $DUR_TXT")"
	duracion_txt "${ahora:-0}"
	txt="$txt $(t "(deco encendido hace $DUR_TXT)" "(box switched on $DUR_TXT ago)")"

	# OpenWebIF: standby y canal que se esta viendo.
	json=$(curl -s --max-time 5 "${WEBIF_AUTH[@]}" "$WEBIF/api/statusinfo" 2>/dev/null)
	estado_webif=$(printf '%s' "$json" | python3 -c '
import json, sys
en = sys.argv[1] == "en"
try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(1)
if str(d.get("inStandby", "")).lower() == "true":
    print("answers (box in standby)" if en else "responde (deco en standby)")
else:
    # currservice_station es el canal; currservice_name, el programa.
    c = d.get("currservice_station") or ""
    p = d.get("currservice_name") or ""
    if c and p and p != c:
        c = "%s: %s" % (c, p)
    else:
        c = c or p
    if c:
        print(("answers (watching %s)" if en else "responde (viendo %s)") % c)
    else:
        print("answers" if en else "responde")
' "$IDIOMA" 2>/dev/null) || estado_webif=$(t "NO responde en $WEBIF" "does NOT answer at $WEBIF")
	txt="$txt
OpenWebIF: $estado_webif"

	# ghostreamy: cualquier respuesta HTTP (aunque sea 401) es que esta vivo.
	codigo_ghost=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "http://127.0.0.1:$GHOST_PORT_INT/" 2>/dev/null)
	case "$codigo_ghost" in
		""|000) txt="$txt
ghostreamy: $(t "NO responde en el puerto $GHOST_PORT_INT" "does NOT answer on port $GHOST_PORT_INT")" ;;
		*) txt="$txt
ghostreamy: $(t "responde en el puerto $GHOST_PORT_INT" "answers on port $GHOST_PORT_INT")" ;;
	esac

	# OSCam: si se esta descifrando bien (ver estado_oscam).
	txt="$txt
$(estado_oscam)"

	# Canales y de donde salen.
	n_can=$(grep -c . canalnombres 2>/dev/null)
	if [ -n "$GHOSTLIST_URL" ]; then
		origen=$(t "descargada de ghostreamy" "downloaded from ghostreamy")
	else
		origen=$(t "fichero $GHOSTLIST" "file $GHOSTLIST")
	fi
	fecha_lista=$(date -r "$GHOSTLIST" "+$(t '%d/%m %H:%M' '%b %d %H:%M')" 2>/dev/null)
	txt="$txt
$(t "Canales: ${n_can:-0} (${LISTA_GRUPOS:+«$LISTA_GRUPOS», }lista $origen${fecha_lista:+, del $fecha_lista})" \
	"Channels: ${n_can:-0} (${LISTA_GRUPOS:+«$LISTA_GRUPOS», }list $origen${fecha_lista:+, from $fecha_lista})")"

	# El enlace de la lista: se prueba sin tocar la cargada, y se dice si
	# ghostreamy tiene ahora otra cosa (cambios que aun no se han cargado).
	if [ -n "$GHOSTLIST_URL" ]; then
		if bajar_lista "$GHOSTLIST_URL" lista.prueba; then
			IFS=$'\t' read -r n_prueba grupos_prueba <<< "$(listas_py info lista.prueba)"
			marca_prueba=$(listas_py cambios canales.tsv lista.prueba | head -n 1)
			if [ "$marca_prueba" = "IGUAL" ]; then
				txt="$txt
$(t "Enlace de la lista: funciona (${grupos_prueba:+«$grupos_prueba», }$n_prueba canales, igual que la cargada)" \
	"List link: works (${grupos_prueba:+«$grupos_prueba», }$n_prueba channels, same as the loaded one)")"
			else
				txt="$txt
$(t "Enlace de la lista: funciona (${grupos_prueba:+«$grupos_prueba», }$n_prueba canales), pero en ghostreamy ha cambiado: manda /actualizar_canales para cargarla" \
	"List link: works (${grupos_prueba:+«$grupos_prueba», }$n_prueba channels), but it has changed in ghostreamy: send /update_channels to load it")"
			fi
		else
			txt="$txt
$(t "Enlace de la lista: NO funciona: $LISTA_ERROR" "List link: does NOT work: $LISTA_ERROR")"
			[ "$LISTA_FALLO" = "enlace" ] && txt="$txt
$(consejo_enlace)"
		fi
		rm -f lista.prueba
	fi

	txt="$txt
$(t "Streams en curso: ${N_ESTADO:-0}" "Streams in progress: ${N_ESTADO:-0}")"

	# IP publica (la de "canal X").
	obtener_ip_publica
	txt="$txt
$(t "IP pública: ${myip:-no se ha podido consultar}" "Public IP: ${myip:-could not be checked}")"

	# IP local (la de "canal_local").
	detectar_lan
	if elegir_lan; then
		txt="$txt
$(t "IP local: $LAN_IP ($LAN_IFACE)" "Local IP: $LAN_IP ($LAN_IFACE)")"
	else
		txt="$txt
$(t "IP local: ninguna" "Local IP: none")"
	fi

	# Grabaciones: carpeta, cuantas hay y espacio libre.
	if [ -d "$GRABACIONES" ]; then
		n_grab=0
		for f in "$GRABACIONES"/*.ts; do
			[ -e "$f" ] && n_grab=$((n_grab + 1))
		done
		libre=$(df -k "$GRABACIONES" 2>/dev/null | awk 'END { if (NF >= 4) printf "%.1f GB", $(NF-2) / 1048576 }')
		txt="$txt
$(t "Grabaciones: $n_grab en $GRABACIONES${libre:+ (libres $libre)}" "Recordings: $n_grab in $GRABACIONES${libre:+ ($libre free)}")"
	else
		txt="$txt
$(t "Grabaciones: la carpeta $GRABACIONES no existe" "Recordings: the folder $GRABACIONES does not exist")"
	fi

	telegram "$txt"
}

# ============================================================

# Carga inicial de la lista de canales (genera canales.tsv, canalnombres,
# canalurls y canalurlstrans). Si falla (lista inexistente o ilegible) el bot
# arranca igualmente y conserva los canal* de la carga anterior; si nunca hubo
# carga, lista, canal y zap avisan de que no hay canales.
# Si la lista se descarga de ghostreamy y aun no esta en el deco, se baja
# ahora (solo si falta: al arrancar el deco ghostreamy puede ir mas lento que
# el bot; para refrescarla esta actualizar_canales).
if [ -n "$GHOSTLIST_URL" ] && [ ! -s "$GHOSTLIST" ]; then
	if descargar_lista "$GHOSTLIST_URL" "$GHOSTLIST"; then
		registrar "Lista de canales descargada de ghostreamy: $LISTA_CANALES canales" \
			"Channel list downloaded from ghostreamy: $LISTA_CANALES channels"
		fijar_puerto_ghost
	else
		registrar "ATENCION: no se ha podido descargar la lista de ghostreamy: $LISTA_ERROR" \
			"WARNING: the ghostreamy list could not be downloaded: $LISTA_ERROR"
	fi
fi
cargar_canales

# ============================================================

# SINCRONIZACION HORARIA POR NTP (vía Python, pone el reloj del sistema
# directamente con clock_settime; evita líos de formato con `date -s`
# en busybox). Necesita que el script corra como root, que en un deco
# Enigma2 es lo normal.

# ============================================================

sincronizar_hora() {
	intentos=0
	while [ "$intentos" -lt 12 ]
	do
		epoch=$(python3 - <<-'PYEOF' 2>/dev/null
			import socket, struct, ctypes, sys

			def ntp_time(host="pool.ntp.org", port=123, timeout=5):
			    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
			    s.settimeout(timeout)
			    s.sendto(b"\x1b" + 47 * b"\0", (host, port))
			    data, _ = s.recvfrom(48)
			    return struct.unpack("!12I", data)[10] - 2208988800

			class timespec(ctypes.Structure):
			    _fields_ = [("tv_sec", ctypes.c_long), ("tv_nsec", ctypes.c_long)]

			try:
			    t = ntp_time()
			    ts = timespec(int(t), 0)
			    libc = ctypes.CDLL(None, use_errno=True)
			    if libc.clock_settime(0, ctypes.byref(ts)) != 0:
			        sys.exit(1)
			    print(int(t))
			except Exception:
			    sys.exit(1)
			PYEOF
		)
		if [ -n "$epoch" ]; then
			registrar "Hora sincronizada por NTP en el intento $((intentos + 1)): $(date '+%d/%m/%Y %H:%M:%S')" \
				"Time synchronized by NTP on attempt $((intentos + 1)): $(date '+%Y-%m-%d %H:%M:%S')"
			return 0
		fi
		intentos=$((intentos + 1))
		registrar "NTP: intento $intentos sin respuesta, reintento en 5s" "NTP: attempt $intentos without answer, retrying in 5s"
		sleep 5
	done
	registrar "ATENCION: no se ha podido sincronizar la hora tras $intentos intentos. La hora del deco puede estar mal" \
		"WARNING: the time could not be synchronized after $intentos attempts. The box's clock may be wrong"
	return 1
}

# Fecha del aviso de arranque, con el dia de la semana en el idioma del bot
# (date +%a lo da segun el locale del deco, que suele ser ingles).
fecha_arranque() {
	local dias dia
	if en_ingles; then
		date +"%a %Y-%m-%d %H:%M:%S"
	else
		dias=(dom lun mar mié jue vie sáb)
		dia=$(date +%w)
		printf '%s %s\n' "${dias[${dia:-0}]}" "$(date +"%d/%m/%Y %H:%M:%S")"
	fi
}

if sincronizar_hora
then
	hora_ok=1
else
	hora_ok=0
fi
fechainicio=$(fecha_arranque)

# epoch_inicio: instante de arranque, tomado DESPUES de sincronizar la hora (si
# no, un salto de reloj falsearia el calculo). Lo usan apagar y reiniciar_deco
# para su proteccion de 120 s.
epoch_inicio=$(date +%s)

# IP publica (una sola consulta al arrancar: queda en cache y en el log) e IP
# local (ver IP LOCAL). Las dos van en el aviso de arranque, con la lista de
# interfaces si hay mas de una.
obtener_ip_publica
detectar_lan
elegir_lan

# VERSION NUEVA: al arrancar, si hay una se dice en el aviso de arranque. Si no
# hay conexion con GitHub (el deco suele tener la red antes que internet), se
# reintenta cada VERSION_ESPERA segundos, hasta VERSION_INTENTOS veces, y solo
# se avisa si aparece una nueva. Ademas se mira una vez al dia, a partir de las
# VERSION_HORA (HHMM; si falla, cada hora), y se avisa una sola vez de cada
# version (VERSION_AVISADA). Ver el final del bucle principal.
VERSION_INTENTOS=6
VERSION_ESPERA=300
VERSION_HORA=1200
VERSION_AVISADA=""
version_intento=1
version_cuando=-1
version_dia=""
version_diaria_cuando=0
if comprobar_version; then
	hoy_y_hora
	[ "$HORA" -ge "$VERSION_HORA" ] && version_dia=$HOY
fi
[ "$VERSION_EST" = "red" ] && version_cuando=$((SECONDS + VERSION_ESPERA))

if [ "$hora_ok" = 1 ]; then
	aviso_inicio=$(t "BOTikor v$VERSION iniciado. $fechainicio" "BOTikor v$VERSION started. $fechainicio")
else
	aviso_inicio=$(t "BOTikor v$VERSION iniciado (aviso: no se pudo sincronizar la hora por internet). $fechainicio" \
		"BOTikor v$VERSION started (warning: the time could not be synchronized over the Internet). $fechainicio")
fi
aviso_inicio="$aviso_inicio
$(t "IP pública (WAN): ${myip:-no se ha podido consultar}" "Public IP (WAN): ${myip:-could not be checked}")
$(t "IP local (LAN): ${LAN_IP:-ninguna}${LAN_IFACE:+ ($LAN_IFACE)}" "Local IP (LAN): ${LAN_IP:-none}${LAN_IFACE:+ ($LAN_IFACE)}")"
if [ "$(printf '%s\n' "$LAN_LISTA" | grep -c .)" -gt 1 ]; then
	aviso_inicio="$aviso_inicio
Interfaces:
$(texto_lan)"
fi
aviso_inicio="$aviso_inicio
$(t "Canales: $(texto_lista_cargada)" "Channels: $(texto_lista_cargada)")"
if [ "$VERSION_EST" = "nueva" ]; then
	aviso_inicio="$aviso_inicio$NL$NL$(texto_version)"
	VERSION_AVISADA=$VERSION_PUB
fi
# Lo que no funciona se dice ya en el aviso de arranque, no solo en el log.
if [ ! -s canalnombres ]; then
	if [ -n "$GHOSTLIST_URL" ]; then
		aviso_inicio="$aviso_inicio
$(t "ATENCIÓN: no hay lista de canales${LISTA_ERROR:+ ($LISTA_ERROR)}. Vuelvo a intentar descargarla dentro de un minuto." \
	"WARNING: there is no channel list${LISTA_ERROR:+ ($LISTA_ERROR)}. I will try to download it again in a minute.")"
	else
		aviso_inicio="$aviso_inicio
$(t "ATENCIÓN: no hay lista de canales: copia la lista en $GHOSTLIST y manda /actualizar_canales." \
	"WARNING: there is no channel list: copy the list to $GHOSTLIST and send /update_channels.")"
	fi
fi
if [ ! -d "$GRABACIONES" ]; then
	aviso_inicio="$aviso_inicio
$(t "ATENCIÓN: la carpeta de grabaciones $GRABACIONES no existe (¿disco sin montar?): no avisaré de grabaciones hasta que aparezca." \
	"WARNING: the recordings folder $GRABACIONES does not exist (disk not mounted?): there will be no recording alerts until it appears.")"
fi
telegram "$aviso_inicio"

# REFRESCO DE LA LISTA AL ARRANCAR: con GHOSTLIST_URL, pasado un minuto (al
# encender el deco ghostreamy arranca despues que el bot) se vuelve a descargar
# la lista, para que lo cambiado en ghostreamy llegue sin tener que pedirlo. Si
# ghostreamy aun no responde se reintenta cada minuto, hasta REFRESCO_INTENTOS
# veces. Solo se avisa por Telegram si la lista ha cambiado o si no se ha podido
# bajar (ver el final del bucle principal).
REFRESCO_INTENTOS=5
refresco_intento=0
refresco_cuando=-1
[ -n "$GHOSTLIST_URL" ] && refresco_cuando=$((SECONDS + 60))

# Varias IP locales igual de buenas y ninguna elegida en botikor.conf: se
# pregunta cual usar. El bot no se para a esperar: sigue con la provisional y
# la respuesta (/lan_N) la atiende el comando lan cuando llegue.
if [ "$LAN_DUDA" = 1 ] && [ "$INTERFAZ_LAN" = "auto" ]; then
	registrar "Varias IP locales posibles: se pregunta por Telegram cual usar (provisional: $LAN_IFACE $LAN_IP)" \
		"Several possible local IPs: asking in Telegram which one to use (provisional: $LAN_IFACE $LAN_IP)"
	telegram "El deco tiene varias IP locales que pueden valer para /canal_local:
$(texto_lan enlaces)
Mientras tanto uso $LAN_IFACE. Toca la que prefieras: la guardo en $CONF y no te lo vuelvo a preguntar (puedes cambiarla cuando quieras con /lan)." \
		"The box has several local IPs that could do for /channel_local:
$(texto_lan enlaces)
Meanwhile I am using $LAN_IFACE. Tap the one you prefer: I save it in $CONF and won't ask again (you can change it at any time with /lan)."
fi

registrar "Entrando en el bucle principal (sondeo largo a Telegram, espera de 5s)" "Entering the main loop (long polling to Telegram, 5s wait)"

# ==========================================================================
# BUCLE PRINCIPAL (un ciclo cada ~5 s)
# ==========================================================================
# Cada vuelta hace, en este orden:
#   1. SONDEO DE TELEGRAM: getUpdates?offset=$OFFSET&timeout=$ESPERA_TG. Es un
#      sondeo largo: Telegram contesta en cuanto llega un mensaje, o a los
#      ESPERA_TG segundos si no llega ninguno. Esa espera es la pausa del
#      ciclo (no hay sleep), asi que un comando se contesta al momento. Por
#      cada mensaje nuevo: guarda el offset, comprueba que viene del chat
#      autorizado ($ID) y lo despacha en "case $comando in".
#   2. DETECCION DE NUEVAS GRABACIONES (mas abajo).
#   3. DETECCION DE STREAMING: altas y bajas, leyendo /proc/net/tcp (mas abajo).
#   4. Refresco de la lista tras el arranque y latido en el log cada ~30 min.
# Los comandos se ejecutan de forma SINCRONA dentro del bucle: mientras uno
# tarda no se vigila nada mas. No hay procesos en segundo plano, a proposito.
# ==========================================================================
ESPERA_TG=5
conflicto_tg=0
token_malo=0
caida_desde=0
caida_hora=""
while [ "$errore" -eq 0 ]
do

inicio_ciclo=$SECONDS
UPDATES=$(curl -s --max-time 20 "https://api.telegram.org/bot$TOKEN/getUpdates?offset=$OFFSET&timeout=$ESPERA_TG")
rc_updates=$?

# MENSAJES: una linea por mensaje nuevo, "offset<TAB>chat<TAB>texto" (offset =
# update_id + 1; el texto en una sola linea, o "null" si no es texto). Una sola
# llamada a python3, y solo si ha llegado algo (lo normal es {"ok":true,"result":[]}).
case "$UPDATES" in
	*'"result":[]'*) MENSAJES=""; NUM_UPDATES=0 ;;
	*)
		if MENSAJES=$(printf '%s' "$UPDATES" | python3 -c '
import json, sys
d = json.load(sys.stdin)
if not d.get("ok"):
    sys.exit(1)
for u in d.get("result", []):
    m = u.get("message") or {}
    texto = m.get("text")
    texto = "null" if texto is None else " ".join(str(texto).split()) or "null"
    print("%d\t%s\t%s" % (u.get("update_id", 0) + 1, m.get("chat", {}).get("id", ""), texto))
' 2>/dev/null); then
			NUM_UPDATES=$(printf '%s' "$MENSAJES" | grep -c .)
		else
			NUM_UPDATES=""
		fi
		;;
esac

# Vigilancia de la conexion con Telegram. Se registra el primer fallo y
# despues uno de cada 60 ciclos (~5 min), para no llenar el log si el
# deco se queda sin internet una noche entera. Si la caida dura 5 minutos o
# mas, al volver se avisa por Telegram de cuanto ha durado.
# Telegram contesta {"ok":false,"error_code":N,...}. 409: otro programa esta
# leyendo los mensajes de este bot (otro BOTikor con el mismo token, en este
# deco o en otro). 401/404: el token ya no vale (revocado en @BotFather). No
# son cortes de conexion: tienen su propio aviso.
codigo_tg=""
case "$UPDATES" in
	*'"ok":false'*) codigo_tg=$(printf '%s' "$UPDATES" | sed -nE 's/.*"error_code": *([0-9]+).*/\1/p') ;;
esac

if [ "$codigo_tg" = "409" ]; then

	conflicto_tg=$((conflicto_tg + 1))
	if [ "$conflicto_tg" -eq 1 ]; then
		registrar "ATENCION: Telegram contesta 409: otro programa esta leyendo los mensajes de este bot (¿otro BOTikor con el mismo token?)" \
			"WARNING: Telegram answers 409: another program is reading the messages of this bot (another BOTikor with the same token?)"
		telegram "Ojo: otro programa está leyendo los mensajes de este bot (Telegram contesta «409 Conflict»). Mientras siga así, puede que no te conteste o que conteste a medias. ¿Hay otro BOTikor en marcha con el mismo token, en este deco o en otro?" \
			"Watch out: another program is reading the messages of this bot (Telegram answers «409 Conflict»). While it lasts, I may not answer you, or only partly. Is there another BOTikor running with the same token, on this box or another one?"
	elif [ $((conflicto_tg % 720)) -eq 0 ]; then
		registrar "Sigue el conflicto 409 con otro programa ($conflicto_tg ciclos)" "The 409 conflict with another program goes on ($conflicto_tg cycles)"
	fi
	[ $((SECONDS - inicio_ciclo)) -lt "$ESPERA_TG" ] && sleep "$ESPERA_TG"

elif [ "$codigo_tg" = "401" ] || [ "$codigo_tg" = "404" ]; then

	# Sin token valido tampoco se puede avisar por Telegram: solo el log.
	token_malo=$((token_malo + 1))
	if [ "$token_malo" -eq 1 ] || [ $((token_malo % 60)) -eq 0 ]; then
		registrar "ATENCION: Telegram rechaza el TOKEN (HTTP $codigo_tg): ya no vale (¿revocado o cambiado en @BotFather?). Pon el nuevo con: /etc/init.d/botikor stop; $SCRIPT_PATH --configurar. Sigo intentandolo cada minuto" \
			"WARNING: Telegram rejects the TOKEN (HTTP $codigo_tg): it is no longer valid (revoked or changed in @BotFather?). Set the new one with: /etc/init.d/botikor stop; $SCRIPT_PATH --setup. I keep trying every minute"
	fi
	sleep 60

elif [ -z "$UPDATES" ] || [ -z "$NUM_UPDATES" ] || printf '%s' "$UPDATES" | grep -q '"ok":false'; then

	fallos_red=$((fallos_red + 1))
	if [ "$fallos_red" -eq 1 ]; then
		caida_desde=$SECONDS
		caida_hora=$(date '+%H:%M')
	fi

	if [ "$fallos_red" -eq 1 ] || [ $((fallos_red % 60)) -eq 0 ]; then
		registrar "ATENCION: getUpdates sin respuesta valida (fallo consecutivo $fallos_red, curl rc=$rc_updates) -> $(resumir "$UPDATES")" \
			"WARNING: getUpdates without a valid answer (consecutive failure $fallos_red, curl rc=$rc_updates) -> $(resumir "$UPDATES")"
	fi

	# Sin la espera de Telegram, el ciclo no puede dar vueltas sin pausa.
	[ $((SECONDS - inicio_ciclo)) -lt "$ESPERA_TG" ] && sleep "$ESPERA_TG"

elif [ "$fallos_red" -gt 0 ]; then

	registrar "Conexion con Telegram recuperada tras $fallos_red ciclos fallidos" \
		"Connection with Telegram recovered after $fallos_red failed cycles"
	if [ $((SECONDS - caida_desde)) -ge 300 ]; then
		duracion_txt $((SECONDS - caida_desde))
		telegram "He estado $DUR_TXT sin conexión con Telegram (desde las $caida_hora). Ya vuelvo a estar conectado." \
			"I have been without a connection to Telegram for $DUR_TXT (since $caida_hora). I am connected again."
	fi
	fallos_red=0

fi

if [ -z "$codigo_tg" ] && [ -n "$NUM_UPDATES" ]; then
	if [ "$conflicto_tg" -gt 0 ]; then
		registrar "Fin del conflicto 409 tras $conflicto_tg ciclos" "End of the 409 conflict after $conflicto_tg cycles"
		telegram "Ya no hay ningún otro programa leyendo los mensajes de este bot: vuelvo a funcionar con normalidad." \
			"There is no other program reading the messages of this bot any more: I am working normally again."
		conflicto_tg=0
	fi
	if [ "$token_malo" -gt 0 ]; then
		registrar "Telegram vuelve a aceptar el TOKEN tras $token_malo intentos" "Telegram accepts the TOKEN again after $token_malo attempts"
		token_malo=0
	fi
fi

NUM_UPDATES=${NUM_UPDATES:-0}


if [ "$NUM_UPDATES" -gt 0 ]
then

	# Por el descriptor 3: asi ningun comando que lea la entrada estandar se
	# puede comer los mensajes que quedan. Se lee en m_offset y no en OFFSET:
	# al llegar al final, read vacia sus variables, y OFFSET tiene que durar.
	while IFS=$'\t' read -r -u 3 m_offset CHAT_ID MESSAGE
	do

		[ -n "$m_offset" ] || continue
		OFFSET="$m_offset"

		# Se guarda YA, antes de ejecutar el comando: si el comando es
		# "apagar" y corta la corriente, al reiniciar el script ya
		# partimos de este offset y Telegram no reenvía el mensaje.
		echo "$OFFSET" > "$OFFSET_FILE"


		# Solo aceptar mensajes de tu ID de Telegram

		if [ "$CHAT_ID" != "$ID" ]; then
			registrar "Mensaje IGNORADO (viene del chat ID $CHAT_ID, que no es el autorizado)" \
				"Message IGNORED (it comes from chat ID $CHAT_ID, which is not the authorized one)"
			continue
		fi


		if [ "$MESSAGE" != "null" ]; then

			registrar "Mensaje recibido: $(resumir "$MESSAGE") | offset guardado: $OFFSET" \
				"Message received: $(resumir "$MESSAGE") | offset saved: $OFFSET"

			# Troceado del mensaje: comando = primera palabra (con o sin "/" delante) y
			# numero = segunda palabra (el parametro: numero de canal, version...).
			# OJO: si el mensaje no tiene espacios, "cut -f 2" devuelve la linea entera, es
			# decir, $numero == $MESSAGE. Por eso los comandos con parametro validan que sea
			# numerico y, si no, explican su uso. El comando se pasa a minusculas: el
			# teclado del movil suele poner mayuscula inicial ("Lista").
			comando=$(echo "$MESSAGE" | cut -d ' ' -f 1)
			comando="${comando#/}"
			comando=$(printf '%s' "$comando" | tr '[:upper:]' '[:lower:]')
			numero=$(echo "$MESSAGE" | cut -d ' ' -f 2)


			# DESPACHO DE COMANDOS. Cada comando tiene un nombre en espanol y otro en
			# ingles (lista|list, canal|channel...): se aceptan los dos sea cual sea el
			# IDIOMA, y la ayuda y los mensajes muestran los del idioma elegido. Los
			# nombres de cada idioma estan en ARQUITECTURA.md ("Comandos").
			# Para ANADIR uno:
			#   1. Nueva rama aqui, con sus dos nombres en minusculas y de UNA palabra
			#      (con _ si hace falta: Telegram solo vuelve clicables letras, cifras y _).
			#   2. Anadirlo a los dos textos de ayuda de la rama final "*)".
			#   3. registrar al entrar y telegram con el resultado, en los dos idiomas.
			#   4. Si es destructivo (apagar, reiniciar...), copiar la proteccion de 120 s
			#      de apagar: evita que un mensaje viejo reentregado por Telegram actue.
			#   5. Si lleva parametro, validar que sea numerico (ver canal y zap).
			#   6. Subir VERSION.
			case $comando in


				# lista: canales numerados. El numero de cada canal es su posicion en
				# canalnombres (la misma linea en canalurls y canalurlstrans) y es el que
				# esperan canal y zap. Va en <pre> (telegram_html) para que las columnas
				# alineen.
				"lista"|"list")

					if [ ! -s canalnombres ]; then
						registrar "Comando 'lista': no hay canales cargados" "Command 'list': no channels loaded"
						telegram "No hay lista de canales cargada. Prueba /actualizar_canales" \
							"No channel list loaded. Try /update_channels"
					else
						n_canales=$(grep -c . canalnombres)
						registrar "Comando 'lista': enviando $n_canales canales" "Command 'list': sending $n_canales channels"

						# Ancho fijo para el numero (2 en 1-99, 3 en 100-999...),
						# asi la columna del nombre siempre empieza en la misma
						# posicion. El <pre> (ver telegram_html) es lo que hace
						# que ese relleno se vea realmente alineado.
						ancho=${#n_canales}
						# El ancho va horneado en la propia cadena de formato
						# (p.ej. "%2d  %s\n"): el busybox awk del deco no
						# soporta "%*d" (ancho tomado de un argumento).
						# printf -v (no un $(...)) para que el \n final no se
						# recorte al capturarlo.
						printf -v formato '%%%dd  %%s\n' "$ancho"
						listac=$(awk -v formato="$formato" '{ printf formato, NR, $0 }' canalnombres)

						# Telegram admite 4096 caracteres por mensaje: si la lista no
						# cabe, se manda en varios, cortando siempre entre lineas.
						# Se mide el texto ya escapado (&amp; cuenta mas que el "&"
						# que vera la persona), asi que nunca se pasa.
						trozo=""
						trozos=0
						trozos_mal=0
						while IFS= read -r linea; do
							if [ -n "$trozo" ] && [ $(( ${#trozo} + ${#linea} + 1 )) -gt 3800 ]; then
								trozos=$((trozos + 1))
								telegram_html "<pre>${trozo%$'\n'}</pre>" || trozos_mal=$((trozos_mal + 1))
								trozo=""
							fi
							trozo+="$linea"$'\n'
						done <<< "$(escapar_html "$listac")"
						if [ -n "$trozo" ]; then
							trozos=$((trozos + 1))
							telegram_html "<pre>${trozo%$'\n'}</pre>" || trozos_mal=$((trozos_mal + 1))
						fi
						# Si Telegram rechaza algun trozo, la lista llega a medias:
						# que se sepa.
						if [ "$trozos_mal" -gt 0 ]; then
							telegram "Ojo: la lista no ha llegado entera (Telegram ha rechazado $trozos_mal de $trozos mensajes). Prueba otra vez con /lista; si sigue pasando, mira el log." \
								"Note: the list has not arrived complete (Telegram has rejected $trozos_mal of $trozos messages). Try /list again; if it keeps happening, check the log."
						fi
					fi

				;;


				# downgrade X: instala la version X. Todo esta en downgrade_botikor(); sin X (o
				# con una X inexistente) lista las versiones disponibles.
				"downgrade")

					downgrade_botikor "$numero"

				;;


				# actualizar_canales: con GHOSTLIST_URL descarga la lista de ghostreamy;
				# despues vuelve a LEER lista.m3u8 y rehace canales.tsv y canal*. Si la
				# descarga o la lectura fallan se conservan los ficheros de la carga anterior.
				"actualizar_canales"|"update_channels")

					registrar "Comando 'actualizar_canales'" "Command 'update_channels'"

					# Ver refrescar_lista. Si falla, se sigue con la lista que habia.
					# La respuesta dice siempre que lista es y que ha cambiado: si no
					# ha cambiado nada, puede que se haya editado otra lista.
					if refrescar_lista; then
						respuesta=$(t "Lista de canales ${GHOSTLIST_URL:+descargada de ghostreamy y }recargada: $(texto_lista_cargada)." \
							"Channel list ${GHOSTLIST_URL:+downloaded from ghostreamy and }reloaded: $(texto_lista_cargada).")
						[ -n "$REFRESCO_TEXTO" ] && respuesta="$respuesta$NL$REFRESCO_TEXTO"
						if [ "$REFRESCO_MARCA" = "IGUAL" ] && [ -n "$GHOSTLIST_URL" ]; then
							respuesta="$respuesta$NL$NL$(t "Si esperabas cambios, mira que los hayas hecho en la lista ${LISTA_GRUPOS:+«$LISTA_GRUPOS» }de ghostreamy: es la que descargo yo. Si querías otra, copia su «m3u URL» en ghostreamy → Listas y ponla con $SCRIPT_PATH --configurar." \
								"If you expected changes, check that you made them in the ghostreamy list${LISTA_GRUPOS:+ «$LISTA_GRUPOS»}: it is the one I download. If you wanted another one, copy its «m3u URL» in ghostreamy → Lists and set it with $SCRIPT_PATH --setup.")"
						fi
						telegram "$respuesta"
					elif [ "$REFRESCO" = "descarga" ]; then
						respuesta=$(t "No he podido descargar la lista de ghostreamy: $LISTA_ERROR.
Sigo con la que tenía ($(texto_lista_cargada))." \
							"I could not download the ghostreamy list: $LISTA_ERROR.
I keep the one I had ($(texto_lista_cargada)).")
						[ "$LISTA_FALLO" = "enlace" ] && respuesta="$respuesta$NL$NL$(consejo_enlace)"
						telegram "$respuesta"
					else
						telegram "No he podido leer los canales de $GHOSTLIST (no existe, está vacío o tiene un formato que no entiendo). Sigo con la lista que tenía ($(texto_lista_cargada))." \
							"I could not read the channels of $GHOSTLIST (it does not exist, is empty or has a format I do not understand). I keep the list I had ($(texto_lista_cargada))."
					fi

				;;


				# actualizar_botikor: ver actualizar_botikor(). Si hay una version mas nueva no
				# vuelve de la funcion (exec).
				"actualizar_botikor"|"update_botikor")

					actualizar_botikor

				;;


				# canal X: da la URL publica del canal X (y la transcodificada si la lista la
				# trae) para abrirla fuera de casa (VLC, Kodi...). Cambia "IP-local:INT" por
				# "IP-publica:EXT" (ver GHOST_PORT_EXT). Necesita la IP publica y el puerto
				# abierto en el router. Ver enviar_canal.
				"canal"|"channel")

					enviar_canal publica "$numero"

				;;


				# canal_local X: lo mismo con la IP del deco en la red de casa y el puerto
				# interno (ver IP LOCAL y enviar_canal). Tambien vale con guion.
				"canal_local"|"channel_local"|"canal-local"|"channel-local")

					enviar_canal local "$numero"

				;;


				# lan: lista las IP locales del deco y cual usa canal_local. "lan_N" (o
				# "lan N") elige la N de esa lista, "lan eth0" una interfaz por su nombre, y
				# "lan_auto" deja que la elija el bot. La eleccion se guarda en INTERFAZ_LAN
				# (solo esa linea de botikor.conf, ver cambiar_clave_conf). Es tambien la
				# respuesta a la pregunta del arranque cuando hay varias posibles.
				"lan"|lan_*)

					eleccion="${comando#lan}"
					eleccion="${eleccion#_}"
					[ -z "$eleccion" ] && [ "$numero" != "$MESSAGE" ] && eleccion="$numero"
					detectar_lan
					elegir_lan
					iface_nueva=""

					case "$eleccion" in
						"")
							;;
						auto|AUTO|Auto)
							iface_nueva="auto"
							;;
						*[!0-9]*)
							printf '%s\n' "$LAN_LISTA" | cut -f 1 | grep -qxF -- "$eleccion" && iface_nueva="$eleccion"
							;;
						*)
							eleccion=$(numero_canal "$eleccion")
							[ "$eleccion" != 0 ] && iface_nueva=$(printf '%s\n' "$LAN_LISTA" | grep . | sed "${eleccion}q;d" | cut -f 1)
							;;
					esac

					if [ -z "$eleccion" ]; then

						registrar "Comando 'lan': $LAN_IFACE $LAN_IP (INTERFAZ_LAN=$INTERFAZ_LAN)" \
							"Command 'lan': $LAN_IFACE $LAN_IP (INTERFAZ_LAN=$INTERFAZ_LAN)"
						if [ -z "$LAN_LISTA" ]; then
							telegram "El deco no tiene ahora ninguna IP local." "The box has no local IP right now."
						elif [ "$INTERFAZ_LAN" = "auto" ]; then
							telegram "IP locales del deco:
$(texto_lan enlaces)
La elijo yo (/lan_auto). Toca otra para usarla siempre en /canal_local." \
								"Local IPs of the box:
$(texto_lan enlaces)
I choose it myself (/lan_auto). Tap another one to always use it in /channel_local."
						else
							telegram "IP locales del deco:
$(texto_lan enlaces)
Elegida en $CONF: $INTERFAZ_LAN. Toca otra para cambiarla, o /lan_auto para que la elija yo." \
								"Local IPs of the box:
$(texto_lan enlaces)
Chosen in $CONF: $INTERFAZ_LAN. Tap another one to change it, or /lan_auto to let me choose."
						fi

					elif [ -z "$iface_nueva" ]; then

						registrar "Comando 'lan': no hay ninguna interfaz '$eleccion'" "Command 'lan': there is no interface '$eleccion'"
						telegram "No hay ninguna IP local con ese número o nombre ($eleccion). Pide /lan para ver la lista" \
							"There is no local IP with that number or name ($eleccion). Send /lan to see the list"

					elif ! cambiar_clave_conf INTERFAZ_LAN "$iface_nueva"; then

						registrar "ATENCION: no se ha podido guardar INTERFAZ_LAN=$iface_nueva en $(pwd)/$CONF" \
							"WARNING: INTERFAZ_LAN=$iface_nueva could not be saved in $(pwd)/$CONF"
						telegram "No he podido guardar la elección en $CONF, así que no la cambio" \
							"I could not save the choice in $CONF, so I am not changing it"

					else

						INTERFAZ_LAN="$iface_nueva"
						elegir_lan
						registrar "INTERFAZ_LAN=$INTERFAZ_LAN guardado en $(pwd)/$CONF: $LAN_IFACE $LAN_IP" \
							"INTERFAZ_LAN=$INTERFAZ_LAN saved in $(pwd)/$CONF: $LAN_IFACE $LAN_IP"
						if [ "$INTERFAZ_LAN" = "auto" ]; then
							telegram "Hecho: la IP local la elijo yo. Ahora uso $LAN_IP ($LAN_IFACE)." \
								"Done: I choose the local IP myself. Now I am using $LAN_IP ($LAN_IFACE)."
						else
							telegram "Hecho: /canal_local usará siempre $LAN_IP ($LAN_IFACE). Guardado en $CONF." \
								"Done: /channel_local will always use $LAN_IP ($LAN_IFACE). Saved in $CONF."
						fi

					fi

				;;


				# zap X: pone el deco en el canal X. Truco: pide 3 s de stream a ghostreamy por
				# la URL local. Cambia el canal del deco SOLO si el usuario de ghostreamy tiene
				# activado "Forzar zap antes de reproducir un canal" Y el deco tiene activado
				# "zap before streaming" en OpenWebIF (sin ambos, ghostreamy abre un stream
				# aparte y el deco no se mueve). No necesita IP publica.
				"zap")

					case "$numero" in

						""|*[!0-9]*)

							registrar "Comando 'zap': falta o no es valido el numero de canal ('$numero')" \
								"Command 'zap': the channel number is missing or not valid ('$numero')"
							telegram "Uso: zap X (por ejemplo: zap 3). Pide 'lista' para ver los números disponibles" \
								"Usage: zap X (for example: zap 3). Send 'list' to see the available numbers"

						;;

						*)

							numero=$(numero_canal "$numero")
							urlbase=$(sed "${numero}q;d" canalurls 2>/dev/null)
							nombrezap=$(sed "${numero}q;d" canalnombres 2>/dev/null)
							[ "$numero" = 0 ] && urlbase=""

							if [ -z "$urlbase" ]; then

								registrar "Comando 'zap $numero': no existe ese numero" "Command 'zap $numero': that number does not exist"
								telegram "No existe ese número de canal. Pide 'lista' para ver los disponibles" \
									"That channel number does not exist. Send 'list' to see the available ones"

							else

								# Consumo corto del stream: como ghostreamy y Enigma2
								# tienen "zap before stream", esto ya provoca el
								# cambio real de canal en el deco. --max-time corta
								# la conexión por sí solo (sin depender de `timeout`,
								# que en algunos builds de busybox no existe).
								# Despues se pregunta a OpenWebIF en que canal
								# esta el deco, para confirmar el cambio.
								registrar "Comando 'zap $numero' -> $nombrezap" "Command 'zap $numero' -> $nombrezap"

								canal_actual && antes_zap="$CANAL_ACTUAL" || antes_zap=""
								codigo_zap=$(curl -s --max-time 3 -o /dev/null -w '%{http_code}' "$urlbase")
								rc_zap=$?

								# rc 28 es el corte por --max-time: aqui es lo
								# normal. Si ghostreamy tarda en contestar no hay
								# codigo HTTP (000): decide la comprobacion del canal.
								if { [ "$rc_zap" -eq 28 ] || [ "$rc_zap" -eq 0 ]; } && { [ "$codigo_zap" = 200 ] || [ "$codigo_zap" = 000 ]; }; then
									registrar "Zap: stream pedido (curl rc=$rc_zap, HTTP $codigo_zap)" "Zap: stream requested (curl rc=$rc_zap, HTTP $codigo_zap)"
									sleep 2
									if ! canal_actual; then
										registrar "Zap: no se puede comprobar el canal (OpenWebIF no responde)" "Zap: the channel cannot be checked (OpenWebIF does not answer)"
										telegram "Zap a $nombrezap pedido, pero no he podido comprobar en OpenWebIF si el deco ha cambiado de canal." \
											"Zap to $nombrezap requested, but I could not check in OpenWebIF whether the box has changed channel."
									elif mismo_canal "$CANAL_ACTUAL" "$nombrezap"; then
										registrar "Zap confirmado: el deco esta en '$CANAL_ACTUAL'" "Zap confirmed: the box is on '$CANAL_ACTUAL'"
										if [ "$EN_STANDBY" = 1 ]; then
											telegram "Zap a $nombrezap hecho, pero el deco sigue en standby (/encender para verlo en la tele)." \
												"Zap to $nombrezap done, but the box is still in standby (/power_on to see it on the TV)."
										elif mismo_canal "$antes_zap" "$nombrezap"; then
											telegram "El deco ya estaba en $nombrezap." "The box was already on $nombrezap."
										else
											telegram "Zap a $nombrezap: hecho." "Zap to $nombrezap: done."
										fi
									else
										registrar "ATENCION: zap a '$nombrezap' sin efecto: el deco sigue en '${CANAL_ACTUAL:-?}'" \
											"WARNING: zap to '$nombrezap' had no effect: the box is still on '${CANAL_ACTUAL:-?}'"
										telegram "He pedido el zap a $nombrezap, pero el deco está en ${CANAL_ACTUAL:-un canal que no sé}. Comprueba que estén activados «Forzar zap antes de reproducir un canal» en el usuario de ghostreamy y «Saltar antes del Stream» en OpenWebIF." \
											"I requested the zap to $nombrezap, but the box is on ${CANAL_ACTUAL:-a channel I do not know}. Check that «Force zap before playing a channel» is enabled in the ghostreamy user and «Zap before streaming» in OpenWebIF."
									fi
								else
									registrar "ATENCION: el zap no ha funcionado (curl rc=$rc_zap, HTTP ${codigo_zap:-?})" \
										"WARNING: the zap has not worked (curl rc=$rc_zap, HTTP ${codigo_zap:-?})"
									# ghostreamy gratuito solo da un canal a la vez: con un
									# stream en curso, pedir otro canal da 401 (comprobado en
									# un deco real). Se mira en Streaming_list de OpenWebIF.
									en_curso=""
									case "$codigo_zap" in 401|403) en_curso=$(streams_en_curso) ;; esac
									case "$codigo_zap" in
										""|000) motivo_zap=$(t "ghostreamy no responde en el puerto $GHOST_PORT_INT" "ghostreamy does not answer on port $GHOST_PORT_INT") ;;
										401|403)
											if [ -n "$en_curso" ]; then
												motivo_zap=$(t "ghostreamy no deja cambiar de canal mientras está dando $en_curso a otro cliente (la versión gratuita sólo admite uno a la vez)" \
													"ghostreamy does not allow changing channel while it is giving $en_curso to another client (the free version only allows one at a time)")
											else
												motivo_zap=$(t "ghostreamy rechaza la URL del canal (HTTP $codigo_zap): la lista cargada es vieja o el usuario ha cambiado; prueba /actualizar_canales" \
													"ghostreamy rejects the channel URL (HTTP $codigo_zap): the loaded list is old or the user has changed; try /update_channels")
											fi ;;
										404) motivo_zap=$(t "ghostreamy ya no tiene ese canal (HTTP 404): la lista cargada es vieja; manda /actualizar_canales" \
											"ghostreamy no longer has that channel (HTTP 404): the loaded list is old; send /update_channels") ;;
										*) motivo_zap=$(t "ghostreamy ha contestado HTTP $codigo_zap" "ghostreamy has answered HTTP $codigo_zap") ;;
									esac
									telegram "No he podido hacer zap a $nombrezap: $motivo_zap." "I could not zap to $nombrezap: $motivo_zap."
								fi

							fi

						;;

					esac

				;;


				# log: manda el fichero de log como documento (log.txt).
				# estado: resumen de si todo funciona. Ver enviar_estado().
				"estado"|"status")

					registrar "Comando 'estado'" "Command 'status'"
					enviar_estado
					# Despues del resumen, para no hacerlo esperar: si hay una
					# version nueva, va en un mensaje aparte.
					comprobar_version && avisar_version_nueva siempre

				;;


				"log")

					registrar "Comando 'log': enviando $log como log.txt" "Command 'log': sending $log as log.txt"

					telegram_documento "$log" "log.txt"

				;;


				# encender: saca al deco de standby (powerstate 4). Solo sirve desde standby
				# normal: en apagado profundo el bot no esta corriendo.
				"encender"|"power_on")

					registrar "Comando 'encender'" "Command 'power_on'"

					if powerstate 4 "$(t "salir de standby" "leave standby")"; then
						telegram "Encendiendo el deco (saliendo de standby)" "Switching the box on (leaving standby)"
					else
						aviso_powerstate_fallido "encender el deco" "switch the box on"
					fi

				;;


				# suspender: standby normal (powerstate 5). El bot sigue vivo y puede despertar
				# al deco con encender.
				"suspender"|"standby")

					registrar "Comando 'suspender'" "Command 'standby'"

					if powerstate 5 "standby"; then
						telegram "Deco a standby (no profundo)" "Box to standby (not deep)"
					else
						aviso_powerstate_fallido "poner el deco en standby" "put the box in standby"
					fi

				;;


				# apagar: apagado PROFUNDO (powerstate 1). Despues el deco no tiene red y el bot
				# no corre: solo se vuelve a encender a mano. Se descarta si el bot lleva menos
				# de 120 s en marcha (un mensaje viejo reentregado no debe apagar un deco recien
				# arrancado).
				"apagar"|"power_off")

					segundos_encendido=$(( $(date +%s) - epoch_inicio ))

					if [ "$segundos_encendido" -lt 120 ]; then

						registrar "Comando 'apagar' DESCARTADO: el bot solo lleva ${segundos_encendido}s en marcha (proteccion de 120s)" \
							"Command 'power_off' DISCARDED: the bot has only been running for ${segundos_encendido}s (120s protection)"
						telegram "El deco lleva menos de 2 minutos encendido, no proceso el apagado por seguridad (posible mensaje duplicado)" \
							"The box has been on for less than 2 minutes, I am not processing the power off for safety (possible duplicate message)"

					else

						registrar "Comando 'apagar' aceptado (bot en marcha desde hace ${segundos_encendido}s)" \
							"Command 'power_off' accepted (bot running for ${segundos_encendido}s)"

						telegram "Apagando el deco (apagado profundo)" "Switching the box off (deep standby)"

						powerstate 1 "$(t "apagado profundo" "deep standby")" || aviso_powerstate_fallido "apagar el deco" "switch the box off"

					fi

				;;


				"exit")

					# Cierra el bot del todo. El offset ya se ha guardado mas
					# arriba, asi que si se vuelve a lanzar a mano no se
					# reprocesa este mismo mensaje. Ojo: si el bot lo lanza
					# un init/cron/watchdog, este puede volver a arrancarlo.
					registrar "Comando 'exit': cerrando BOTikor v$VERSION (PID $$) tras $((SECONDS / 60)) min en marcha" \
						"Command 'exit': closing BOTikor v$VERSION (PID $$) after $((SECONDS / 60)) min running"

					telegram "Cerrando BOTikor v$VERSION. Para volver a arrancarlo hay que lanzarlo a mano en el deco" \
						"Closing BOTikor v$VERSION. To start it again it has to be launched by hand on the box"

					registrar "BOTikor cerrado por comando 'exit'" "BOTikor closed by command 'exit'"

					exit 0

				;;


				# reiniciar_deco: reinicia el deco entero (powerstate 2), con la misma proteccion
				# de 120 s que apagar.
				"reiniciar_deco"|"reboot_box")

					# Misma proteccion que "apagar": si el bot acaba de
					# arrancar, un mensaje viejo reentregado por Telegram
					# podria dejar el deco en bucle de reinicios.
					segundos_encendido=$(( $(date +%s) - epoch_inicio ))

					if [ "$segundos_encendido" -lt 120 ]; then

						registrar "Comando 'reiniciar_deco' DESCARTADO: el bot solo lleva ${segundos_encendido}s en marcha (proteccion de 120s)" \
							"Command 'reboot_box' DISCARDED: the bot has only been running for ${segundos_encendido}s (120s protection)"
						telegram "El bot lleva menos de 2 minutos en marcha, no proceso el reinicio del deco por seguridad (posible mensaje duplicado)" \
							"The bot has been running for less than 2 minutes, I am not processing the box reboot for safety (possible duplicate message)"

					else

						# Se avisa ANTES: el reinicio se lleva por delante
						# al propio script.
						registrar "Comando 'reiniciar_deco' aceptado (bot en marcha desde hace ${segundos_encendido}s)" \
							"Command 'reboot_box' accepted (bot running for ${segundos_encendido}s)"

						telegram "Reiniciando el deco..." "Rebooting the box..."

						powerstate 2 "$(t "reinicio del deco" "box reboot")" || aviso_powerstate_fallido "reiniciar el deco" "reboot the box"

					fi

				;;


				# reiniciar_bot: relanza este mismo script con exec (mismo PID) conservando el
				# offset, para que arranque limpio sin reiniciar el deco.
				"reiniciar_bot"|"restart_bot")

					# El offset ya se ha guardado mas arriba, asi que al
					# relanzar no se vuelve a procesar este mismo mensaje.
					registrar "Comando 'reiniciar_bot': relanzando $SCRIPT_PATH con offset $OFFSET" \
						"Command 'restart_bot': restarting $SCRIPT_PATH with offset $OFFSET"

					telegram "Reiniciando BOTikor v$VERSION..." "Restarting BOTikor v$VERSION..."

					echo "$OFFSET" > "$OFFSET_FILE"

					chmod +x "$SCRIPT_PATH" 2>/dev/null

					if [ -x "$SCRIPT_PATH" ]; then
						exec "$SCRIPT_PATH"
					else
						exec bash "$SCRIPT_PATH"
					fi

				;;


				# parar_stream: corta los streams activos (los de Enigma2 y los de ghostreamy)
				# sin reiniciar nada. Mecanismo en parar_streams() (RST); lo que sigue solo
				# decide que mensaje mandar segun el resultado.
				"parar_stream"|"stop_stream")

					# Cortar streams no reinicia nada ni es peligroso, asi que
					# aqui NO hay proteccion de 120s (solo la necesitan apagar y
					# reiniciar el deco). Ver parar_streams() mas arriba.
					registrar "Comando 'parar_stream' | streams confirmados=$N_ESTADO" "Command 'stop_stream' | confirmed streams=$N_ESTADO"

					parar_streams
					rc_parar=$?

					if [ "$rc_parar" -eq 2 ]; then

						telegram "No he podido cortar los streams: ha fallado el script de corte ($CORTE_ERROR)" \
							"I could not cut the streams: the cutting script has failed ($CORTE_ERROR)"

					elif [ "${CORTE_ANTES:-0}" -eq 0 ] && [ -z "$CORTE_ERROR" ]; then

						telegram "No había ningún stream activo que cortar" "There was no active stream to cut"

					elif [ "${CORTE_CORTADAS:-0}" -eq 0 ]; then

						telegram "No he conseguido cortar el stream: he mandado ${CORTE_RST:-0} RST y la conexión sigue abierta (challenge ACK: ${CORTE_CHALLENGE:-?}).${CORTE_ERROR:+ $CORTE_ERROR} Mira el log para más detalles" \
							"I did not manage to cut the stream: I sent ${CORTE_RST:-0} RST and the connection is still open (challenge ACK: ${CORTE_CHALLENGE:-?}).${CORTE_ERROR:+ $CORTE_ERROR} Check the log for more details"

					else

						# Se cuentan clientes (IPs), no conexiones: ver parar_streams().
						if [ "$CORTE_NCLIENTES" -eq 1 ]; then
							cortado_txt=$(t "Stream cortado (cliente: $CORTE_CLIENTES)" "Stream cut (client: $CORTE_CLIENTES)")
						elif [ "$CORTE_NCLIENTES" -gt 1 ]; then
							cortado_txt=$(t "Streams cortados: $CORTE_NCLIENTES clientes (${CORTE_CLIENTES//,/, })" \
								"Streams cut: $CORTE_NCLIENTES clients (${CORTE_CLIENTES//,/, })")
						else
							cortado_txt=$(t "Cortadas las conexiones internas de ghostreamy (sin ningún cliente visible)" \
								"Cut the internal ghostreamy connections (no visible client)")
						fi

						if [ -n "$CORTE_ERROR" ]; then
							telegram "$cortado_txt. Algún aviso: $CORTE_ERROR" "$cortado_txt. Some warning: $CORTE_ERROR"
						elif [ "$RESTANTES" -gt 0 ]; then
							telegram "$cortado_txt, pero siguen abiertas $RESTANTES conexión(es) en los puertos $STREAMPORT_NATIVO/$GHOST_PORT_INT (puede que algún cliente haya reconectado solo)" \
								"$cortado_txt, but $RESTANTES connection(s) are still open on ports $STREAMPORT_NATIVO/$GHOST_PORT_INT (some client may have reconnected by itself)"
						else
							telegram "$cortado_txt"
						fi

					fi

				;;


				# idioma X: cambia el idioma del bot (es o en) al momento, sin reiniciarlo.
				# Lo guarda en botikor.conf (solo la linea IDIOMA, ver cambiar_clave_conf),
				# rehace /etc/init.d/botikor si lo creo BOTikor (para que sus mensajes
				# tambien cambien) y contesta con la ayuda en el idioma nuevo. Sin X (o
				# con una X que no entiende) dice el idioma actual y como cambiarlo.
				"idioma"|"language")

					case "$numero" in
						es|ES|Es|español|Español|espanol|Espanol|castellano|Castellano|spanish|Spanish) idioma_nuevo="es" ;;
						en|EN|En|inglés|Inglés|ingles|Ingles|english|English) idioma_nuevo="en" ;;
						*) idioma_nuevo="" ;;
					esac

					if [ -z "$idioma_nuevo" ]; then

						registrar "Comando 'idioma': sin idioma valido ('$numero'), se explica el uso" \
							"Command 'language': no valid language ('$numero'), explaining usage"
						telegram "Idioma actual: español. Para cambiarlo:
/idioma en (inglés)
/idioma es (español)" \
							"Current language: English. To change it:
/language es (Spanish)
/language en (English)"

					elif [ "$idioma_nuevo" = "$IDIOMA" ]; then

						registrar "Comando 'idioma $idioma_nuevo': ya es el idioma actual" "Command 'language $idioma_nuevo': it is already the current language"
						telegram "Ya estoy en español" "I am already in English"

					elif ! cambiar_clave_conf IDIOMA "$idioma_nuevo"; then

						registrar "ATENCION: no se ha podido guardar IDIOMA=$idioma_nuevo en $(pwd)/$CONF" \
							"WARNING: IDIOMA=$idioma_nuevo could not be saved in $(pwd)/$CONF"
						telegram "No he podido guardar el idioma en $CONF, así que no lo cambio" \
							"I could not save the language in $CONF, so I am not changing it"

					else

						IDIOMA="$idioma_nuevo"
						TXT_STREAMS_ACTIVOS=$(t "Streams activos:" "Active streams:")
						TXT_VIA=$(t "vía" "via")
						TXT_DIRECTO=$(t "directo" "direct")
						registrar "Idioma cambiado a '$IDIOMA' y guardado en $(pwd)/$CONF" \
							"Language changed to '$IDIOMA' and saved in $(pwd)/$CONF"

						if [ -f "$INIT_BOTIKOR" ] && grep -q 'Creado por BOTikor' "$INIT_BOTIKOR" 2>/dev/null; then
							if script_arranque > "$INIT_BOTIKOR.nuevo" && chmod 755 "$INIT_BOTIKOR.nuevo" && mv "$INIT_BOTIKOR.nuevo" "$INIT_BOTIKOR"; then
								registrar "$INIT_BOTIKOR rehecho en el idioma nuevo" "$INIT_BOTIKOR recreated in the new language"
							else
								rm -f "$INIT_BOTIKOR.nuevo"
								registrar "ATENCION: no se ha podido rehacer $INIT_BOTIKOR" "WARNING: $INIT_BOTIKOR could not be recreated"
							fi
						fi

						telegram "Idioma cambiado a español." "Language changed to English."
						enviar_ayuda

					fi

				;;


				# Cualquier otra cosa (incluido un "hola"): se contesta con la ayuda (ver
				# enviar_ayuda).
				*)

					registrar "Comando no reconocido: '$(resumir "$MESSAGE")'" "Unknown command: '$(resumir "$MESSAGE")'"
					enviar_ayuda

				;;

			esac

		fi

	done 3<<< "$MENSAJES"

fi

# ========================================================
# DETECCION DE NUEVAS GRABACIONES
# ========================================================

# Solo se mira el *.ts MAS RECIENTE de $GRABACIONES (por fecha de modificacion).
# Si cambia y no esta en listagrabaciones, se anuncia como "grabacion iniciada".
# Limitaciones: avisa solo del INICIO (no del final); si dos grabaciones
# empiezan en el mismo ciclo solo se anuncia una; y el nombre se recorta con
# nombre_grabacion (ver la nota GRABACIONES al arrancar).
newlastfile=$(ultima_grabacion)
[ -n "$newlastfile" ] && newlastfile=$(nombre_grabacion "$newlastfile")

if [ "$lastfile" = "$newlastfile" ]
then

	: # nada nuevo

else

	numerob=${#newlastfile}

	if [ "$numerob" -gt 3 ]
	then

		existe=$(grep -Fx -- "$newlastfile" listagrabaciones 2>/dev/null || true)

		numerob=${#existe}

		if [ "$numerob" -lt 3 ]; then

			lastfile="$newlastfile"

			echo "$lastfile" >> listagrabaciones

			registrar "Nueva grabacion detectada: $lastfile" "New recording detected: $lastfile"

			telegram "Se ha iniciado una grabación: $lastfile" "A recording has started: $lastfile"

		fi

	fi

fi


# ========================================================
# DETECCION DE STREAMING
#
# Se vigilan los dos puertos: el NATIVO de Enigma2 (STREAMPORT_NATIVO,
# 8001), donde entran los clientes "tradicionales" directos (red local,
# VPN...), y el de ghostreamy (GHOST_PORT_INT, 3138), donde entran sus
# clientes. Cada conexion ESTABLISHED se clasifica como:
#   - directo:    8001, IP no loopback
#   - ghostreamy: 3138, IP no loopback
#   - interna:    8001, loopback -> es ghostreamy tirando del canal, no un
#                 stream en si; se descarta.
# La clave de cada stream es (tipo, IP, puerto de origen): dos ventanas
# desde la misma IP son dos streams.
#
# Coste por ciclo: un unico awk sobre /proc/net/tcp(6). Su texto crudo se
# compara con el del ciclo anterior y solo si es distinto se lanza python3
# para decodificarlo. La contabilidad de confirmacion y bajas, que es
# barata (solo texto y builtins de bash), se ejecuta siempre: si no, un
# stream estable nunca llegaria a confirmarse.
#
# - Alta: hay que verla 2 ciclos seguidos (~5-10s) para filtrar
#   conexiones instantaneas. Al confirmarse, se pide Streaming_list para
#   sacar el canal (ver resolver_canales()). Una conexion a ghostreamy
#   solo es un stream si Streaming_list tiene una entrada de ghostreamy
#   (loopback) que le corresponda: si no, es alguien navegando por su web
#   y NO se anuncia (se reintenta, ver ALTA_REINTENTOS).
# - Baja: se anuncia en cuanto desaparece de las conexiones vivas.
# ========================================================

# CICLO DE VIDA DE UNA CONEXION (maquina de estados). Formatos de cada variable en
# "ESTADO DE LOS STREAMS: FUNCIONES DE APOYO".
#
#   /proc/net/tcp --awk--> RAW_CONEXIONES --python--> VIVOS   conexiones de AHORA
#
#   VIVOS --(1er ciclo)-------------> PEND         n=1: vista, sin confirmar
#   PEND  --(2o ciclo, n>=2)--------> NUEVOS_CONF --resolver_canales()--+
#                                                                       |
#         canal (nombre o "-") ---------------------------------------> ESTADO
#                                     aviso "Stream iniciado"
#         "!" = ghostreamy sin stream detras (navegando por su web)
#               ---------------------------------> vuelve a PEND con su n,
#                                                   sin anunciar
#   ESTADO --(ya no esta en VIVOS)--> FINALIZADOS --> aviso "Stream terminado"
#
# Reintentos de las conexiones a ghostreamy sin stream: en cada ciclo hasta
# n = ALTA_REINTENTOS (~40 s) y despues solo cuando n es multiplo de
# ALTA_REINTENTO_LENTO (~1 min). RESERVAS: las conexiones a ghostreamy aun sin
# confirmar (n < 2) entran en la consulta solo para que reserven su entrada de
# Streaming_list antes que una conexion antigua; no se anuncian ahi.
RAW_CONEXIONES=$(awk -v p1=":$PUERTO_HEX_NATIVO" -v p2=":$PUERTO_HEX_GHOST" '
	$4 == "01" && ($2 ~ p1"$" || $2 ~ p2"$") { print substr($2, length($2) - 3), $3 }
' /proc/net/tcp /proc/net/tcp6 2>/dev/null)

# Paso caro: solo si las conexiones han cambiado desde el ciclo anterior.
if [ "$RAW_CONEXIONES" != "$RAW_PREVIO" ]; then

	if [ -z "$RAW_CONEXIONES" ]; then
		nuevos_vivos=""
		rc_decod=0
	else
		nuevos_vivos=$(decodificar_conexiones "$RAW_CONEXIONES" 2>/dev/null)
		rc_decod=$?
	fi

	if [ "$rc_decod" -eq 0 ]; then
		RAW_PREVIO="$RAW_CONEXIONES"
		fallos_decod=0
		if [ "$nuevos_vivos" != "$VIVOS" ]; then
			VIVOS="$nuevos_vivos"
			registrar "Conexiones de streaming en los puertos $STREAMPORT_NATIVO/$GHOST_PORT_INT: $([ -n "$VIVOS" ] && resumir "$VIVOS" || echo ninguna)" \
				"Streaming connections on ports $STREAMPORT_NATIVO/$GHOST_PORT_INT: $([ -n "$VIVOS" ] && resumir "$VIVOS" || echo none)"
		fi
	else
		# Si python falla NO se da por vacio el estado (se anunciarian como
		# terminados todos los streams): se conserva lo anterior y se
		# reintenta en el ciclo siguiente.
		fallos_decod=$((fallos_decod + 1))
		if [ "$fallos_decod" -eq 1 ] || [ $((fallos_decod % 60)) -eq 0 ]; then
			registrar "ATENCION: no se han podido decodificar las conexiones de streaming (rc=$rc_decod, fallo consecutivo $fallos_decod). Se mantiene el estado anterior" \
				"WARNING: the streaming connections could not be decoded (rc=$rc_decod, consecutive failure $fallos_decod). Keeping the previous state"
		fi
	fi

fi

# Contabilidad barata: solo si hay algo vivo, pendiente o confirmado.
if [ -n "$VIVOS$PEND$ESTADO" ]; then

	# --- Bajas: streams confirmados que ya no estan conectados ---
	ESTADO_VIVO=""
	FINALIZADOS=""
	while IFS=$'\t' read -r e_tipo e_ip e_puerto e_canal e_inicio; do
		[ -n "$e_tipo" ] || continue
		if clave_en "$VIVOS" "$e_tipo$TAB$e_ip$TAB$e_puerto"; then
			agregar_linea ESTADO_VIVO "$e_tipo$TAB$e_ip$TAB$e_puerto$TAB$e_canal$TAB$e_inicio"
		else
			agregar_linea FINALIZADOS "$e_tipo$TAB$e_ip$TAB$e_puerto$TAB$e_canal$TAB$e_inicio"
		fi
	done <<< "$ESTADO"

	# --- Altas: claves vivas aun no confirmadas (cuentan ciclos) ---
	PEND_NUEVO=""
	NUEVOS_CONF=""
	RESERVAS=""
	while IFS=$'\t' read -r v_tipo v_ip v_puerto; do
		[ -n "$v_tipo" ] || continue
		clave="$v_tipo$TAB$v_ip$TAB$v_puerto"
		clave_en "$ESTADO_VIVO" "$clave" && continue
		n_ciclos=0
		visto=$SECONDS
		while IFS=$'\t' read -r p_tipo p_ip p_puerto p_n p_visto; do
			if [ "$p_tipo" = "$v_tipo" ] && [ "$p_ip" = "$v_ip" ] && [ "$p_puerto" = "$v_puerto" ]; then
				n_ciclos=$p_n
				visto=$p_visto
				break
			fi
		done <<< "$PEND"
		n_ciclos=$((n_ciclos + 1))
		if [ "$n_ciclos" -lt 2 ]; then
			agregar_linea PEND_NUEVO "$clave$TAB$n_ciclos$TAB$visto"
			# Una conexion a ghostreamy aun sin confirmar puede ser el stream
			# real que acaba de empezar: entra en la resolucion (no se
			# anuncia) para que, con prioridad a la mas reciente, reserve
			# la entrada de Streaming_list antes que una conexion antigua
			# (un navegador que ya estaba abierto).
			if [ "$v_tipo" = "ghostreamy" ]; then
				agregar_linea RESERVAS "$clave$TAB$visto$TAB$n_ciclos"
			fi
		elif [ "$v_tipo" != "ghostreamy" ] || [ "$n_ciclos" -le "$ALTA_REINTENTOS" ] || [ $((n_ciclos % ALTA_REINTENTO_LENTO)) -eq 0 ]; then
			# Se intenta confirmar (y resolver el canal). Una conexion a
			# ghostreamy que no resulta ser un stream vuelve a PEND con su
			# contador (ver mas abajo) y se reintenta con menos frecuencia.
			agregar_linea NUEVOS_CONF "$clave$TAB$visto$TAB$n_ciclos"
		else
			agregar_linea PEND_NUEVO "$clave$TAB$n_ciclos$TAB$visto"
		fi
	done <<< "$VIVOS"
	PEND="$PEND_NUEVO"
	ESTADO="$ESTADO_VIVO"

	# --- Aviso de bajas (antes que las altas, con lo que queda activo) ---
	if [ -n "$FINALIZADOS" ]; then
		mensaje=""
		while IFS=$'\t' read -r f_tipo f_ip f_puerto f_canal f_inicio; do
			[ -n "$f_tipo" ] || continue
			[ "$f_canal" = "-" ] && f_canal=""
			duracion_txt $((SECONDS - f_inicio))
			registrar "Stream terminado: $f_tipo $f_ip:$f_puerto canal='${f_canal}' duracion=$DUR_TXT" \
				"Stream ended: $f_tipo $f_ip:$f_puerto channel='${f_canal}' duration=$DUR_TXT"
			if en_ingles; then
				agregar_linea mensaje "Stream ended: $f_ip${f_canal:+, $f_canal} (lasted $DUR_TXT)"
			else
				agregar_linea mensaje "Stream terminado: $f_ip${f_canal:+, $f_canal} (duró $DUR_TXT)"
			fi
		done <<< "$FINALIZADOS"

		if [ -n "$ESTADO" ]; then
			lista_activos
			mensaje="$mensaje$NL$NL$LISTA_ACTIVOS"
		fi

		telegram "$mensaje"
	fi

	# --- Aviso de altas ---
	if [ -n "$NUEVOS_CONF" ]; then

		# Una sola consulta a OpenWebIF para todos los confirmados de este ciclo.
		json_estado=$(curl -s --max-time 5 "${WEBIF_AUTH[@]}" "$WEBIF/api/statusinfo")
		resueltos=$(resolver_canales "$json_estado" "$ESTADO" "$NUEVOS_CONF${RESERVAS:+$NL$RESERVAS}" 2>/dev/null)

		if [ -z "$resueltos" ]; then
			# Sin canales (python o OpenWebIF han fallado): se anuncia igualmente.
			registrar "ATENCION: no se ha podido resolver el canal de los streams nuevos (OpenWebIF sin respuesta o python3 fallido)" \
				"WARNING: the channel of the new streams could not be resolved (no answer from OpenWebIF or python3 failed)"
			resueltos=""
			while IFS=$'\t' read -r r_tipo r_ip r_puerto r_visto r_n; do
				[ -n "$r_tipo" ] || continue
				agregar_linea resueltos "$r_tipo$TAB$r_ip$TAB$r_puerto$TAB-$TAB$r_visto$TAB$r_n"
			done <<< "$NUEVOS_CONF"
		fi

		contar_lineas "$ESTADO"
		previos=$N_LINEAS
		nuevos_n=0
		nuevos_txt=""

		while IFS=$'\t' read -r n_tipo n_ip n_puerto n_canal n_inicio n_n; do
			[ -n "$n_tipo" ] || continue

			# Las reservas (n < 2) solo servian para repartir bien las
			# entradas: ya estan en PEND y se confirmaran en su momento.
			[ "${n_n:-2}" -ge 2 ] || continue

			# "!" = conexion a ghostreamy sin stream detras (alguien mirando
			# su web, la guia, los picons...). No se anuncia: vuelve a PEND
			# conservando su contador, por si ghostreamy tarda en pedir el
			# canal y luego si resulta ser un stream.
			if [ "$n_canal" = "!" ]; then
				[ "${n_n:-2}" -eq 2 ] && registrar "Conexion a ghostreamy sin stream detras (navegacion web?): $n_ip:$n_puerto. No se anuncia; se sigue vigilando" \
					"Connection to ghostreamy with no stream behind it (web browsing?): $n_ip:$n_puerto. Not announced; still watching it"
				agregar_linea PEND "$n_tipo$TAB$n_ip$TAB$n_puerto$TAB${n_n:-2}$TAB$n_inicio"
				continue
			fi

			agregar_linea ESTADO "$n_tipo$TAB$n_ip$TAB$n_puerto$TAB$n_canal$TAB$n_inicio"
			canal_log=$n_canal
			[ "$canal_log" = "-" ] && canal_log=$(t "(desconocido)" "(unknown)")
			registrar "Stream confirmado (2 ciclos): $n_tipo $n_ip:$n_puerto canal='$canal_log'" \
				"Stream confirmed (2 cycles): $n_tipo $n_ip:$n_puerto channel='$canal_log'"
			nuevos_n=$((nuevos_n + 1))
			if en_ingles; then
				agregar_linea nuevos_txt "New client connected: $n_ip"
			else
				agregar_linea nuevos_txt "Nuevo cliente conectado: $n_ip"
			fi
			# (al llegar a EOF, `read` vacia sus variables: se guarda el ultimo)
			ult_tipo=$n_tipo
			ult_ip=$n_ip
			ult_canal=$n_canal
		done <<< "$resueltos"

		if [ "$nuevos_n" -gt 0 ]; then

			if [ "$previos" -eq 0 ] && [ "$nuevos_n" -eq 1 ]; then
				# Un unico stream activo: el mensaje de siempre.
				[ "$ult_canal" = "-" ] && ult_canal=""
				[ "$ult_tipo" = "directo" ] && ult_tipo="$TXT_DIRECTO"
				if en_ingles; then
					mensaje="Stream started${NL}From: $ult_ip${NL}via $ult_tipo"
					[ -n "$ult_canal" ] && mensaje="$mensaje${NL}Channel: $ult_canal"
				else
					mensaje="Stream iniciado${NL}Origen: $ult_ip${NL}vía $ult_tipo"
					[ -n "$ult_canal" ] && mensaje="$mensaje${NL}Canal: $ult_canal"
				fi
			else
				lista_activos
				if [ "$previos" -eq 0 ]; then
					mensaje="$(t "Streams iniciados" "Streams started")$NL$NL$LISTA_ACTIVOS"
				else
					mensaje="$nuevos_txt$NL$NL$LISTA_ACTIVOS"
				fi
			fi

			telegram "$mensaje"
		fi
	fi

	contar_lineas "$ESTADO"
	N_ESTADO=$N_LINEAS

fi

# Refresco de la lista tras el arranque (ver REFRESCO DE LA LISTA AL ARRANCAR).
if [ "$refresco_cuando" -ge 0 ] && [ "$SECONDS" -ge "$refresco_cuando" ]; then
	refresco_intento=$((refresco_intento + 1))
	refresco_cuando=-1
	habia_canales=0
	[ -s canalnombres ] && habia_canales=1
	if refrescar_lista; then
		if [ "$habia_canales" = 0 ]; then
			telegram "Ya tengo la lista de canales: $(texto_lista_cargada)." "I have the channel list now: $(texto_lista_cargada)."
		else
			case "$REFRESCO_MARCA" in
				""|IGUAL) ;;
				*) telegram "He vuelto a descargar la lista de ghostreamy al arrancar y ha cambiado: $(texto_lista_cargada).$NL$REFRESCO_TEXTO" \
					"I downloaded the ghostreamy list again at startup and it has changed: $(texto_lista_cargada).$NL$REFRESCO_TEXTO" ;;
			esac
		fi
	elif [ "$REFRESCO" = "descarga" ] && [ "$LISTA_FALLO" = "red" ] && [ "$refresco_intento" -lt "$REFRESCO_INTENTOS" ]; then
		# ghostreamy aun no responde: otro intento dentro de un minuto.
		refresco_cuando=$((SECONDS + 60))
	elif [ "$REFRESCO" = "descarga" ]; then
		respuesta=$(t "Al arrancar no he podido descargar la lista de ghostreamy: $LISTA_ERROR.
Sigo con la que tenía ($(texto_lista_cargada))." \
			"At startup I could not download the ghostreamy list: $LISTA_ERROR.
I keep the one I had ($(texto_lista_cargada)).")
		[ "$LISTA_FALLO" = "enlace" ] && respuesta="$respuesta$NL$NL$(consejo_enlace)"
		telegram "$respuesta"
	else
		telegram "Al arrancar he descargado la lista de ghostreamy, pero no he podido leer sus canales. Sigo con la que tenía ($(texto_lista_cargada))." \
			"At startup I downloaded the ghostreamy list, but I could not read its channels. I keep the one I had ($(texto_lista_cargada))."
	fi
fi

# Reintento de la comprobacion de version (ver VERSION NUEVA AL ARRANCAR).
if [ "$version_cuando" -ge 0 ] && [ "$SECONDS" -ge "$version_cuando" ]; then
	version_intento=$((version_intento + 1))
	version_cuando=-1
	comprobar_version
	if [ "$VERSION_EST" = "nueva" ]; then
		avisar_version_nueva
	elif [ "$VERSION_EST" = "red" ] && [ "$version_intento" -lt "$VERSION_INTENTOS" ]; then
		version_cuando=$((SECONDS + VERSION_ESPERA))
	fi
fi

# Comprobacion diaria de version (ver VERSION NUEVA).
if [ "$version_cuando" -lt 0 ] && [ "$SECONDS" -ge "$version_diaria_cuando" ]; then
	hoy_y_hora
	if [ "$HORA" -ge "$VERSION_HORA" ] && [ "$version_dia" != "$HOY" ]; then
		if comprobar_version; then
			version_dia=$HOY
			avisar_version_nueva
		else
			version_diaria_cuando=$((SECONDS + 3600))
		fi
	fi
fi

# Latido cada ~30 minutos (360 ciclos de 5s): sirve para saber, leyendo
# el log, que el bot ha seguido vivo aunque no pasara nada.
ciclos=$((ciclos + 1))

if [ $((ciclos % 360)) -eq 0 ]; then
	registrar "Latido: $ciclos ciclos | offset $OFFSET | IP en cache ${myip:-(sin consultar)} | streams=$N_ESTADO | fallos de red seguidos=$fallos_red" \
		"Heartbeat: $ciclos cycles | offset $OFFSET | cached IP ${myip:-(not checked)} | streams=$N_ESTADO | consecutive network failures=$fallos_red"
fi

# No hay sleep: la pausa entre ciclos es la espera del sondeo largo de Telegram
# (ESPERA_TG, al principio del ciclo). Un stream se confirma tras 2 ciclos y el
# latido del log cuenta 360 ciclos (~30 min).

done
