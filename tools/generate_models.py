"""Генератор 3D-моделей комплектующих ПК (GLB, glTF 2.0).

Запуск:     python3 tools/generate_models.py [id ...]
Результат:  assets/models/<id>.glb — отдельная модель для каждого товара каталога.

Модели процедурные: строятся из параметрических деталей (вентиляторы, рёбра
радиаторов, тепловые трубки, разъёмы, наклейки) в реальных размерах (мм → м).
Зависимостей нет — только стандартная библиотека Python (см. gltf_kit.py).
"""
import os
import random
import sys

from gltf_kit import (Image, Mat, Model, Texture, bezier, contacts_image, glow, holes_image,
                      hue, pads_image, pcb_image, pins_image, rounded_path, stripes_image)

OUT_DIR = os.path.join(os.path.dirname(__file__), "..", "assets", "models")

# ──────────────────────────────── материалы ─────────────────────────────────
GOLD = Mat((214, 176, 70), 1.0, 0.25)
COPPER = Mat((190, 112, 70), 1.0, 0.28)
NICKEL = Mat((205, 205, 210), 1.0, 0.18)
ALU = Mat((200, 203, 208), 1.0, 0.32)
ALU_DARK = Mat((78, 80, 86), 0.9, 0.38)
STEEL = Mat((165, 168, 173), 1.0, 0.35)
GRAPHITE = Mat((44, 45, 48), 0.85, 0.42)
BLACK = Mat((20, 20, 22), 0.0, 0.55)
BLACK_SOFT = Mat((30, 30, 33), 0.1, 0.75)
BLACK_METAL = Mat((30, 31, 34), 0.8, 0.45)
BLACK_GLOSS = Mat((14, 14, 16), 0.3, 0.2)
WHITE = Mat((238, 238, 236), 0.0, 0.45)
WHITE_METAL = Mat((236, 236, 236), 0.3, 0.4)
CHIP = Mat((26, 26, 28), 0.1, 0.35)
SMD_CAP = Mat((170, 130, 80), 0.1, 0.5)
SMD_RES = Mat((25, 25, 25), 0.0, 0.6)
CHOKE = Mat((70, 72, 76), 0.6, 0.45)
CAP_TOP = Mat((180, 182, 186), 1.0, 0.3)
RUBBER = Mat((26, 26, 28), 0.0, 0.9)
GLASS = Mat((40, 44, 50), 0.0, 0.05, alpha=0.12, mode="BLEND", double=True)
PCB_GREEN = Mat((255, 255, 255), 0.1, 0.45,
                tex=Texture(pcb_image((24, 92, 48), (36, 120, 62), seed=3)), tile=40)
PCB_BLACK = Mat((255, 255, 255), 0.1, 0.4,
                tex=Texture(pcb_image((22, 23, 26), (34, 36, 40), pad=(88, 88, 92, 255), seed=7)), tile=60)
LGA_PADS = Mat((255, 255, 255), 0.6, 0.3, tex=Texture(pads_image()), tile=40)
SOCKET_PINS = Mat((255, 255, 255), 0.5, 0.35, tex=Texture(pins_image()), tile=40)
CONTACTS = Mat((255, 255, 255), 0.8, 0.3, tex=Texture(contacts_image()))
CONTACTS_BLACK = Mat((255, 255, 255), 0.8, 0.3, tex=Texture(contacts_image((22, 23, 26))))
FIN_STRIPES = Mat((255, 255, 255), 0.7, 0.4, tex=Texture(stripes_image()))


def perforation(hole_color, r=0.36):
    """Отверстия, нарисованные на сплошной панели (тёмные точки)."""
    img = Image(64, 64, (0, 0, 0, 0))
    half = 32
    for cx, cy in [(16, 16), (48, 16), (0, 48), (32, 48), (64, 48)]:
        img.disc(cx, cy, 64 * r / 2, hole_color + (255,), wrap=True)
    return Mat((255, 255, 255), 0.0, 0.7, tex=Texture(img), mode="MASK")


def see_through_mesh(color, metallic=0.4, r=0.36):
    """Сквозная сетка: сквозь отверстия видно то, что внутри корпуса."""
    return Mat(color, metallic, 0.5, tex=Texture(holes_image((255, 255, 255), r=r)),
               mode="MASK", double=True)


# ──────────────────────────── общие детали ──────────────────────────────────


def smd_field(m, x0, z0, x1, z1, y, count, seed=1):
    """Россыпь мелких SMD-компонентов на плате."""
    rnd = random.Random(seed)
    for _ in range(count):
        x, z = rnd.uniform(x0, x1), rnd.uniform(z0, z1)
        kind = rnd.random()
        if kind < 0.45:
            m.box(SMD_CAP, (x, y + 0.3, z), (1.0, 0.6, 0.5), rot=(0, rnd.choice([0, 90]), 0))
        elif kind < 0.85:
            m.box(SMD_RES, (x, y + 0.2, z), (1.0, 0.4, 0.5), rot=(0, rnd.choice([0, 90]), 0))
        else:
            s = rnd.uniform(2.5, 5)
            m.box(CHIP, (x, y + 0.4, z), (s, 0.8, s), r=0.2, seg=1)


def fan_round(m, center, radius, depth, blade_mat, hub_mat, blades=9, rot=(0, 0, 0),
              back=True, rgb=False, hub_text=None):
    """Круглый вентилятор (видеокарты, БП). Смотрит вдоль +Z."""
    with m.at(center, rot):
        if back:
            m.cyl(BLACK_SOFT, (0, 0, -depth / 2 - 0.6), radius * 1.02, 1.0, axis="z", seg=48)
        m.blades(blade_mat, (0, 0, 0), radius * 0.34, radius * 0.97, n=blades, depth=depth * 0.75)
        hub_r = radius * 0.34
        m.lathe(hub_mat, [(0, -depth / 2), (hub_r, -depth / 2), (hub_r, depth * 0.3),
                          (hub_r * 0.85, depth / 2), (0, depth / 2)], axis="z", seg=40)
        if hub_text:
            m.label((0, 0, depth / 2), [hub_text], "+z", width=hub_r * 1.3, fg=(230, 230, 230))
        if rgb:
            for k in range(24):
                m.ring(glow(hue(k / 24)), (0, 0, depth / 2 - 1), radius * 1.06, radius * 1.0, 1.4,
                       axis="z", seg=2, a0=k * 15, a1=(k + 1) * 15)


def fan_square(m, center, size, depth, frame_mat, blade_mat, hub_mat, rot=(0, 0, 0),
               blades=9, rgb=False, pads=None, hub_text=None):
    """Корпусной вентилятор с квадратной рамкой. Смотрит вдоль +Z."""
    half = size / 2
    r_in = half * 0.95
    with m.at(center, rot):
        m.rect_ring(frame_mat, (0, 0, 0), half, half, r_in, depth)
        for sx in (-1, 1):  # отверстия под винты
            for sy in (-1, 1):
                m.cyl(BLACK, (sx * (half - 7.5), sy * (half - 7.5), 0), 2.2, depth + 0.2, axis="z",
                      seg=12)
                if pads:
                    m.box(pads, (sx * (half - 7), sy * (half - 7), depth / 2 + 0.6), (11, 11, 1.6),
                          r=1.5)
        for k in range(4):  # стойки мотора
            ang = 45 + 90 * k
            with m.at((0, 0, -depth / 2 + 1.5), (0, 0, ang)):
                m.box(frame_mat, (half * 0.62, 0, 0), (half * 0.95, 3.0, 2.5))
        m.cyl(frame_mat, (0, 0, -depth / 2 + 1.5), size * 0.2, 2.5, axis="z")
        m.blades(blade_mat, (0, 0, 0.5), size * 0.17, r_in - 1.5, n=blades, depth=depth * 0.62)
        hub_r = size * 0.17
        m.lathe(hub_mat, [(0, -depth / 2 + 2), (hub_r, -depth / 2 + 2), (hub_r, depth * 0.28),
                          (hub_r * 0.9, depth * 0.36), (0, depth * 0.36)], axis="z", seg=40)
        if hub_text:
            m.label((0, 0, depth * 0.36), [hub_text], "+z", width=hub_r * 1.4, fg=(235, 235, 235))
        if rgb:
            for k in range(24):
                m.ring(glow(hue(k / 24)), (0, 0, 0), r_in + 0.2, r_in - 1.6, depth * 0.7, axis="z",
                       seg=2, a0=k * 15, a1=(k + 1) * 15)
                m.ring(glow(hue(k / 24 + 0.5)), (0, 0, 0), hub_r + 1.2, hub_r - 0.2, depth * 0.72,
                       axis="z", seg=2, a0=k * 15, a1=(k + 1) * 15)


def gold_fingers(m, center, length, height, thick, period_mm, facing_pair=("+z", "-z"),
                 mat=CONTACTS):
    """Ламели на обеих сторонах платы (центр — середина полосы контактов)."""
    reps = length / (period_mm * 8)
    for f, dz in ((facing_pair[0], thick / 2), (facing_pair[1], -thick / 2)):
        m.quad(mat, (center[0], center[1], center[2] + dz), length, height, f,
               uv=((0, 0), (reps, 1)), offset=0.05)


# ──────────────────────────────── процессоры ────────────────────────────────


def cpu_amd(m, lines):
    """AMD AM5: «осьминог»-крышка с вырезами, конденсаторы в вырезах."""
    t = 1.2
    m.box(PCB_GREEN, (0, t / 2, 0), (40, t, 40), r=0.4, seg=1)
    m.quad(LGA_PADS, (0, 0, 0), 39, 39, "-y", uv=((0, 0), (1, 1)), offset=0.05)
    m.box(IHS, (0, t + 2.1, 0), (29, 4.2, 37), r=0.9, seg=2)
    for side in (-1, 1):
        for z in (-15.5, 0, 15.5):
            m.box(IHS, (side * 16.6, t + 0.8, z), (6.2, 1.6, 5.2), r=0.5, seg=1)
        for z in (-7.75, 7.75):
            for k in range(6):
                m.box(SMD_CAP, (side * (16 + (k % 2) * 1.6), t + 0.3, z - 3 + (k // 2) * 2.6),
                      (1.0, 0.6, 0.5))
    m.box(GOLD, (-18.5, t + 0.02, 18.5), (2.2, 0.06, 2.2), rot=(0, 45, 0))
    m.label((0, t + 4.2, -2), lines, "+y", width=24, fg=(70, 72, 78), roughness=0.4)
    m.label((0, t + 4.2, 12), ["DIFFUSED IN USA", "MADE IN CHINA"], "+y", width=14,
            fg=(90, 92, 98))


def cpu_intel(m, lines):
    """Intel LGA1700: прямоугольная подложка 45 × 37.5 мм, крышка с «ушками»."""
    t = 1.2
    m.box(PCB_GREEN, (0, t / 2, 0), (45, t, 37.5), r=0.4, seg=1)
    for side in (-1, 1):  # ключи-вырезы
        m.box(BLACK, (side * 13, t / 2, 18.6), (2.5, t + 0.05, 0.6))
    m.quad(LGA_PADS, (0, 0, 0), 44, 36.5, "-y", uv=((0, 0), (1.2, 1)), offset=0.05)
    m.box(IHS, (0, t + 2.0, 0), (31, 4.0, 29), r=0.9, seg=2)
    for side in (-1, 1):
        m.box(IHS, (side * 17.5, t + 0.75, 0), (5, 1.5, 22), r=0.5, seg=1)
        for k in range(10):
            m.box(SMD_CAP, (side * 20.8, t + 0.3, -8 + k * 1.8), (1.0, 0.6, 0.5), rot=(0, 90, 0))
    m.label((0, t + 4.0, -1.5), lines, "+y", width=24, fg=(70, 72, 78))
    m.label((0, t + 4.0, 9.5), ["LGA1700"], "+y", width=8, fg=(90, 92, 98))


IHS = Mat((206, 208, 212), 1.0, 0.22)


def ryzen7_7800x3d(m):
    cpu_amd(m, [("AMD RYZEN 7", 2), "7800X3D", "100-000000910"])


def ryzen9_9950x(m):
    cpu_amd(m, [("AMD RYZEN 9", 2), "9950X", "100-000001277"])


def core_i5_14600k(m):
    cpu_intel(m, [("INTEL CORE", 2), "I5-14600K"])


def core_i9_14900k(m):
    cpu_intel(m, [("INTEL CORE", 2), "I9-14900K"])


# ──────────────────────────────── видеокарты ────────────────────────────────


def gpu_common(m, L, H, T, slots, pcb_z):
    """Планка с разъёмами, плата с ламелями PCIe x16."""
    # PCIe x16: 89 мм ламелей, начинаются ~ в 42 мм от планки
    x0 = -L / 2 + 42
    m.box(PCB_BLACK, (x0 + 45, -3.5, pcb_z), (95, 9, 1.6))
    gold_fingers(m, (x0 + 44.5, -5, pcb_z), 89, 6, 1.6, 1.0, mat=CONTACTS_BLACK)
    # планка (bracket)
    bw = slots * 20.32
    bz = pcb_z - 4 + bw / 2
    with m.at((-L / 2 - 2.5, 0, 0)):
        m.box(STEEL, (0, 55, bz), (1.2, 125, bw), r=0.3, seg=1)
        m.box(STEEL, (-5.5, 117, bz), (11, 1.2, bw), r=0.3, seg=1)
        for k, (y, kind) in enumerate([(14, "dp"), (34, "dp"), (54, "dp"), (76, "hdmi")]):
            w = 16 if kind == "dp" else 14.5
            m.box(STEEL, (-1.2, y, pcb_z + 9), (2.4, w + 1.5, 7.5), r=0.6, seg=1)
            m.box(BLACK, (-2.5, y, pcb_z + 9), (0.5, w, 5.2), r=0.4, seg=1)
        m.label((-0.7, 96, bz), ["- - - -", "- - - -", "- - - -"], "-x", width=bw * 0.7,
                fg=(25, 25, 27), bold=True)


def gpu_founders(m, L, H, T, slots, body, name):
    """«Founders Edition»: вентилятор с лицевой стороны у планки,
    второй — с обратной стороны в конце карты (продувная схема)."""
    D = 9  # глубина ниш под вентиляторы
    pcb_z = -T / 2 + 7
    m.box(body, (0, H / 2, 0), (L, H, T - 2 * D), r=2, seg=2)  # сердцевина
    R = H / 2 - 4
    xf = -L / 2 + H / 2 + 6
    xb = L / 2 - H / 2 - 6
    for side, xfan in ((1, xf), (-1, xb)):
        zc = side * (T / 2 - D / 2)
        m.rect_ring(body, (xfan, H / 2, zc), H / 2, H / 2, R + 1, D)
        rot = (0, 0, 0) if side > 0 else (0, 180, 0)
        fan_round(m, (xfan, H / 2, zc), R, D * 0.8, BLACK_GLOSS, BLACK_GLOSS, blades=7 + side,
                  rot=rot)
        # остальная часть стороны: открытые рёбра радиатора
        x_end = xfan + H / 2
        rest_from, rest_to = (x_end, L / 2) if side > 0 else (-L / 2, xfan - H / 2)
        w = rest_to - rest_from
        cx = (rest_from + rest_to) / 2
        m.box(body, (cx, H - 5, zc), (w, 10, D), r=1, seg=1)
        m.box(body, (cx, 5, zc), (w, 10, D), r=1, seg=1)
        n_fins = int(w / 2.6)
        for k in range(n_fins):
            x = rest_from + 2 + k * (w - 4) / max(1, n_fins - 1)
            m.box(ALU_DARK, (x, H / 2, zc - side * 1.5), (0.5, H - 20, D - 3))
        m.box(BLACK_SOFT, (cx, H / 2, zc - side * (D / 2 - 0.5)), (w, H - 20, 1))
    # тёмные вставки вдоль граней («X»-окантовка)
    m.box(BLACK_GLOSS, (0, H + 0.3, 0), (L - 30, 0.8, T * 0.45), r=0.3, seg=1)
    m.label((L * 0.12, H + 0.7, 0), [name], "+y", height=T * 0.22, glow_strength=1.6,
            fg=(245, 245, 245))
    m.box(BLACK, (-L * 0.12, H + 2, 0), (20, 4, 9), r=0.8, seg=1)  # 12VHPWR
    for k in range(4):
        m.box(GOLD, (-L * 0.12 - 7 + k * 4.6, H + 4.05, 0), (2, 0.1, 6))
    gpu_common(m, L, H, T, slots, pcb_z)


def gpu_reference_amd(m, L, H, T, slots, name):
    """Референс AMD: два вентилятора спереди, красные полосы, бэкплейт."""
    D = 9
    pcb_z = -T / 2 + 5
    body = GRAPHITE
    m.box(body, (0, H / 2, -D / 2), (L, H, T - D), r=2, seg=2)
    R = H / 2 - 5
    centers = [-L / 2 + H / 2 + 8, -L / 2 + H * 1.5 + 12]
    zc = T / 2 - D / 2
    for xfan in centers:
        m.rect_ring(body, (xfan, H / 2, zc), H / 2 + 2, H / 2, R + 1, D)
        fan_round(m, (xfan, H / 2, zc), R, D * 0.8, BLACK_GLOSS, BLACK_GLOSS, blades=11,
                  hub_text="AMD")
    gap = centers[1] - centers[0] - H - 4
    m.box(body, ((centers[0] + centers[1]) / 2, H / 2, zc), (max(gap, 0.5), H, D))
    tail_from = centers[1] + H / 2 + 2
    m.box(body, ((tail_from + L / 2) / 2, H / 2, zc), (L / 2 - tail_from, H, D), r=1.5, seg=1)
    red = Mat((200, 20, 30), 0.5, 0.35)
    for dy in (-16, 16):
        m.box(red, ((tail_from + L / 2) / 2, H / 2 + dy, T / 2 + 0.2),
              (L / 2 - tail_from - 6, 2.2, 0.6))
    m.box(BLACK_METAL, (0, H / 2, -T / 2 - 0.7), (L - 4, H - 4, 1.4), r=0.5, seg=1)  # бэкплейт
    m.label((L * 0.1, H / 2, -T / 2 - 1.4), [name], "-z", height=12, fg=(220, 220, 220))
    m.box(red, (L * 0.36, H / 2, -T / 2 - 1.5), (6, H * 0.5, 0.3))
    m.label((L * 0.05, H, 0), [name], "+y", height=T * 0.28, fg=(230, 230, 230))
    for k in range(2):  # 2× 8-pin
        x = L * 0.25 + k * 24
        m.box(BLACK, (x, H + 3, -2), (21, 6, 9), r=0.8, seg=1)
    # рёбра радиатора видны вдоль верхней грани
    m.quad(FIN_STRIPES, (-L * 0.15, H, -D / 2), L * 0.5, T - D - 4, "+y",
           uv=((0, 0), (L * 0.5 / 16, 1)), offset=0.05)
    gpu_common(m, L, H, T, slots, pcb_z)


def rtx_4070_super(m):
    gpu_founders(m, 244, 112, 40, 2, Mat((48, 49, 52), 0.85, 0.35), "GEFORCE RTX")


def rtx_4090(m):
    gpu_founders(m, 304, 137, 61, 3, Mat((190, 192, 196), 1.0, 0.3), "GEFORCE RTX")


def rx_7800_xt(m):
    gpu_reference_amd(m, 267, 113, 50, 2, "RADEON")


# ──────────────────────────────── память ────────────────────────────────────


def dimm(m, height, spreader, top_fn, side_text, sticker):
    """Модуль DDR5 DIMM 133.35 мм с радиатором."""
    L, t = 133.35, 1.2
    notch = 1.5
    m.box(PCB_BLACK, (0, 4 + (31.25 - 4) / 2, 0), (L, 31.25 - 4, t))
    left_w = L / 2 + notch - 1
    right_w = L / 2 - notch - 1
    m.box(PCB_BLACK, (-L / 2 + left_w / 2, 2, 0), (left_w, 4, t))
    m.box(PCB_BLACK, (L / 2 - right_w / 2, 2, 0), (right_w, 4, t))
    gold_fingers(m, (-L / 2 + left_w / 2, 1.9, 0), left_w - 2, 3.4, t, 0.85)
    gold_fingers(m, (L / 2 - right_w / 2, 1.9, 0), right_w - 2, 3.4, t, 0.85)
    y0 = 6.5
    for side in (-1, 1):
        m.box(spreader, (0, (y0 + height) / 2, side * (t / 2 + 0.9)), (L - 1, height - y0, 1.6),
              r=0.6, seg=2)
    top_fn(m, L, height)
    m.label((-L * 0.18, (y0 + height) / 2, t / 2 + 1.7), side_text, "+z",
            height=(height - y0) * 0.42, fg=(240, 240, 240), metallic=0.4)
    m.label((L * 0.22, (y0 + height) / 2, -t / 2 - 1.7), sticker, "-z",
            height=(height - y0) * 0.55, fg=(30, 30, 32), bg=(196, 198, 202))


def fury_beast(m):
    def top(m, L, h):
        m.box(BLACK_METAL, (0, h - 0.8, 0), (L - 1, 1.6, 5), r=0.6, seg=1)
        for side in (-1, 1):  # гранёный рисунок радиатора
            for k in range(5):
                m.box(Mat((52, 53, 58), 0.8, 0.35), (L * 0.18 + k * 9, 21, side * 2.5),
                      (2.0, 22, 0.4), rot=(0, 0, 32))

    dimm(m, 34.9, BLACK_METAL, top, [("FURY", 2), "BEAST DDR5"],
         ["KINGSTON", "32GB DDR5-6000", "KF560C36BBEK2-32"])


def vengeance_rgb(m):
    def top(m, L, h):
        n = 12
        for k in range(n):  # светорассеиватель с переливом RGB
            m.box(glow(hue(k / n)), (-L / 2 + 0.5 + (k + 0.5) * (L - 1) / n, h + 2.8, 0),
                  ((L - 1) / n + 0.02, 5.6, 4.2))
        m.box(GRAPHITE, (0, h + 6.0, 0), (L - 1, 0.8, 5.2), r=0.3, seg=1)

    dimm(m, 38.5, ALU_DARK, top, [("VENGEANCE", 1)], ["CORSAIR", "32GB DDR5-6000", "CL30 1.40V"])


# ─────────────────────────────── накопители ─────────────────────────────────


def m2_2280(m, label_lines, controller=False, label_bg=(22, 22, 24), fg=(235, 235, 235)):
    L, W, t = 80, 22, 0.8
    m.box(PCB_BLACK, (0, t / 2, 0), (L, t, W), r=0.2, seg=1)
    # ключ M: ламели с вырезом
    m.box(BLACK, (-L / 2 + 1.5, t / 2, -W / 2 + 6.6), (3.1, t + 0.04, 1.2))
    for f in ("+y", "-y"):
        m.quad(CONTACTS_BLACK, (-L / 2 + 1.6, t if f == "+y" else 0, 2.5), 3, 14, f,
               uv=((0, 0), (1, 14 / 4)), rot=(0, 90, 0), offset=0.05)
    m.ring(GOLD, (L / 2, t / 2, 0), 3.4, 1.8, t + 0.1, a0=90, a1=270, seg=16)
    if controller:
        m.box(NICKEL, (-L / 2 + 15, t + 0.6, 0), (11, 1.2, 11), r=0.5, seg=1)
        m.label((-L / 2 + 15, t + 1.2, 0), ["SAMSUNG"], "+y", width=8, fg=(80, 80, 84))
        lx, lw = 13, 51
    else:
        lx, lw = 3, 70
    for x in (lx - lw / 4, lx + lw / 4):
        m.box(CHIP, (x, t + 0.6, 0), (lw / 2 - 3, 1.2, 14), r=0.3, seg=1)
    m.label((lx, t + 1.25, 0), label_lines, "+y", width=lw, height=W - 2, fg=fg, bg=label_bg,
            offset=0.05)
    smd_field(m, -L / 2 + 5, -W / 2 + 1, L / 2 - 6, -W / 2 + 3, t, 14, seed=4)


def samsung_990_pro(m):
    m2_2280(m, [("SAMSUNG", 2), "990 PRO", "NVME M.2 SSD 1TB"], controller=True)


def wd_black_sn850x(m):
    m2_2280(m, [("WD_BLACK", 2), "SN850X NVME SSD", "1TB  PCIE GEN4"], fg=(240, 240, 240))


def samsung_870_evo(m):
    """SATA SSD 2.5\" (100 × 69.85 × 6.8 мм)."""
    L, W, H = 100, 69.85, 6.8
    m.box(Mat((36, 36, 38), 0.7, 0.4), (0, H / 2, 0), (L, H, W), r=0.8, seg=2)
    m.label((-4, H, 0), [("SAMSUNG", 2), ("870 EVO", 3), "SATA III 2.5 SSD  1TB"], "+y",
            width=74, height=48, fg=(235, 235, 235), bg=(26, 26, 28), offset=0.06)
    with m.at((L / 2, H / 2, 0)):
        m.box(BLACK, (0.6, 0, 9), (1.4, 3.6, 16), r=0.3, seg=1)   # данные
        m.box(BLACK, (0.6, 0, -11), (1.4, 3.6, 22), r=0.3, seg=1)  # питание
        m.quad(CONTACTS_BLACK, (1.3, 0.2, 9), 14, 1.6, "+x", uv=((0, 0), (2, 1)), offset=0.05)
        m.quad(CONTACTS_BLACK, (1.3, 0.2, -11), 20, 1.6, "+x", uv=((0, 0), (3, 1)), offset=0.05)
    for x in (-L / 2 + 14, L / 2 - 23):
        for side in (-1, 1):
            m.cyl(BLACK, (x, 3, side * W / 2), 1.6, 0.4, axis="z", seg=12)


def barracuda_2tb(m):
    """HDD 3.5\" (147 × 101.6 × 20.2 мм): литой корпус, крышка, плата снизу."""
    L, W, H = 147, 101.6, 20.2
    m.box(ALU, (0, H / 2 + 1.5, 0), (L, H - 3, W), r=1.0, seg=2)
    m.box(STEEL, (-2, H + 0.3, 0), (L - 12, 1.0, W - 6), r=1.0, seg=1)
    m.label((-14, H + 0.85, 0), [("SEAGATE", 2), ("BARRACUDA", 2), "2TB  7200 RPM",
                                  "ST2000DM008"], "+y", width=96, height=72, fg=(25, 95, 55),
            bg=(240, 242, 238))
    for k in range(6):
        ang = k * 60
        with m.at((L / 2 - 30, H + 0.8, 26), (0, ang, 0)):
            m.cyl(STEEL, (6, 0, 0), 1.2, 0.6, seg=10)
    m.box(PCB_GREEN, (6, 0.8, 0), (L - 22, 1.6, W - 12))
    for x, z, s in [(10, 10, 14), (-20, -15, 10), (35, -20, 8), (-40, 20, 12)]:
        m.box(CHIP, (x, -0.5, z), (s, 1.2, s), r=0.3, seg=1)
    with m.at((-L / 2, H / 2 - 4, 0)):
        m.box(BLACK, (-0.6, 0, 18), (1.6, 5, 16), r=0.3, seg=1)
        m.box(BLACK, (-0.6, 0, -6), (1.6, 5, 22), r=0.3, seg=1)
    for x in (-L / 2 + 28.5, L / 2 - 30):
        for side in (-1, 1):
            m.cyl(BLACK, (x, 6.35, side * W / 2), 1.8, 0.4, axis="z", seg=12)


# ───────────────────────────── материнские платы ────────────────────────────


def socket(m, kind, center):
    with m.at(center):
        if kind == "AM5":
            w, d = 40, 40
        else:
            w, d = 38, 46
        m.box(BLACK_SOFT, (0, 2, 0), (w + 8, 4, d + 8), r=0.6, seg=1)
        m.quad(SOCKET_PINS, (0, 4, 0), w - 2, d - 2, "+y", uv=((0, 0), (1, d / w)), offset=0.05)
        # металлическая рамка поверх (рамка = 4 планки)
        for sx in (-1, 1):
            m.box(STEEL, (sx * (w / 2 + 2), 5.0, 0), (4, 1.0, d + 8), r=0.3, seg=1)
        for sz in (-1, 1):
            m.box(STEEL, (0, 5.0, sz * (d / 2 + 2)), (w, 1.0, 4), r=0.3, seg=1)
        lever = rounded_path([(w / 2 + 6, 3, d / 2 + 6), (w / 2 + 6, 3, -d / 2 - 4),
                              (w / 2 + 12, 3, -d / 2 - 4)], 3)
        m.sweep(STEEL, lever, 0.9, seg=10)
        if kind == "AM5":  # пластиковые крепления кулера
            for sz in (-1, 1):
                m.box(BLACK, (0, 3, sz * (d / 2 + 13)), (54, 6, 7), r=1.0, seg=1)
                for sx in (-1, 1):
                    m.cyl(STEEL, (sx * 22, 6.2, sz * (d / 2 + 13)), 2.2, 0.8, seg=12)
        else:
            for sx in (-1, 1):
                for sz in (-1, 1):
                    m.cyl(STEEL, (sx * 37, 1.5, sz * 37), 3.5, 1.2, seg=16)


def finned_block(m, mat, center, size, axis="x", gap=2.4):
    """Радиатор VRM: основание и параллельные рёбра."""
    sx, sy, sz = size
    cx, cy, cz = center
    m.box(mat, (cx, cy - sy / 2 + 2, cz), (sx, 4, sz), r=0.8, seg=1)
    n = int((sx if axis == "x" else sz) / gap)
    for k in range(n):
        if axis == "x":
            x = cx - sx / 2 + (k + 0.5) * sx / n
            m.box(mat, (x, cy + 1, cz), (sx / n * 0.55, sy - 2, sz), r=0.3, seg=1)
        else:
            z = cz - sz / 2 + (k + 0.5) * sz / n
            m.box(mat, (cx, cy + 1, z), (sx, sy - 2, sz / n * 0.55), r=0.3, seg=1)


SOCKET_POS = (-35, -75)
PCIE1_Z = 0.0


def motherboard(m, th):
    """ATX 244 × 305 мм. Плата лежит в плоскости XZ, верхний край (I/O) — к −Z."""
    W, D, top = 244, 305, 1.6
    m.box(PCB_BLACK, (0, top / 2, 0), (W, top, D), r=0.6, seg=1)
    for x, z in [(-115, -145), (-115, -20), (-115, 140), (15, -145), (15, -20), (15, 140),
                 (115, -145), (115, -20), (115, 140)]:
        m.ring(STEEL, (x, top + 0.05, z), 3.6, 1.8, 0.1, seg=20)
    sx, sz = SOCKET_POS
    socket(m, th["socket"], (sx, top, sz))
    # дроссели и конденсаторы фаз питания
    for k in range(9):
        m.box(CHOKE, (-100 + k * 9.5, top + 3.5, -113), (8, 7, 8), r=0.8, seg=1)
    for k in range(7):
        m.box(CHOKE, (-89, top + 3.5, -100 + k * 9.5), (8, 7, 8), r=0.8, seg=1)
    for k in range(8):
        m.cyl(BLACK_METAL, (-98 + k * 10, top + 3, -104), 2.8, 6, seg=16)
        m.cyl(CAP_TOP, (-98 + k * 10, top + 6.05, -104), 2.6, 0.1, seg=16)
    # радиаторы VRM
    finned_block(m, th["hs"], (-58, top + 12, -132), (100, 22, 22), axis="x")
    finned_block(m, th["hs"], (-104, top + 13, -78), (24, 24, 92), axis="z")
    # кожух задней панели
    m.box(th["shroud"], (-112, top + 19, -96), (20, 36, 112), r=2, seg=2)
    m.label((-101.9, top + 22, -96), th["shroud_text"], "+x", width=80, fg=th["text"],
            glow_strength=th.get("glow", 0.0))
    for k, z in enumerate(range(-145, -50, 13)):  # разъёмы задней панели
        m.box(STEEL if k % 3 else BLACK, (-124, top + 8, z), (6, 13, 10), r=0.6, seg=1)
    m.box(th["hs"], (-123, top + 4, -40), (5, 6, 18), r=0.6, seg=1)
    # слоты памяти DIMM
    for k in range(4):
        x = 28 + k * 10
        col = th["dimm"][k % 2]
        m.box(col, (x, top + 3.5, -75), (6.5, 7, 134), r=0.6, seg=1)
        m.box(BLACK, (x, top + 7.05, -75), (2, 0.1, 128))
        for zz in (-143, -7):
            m.box(col, (x, top + 6, zz), (6.5, 12, 4), r=0.5, seg=1)
    # питание: 24-pin и EPS 8-pin
    m.box(BLACK, (115, top + 7, -55), (10, 14, 53), r=0.6, seg=1)
    for i in range(2):
        for j in range(12):
            m.box(BLACK_GLOSS, (113 + i * 4, top + 14.05, -77 + j * 4.2), (3, 0.1, 3))
    m.box(BLACK, (-86, top + 7, -146), (20, 14, 10), r=0.6, seg=1)
    # PCIe-слоты
    m.box(STEEL, (-65, top + 5.5, PCIE1_Z), (90, 11, 8), r=1, seg=1)
    m.box(BLACK, (-65, top + 11.05, PCIE1_Z), (86, 0.1, 2.2))
    m.box(BLACK, (-65, top + 5.5, 80), (90, 11, 8), r=1, seg=1)
    m.box(BLACK, (-98, top + 5.5, 40), (25, 11, 8), r=1, seg=1)
    m.box(BLACK, (-14, top + 6, PCIE1_Z), (6, 12, 10), r=0.8, seg=1)  # защёлка
    # радиаторы M.2
    for z, w in ((-36, 70), (25, 70), (112, 82)):
        m.box(th["hs"], (-50 if w == 70 else -45, top + 4, z), (w, 7, 24), r=1.5, seg=2)
        m.label((-50 if w == 70 else -45, top + 7.5, z), th["m2_text"], "+y", height=6,
                fg=th["text"])
    # чипсет
    m.box(th["hs"], (55, top + 5.5, 92), (64, 11, 58), r=2, seg=2)
    m.box(th["accent"], (55, top + 11.1, 92), (52, 0.3, 46), r=0.1, seg=1)
    m.label((55, top + 11.3, 92), th["chipset_text"], "+y", width=46, fg=th["text"])
    # SATA-порты
    for i in range(2):
        for j in range(2):
            m.box(BLACK, (114, top + 4 + j * 7, 75 + i * 12), (12, 6.5, 9), r=0.6, seg=1)
    # батарейка CMOS
    m.cyl(STEEL, (20, top + 1.6, 45), 10, 3.2, bevel=0.6)
    m.box(BLACK, (20, top + 1, 45), (24, 2, 6))
    # аудиотракт
    for k in range(6):
        m.cyl(Mat((210, 170, 40), 0.3, 0.4), (-108 + (k % 3) * 9, top + 4, 110 + (k // 3) * 10),
              3.4, 8)
    m.box(CHIP, (-80, top + 0.6, 135), (7, 1.2, 7), r=0.3, seg=1)
    # колодки на нижнем крае
    for k in range(7):
        x = -90 + k * 30
        m.box(BLACK, (x, top + 2.5, 146), (20, 5, 6), r=0.4, seg=1)
        for i in range(9):
            for j in range(2):
                m.box(GOLD, (x - 8 + i * 2, top + 6.5, 144.8 + j * 2.4), (0.6, 3, 0.6))
    for x, z in ((0, -146), (110, 20), (60, -2)):  # разъёмы вентиляторов
        m.box(WHITE, (x, top + 3, z), (10, 6, 5), r=0.4, seg=1)
    smd_field(m, -10, -40, 110, 60, top, 45, seed=11)
    smd_field(m, -115, 60, -20, 140, top, 25, seed=12)


ASUS_THEME = {
    "socket": "AM5",
    "hs": Mat((214, 216, 220), 0.85, 0.32),
    "shroud": Mat((214, 216, 220), 0.85, 0.32),
    "accent": Mat((40, 40, 44), 0.6, 0.3),
    "dimm": (Mat((190, 190, 192), 0.0, 0.5), Mat((60, 60, 62), 0.0, 0.5)),
    "text": (230, 60, 120),
    "glow": 1.5,
    "shroud_text": [("ROG STRIX", 2)],
    "chipset_text": ["ROG STRIX", "B650-A GAMING WIFI"],
    "m2_text": ["ROG STRIX"],
}
MSI_THEME = {
    "socket": "LGA1700",
    "hs": Mat((46, 48, 52), 0.6, 0.5),
    "shroud": Mat((36, 37, 40), 0.6, 0.5),
    "accent": Mat((140, 142, 146), 1.0, 0.3),
    "dimm": (Mat((28, 28, 30), 0.0, 0.5), Mat((28, 28, 30), 0.0, 0.5)),
    "text": (235, 235, 235),
    "shroud_text": [("MAG", 2), "TOMAHAWK"],
    "chipset_text": [("MAG", 2), "Z790 TOMAHAWK WIFI"],
    "m2_text": ["MAG SERIES"],
}


def rog_strix_b650a(m):
    motherboard(m, ASUS_THEME)


def mag_z790_tomahawk(m):
    motherboard(m, MSI_THEME)


# ─────────────────────────────── блоки питания ──────────────────────────────


def psu(m, D, fan, side_lines, label_lines, grille, hub_text):
    W, H = 150, 86
    body = Mat((28, 29, 32), 0.75, 0.48)
    m.box(body, (0, (H - 6) / 2, 0), (W, H - 6, D), r=1.5, seg=2)
    R = fan / 2
    m.rect_ring(body, (0, H - 3, 0), W / 2, D / 2, R + 1, 6, rot=(90, 0, 0))
    fan_round(m, (0, H - 3.5, 0), R, 5, BLACK_GLOSS, BLACK_GLOSS, blades=7, rot=(-90, 0, 0),
              back=True)
    # решётка вентилятора
    for k in range(1, 7):
        m.ring(grille, (0, H + 0.3, 0), R * k / 6.6 + 0.6, R * k / 6.6 - 0.6, 1.2, seg=48)
    for k in range(4):
        with m.at((0, H + 0.3, 0), (0, 45 + 90 * k, 0)):
            m.box(grille, (R * 0.55, 0, 0), (R * 0.9, 1.2, 1.4))
    m.cyl(grille, (0, H + 0.6, 0), R * 0.2, 1.4, bevel=0.4)
    m.label((0, H + 1.35, 0), [hub_text], "+y", width=R * 0.32, fg=(30, 30, 32))
    # торец с модульными разъёмами (+Z)
    for row, (y, n, w) in enumerate(((60, 4, 20), (42, 4, 20), (22, 3, 26))):
        for k in range(n):
            x = -W / 2 + 18 + k * (w + 10)
            m.box(BLACK, (x, y, D / 2 + 1), (w, 10, 2), r=0.6, seg=1)
            m.label((x, y, D / 2 + 2), ["...."], "+z", width=w * 0.8, fg=(10, 10, 10), bold=True)
    m.label((W / 2 - 18, 70, D / 2), ["PCIE/CPU", "SATA", "ATX"], "+z", width=22,
            fg=(220, 220, 220))
    # торец с вводом питания (−Z): сота, разъём C14, выключатель
    m.quad(perforation((8, 8, 9), r=0.6), (-15, H / 2, -D / 2), 110, 70, "-z",
           uv=((0, 0), (110 / 6, 70 / 6)), offset=0.08)
    m.box(BLACK, (W / 2 - 22, 30, -D / 2 - 1), (26, 20, 2.5), r=1, seg=1)
    for dx in (-6, 0, 6):
        m.box(Mat((5, 5, 5)), (W / 2 - 22 + dx, 30, -D / 2 - 2.3), (2, 7, 0.4))
    m.box(BLACK_GLOSS, (W / 2 - 22, 52, -D / 2 - 1.4), (10, 14, 3), r=1, seg=1, rot=(8, 0, 0))
    # бока
    m.label((W / 2, H / 2, 0), side_lines, "+x", width=D * 0.75, fg=(220, 222, 226), metallic=0.6)
    m.label((-W / 2, H / 2, -10), label_lines, "-x", width=D * 0.6, fg=(20, 20, 22),
            bg=(205, 207, 210), offset=0.08)


def rm850x(m):
    psu(m, 160, 135, [("CORSAIR", 2), ("RM850X", 3)],
        ["CORSAIR RM850X", "850W  80 PLUS GOLD", "AC INPUT 100-240V", "FULLY MODULAR"],
        BLACK_METAL, "C")


def pure_power_12m(m):
    psu(m, 160, 120, [("BE QUIET!", 2), ("PURE POWER 12 M", 1)],
        ["BE QUIET! PURE POWER 12 M", "750W  80 PLUS GOLD", "ATX 3.0  PCIE 5.0"],
        Mat((60, 62, 66), 0.9, 0.35), "BQ")


# ──────────────────────────────── охлаждение ────────────────────────────────


def tower_cooler(m, th):
    """Двухбашенный кулер: медное основание, U-образные тепловые трубки,
    два стека рёбер, два вентилятора (между башнями и спереди)."""
    tw, td = th["tower_w"], th["tower_d"]
    fan, fd = th["fan"], 25
    y_bot, y_top = th["fin_bottom"], th["height"] - 6
    cx = fd / 2 + tw / 2
    # основание
    m.box(th["base"], (0, 4, 0), (40, 8, 38), r=0.6, seg=1)
    m.box(th["base"], (0, 11, 0), (36, 6, 34), r=0.8, seg=1)
    m.box(STEEL, (0, 15.5, 0), (78, 3, 12), r=0.6, seg=1)
    for sx in (-1, 1):
        m.cyl(STEEL, (sx * 34, 18, 0), 3, 4, seg=16)
    # тепловые трубки
    for i in range(6):
        a = cx - tw / 2 + 6 + (i % 3) * (tw - 12) / 2
        z = (-1 if i < 3 else 1) * (6 + (i % 3) * 5)
        a2 = a if i < 3 else a + 3
        path = rounded_path([(-a2, y_top - 2, z), (-a2, 9, z), (a2, 9, z), (a2, y_top - 2, z)], 14,
                            steps=8)
        m.sweep(th["pipe"], path, 3.0, seg=12)
        for sx in (-1, 1):
            m.cyl(th["pipe"], (sx * a2, y_top + 1, z), 3.2, 1.5, seg=12)
    # стеки рёбер
    for sx in (-1, 1):
        n = int((y_top - y_bot) / 2.4)
        for k in range(n):
            y = y_bot + k * (y_top - y_bot) / n
            m.box(th["fins"], (sx * cx, y, 0), (tw, 0.45, td))
        m.box(th["cover"], (sx * cx, y_top + 2.5, 0), (tw + 1, 5, td + 1), r=1.5, seg=2)
        if th.get("cover_text"):
            m.label((sx * cx, y_top + 5, 0), th["cover_text"], "+y", width=tw * 0.7,
                    fg=th["cover_fg"], rot=(0, -90, 0))
    # вентиляторы (дуют вдоль +X)
    fy = y_top - fan / 2 - 2
    for x in (0, -cx - tw / 2 - fd / 2):
        fan_square(m, (x, fy, 0), fan, fd, th["frame"], th["blades"], th["hub"], rot=(0, 90, 0),
                   blades=th["n_blades"], pads=th.get("pads"), hub_text=th.get("hub_text"))


NOCTUA = {
    "tower_w": 47, "tower_d": 150, "fan": 140, "height": 165, "fin_bottom": 38,
    "base": NICKEL, "pipe": NICKEL, "fins": ALU, "cover": ALU,
    "cover_text": [("NOCTUA", 2)], "cover_fg": (110, 70, 55),
    "frame": Mat((214, 190, 160), 0.0, 0.6), "blades": Mat((120, 72, 58), 0.0, 0.5, double=True),
    "hub": Mat((214, 190, 160), 0.0, 0.6), "pads": Mat((110, 66, 52), 0.0, 0.9),
    "n_blades": 7, "hub_text": "NOCTUA",
}
DEEPCOOL = {
    "tower_w": 43, "tower_d": 128, "fan": 120, "height": 160, "fin_bottom": 36,
    "base": NICKEL, "pipe": BLACK_METAL, "fins": BLACK_METAL, "cover": GRAPHITE,
    "cover_text": [("DEEPCOOL", 2)], "cover_fg": (200, 200, 205),
    "frame": BLACK_SOFT, "blades": Mat((24, 24, 26), 0.0, 0.5, double=True),
    "hub": BLACK_SOFT, "n_blades": 9, "hub_text": "DEEPCOOL",
}


def nh_d15(m):
    with m.at((0, 0, 0), (0, 90, 0)):  # передним вентилятором к зрителю
        tower_cooler(m, NOCTUA)


def ak620(m):
    with m.at((0, 0, 0), (0, 90, 0)):
        tower_cooler(m, DEEPCOOL)


def radiator(m, center, n=3, fan=120, thick=38, rot=(0, 0, 0), rgb=False):
    """Радиатор СЖО (лежит в плоскости XZ), вентиляторы сверху."""
    L = n * fan + 6
    with m.at(center, rot):
        m.box(BLACK_METAL, (0, thick / 2, 0), (L, thick - 4, fan + 2), r=0.8, seg=1)
        for f in ("+y", "-y"):
            m.quad(FIN_STRIPES, (0, thick - 2 if f == "+y" else 2, 0), L - 4, fan - 4, f,
                   uv=((0, 0), ((L - 4) / 6, 1)), offset=0.05)
        m.box(BLACK_METAL, (0, thick - 1, fan / 2 + 1), (L, 2, 4), r=0.5, seg=1)
        m.box(BLACK_METAL, (0, thick - 1, -fan / 2 - 1), (L, 2, 4), r=0.5, seg=1)
        for sx in (-1, 1):
            m.box(BLACK, (sx * (L / 2 + 9), thick / 2, 0), (18, thick, fan + 6), r=2, seg=2)
        for k in range(n):
            x = -L / 2 + 3 + fan / 2 + k * fan
            fan_square(m, (x, thick + 12.5, 0), fan, 25, BLACK_SOFT,
                       Mat((24, 24, 26), 0.0, 0.5, double=True), BLACK_SOFT, rot=(-90, 0, 0),
                       rgb=rgb)
        ports = []
        for dz in (-18, 18):
            m.cyl(BLACK_GLOSS, (L / 2 + 20, thick / 2, dz), 7, 8, axis="x")
            ports.append((L / 2 + 24, thick / 2, dz))
        return L, ports


def pump_block(m, center, rot=(0, 0, 0)):
    """Помпа Arctic: медное основание, корпус, вентилятор VRM 40 мм."""
    with m.at(center, rot):
        m.box(COPPER, (0, 1.5, 0), (40, 3, 40), r=0.4, seg=1)
        m.box(BLACK_METAL, (0, 4, 0), (70, 3, 70), r=2, seg=1)
        m.box(BLACK_SOFT, (0, 24, 0), (64, 38, 64), r=6, seg=3)
        m.box(GRAPHITE, (0, 43.5, 0), (60, 1.5, 60), r=1, seg=1)
        m.label((-8, 44.3, 0), [("ARCTIC", 2)], "+y", width=32, fg=(235, 235, 235),
                rot=(0, 90, 0))
        fan_square(m, (16, 50, 0), 40, 10, BLACK_SOFT, Mat((24, 24, 26), 0, 0.5, double=True),
                   BLACK_SOFT, rot=(-90, 0, 0), blades=7)
        for dz in (-12, 12):
            m.cyl(BLACK_GLOSS, (34, 24, dz), 6.5, 8, axis="x")


def liquid_freezer_360(m):
    L, ports = radiator(m, (0, 0, 0))
    pump_at = (L / 2 - 30, 0, 170)
    pump_block(m, pump_at, rot=(0, 180, 0))
    for (px, py, pz), dz in zip(ports, (-12, 12)):
        start = (px + 4, py, pz)
        end = (pump_at[0] - 38, 24, pump_at[2] - dz)
        path = bezier(start, (start[0] + 80, py + 8, pz), (end[0] - 40, 26, end[2] - 80), end,
                      steps=28)
        m.sweep(BLACK_SOFT, path, 6.5, seg=14)


# ──────────────────────────────── корпуса ───────────────────────────────────


def build_inside(m, board_center, theme, cooler=None, gpu=None, gpu_dims=None, pump=False):
    """Готовая сборка внутри корпуса: плата на поддоне, кулер, видеокарта."""
    with m.at(board_center, (90, 0, 0)):
        motherboard(m, theme)
        sx, sz = SOCKET_POS
        if cooler:
            with m.at((sx, 1.6 + 5, sz)):
                tower_cooler(m, cooler)
        if pump:
            pump_block(m, (sx, 1.6 + 5, sz), rot=(0, -90, 0))
        if gpu:
            L, T = gpu_dims
            pcb_z = -T / 2 + 7
            with m.at((-122 - 12 + L / 2, 1.6 + 9.5, PCIE1_Z - pcb_z)):
                gpu(m)


def nzxt_h5_flow(m):
    """Mid-tower 446 × 227 × 464 мм (Д × Ш × В), белый, стекло слева, сетчатая морда."""
    D, W, H = 446, 227, 464
    shell = Mat((236, 236, 234), 0.35, 0.45)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box(BLACK_SOFT, (sx * (D / 2 - 40), 5, sz * (W / 2 - 25)), (50, 10, 22), r=3, seg=2)
    m.box(shell, (0, 13, 0), (D, 6, W), r=2, seg=2)
    m.box(shell, (0, H - 3, 0), (D, 6, W), r=2, seg=2)
    m.quad(perforation((30, 30, 32)), (-20, H, 0), D - 80, W - 50, "+y",
           uv=((0, 0), ((D - 80) / 8, (W - 50) / 8)), offset=0.1)
    m.box(shell, (-D / 2 + 2, H / 2, 0), (4, H - 12, W), r=1, seg=1)
    m.box(shell, (0, H / 2, -W / 2 + 2), (D, H - 12, 4), r=1, seg=1)
    # задняя панель: слоты расширения, I/O, вентиляция
    for k in range(7):
        m.box(Mat((210, 210, 208), 0.4, 0.45), (-D / 2 - 0.5, 150 + k * 20.3, -10), (1.2, 15, 105),
              r=0.5, seg=1)
    m.box(BLACK, (-D / 2 - 0.2, 360, -60), (1.2, 160, 46), r=0.5, seg=1)
    m.quad(perforation((30, 30, 32)), (-D / 2, 380, 40), 120, 120, "-x",
           uv=((0, 0), (15, 15)), offset=0.6)
    m.box(BLACK, (-D / 2 - 0.2, 60, 0), (1.2, 86, 150), r=1, seg=1)
    # морда: рамка + сквозная сетка
    for sz in (-1, 1):
        m.box(shell, (D / 2 - 4, H / 2, sz * (W / 2 - 8)), (8, H - 12, 16), r=2, seg=2)
    m.box(shell, (D / 2 - 4, 22, 0), (8, 20, W), r=2, seg=1)
    m.box(shell, (D / 2 - 4, H - 22, 0), (8, 20, W), r=2, seg=1)
    m.quad(see_through_mesh((240, 240, 238)), (D / 2, H / 2, 0), W - 32, H - 64, "+x",
           uv=((0, 0), ((W - 32) / 7, (H - 64) / 7)), offset=0.0)
    # стекло с тонировкой по краям
    m.box(GLASS, (0, H / 2, W / 2 - 2), (D - 6, H - 14, 4), r=1, seg=1)
    tint = Mat((18, 18, 20), 0.2, 0.3)
    for (x, y, w, h) in ((0, 14, D - 6, 10), (0, H - 14, D - 6, 10),
                         (-D / 2 + 8, H / 2, 10, H - 14), (D / 2 - 8, H / 2, 10, H - 14)):
        m.box(tint, (x, y, W / 2 + 0.2), (w, h, 0.4))
    # кожух БП с вентиляцией
    m.box(shell, (0, 75, 0), (D - 10, 118, W - 10), r=3, seg=2)
    m.label((D / 2 - 90, 75, W / 2 - 5), [("NZXT", 3)], "+z", width=70, fg=(30, 30, 32))
    m.quad(perforation((40, 40, 42)), (60, 134, 20), 140, 120, "+y", uv=((0, 0), (17, 15)),
           offset=0.2)
    # вентиляторы: 2 на вдув за сеткой, 1 на выдув сзади
    fan_white = Mat((240, 240, 238), 0.0, 0.5)
    blade_white = Mat((242, 242, 240), 0.0, 0.5, double=True)
    for y in (215, 355):
        fan_square(m, (D / 2 - 26, y, 0), 120, 25, fan_white, blade_white, fan_white,
                   rot=(0, 90, 0), hub_text="NZXT")
    fan_square(m, (-D / 2 + 18, 380, 40), 120, 25, fan_white, blade_white, fan_white,
               rot=(0, -90, 0), hub_text="NZXT")
    # сборка внутри
    build_inside(m, (-D / 2 + 26 + 122, H - 28 - 152.5, -W / 2 + 12), MSI_THEME,
                 cooler=DEEPCOOL, gpu=rtx_4070_super, gpu_dims=(244, 40))


def o11_dynamic_evo(m):
    """Двухкамерный корпус 465 × 285 × 459 мм: панорамное стекло спереди и сбоку,
    9 вентиляторов с RGB-подсветкой, СЖО сверху."""
    D, W, H = 465, 285, 459
    shell = Mat((26, 26, 28), 0.5, 0.45)
    tray_z = -W / 2 + 95
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box(BLACK_SOFT, (sx * (D / 2 - 30), 6, sz * (W / 2 - 25)), (40, 12, 30), r=3, seg=2)
    m.box(shell, (0, 15, 0), (D, 6, W), r=2, seg=2)
    m.box(shell, (0, H - 3, 0), (D, 6, W), r=2, seg=2)
    m.quad(perforation((8, 8, 9)), (0, H, 30), D - 60, 160, "+y",
           uv=((0, 0), ((D - 60) / 8, 20)), offset=0.1)
    m.box(shell, (-D / 2 + 2, H / 2, 0), (4, H - 12, W), r=1, seg=1)
    m.box(shell, (0, H / 2, -W / 2 + 2), (D, H - 12, 4), r=1, seg=1)
    m.box(shell, (0, H / 2, tray_z - 2), (D - 10, H - 20, 3))  # поддон платы
    for k in range(3):  # отверстия для кабелей
        m.box(BLACK_GLOSS, (D / 2 - 55, 150 + k * 90, tray_z), (14, 60, 3.2), r=3, seg=2)
    for k in range(7):
        m.box(BLACK_METAL, (-D / 2 - 0.5, 150 + k * 20.3, 0), (1.2, 15, 105), r=0.5, seg=1)
    m.box(BLACK, (-D / 2 - 0.2, 360, -30), (1.2, 160, 46), r=0.5, seg=1)
    # передняя и боковая стёкла без стойки
    m.box(GLASS, (D / 2 - 2, H / 2 + 2, 0), (4, H - 16, W - 4), r=1, seg=1)
    m.box(GLASS, (-2, H / 2 + 2, W / 2 - 2), (D - 8, H - 16, 4), r=1, seg=1)
    m.box(shell, (D / 2 - 2, 26, W / 2 - 2), (4, 22, 4))
    m.label((D / 2 + 0.2, 30, 0), [("LIAN LI", 2)], "+x", width=60, fg=(200, 200, 205),
            metallic=0.8)
    # вентиляторы с RGB: 3 снизу, 3 сбоку
    blades = Mat((30, 30, 34), 0.0, 0.4, double=True)
    for x in (-110, 15, 140):
        fan_square(m, (x, 32, 45), 120, 25, BLACK_SOFT, blades, BLACK_SOFT, rot=(-90, 0, 0),
                   rgb=True)
    for y in (100, 225, 350):
        fan_square(m, (D / 2 - 30, y, 50), 120, 25, BLACK_SOFT, blades, BLACK_SOFT,
                   rot=(0, -90, 0), rgb=True)
    # СЖО: радиатор с RGB-вентиляторами под крышкой, помпа на процессоре
    L, ports = radiator(m, (-30, H - 46, 45), rgb=True, rot=(0, 0, 180))
    board_center = (-D / 2 + 30 + 122, H - 70 - 152.5, tray_z + 8)
    build_inside(m, board_center, ASUS_THEME, gpu=rtx_4090, gpu_dims=(304, 61), pump=True)
    sx, sz = SOCKET_POS
    pump = (board_center[0] + sx, board_center[1] - sz, board_center[2] + 1.6 + 5 + 24)
    for dz in (-12, 12):
        start = (pump[0] + dz, pump[1] + 34, pump[2])
        end = (-30 - L / 2 - 24, H - 46 + 19, 45 + dz)
        path = bezier(start, (start[0], start[1] + 50, start[2] + 10),
                      (end[0] + 60, end[1] - 10, end[2]), end, steps=24)
        m.sweep(BLACK_SOFT, path, 6.5, seg=12)


# ─────────────────────────────── список моделей ─────────────────────────────

MODELS = {
    "cpu-ryzen7-7800x3d": ryzen7_7800x3d,
    "cpu-ryzen9-9950x": ryzen9_9950x,
    "cpu-core-i5-14600k": core_i5_14600k,
    "cpu-core-i9-14900k": core_i9_14900k,
    "gpu-rtx-4070-super": rtx_4070_super,
    "gpu-rtx-4090": rtx_4090,
    "gpu-rx-7800-xt": rx_7800_xt,
    "ram-kingston-fury-beast-ddr5": fury_beast,
    "ram-corsair-vengeance-rgb-ddr5": vengeance_rgb,
    "ssd-samsung-990-pro": samsung_990_pro,
    "ssd-wd-black-sn850x": wd_black_sn850x,
    "ssd-samsung-870-evo": samsung_870_evo,
    "hdd-seagate-barracuda-2tb": barracuda_2tb,
    "mb-asus-rog-strix-b650-a": rog_strix_b650a,
    "mb-msi-mag-z790-tomahawk": mag_z790_tomahawk,
    "psu-corsair-rm850x": rm850x,
    "psu-bequiet-pure-power-12m-750": pure_power_12m,
    "cool-noctua-nh-d15": nh_d15,
    "cool-deepcool-ak620": ak620,
    "cool-arctic-liquid-freezer-iii-360": liquid_freezer_360,
    "case-nzxt-h5-flow": nzxt_h5_flow,
    "case-lian-li-o11-dynamic-evo": o11_dynamic_evo,
}

if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    only = set(sys.argv[1:])
    for name, build in MODELS.items():
        if only and name not in only:
            continue
        m = Model()
        build(m)
        path = os.path.join(OUT_DIR, f"{name}.glb")
        m.save(path, name)
        print(f"{name}.glb: {os.path.getsize(path) // 1024} KB")
