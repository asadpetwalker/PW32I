import glob
import sys
import gdstk
import numpy as np
from PIL import Image, ImageDraw

gds_files = sorted(glob.glob("runs/wokwi/final/gds/*.gds")) or sorted(
    glob.glob("runs/wokwi/*-klayout-streamout/*.gds")
)
if not gds_files:
    print("No GDS file found, skipping GIF")
    sys.exit(0)

lib = gdstk.read_gds(gds_files[0])
top = lib.top_level()[0]
bbox = top.bounding_box()
(xmin, ymin), (xmax, ymax) = bbox

width = 1400
scale = width / (xmax - xmin)
height = max(1, int((ymax - ymin) * scale))

# GF180MCU GDS layers: (layer_num, datatype, RGBA_color)
stages = [
    [(21, 0, (45, 70, 120, 140)), (22, 0, (40, 140, 110, 160))],   # Nwell + COMP
    [(30, 0, (220, 60, 60, 180))],                                  # Poly2
    [(33, 0, (200, 200, 200, 180)), (34, 0, (60, 150, 255, 175))], # Contact + Metal1
    [(35, 0, (180, 255, 180, 180)), (36, 0, (60, 220, 120, 175))], # Via1 + Metal2
    [(38, 0, (255, 220, 120, 180)), (42, 0, (255, 175, 50, 185))], # Via2 + Metal3
    [(40, 0, (255, 140, 255, 180)), (46, 0, (210, 80, 230, 190))], # Via3 + Metal4
    [(41, 0, (255, 255, 255, 180)), (81, 0, (240, 240, 255, 200))],# Via4 + Metal5
]

canvas = Image.new("RGBA", (width, height), (13, 17, 23, 255))
frames = [canvas.convert("P", palette=Image.Palette.ADAPTIVE)]

for stage in stages:
    overlay = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    drew_any = False

    for layer, dt, color in stage:
        for poly in top.get_polygons(layer=layer, datatype=dt):
            pts = poly.points
            if len(pts) < 3:
                continue
            x = (pts[:, 0] - xmin) * scale
            y = height - (pts[:, 1] - ymin) * scale
            xy = np.column_stack((x, y)).astype(np.int32).ravel().tolist()
            draw.polygon(xy, fill=color)
            drew_any = True

    if drew_any:
        canvas = Image.alpha_composite(canvas, overlay)
        frames.append(canvas.convert("P", palette=Image.Palette.ADAPTIVE))

durations = [500] * (len(frames) - 1) + [2200]
frames[0].save(
    "gds_lapse.gif",
    save_all=True,
    append_images=frames[1:],
    duration=durations,
    loop=0,
    optimize=True,
)
print(f"Saved gds_lapse.gif ({len(frames)} frames)")
