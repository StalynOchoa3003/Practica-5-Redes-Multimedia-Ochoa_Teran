#!/usr/bin/env python3
"""
Script para graficar los resultados de PSNR de la Práctica 5.
Genera dos gráficas:
  1. Barras comparativas con el PSNR promedio por variante
  2. PSNR frame-a-frame para las 4 variantes
"""

import re
import os
import matplotlib
matplotlib.use('Agg')  # Backend sin GUI
import matplotlib.pyplot as plt
import numpy as np

# Directorio de trabajo
WORKDIR = os.path.dirname(os.path.abspath(__file__))
RESULTADOS_DIR = os.path.join(WORKDIR, "Resultados")

# Usar Resultados/ si los archivos PSNR existen ahí, sino usar WORKDIR
if os.path.isfile(os.path.join(RESULTADOS_DIR, "psnr_v1_512k_noqp.txt")):
    DATA_DIR = RESULTADOS_DIR
    print(f"Usando archivos de: {RESULTADOS_DIR}")
else:
    DATA_DIR = WORKDIR
    print(f"Usando archivos de: {WORKDIR}")

# Definición de variantes: (etiqueta, archivo PSNR)
variantes = [
    ("V1\n512k\nNo_QP",     "psnr_v1_512k_noqp.txt"),
    ("V2\n256k\nNo_QP",     "psnr_v2_256k_noqp.txt"),
    ("V3\nNo_Bitrate\nqp5", "psnr_v3_nobitrate_qp5.txt"),
    ("V4\nNo_Bitrate\nqp20","psnr_v4_nobitrate_qp20.txt"),
]

# Colores vibrantes
colores = ['#2196F3', '#FF9800', '#4CAF50', '#F44336']

# ── Parsear archivos PSNR ──
medias = []
stdvs = []
frames_data = []

for label, fname in variantes:
    filepath = os.path.join(DATA_DIR, fname)
    with open(filepath, 'r') as f:
        lines = f.readlines()

    # Leer líneas y calcular PSNR
    frame_psnr = []
    for line in lines:
        line = line.strip()
        if line and not line.startswith("psnr"):
            try:
                frame_psnr.append(float(line))
            except ValueError:
                pass
    frames_data.append(frame_psnr)
    
    media = np.mean(frame_psnr) if frame_psnr else 0
    stdv = np.std(frame_psnr) if frame_psnr else 0
    medias.append(media)
    stdvs.append(stdv)

    print(f"{label.replace(chr(10), ' ')}: mean={media:.2f} dB, stdv={stdv:.2f}")

# ── Gráfica 1: Barras comparativas de PSNR promedio ──
fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(12, 5))

etiquetas = [v[0] for v in variantes]
x = np.arange(len(etiquetas))

bars = ax1.bar(x, medias, color=colores, width=0.6, edgecolor='black', linewidth=0.8, yerr=stdvs, capsize=5)
ax1.set_xlabel('Video Codificado', fontsize=11, fontweight='bold')
ax1.set_ylabel('PSNR Promedio (dB)', fontsize=11, fontweight='bold')
ax1.set_title('PSNR Promedio por Variante', fontsize=12, fontweight='bold')
ax1.set_xticks(x)
ax1.set_xticklabels(etiquetas, fontsize=9)
ax1.grid(axis='y', alpha=0.3, linestyle='--')
max_media = max(medias) if medias and max(medias) > 0 else 50
ax1.set_ylim(0, max_media * 1.3)

# Añadir valor sobre cada barra
for bar, media in zip(bars, medias):
    ax1.text(bar.get_x() + bar.get_width()/2., bar.get_height() + 0.5,
             f'{media:.2f} dB', ha='center', va='bottom', fontweight='bold', fontsize=11)

# ── Gráfica 2: PSNR frame a frame ──
for i, (label, fname) in enumerate(variantes):
    ax2.plot(range(1, len(frames_data[i])+1), frames_data[i],
             color=colores[i], alpha=0.8, linewidth=1.2,
             label=label.replace('\n', ' '))

ax2.set_xlabel('Frame', fontsize=12, fontweight='bold')
ax2.set_ylabel('PSNR (dB)', fontsize=12, fontweight='bold')
ax2.set_title('PSNR Frame a Frame', fontsize=14, fontweight='bold')
ax2.legend(loc='lower left', fontsize=10)
ax2.grid(alpha=0.3, linestyle='--')

plt.tight_layout()
output_path = os.path.join(WORKDIR, 'grafica_psnr.png')
plt.savefig(output_path, dpi=150, bbox_inches='tight')
print(f"\nGráfica guardada en: {output_path}")
