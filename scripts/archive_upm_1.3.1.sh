#!/usr/bin/env bash
# Archiva el Cuadro 1.3.1 de UPM (SEGOB) cada mes SIN sobrescribir.
#
# Por qué existe: UPM publica el 1.3.1 (entradas aéreas por nacionalidad y punto
# de internación) como un solo archivo por año que se SOBRESCRIBE cada mes. Al
# cerrar el año queda como año completo y se pierde la foto acumulada de cada
# mes (p. ej. ene-may). Este script baja el archivo vigente y lo guarda sin
# tocar las versiones anteriores.
#
# NOMBRE POR LAST-MODIFIED, NO POR EL TÍTULO (13-dic-2026). Cada versión se
# guarda como data/upm/c131_AAAA_lmAAAAMMDD.xls: año del cuadro y fecha del
# Last-Modified que manda el servidor, con sus cabeceras en .hdr y una línea por
# archivo en data/upm/SHA256SUMS.txt. El periodo del título NO nombra: el archivo
# publicado el 2-dic-2026 dice «enero-diciembre de 2026» y trae ene-oct (Cancún
# 7,419,993 contra 6,831,618 de ene-sep). Con el nombre por título se habría
# guardado como c131_2026_12.xls y el ene-dic de verdad, en febrero, se habría
# saltado por «ya existe». El periodo del título y el total de Cancún se anotan
# en data/upm/capturas.tsv solo como referencia, para cotejarlos.
# Mismo método que pulse-pronostico-2027/bin/upm_131.py.
#
# Los tres archivos de antes conservan su nombre por periodo (c131_2025_12,
# c131_2026_05, c131_2026_09): se cotejaron el 13-dic-2026 contra AFAC y su
# título coincide con sus cifras, y hay scripts que los leen por ese nombre.
#
# Años: el del año en curso y, de enero a abril, también el anterior (el
# acumulado de diciembre del año Y sale en febrero de Y+1, en la página de Y).
#
# Cadencia: el acumulado del mes M se publica ~día 7 del mes M+2. Corre cada lunes
# por cron en el VPS (ver scripts/upm_cron.sh). El host portales.segob.gob.mx
# tenía el cert TLS mal encadenado -> curl -k (upm_131.py lo probó sin -k el
# 13-dic-2026 y respondió; se deja -k para no romper el cron).
#
# Idempotente: si el mismo contenido (SHA-256) ya está guardado, no hace nada;
# si el nombre ya existe con otro contenido, no sobrescribe y lo registra.
# Portable macOS/Linux: stat y sha256 de GNU o de BSD, según haya.
set -uo pipefail

tamano(){ stat -c%s "$1" 2>/dev/null || stat -f%z "$1" 2>/dev/null || echo 0; }
sha(){ { sha256sum "$1" 2>/dev/null || shasum -a 256 "$1"; } | awk '{print $1}'; }

REPO="$(cd "$(dirname "$0")/.." && pwd)"
DEST="${UPM_DEST:-$REPO/data/upm}"
LOG="$DEST/archive.log"
SUMS="$DEST/SHA256SUMS.txt"
CAP="$DEST/capturas.tsv"
PY="${UPM_PY:-$REPO/.venv/bin/python}"
UA="Mozilla/5.0 (archivador UPM 1.3.1; Riviera Maya Pulse)"
HOY="$(date +%Y-%m-%d)"; ANIO="$(date +%Y)"; MES="$(date +%m)"

mkdir -p "$DEST"
log(){ echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >>"$LOG"; }

TMPD="$(mktemp -d)"
trap 'rm -rf "$TMPD"' EXIT

ANIOS="$ANIO"
[ "$((10#$MES))" -le 4 ] && ANIOS="$((ANIO-1)) $ANIO"

fallas=0; salida=""
for Y in $ANIOS; do
  PAGE="https://portales.segob.gob.mx/es/PoliticaMigratoria/CuadrosBOLETIN?Anual=${Y}&Secc=1"
  BASE="https://portales.segob.gob.mx/work/models/PoliticaMigratoria/CEM/Estadisticas/Boletines_Estadisticos/${Y}"

  # 1) href del 1.3.1 en la página del año (el nombre del archivo varía por año;
  #    la página viene en Latin-1, por eso la extracción va en _upm_href.py).
  href=""
  for try in 1 2 3 4 5; do
    curl -sk -A "$UA" --max-time 40 -o "$TMPD/pagina.html" "$PAGE" 2>/dev/null
    href="$("$PY" "$REPO/scripts/_upm_href.py" "$Y" <"$TMPD/pagina.html" 2>/dev/null)"
    [ -n "$href" ] && break
    sleep 5
  done
  if [ -z "$href" ]; then
    log "FALLO ${Y}: no se encontró el href de 1.3.1 en la página tras 5 intentos (¿cambió el sitio?)"
    salida="$salida ${Y}:FALLO-href"; fallas=$((fallas+1)); continue
  fi
  URL="${BASE}/${href}"

  # 2) descargar con cabeceras
  TMP="$TMPD/c131_${Y}.xls"; HDR="$TMPD/c131_${Y}.hdr"
  code="$(curl -sk -A "$UA" --retry 4 --retry-delay 5 --max-time 120 -D "$HDR" -o "$TMP" -w '%{http_code}' "$URL" 2>/dev/null)"
  size="$(tamano "$TMP")"
  if [ "$code" != "200" ] || [ "$size" -lt 500000 ]; then
    log "FALLO ${Y}: descarga http=$code size=${size}b url=$URL"
    salida="$salida ${Y}:FALLO-descarga"; fallas=$((fallas+1)); continue
  fi

  # 3) validar estructura; el periodo del título solo se anota
  chk="$("$PY" "$REPO/scripts/_upm_check.py" "$TMP" 2>/dev/null)"
  if [ "${chk%% *}" != "OK" ]; then
    log "FALLO ${Y}: validación $chk (size=${size}b)"
    salida="$salida ${Y}:FALLO-validacion"; fallas=$((fallas+1)); continue
  fi
  per="$(echo "$chk" | awk '{print $2"-"$3}')"; cun="$(echo "$chk" | awk '{print $4}')"

  # 4) mismo contenido ya guardado: nada que hacer
  h="$(sha "$TMP")"; dup=""
  for f in "$DEST"/c131_*.xls; do
    [ -e "$f" ] && [ "$(sha "$f")" = "$h" ] && { dup="$(basename "$f")"; break; }
  done
  if [ -n "$dup" ]; then
    log "OK ${Y}: sin cambio, el contenido ya está guardado como $dup"
    salida="$salida ${Y}:sin-cambio"; continue
  fi

  # 5) nombre por Last-Modified
  lm="$(tr -d '\r' <"$HDR" | awk 'tolower($0) ~ /^last-modified:/ {sub(/^[^:]*:[ \t]*/,""); v=$0} END{print v}')"
  lmd="$("$PY" -c 'import sys,email.utils as e; print(e.parsedate_to_datetime(sys.argv[1]).strftime("%Y%m%d"))' "$lm" 2>/dev/null)"
  [ -n "$lmd" ] || lmd="sinLM$(date +%Y%m%d)"
  NOM="c131_${Y}_lm${lmd}.xls"; OUT="$DEST/$NOM"
  if [ -e "$OUT" ]; then
    log "AVISO ${Y}: $NOM ya existe con otro contenido; no se sobrescribe (sha nuevo $h)"
    salida="$salida ${Y}:existe-otro-contenido"; fallas=$((fallas+1)); continue
  fi
  mv "$TMP" "$OUT"; mv "$HDR" "$OUT.hdr"
  for f in "$OUT" "$OUT.hdr"; do echo "$(sha "$f")  $(basename "$f")" >>"$SUMS"; done
  [ -e "$CAP" ] || printf 'fecha_captura\tarchivo\tlast_modified\tperiodo_titulo\ttotal_cancun\tbytes\turl\n' >"$CAP"
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$HOY" "$NOM" "$lm" "$per" "$cun" "$size" "$URL" >>"$CAP"
  log "OK ${Y}: archivado $NOM (${size}b; título $per, Cancún $cun) desde $URL"
  salida="$salida ${Y}:OK-$NOM"
done

echo "upm:${salida}"
[ "$fallas" -eq 0 ] || exit 1
exit 0
