"""
Script para reproducir los 4 videos originales junto a sus versiones reconstruidas
en un grid de 4x2 (4 filas, 2 columnas) de forma simultánea usando OpenCV.

Columna izquierda: Video original
Columna derecha: Video reconstruido

Controles:
  - 'q' o ESC: Salir
  - ESPACIO: Pausar/Reanudar
"""

import cv2
import numpy as np
import os
import sys

# --- Configuración de videos ---
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
RESULTADOS_DIR = os.path.join(BASE_DIR, "Resultados")

# Usar Resultados/ si los videos reconstruidos existen ahí
if os.path.isfile(os.path.join(RESULTADOS_DIR, "rec_v1.mp4")):
    REC_DIR = RESULTADOS_DIR
    VID_DIR = RESULTADOS_DIR
else:
    REC_DIR = BASE_DIR
    VID_DIR = BASE_DIR

# Pares: (etiqueta, ruta original, ruta reconstruido)
VIDEO_PAIRS = [
    (
        "V1 (512k, No QP)",
        os.path.join(VID_DIR, "mobile_v1_512k_noqp.mp4"),
        os.path.join(REC_DIR, "rec_v1.mp4"),
    ),
    (
        "V2 (256k, No QP)",
        os.path.join(VID_DIR, "mobile_v2_256k_noqp.mp4"),
        os.path.join(REC_DIR, "rec_v2.mp4"),
    ),
    (
        "V3 (No Bitrate, qp5)",
        os.path.join(VID_DIR, "mobile_v3_nobitrate_qp5.mp4"),
        os.path.join(REC_DIR, "rec_v3.mp4"),
    ),
    (
        "V4 (No Bitrate, qp20)",
        os.path.join(VID_DIR, "mobile_v4_nobitrate_qp20.mp4"),
        os.path.join(REC_DIR, "rec_v4.mp4"),
    ),
]

# Tamaño de cada celda del grid (ancho x alto)
CELL_W = 360
CELL_H = 288

# Colores
COLOR_BG = (30, 30, 30)
COLOR_LABEL_ORIG = (0, 200, 100)      # Verde para original
COLOR_LABEL_REC = (100, 150, 255)     # Azul para reconstruido
COLOR_HEADER = (255, 255, 255)
COLOR_PAUSED = (0, 0, 255)

FONT = cv2.FONT_HERSHEY_SIMPLEX
FONT_SCALE = 0.5
FONT_THICKNESS = 1
LABEL_HEIGHT = 30  # Altura de la barra de etiqueta


def draw_label(frame, text, color):
    """Dibuja una barra con etiqueta en la parte superior del frame."""
    h, w = frame.shape[:2]
    # Barra semitransparente
    overlay = frame.copy()
    cv2.rectangle(overlay, (0, 0), (w, LABEL_HEIGHT), (0, 0, 0), -1)
    cv2.addWeighted(overlay, 0.6, frame, 0.4, 0, frame)
    # Texto
    text_size = cv2.getTextSize(text, FONT, FONT_SCALE, FONT_THICKNESS)[0]
    text_x = (w - text_size[0]) // 2
    text_y = (LABEL_HEIGHT + text_size[1]) // 2
    cv2.putText(frame, text, (text_x, text_y), FONT, FONT_SCALE, color, FONT_THICKNESS, cv2.LINE_AA)
    return frame


def main():
    # --- Verificar que todos los archivos existen ---
    for label, orig, rec in VIDEO_PAIRS:
        for path in (orig, rec):
            if not os.path.isfile(path):
                print(f"[ERROR] No se encontró el archivo: {path}")
                sys.exit(1)

    # --- Abrir todos los VideoCapture ---
    caps = []  # Lista de (label, cap_orig, cap_rec)
    for label, orig, rec in VIDEO_PAIRS:
        cap_orig = cv2.VideoCapture(orig)
        cap_rec = cv2.VideoCapture(rec)
        if not cap_orig.isOpened():
            print(f"[ERROR] No se pudo abrir: {orig}")
            sys.exit(1)
        if not cap_rec.isOpened():
            print(f"[ERROR] No se pudo abrir: {rec}")
            sys.exit(1)
        caps.append((label, cap_orig, cap_rec))

    # Obtener FPS del primer video (se usa como referencia)
    fps = caps[0][1].get(cv2.CAP_PROP_FPS)
    if fps <= 0:
        fps = 30.0
    delay = int(1000 / fps)

    # Dimensiones del grid: 4 filas x 2 columnas
    GRID_COLS = 2
    GRID_ROWS = len(VIDEO_PAIRS)
    grid_w = GRID_COLS * CELL_W
    grid_h = GRID_ROWS * CELL_H

    window_name = "Grid de Videos: Original vs Reconstruido"
    cv2.namedWindow(window_name, cv2.WINDOW_NORMAL)
    cv2.resizeWindow(window_name, grid_w, grid_h)

    paused = False
    frame_count = 0

    print(f"Reproduciendo {len(VIDEO_PAIRS) * 2} videos en grid {GRID_ROWS}x{GRID_COLS}")
    print(f"FPS: {fps:.1f} | Celda: {CELL_W}x{CELL_H} | Ventana: {grid_w}x{grid_h}")
    print("Controles: 'q'/ESC = Salir | ESPACIO = Pausar/Reanudar")

    while True:
        if not paused:
            grid = np.full((grid_h, grid_w, 3), COLOR_BG, dtype=np.uint8)
            all_finished = True

            for row, (label, cap_orig, cap_rec) in enumerate(caps):
                # Leer frame original
                ret_orig, frame_orig = cap_orig.read()
                ret_rec, frame_rec = cap_rec.read()

                if ret_orig:
                    all_finished = False
                    frame_orig = cv2.resize(frame_orig, (CELL_W, CELL_H))
                    draw_label(frame_orig, f"ORIGINAL - {label}", COLOR_LABEL_ORIG)
                else:
                    frame_orig = np.full((CELL_H, CELL_W, 3), COLOR_BG, dtype=np.uint8)
                    cv2.putText(frame_orig, "FIN", (CELL_W // 2 - 30, CELL_H // 2),
                                FONT, 1, (100, 100, 100), 2, cv2.LINE_AA)

                if ret_rec:
                    all_finished = False
                    frame_rec = cv2.resize(frame_rec, (CELL_W, CELL_H))
                    draw_label(frame_rec, f"RECONSTRUIDO - {label}", COLOR_LABEL_REC)
                else:
                    frame_rec = np.full((CELL_H, CELL_W, 3), COLOR_BG, dtype=np.uint8)
                    cv2.putText(frame_rec, "FIN", (CELL_W // 2 - 30, CELL_H // 2),
                                FONT, 1, (100, 100, 100), 2, cv2.LINE_AA)

                # Colocar en el grid
                y_start = row * CELL_H
                y_end = y_start + CELL_H
                # Columna 0: Original
                grid[y_start:y_end, 0:CELL_W] = frame_orig
                # Columna 1: Reconstruido
                grid[y_start:y_end, CELL_W:CELL_W * 2] = frame_rec

            frame_count += 1

            if all_finished:
                print("Todos los videos han terminado. Reiniciando...")
                for _, cap_orig, cap_rec in caps:
                    cap_orig.set(cv2.CAP_PROP_POS_FRAMES, 0)
                    cap_rec.set(cv2.CAP_PROP_POS_FRAMES, 0)
                frame_count = 0
                continue

        # Si está pausado, mostrar indicador
        display = grid.copy() if paused else grid
        if paused:
            cv2.putText(display, "|| PAUSADO", (10, grid_h - 15),
                        FONT, 0.7, COLOR_PAUSED, 2, cv2.LINE_AA)

        cv2.imshow(window_name, display)

        key = cv2.waitKey(delay) & 0xFF
        if key == ord('q') or key == 27:  # q o ESC
            break
        elif key == ord(' '):  # Espacio
            paused = not paused
            if paused:
                print(f"Pausado en frame {frame_count}")
            else:
                print("Reanudado")

    # --- Liberar recursos ---
    for _, cap_orig, cap_rec in caps:
        cap_orig.release()
        cap_rec.release()
    cv2.destroyAllWindows()
    print("Reproducción finalizada.")


if __name__ == "__main__":
    main()
