#!/usr/bin/env python3
"""Gera 60 frames PNG do anel giratório para o tema Plymouth."""
import math
import os
from PIL import Image, ImageDraw, ImageFilter

OUT_DIR = os.path.join(os.path.dirname(__file__), "assets")
os.makedirs(OUT_DIR, exist_ok=True)

SIZE    = 120      # canvas size — anel maior
PAD     = 8        # padding para o glow não ser cortado
R       = 46       # raio
LW      = 5        # espessura da linha
CX      = SIZE / 2
CY      = SIZE / 2
NFRAMES = 60

# Branco puro para o arco principal, ponta com brilho azul
WR, WG, WB = 255, 255, 255
BR, BG, BB = 120, 180, 255   # azul-frio pálido para o glow da ponta

def rgba(r, g, b, a):
    return (r, g, b, int(a * 255))

def draw_arc_segment(draw, theta_start, theta_end, color, width, steps=60):
    """Desenha um arco como polyline para suavidade."""
    pts = []
    for k in range(steps + 1):
        t = theta_start + (theta_end - theta_start) * k / steps
        x = CX + R * math.cos(t)
        y = CY + R * math.sin(t)
        pts.append((x, y))
    if len(pts) >= 2:
        draw.line(pts, fill=color, width=width, joint="curve")

def draw_frame(theta):
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)

    # Trilho fantasma
    box = [CX - R - LW//2, CY - R - LW//2, CX + R + LW//2, CY + R + LW//2]
    draw.arc(box, start=0, end=360, fill=rgba(255, 255, 255, 14), width=LW - 1)

    # Cauda: 5 segmentos de transparência crescente
    tail_segments = [
        (theta - 2.80, theta - 2.10, rgba(WR, WG, WB, 12),  LW - 2),
        (theta - 2.10, theta - 1.50, rgba(WR, WG, WB, 40),  LW - 1),
        (theta - 1.50, theta - 0.95, rgba(WR, WG, WB, 90),  LW),
        (theta - 0.95, theta - 0.45, rgba(WR, WG, WB, 160), LW),
        (theta - 0.45, theta,        rgba(WR, WG, WB, 230), LW + 1),
    ]
    for t0, t1, color, w in tail_segments:
        draw_arc_segment(draw, t0, t1, color, w)

    # Ponta brilhante (dot branco com halo azul)
    hx = CX + R * math.cos(theta)
    hy = CY + R * math.sin(theta)

    # Halo externo (glow difuso)
    hr_outer = LW + 4
    draw.ellipse([hx - hr_outer, hy - hr_outer, hx + hr_outer, hy + hr_outer],
                 fill=rgba(BR, BG, BB, 60))

    # Ponto central branco
    hr = LW
    draw.ellipse([hx - hr, hy - hr, hx + hr, hy + hr],
                 fill=rgba(255, 255, 255, 255))

    return img

for i in range(NFRAMES):
    theta = i * 2 * math.pi / NFRAMES
    frame = draw_frame(theta)
    path = os.path.join(OUT_DIR, f"ring-{i}.png")
    frame.save(path, "PNG")

print(f"Gerados {NFRAMES} frames em {OUT_DIR}/ring-0.png … ring-{NFRAMES-1}.png  (SIZE={SIZE}px)")
