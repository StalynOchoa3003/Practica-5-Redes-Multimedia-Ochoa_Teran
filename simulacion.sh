#!/bin/bash
# ==============================================================================
# simulacion.sh - Automatización de la Práctica 5
# "Estudio del Tráfico de Video en una Red Ad hoc con NS-3 y EvalVid"
#
# Este script automatiza TODO el flujo completo para las 4 variantes:
#   1. Codifica el video fuente (ffmpeg + MP4Box + mp4trace)
#   2. Compila la simulación NS-3
#   3. Ejecuta la simulación para cada variante
#   4. Reconstruye los videos recibidos (etmp4 + ffmpeg)
#   5. Calcula PSNR
#   6. Genera archivos de delay, loss y rate
# ==============================================================================

# NO usar set -e para evitar que el script se detenga por errores menores

# ═══════════════════════════════════════════════════════════════════════════════
#                              CONFIGURACIÓN
# ═══════════════════════════════════════════════════════════════════════════════

# Rutas principales
PRACTICA_DIR="/home/stalyn/Escritorio/RedesMultimedia/Practica5"
RESULTADOS_DIR="${PRACTICA_DIR}/Resultados"
NS3_DIR="/home/stalyn/Escritorio/NS3/ns-3.47"

# Video fuente
VIDEO_YUV="${PRACTICA_DIR}/mobile_cif.yuv"
RESOLUCION="352x288"  # CIF
WIDTH=352
HEIGHT=288
FPS=30

# Definición de las 4 variantes de codificación
# Formato: NOMBRE|EXTRA_FLAGS
VARIANTES=(
    "v1_512k_noqp|-b:v 512k"
    "v2_256k_noqp|-b:v 256k"
    "v3_nobitrate_qp5|-q 5"
    "v4_nobitrate_qp20|-q 20"
)

# ═══════════════════════════════════════════════════════════════════════════════
#                      SOLICITAR DISTANCIA AL USUARIO
# ═══════════════════════════════════════════════════════════════════════════════

echo ""
echo "╔══════════════════════════════════════════════════════════════════════════╗"
echo "║        PRÁCTICA 5 - Tráfico de Video en Red Ad Hoc con NS-3           ║"
echo "║        Simulación con EvalVid + Canal Realista (Nakagami+LogDist)      ║"
echo "╚══════════════════════════════════════════════════════════════════════════╝"
echo ""
echo "Parámetros del canal (iguales a twoNodes.cc):"
echo "  - Estándar:        802.11g (ErpOfdmRate54Mbps)"
echo "  - Propagación:     LogDistance (exp=3.0, RefLoss=46.67dB)"
echo "  - Fading:          Nakagami (m=1.0 → Rayleigh, NLOS)"
echo "  - Potencia TX:     22 dBm"
echo "  - Ganancia antena: 2 dBi (TX y RX)"
echo "  - Sensibilidad RX: -90 dBm"
echo ""
read -p "Ingrese la distancia entre nodos en metros (ej: 20, 50, 80, 100): " DISTANCIA

# Validar que sea un número
if ! [[ "$DISTANCIA" =~ ^[0-9]+\.?[0-9]*$ ]]; then
    echo "[ERROR] '$DISTANCIA' no es un número válido."
    exit 1
fi

echo ""
echo "==> Distancia seleccionada: ${DISTANCIA} metros"
echo "==> Ejecutando las 4 variantes de video de forma continua..."
echo ""

# ═══════════════════════════════════════════════════════════════════════════════
#                         PREPARAR DIRECTORIO
# ═══════════════════════════════════════════════════════════════════════════════

mkdir -p "$RESULTADOS_DIR"

# Verificar que el video fuente existe
if [ ! -f "$VIDEO_YUV" ]; then
    echo "[ERROR] No se encontró el video fuente: $VIDEO_YUV"
    exit 1
fi

# ═══════════════════════════════════════════════════════════════════════════════
#     PASO 1: CODIFICACIÓN DEL VIDEO + HINT TRACK + TRAZAS (las 4 variantes)
# ═══════════════════════════════════════════════════════════════════════════════

echo "════════════════════════════════════════════════════════════════"
echo "  PASO 1/6: Codificación de las 4 variantes (ffmpeg + MP4Box + mp4trace)"
echo "════════════════════════════════════════════════════════════════"

for variante in "${VARIANTES[@]}"; do
    IFS='|' read -r NOMBRE EXTRA_FLAGS <<< "$variante"

    MP4_FILE="${RESULTADOS_DIR}/mobile_${NOMBRE}.mp4"
    TRAZA_FILE="${RESULTADOS_DIR}/traza_${NOMBRE}.f"

    # --- 1a. Codificar video con ffmpeg (codec mpeg4 para compatibilidad con EvalVid) ---
    if [ -f "$MP4_FILE" ] && [ -s "$MP4_FILE" ]; then
        # Verificar que tenga hint track
        HAS_HINT=$(ffprobe "$MP4_FILE" 2>&1 | grep -c "rtp")
        if [ "$HAS_HINT" -gt 0 ] && [ -f "$TRAZA_FILE" ] && [ -s "$TRAZA_FILE" ]; then
            echo "  [OK] Ya existe: mobile_${NOMBRE}.mp4 con hint track y traza"
            continue
        fi
    fi

    echo "  [>>] Codificando mobile_${NOMBRE}.mp4 (${EXTRA_FLAGS})..."
    ffmpeg -y -s "$RESOLUCION" -r $FPS -i "$VIDEO_YUV" \
        -vcodec mpeg4 $EXTRA_FLAGS \
        "$MP4_FILE" 2>/dev/null

    if [ ! -f "$MP4_FILE" ] || [ ! -s "$MP4_FILE" ]; then
        echo "  [ERROR] Falló la codificación de mobile_${NOMBRE}.mp4"
        continue
    fi
    echo "  [OK] mobile_${NOMBRE}.mp4 codificado ($(du -h "$MP4_FILE" | cut -f1))"

    # --- 1b. Añadir hint track RTP con MP4Box (OBLIGATORIO para mp4trace) ---
    echo "  [>>] Añadiendo hint track RTP (MP4Box -hint)..."
    MP4Box -hint "$MP4_FILE" 2>/dev/null
    if [ $? -ne 0 ]; then
        echo "  [WARN] MP4Box -hint falló, intentando sin hint..."
    fi

    # Verificar que se añadió el hint track
    HAS_HINT=$(ffprobe "$MP4_FILE" 2>&1 | grep -c "rtp")
    if [ "$HAS_HINT" -gt 0 ]; then
        echo "  [OK] Hint track RTP añadida correctamente"
    else
        echo "  [WARN] No se detectó hint track, mp4trace podría fallar"
    fi

    # --- 1c. Generar traza EvalVid con mp4trace ---
    echo "  [>>] Generando traza EvalVid: traza_${NOMBRE}.f..."
    mp4trace -f "$MP4_FILE" 2>/dev/null | grep -v "^Track" > "${TRAZA_FILE}.raw"

    # Corregir timestamps 'inf' → calcular desde frame number a 30fps
    python3 -c "
fps = 30.0
with open('${TRAZA_FILE}.raw') as fin, open('${TRAZA_FILE}', 'w') as fout:
    for line in fin:
        parts = line.strip().split('\t')
        if len(parts) >= 5 and parts[0].isdigit():
            frame_num = int(parts[0])
            parts[4] = f'{(frame_num - 1) / fps:.4f}'
            fout.write('\t'.join(parts) + '\n')
"
    rm -f "${TRAZA_FILE}.raw"

    if [ -f "$TRAZA_FILE" ] && [ -s "$TRAZA_FILE" ]; then
        NFRAMES=$(wc -l < "$TRAZA_FILE")
        echo "  [OK] traza_${NOMBRE}.f creada (${NFRAMES} frames)"
    else
        echo "  [ERROR] Traza vacía o no generada para ${NOMBRE}"
    fi

    echo ""
done

# ═══════════════════════════════════════════════════════════════════════════════
#                PASO 2: COMPILAR SIMULACIÓN NS-3
# ═══════════════════════════════════════════════════════════════════════════════

echo "════════════════════════════════════════════════════════════════"
echo "  PASO 2/6: Compilando simulación NS-3 (twoNodes_video)"
echo "════════════════════════════════════════════════════════════════"

cd "$NS3_DIR"
./ns3 build twoNodes_video 2>&1 | tail -5
if [ $? -eq 0 ]; then
    echo "  [OK] Compilación exitosa"
else
    echo "  [ERROR] Falló la compilación. Revisa twoNodes_video.cc"
    exit 1
fi

# ═══════════════════════════════════════════════════════════════════════════════
#            PASO 3: EJECUTAR SIMULACIÓN NS-3 PARA LAS 4 VARIANTES
# ═══════════════════════════════════════════════════════════════════════════════

echo ""
echo "════════════════════════════════════════════════════════════════"
echo "  PASO 3/6: Simulación NS-3 de las 4 variantes (distancia=${DISTANCIA}m)"
echo "════════════════════════════════════════════════════════════════"

for variante in "${VARIANTES[@]}"; do
    IFS='|' read -r NOMBRE EXTRA_FLAGS <<< "$variante"

    TRAZA_FILE="${RESULTADOS_DIR}/traza_${NOMBRE}.f"
    SD_FILE="${RESULTADOS_DIR}/sd_${NOMBRE}"
    RD_FILE="${RESULTADOS_DIR}/rd_${NOMBRE}"

    # Verificar que la traza existe y no está vacía
    if [ ! -f "$TRAZA_FILE" ] || [ ! -s "$TRAZA_FILE" ]; then
        echo "  [SKIP] Traza vacía o inexistente para ${NOMBRE}"
        continue
    fi

    echo ""
    echo "  [>>] Simulando ${NOMBRE} a ${DISTANCIA}m..."

    cd "$NS3_DIR"
    ./ns3 run "twoNodes_video \
        --distancia=${DISTANCIA} \
        --traceFile=${TRAZA_FILE} \
        --sdFile=${SD_FILE} \
        --rdFile=${RD_FILE}" 2>&1 | grep -v "^$" | tail -5

    # Verificar resultados
    if [ -f "$SD_FILE" ] && [ -s "$SD_FILE" ]; then
        sd_lines=$(wc -l < "$SD_FILE")
        rd_lines=0
        if [ -f "$RD_FILE" ] && [ -s "$RD_FILE" ]; then
            rd_lines=$(wc -l < "$RD_FILE")
        fi
        echo "  [OK] sd_${NOMBRE}: ${sd_lines} paquetes enviados"
        echo "  [OK] rd_${NOMBRE}: ${rd_lines} paquetes recibidos"
        if [ "$rd_lines" -lt "$sd_lines" ]; then
            perdidos=$((sd_lines - rd_lines))
            pct=$(echo "scale=2; ($perdidos * 100) / $sd_lines" | bc)
            echo "  [!!] PÉRDIDAS: ${perdidos} paquetes (${pct}%)"
        else
            echo "  [OK] Sin pérdidas de paquetes"
        fi
    else
        echo "  [ERROR] sd_${NOMBRE} vacío o no generado. La simulación pudo haber fallado."
    fi
done

# ═══════════════════════════════════════════════════════════════════════════════
#          PASO 4: RECONSTRUCCIÓN DE VIDEOS (etmp4 + ffmpeg)
# ═══════════════════════════════════════════════════════════════════════════════

echo ""
echo "════════════════════════════════════════════════════════════════"
echo "  PASO 4/6: Reconstrucción de videos (etmp4 + ffmpeg)"
echo "════════════════════════════════════════════════════════════════"

for variante in "${VARIANTES[@]}"; do
    IFS='|' read -r NOMBRE EXTRA_FLAGS <<< "$variante"

    MP4_FILE="${RESULTADOS_DIR}/mobile_${NOMBRE}.mp4"
    TRAZA_FILE="${RESULTADOS_DIR}/traza_${NOMBRE}.f"
    SD_FILE="${RESULTADOS_DIR}/sd_${NOMBRE}"
    RD_FILE="${RESULTADOS_DIR}/rd_${NOMBRE}"
    REC_BASE="${RESULTADOS_DIR}/rec_${NOMBRE}"
    REC_YUV="${RESULTADOS_DIR}/reconstruido_${NOMBRE}.yuv"

    # Verificar que el SD exista (si no, la simulación falló completamente)
    if [ ! -s "$SD_FILE" ]; then
        echo "  [SKIP] Archivo sd vacío para ${NOMBRE} (la simulación falló)"
        continue
    fi

    # Si hay 100% de pérdidas, el archivo RD puede estar vacío. Aseguramos que exista.
    if [ ! -f "$RD_FILE" ]; then
        touch "$RD_FILE"
    fi

    echo ""
    echo "  [>>] Reconstruyendo video ${NOMBRE}..."

    # etmp4: reconstruir video desde trazas de red
    # etmp4: reconstruir video desde trazas de red
    # Sintaxis: etmp4 -f -0 <sd> <rd> <traza.f> <original.mp4> <output_base>
    # NOTA 1: etmp4 tiene un error interno si se le pasan rutas absolutas largas (buffer overflow).
    #         Por lo tanto, nos movemos al directorio de resultados y usamos nombres cortos.
    # NOTA 2: etmp4 suele dar "double free" (código 134) al final, así que suprimimos el error.
    (
        cd "$RESULTADOS_DIR" || exit
        ln -sf "$(basename "$SD_FILE")" s_tmp
        ln -sf "$(basename "$RD_FILE")" r_tmp
        ln -sf "$(basename "$TRAZA_FILE")" t_tmp.f
        ln -sf "$(basename "$MP4_FILE")" m_tmp.mp4
        etmp4 -f -0 s_tmp r_tmp t_tmp.f m_tmp.mp4 out_tmp > /dev/null 2>&1
        rm -f s_tmp r_tmp t_tmp.f m_tmp.mp4
        [ -f out_tmp.mp4 ] && mv out_tmp.mp4 "$(basename "$REC_BASE").mp4"
        [ -f out_tmp.m4v ] && mv out_tmp.m4v "$(basename "$REC_BASE").m4v"
        [ -f out_tmp ] && mv out_tmp "$(basename "$REC_BASE")"
    ) || true

    # etmp4 puede generar .m4v, .mp4 o usar el nombre base. Buscamos el que tenga tamaño > 0
    REC_OUTPUT=""
    for ext in ".mp4" ".m4v" ""; do
        if [ -s "${REC_BASE}${ext}" ]; then
            REC_OUTPUT="${REC_BASE}${ext}"
            break
        fi
    done

    if [ -z "$REC_OUTPUT" ]; then
        echo "  [ERROR] etmp4 falló o el archivo generado está vacío para ${NOMBRE}"
        continue
    fi

    echo "  [OK] etmp4 generó: $(basename "$REC_OUTPUT") ($(du -h "$REC_OUTPUT" | cut -f1))"

    # Copiar como .mp4 para compatibilidad
    if [[ "$REC_OUTPUT" == *.m4v ]]; then
        cp "$REC_OUTPUT" "${REC_BASE}.mp4" 2>/dev/null
    fi

    # Decodificar a YUV para cálculo de PSNR
    echo "  [>>] Decodificando a YUV..."
    ffmpeg -y -i "$REC_OUTPUT" -s "$RESOLUCION" -pix_fmt yuv420p "$REC_YUV" 2>/dev/null

    if [ -f "$REC_YUV" ] && [ -s "$REC_YUV" ]; then
        echo "  [OK] reconstruido_${NOMBRE}.yuv creado ($(du -h "$REC_YUV" | cut -f1))"
    else
        echo "  [ERROR] No se pudo decodificar a YUV para ${NOMBRE}"
    fi

    # Crear copia como rec_vX.mp4 para el script de reproducción
    VNUM=$(echo "$NOMBRE" | grep -oP 'v\d')
    if [ -n "$VNUM" ]; then
        cp "${REC_BASE}.mp4" "${RESULTADOS_DIR}/rec_${VNUM}.mp4" 2>/dev/null || \
        cp "$REC_OUTPUT" "${RESULTADOS_DIR}/rec_${VNUM}.mp4" 2>/dev/null || true
    fi
done

# ═══════════════════════════════════════════════════════════════════════════════
#                    PASO 5: CÁLCULO DE PSNR
# ═══════════════════════════════════════════════════════════════════════════════

echo ""
echo "════════════════════════════════════════════════════════════════"
echo "  PASO 5/6: Cálculo de PSNR (original vs reconstruido)"
echo "════════════════════════════════════════════════════════════════"

for variante in "${VARIANTES[@]}"; do
    IFS='|' read -r NOMBRE EXTRA_FLAGS <<< "$variante"

    REC_YUV="${RESULTADOS_DIR}/reconstruido_${NOMBRE}.yuv"
    PSNR_FILE="${RESULTADOS_DIR}/psnr_${NOMBRE}.txt"

    if [ ! -f "$REC_YUV" ] || [ ! -s "$REC_YUV" ]; then
        echo "  [SKIP] No existe reconstruido_${NOMBRE}.yuv"
        continue
    fi

    echo "  [>>] Calculando PSNR para ${NOMBRE}..."
    psnr $WIDTH $HEIGHT 420 "$VIDEO_YUV" "$REC_YUV" > "$PSNR_FILE" 2>/dev/null

    if [ -f "$PSNR_FILE" ] && [ -s "$PSNR_FILE" ]; then
        HEADER=$(head -1 "$PSNR_FILE")
        echo "  [OK] ${NOMBRE}: ${HEADER}"
    else
        echo "  [ERROR] No se pudo calcular PSNR para ${NOMBRE}"
    fi
done

# ═══════════════════════════════════════════════════════════════════════════════
#          PASO 6: GENERAR ARCHIVOS DE DELAY, LOSS Y RATE
# ═══════════════════════════════════════════════════════════════════════════════

echo ""
echo "════════════════════════════════════════════════════════════════"
echo "  PASO 6/6: Generando archivos de delay, loss y rate"
echo "════════════════════════════════════════════════════════════════"

for variante in "${VARIANTES[@]}"; do
    IFS='|' read -r NOMBRE EXTRA_FLAGS <<< "$variante"

    TRAZA_FILE="${RESULTADOS_DIR}/traza_${NOMBRE}.f"
    SD_FILE="${RESULTADOS_DIR}/sd_${NOMBRE}"
    RD_FILE="${RESULTADOS_DIR}/rd_${NOMBRE}"
    VNUM=$(echo "$NOMBRE" | grep -oP 'v\d')

    DELAY_FILE="${RESULTADOS_DIR}/delay_rec_${VNUM}.txt"
    LOSS_FILE="${RESULTADOS_DIR}/loss_rec_${VNUM}.txt"
    RATE_S_FILE="${RESULTADOS_DIR}/rate_s_rec_${VNUM}.txt"
    RATE_R_FILE="${RESULTADOS_DIR}/rate_r_rec_${VNUM}.txt"

    if [ ! -s "$SD_FILE" ]; then
        echo "  [SKIP] Falta archivo sd para ${NOMBRE}"
        continue
    fi

    if [ ! -f "$RD_FILE" ]; then
        touch "$RD_FILE"
    fi

    echo "  [>>] Generando métricas para ${NOMBRE}..."

    python3 - "$TRAZA_FILE" "$SD_FILE" "$RD_FILE" "$DELAY_FILE" "$LOSS_FILE" "$RATE_S_FILE" "$RATE_R_FILE" << 'PYEOF'
import sys

traza_file = sys.argv[1]
sd_file = sys.argv[2]
rd_file = sys.argv[3]
delay_file = sys.argv[4]
loss_file = sys.argv[5]
rate_s_file = sys.argv[6]
rate_r_file = sys.argv[7]

# --- Leer traza (frames) ---
frames = []
with open(traza_file) as f:
    for line in f:
        parts = line.strip().split()
        if len(parts) >= 5:
            frames.append({
                'num': int(parts[0]),
                'type': parts[1],
                'size': int(parts[2]),
                'pkts': int(parts[3]),
                'time': float(parts[4])
            })

# --- Leer sd (paquetes enviados) ---
sd_pkts = {}
with open(sd_file) as f:
    for line in f:
        parts = line.strip().split()
        if len(parts) >= 4:
            ts = float(parts[0])
            pkt_id = int(parts[2])
            sd_pkts[pkt_id] = ts

# --- Leer rd (paquetes recibidos) ---
rd_pkts = {}
with open(rd_file) as f:
    for line in f:
        parts = line.strip().split()
        if len(parts) >= 4:
            ts = float(parts[0])
            pkt_id = int(parts[2])
            rd_pkts[pkt_id] = ts

# --- Asignar paquetes a frames y calcular métricas ---
pkt_id = 1
frame_delays = []
total_lost_h = 0; total_h = 0
total_lost_p = 0; total_p = 0

for fr in frames:
    npkts = fr['pkts']
    delays = []
    lost = 0
    for p in range(npkts):
        if pkt_id in sd_pkts:
            if fr['type'] == 'H': total_h += 1
            else: total_p += 1
            if pkt_id in rd_pkts:
                d = rd_pkts[pkt_id] - sd_pkts[pkt_id]
                delays.append(d)
            else:
                lost += 1
                if fr['type'] == 'H': total_lost_h += 1
                else: total_lost_p += 1
        pkt_id += 1

    avg_delay = sum(delays) / len(delays) if delays else 0
    frame_delays.append({
        'num': fr['num'],
        'lost_flag': 1 if lost > 0 else 0,
        'delay': avg_delay,
    })

# --- Escribir delay ---
with open(delay_file, 'w') as f:
    prev_delay = 0
    for i, fd in enumerate(frame_delays):
        interval = 1.0/30.0 if i > 0 else 0
        jitter = abs(fd['delay'] - prev_delay) if i > 0 else 0
        deviation = fd['delay'] - prev_delay if i > 0 else 0
        f.write(f"{fd['num']}\t{fd['lost_flag']}\t{fd['delay']:.6f}\t{interval:.6f}\t{jitter:.6f}\t{deviation:.6f}\n")
        prev_delay = fd['delay']

# --- Escribir loss ---
total_all = total_h + total_p
total_lost_all = total_lost_h + total_lost_p
loss_h = (total_lost_h / total_h * 100) if total_h > 0 else 0
loss_p = (total_lost_p / total_p * 100) if total_p > 0 else 0
loss_all = (total_lost_all / total_all * 100) if total_all > 0 else 0
with open(loss_file, 'w') as f:
    f.write(f"    {loss_h:.2f}    {loss_p:.2f}    {loss_all:.2f}    {loss_all:.2f}\n")

# --- Escribir rate ---
def calc_rate(pkts_dict, outfile):
    if not pkts_dict:
        with open(outfile, 'w') as f:
            f.write("0.000\t0.0\t0.0\n")
        return
    sorted_items = sorted(pkts_dict.items(), key=lambda x: x[1])
    t_start = sorted_items[0][1]
    interval = 1.0
    total_bytes = 0; t_ref = t_start; slot_bytes = 0
    rates = []
    for pid, ts in sorted_items:
        total_bytes += 1014
        slot_bytes += 1014
        if ts - t_ref >= interval:
            elapsed = ts - t_start
            rate_inst = slot_bytes * 8 / max(ts - t_ref, 0.001)
            rate_avg = total_bytes * 8 / elapsed if elapsed > 0 else 0
            rates.append((elapsed, rate_inst, rate_avg))
            t_ref = ts; slot_bytes = 0
    if slot_bytes > 0:
        elapsed = sorted_items[-1][1] - t_start
        rate_inst = slot_bytes * 8 / max(sorted_items[-1][1] - t_ref, 0.001)
        rate_avg = total_bytes * 8 / elapsed if elapsed > 0 else 0
        rates.append((elapsed, rate_inst, rate_avg))
    with open(outfile, 'w') as f:
        for t, ri, ra in rates:
            f.write(f"{t:.3f}\t{ri:.1f}\t{ra:.1f}\n")

calc_rate(sd_pkts, rate_s_file)
calc_rate(rd_pkts, rate_r_file)

print(f"    Pérdidas: H={loss_h:.2f}% P={loss_p:.2f}% Total={loss_all:.2f}%")
PYEOF

    echo "  [OK] delay_rec_${VNUM}.txt, loss_rec_${VNUM}.txt, rate_s/r_rec_${VNUM}.txt"
done

# ═══════════════════════════════════════════════════════════════════════════════
#                          RESUMEN FINAL
# ═══════════════════════════════════════════════════════════════════════════════

echo ""
echo "╔══════════════════════════════════════════════════════════════════════════╗"
echo "║                     SIMULACIÓN COMPLETADA                              ║"
echo "╠══════════════════════════════════════════════════════════════════════════╣"
printf "║  Distancia: %-58s ║\n" "${DISTANCIA} metros"
printf "║  Resultados: %-57s ║\n" "${RESULTADOS_DIR}/"
echo "╚══════════════════════════════════════════════════════════════════════════╝"
echo ""
echo "Archivos generados:"
echo "─────────────────────────────────────"
ls -1 "$RESULTADOS_DIR/" 2>/dev/null
echo ""

# Resumen de PSNR
echo "═══ Resumen PSNR ═══"
for variante in "${VARIANTES[@]}"; do
    IFS='|' read -r NOMBRE EXTRA_FLAGS <<< "$variante"
    PSNR_FILE="${RESULTADOS_DIR}/psnr_${NOMBRE}.txt"
    if [ -f "$PSNR_FILE" ] && [ -s "$PSNR_FILE" ]; then
        # Calcular el promedio usando awk
        PSNR_MEAN=$(awk '{sum+=$1; count++} END {if(count>0) printf "%.2f", sum/count; else print "0"}' "$PSNR_FILE")
        echo "  ${NOMBRE}: ${PSNR_MEAN} dB"
    else
        echo "  ${NOMBRE}: NO DISPONIBLE"
    fi
done

echo ""
echo "═══ Resumen Pérdidas ═══"
for variante in "${VARIANTES[@]}"; do
    IFS='|' read -r NOMBRE EXTRA_FLAGS <<< "$variante"
    VNUM=$(echo "$NOMBRE" | grep -oP 'v\d')
    LOSS_FILE="${RESULTADOS_DIR}/loss_rec_${VNUM}.txt"
    if [ -f "$LOSS_FILE" ] && [ -s "$LOSS_FILE" ]; then
        echo "  ${NOMBRE}: $(cat "$LOSS_FILE")"
    else
        echo "  ${NOMBRE}: NO DISPONIBLE"
    fi
done

echo ""
echo "=== TODO LISTO ==="
