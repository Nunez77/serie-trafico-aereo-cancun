#!/usr/bin/env bash
# Envoltura de cron de los archivadores. Corre en el VPS (187.77.12.2,
# /opt/upm-archive) cada lunes a las 09:15 UTC (desde el 13-dic-2026; antes,
# el día 15 de cada mes). Semanal porque UPM no publica en fecha fija y el
# archivo se sobrescribe: una semana es la ventana máxima en que se puede
# perder una versión. Las corridas sin novedad no commitean nada.
#
# Hace tres cosas y en este orden:
#   1. sincroniza el repo (pull --rebase) para no divergir de lo que se trabaja local,
#   2. corre los archivadores, que son idempotentes:
#        - Cuadro 1.3.1 de UPM (SEGOB), que se sobrescribe cada mes,
#        - "¿Cómo vamos?" de SEDETUR QRoo, que REEXPRESA cifras ya publicadas,
#   3. si apareció material nuevo, lo commitea y lo empuja.
#
# El commit se limita a data/upm/ y data/sedetur/: hay trabajo en paralelo en
# otras carpetas de este repo y el cron no debe arrastrarlo. Nunca `git add -A`.
#
# Un archivador que falle no cancela al otro: se registra y se sigue.
#
# Si el de UPM falla, deja data/upm/FALLO_UPM_AAAAMMDD.txt con la salida y las
# líneas de data/upm/archive.log de esa corrida, y se commitea y empuja como
# cualquier otro archivo: así el fallo se ve en el repo, no solo en el log del
# VPS. Un segundo fallo el mismo día se añade al mismo archivo.
#
# Si el push falla, el .xls YA está archivado en disco: se pierde el versionado
# de ese mes, no el dato. El log lo deja anotado para recuperarlo a mano.
set -uo pipefail

REPO="/opt/upm-archive"
LOG="/var/log/upm-archive.log"

log(){ echo "$(date '+%Y-%m-%d %H:%M:%S') [cron] $*" >>"$LOG"; }

cd "$REPO" || { log "FALLO no existe $REPO"; exit 1; }

log "inicio"

# 1) sincronizar. Si el pull falla se sigue de todos modos: archivar el .xls es
# más urgente que el versionado, y UPM sobrescribe el archivo cada mes.
if ! git pull --rebase --quiet 2>>"$LOG"; then
  log "AVISO git pull falló; se archiva igual y se intentará commitear después"
fi

# 2) archivar. Cada fuente por separado; el fallo de una no tumba a la otra.
fallas=0

ALOG="data/upm/archive.log"
alog_ini=$( { wc -l <"$ALOG"; } 2>/dev/null || echo 0)
salida="$(./scripts/archive_upm_1.3.1.sh 2>&1)"
estado=$?
log "archivador UPM: $salida (estado=$estado)"
if [ $estado -ne 0 ]; then
  fallas=$((fallas+1))
  FALLO="data/upm/FALLO_UPM_$(date -u +%Y%m%d).txt"
  {
    echo "Corrida fallida del archivador UPM 1.3.1"
    echo "fecha (UTC): $(date -u '+%Y-%m-%d %H:%M:%S')"
    echo "host: $(hostname)   repo: $REPO   commit: $(git rev-parse --short HEAD)"
    echo "estado de salida: $estado"
    echo
    echo "--- salida del archivador"
    echo "$salida"
    echo
    echo "--- $ALOG de esta corrida"
    tail -n +"$((alog_ini+1))" "$ALOG" 2>/dev/null
    echo
  } >>"$FALLO"
  log "FALLO UPM anotado en $FALLO"
fi

salida="$(./scripts/archive_sedetur_comovamos.sh 2>&1)"
estado=$?
log "archivador SEDETUR: $salida (estado=$estado)"
[ $estado -ne 0 ] && fallas=$((fallas+1))

# 3) versionar solo si hay material nuevo bajo data/upm/ o data/sedetur/
if [ -z "$(git status --porcelain -- data/upm data/sedetur)" ]; then
  log "sin cambios que versionar"
  log "fin (archivadores con falla: $fallas)"
  exit $([ "$fallas" -gt 0 ] && echo 2 || echo 0)
fi

nuevos="$(git status --porcelain -- data/upm data/sedetur | awk '{print $2}' | tr '\n' ' ')"
# Un patrón sin coincidencias hace fallar a `git add` entero (y FALLO_UPM_*.txt
# casi nunca existe), así que cada patrón se añade solo si hay algo que añadir.
for pat in 'data/upm/*.xls' 'data/upm/*.xls.hdr' 'data/upm/FALLO_UPM_*.txt' 'data/upm/SHA256SUMS.txt' 'data/upm/capturas.tsv' 'data/sedetur/*.pdf' 'data/sedetur/SHA256SUMS.txt'; do
  [ -n "$(git ls-files -mo --exclude-standard -- "$pat")" ] && git add -- "$pat"
done
if git diff --cached --quiet; then
  log "cambios en data/ pero nada archivable (¿solo los logs?); nada que commitear"
  log "fin (archivadores con falla: $fallas)"
  exit $([ "$fallas" -gt 0 ] && echo 2 || echo 0)
fi

git commit --quiet -m "Archivadores: snapshots de UPM 1.3.1 y SEDETUR ($(date '+%Y-%m-%d'))$( [ "$fallas" -gt 0 ] && echo ' — con FALLO')" 2>>"$LOG"
if git push --quiet 2>>"$LOG"; then
  log "OK commit y push de: $nuevos"
else
  log "FALLO push; el commit quedó local en $REPO con: $nuevos"
fi

log "fin (archivadores con falla: $fallas)"
exit $([ "$fallas" -gt 0 ] && echo 2 || echo 0)
