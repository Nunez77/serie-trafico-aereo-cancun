# AFAC · Estadística Operativa de Aeropuertos 2006-2026 · versión del 26-nov-2026

**Versión nueva, sellada aparte.** No sustituye a `data/afac_aeropuertos_2006_2026.xlsx`, el libro
que se usó antes y que está sólo en la MacBook (gitignored, en ningún commit). AFAC revisa: esta es
otra versión y no se ha cotejado con aquélla.

| | |
|---|---|
| Archivo | `producto-aeropuertos-2006-2026-sep-27102026.xlsx`, nombre original de la fuente |
| Página | https://www.gob.mx/afac/acciones-y-programas/estadisticas-280404, enlace «(Excel File) Estadística Operativa de Aeropuertos / Statistics by Airport 2006-2026» |
| URL directa | https://www.gob.mx/cms/uploads/attachment/file/1112825/producto-aeropuertos-2006-2026-sep-27102026.xlsx |
| Último dato | **septiembre de 2026** (así lo dicen el nombre del archivo y los PDF de la misma página) |
| Last-Modified | Tue, 27 Oct 2026 16:19:07 GMT · cabeceras completas en `hdr_afac.txt` |
| Tamaño · SHA256 | 705,225 bytes · `156b4d72a90cc4fd932936d0e308a54c4bf89e7d10ae9d5cabb43a2ef324e729` |
| Hojas | `graficos_graphics` (747 × 29) y `TD Prod Aptos` (107 × 22) |

**Cómo se bajó.** La página de estadísticas sirve un cierre de JavaScript a clientes que no son
navegador. El enlace se leyó en Chrome. El adjunto `/cms/uploads/` **no** tiene ese cierre: se bajó
con `curl` sin cabeceras especiales y su SHA256 coincide con el del mismo archivo bajado dentro de
Chrome.

**No se corrió el frente 2.** Los scripts siguen apuntando a `data/afac_aeropuertos_2006_2026.xlsx`.
El `.xlsx` no se versiona (repo público; ver `.gitignore`); sí el sello y esta procedencia.

⚠ **Desde un clon, la línea del `.xlsx` en `SHA256SUMS.txt` falla** hasta que se baje el archivo de la URL
directa. Es esperado: el sello se escribió sobre la copia local del 26-nov y el hash de arriba es el de
referencia.
