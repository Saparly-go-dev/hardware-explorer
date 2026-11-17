"""Генератор упрощённых 3D-моделей комплектующих ПК в формате GLB (glTF 2.0).

Зависимостей нет — только стандартная библиотека Python.
Запуск:  python3 tools/generate_models.py
Результат: assets/models/*.glb

Модели — стилизованные заглушки из примитивов (параллелепипеды и цилиндры).
Для финальной версии диплома их можно заменить реалистичными моделями
(Sketchfab, CGTrader и т.п.), сохранив те же имена файлов.
"""
import json
import math
import os
import struct

OUT_DIR = os.path.join(os.path.dirname(__file__), "..", "assets", "models")


class Model:
    def __init__(self):
        self.parts = []  # (positions, normals, indices, color, metallic, roughness)

    def box(self, center, size, color, metallic=0.1, roughness=0.6):
        cx, cy, cz = center
        sx, sy, sz = (s / 2 for s in size)
        faces = [
            ((1, 0, 0), [(sx, -sy, -sz), (sx, sy, -sz), (sx, sy, sz), (sx, -sy, sz)]),
            ((-1, 0, 0), [(-sx, -sy, sz), (-sx, sy, sz), (-sx, sy, -sz), (-sx, -sy, -sz)]),
            ((0, 1, 0), [(-sx, sy, -sz), (-sx, sy, sz), (sx, sy, sz), (sx, sy, -sz)]),
            ((0, -1, 0), [(-sx, -sy, sz), (-sx, -sy, -sz), (sx, -sy, -sz), (sx, -sy, sz)]),
            ((0, 0, 1), [(-sx, -sy, sz), (sx, -sy, sz), (sx, sy, sz), (-sx, sy, sz)]),
            ((0, 0, -1), [(sx, -sy, -sz), (-sx, -sy, -sz), (-sx, sy, -sz), (sx, sy, -sz)]),
        ]
        pos, nor, idx = [], [], []
        for n, verts in faces:
            base = len(pos)
            for v in verts:
                pos.append((v[0] + cx, v[1] + cy, v[2] + cz))
                nor.append(n)
            idx += [base, base + 1, base + 2, base, base + 2, base + 3]
        self.parts.append((pos, nor, idx, color, metallic, roughness))

    def cylinder(self, center, radius, height, color, axis="z", segments=32,
                 metallic=0.1, roughness=0.6):
        """Цилиндр вдоль заданной оси (x, y или z)."""
        def orient(a, b, h):
            # a, b — координаты в плоскости сечения, h — вдоль оси
            if axis == "x":
                return (h, a, b)
            if axis == "y":
                return (a, h, b)
            return (a, b, h)

        cx, cy, cz = center
        hh = height / 2
        pos, nor, idx = [], [], []

        def add(p, n):
            pos.append((p[0] + cx, p[1] + cy, p[2] + cz))
            nor.append(n)
            return len(pos) - 1

        for i in range(segments):
            t0 = 2 * math.pi * i / segments
            t1 = 2 * math.pi * (i + 1) / segments
            a0, b0 = math.cos(t0), math.sin(t0)
            a1, b1 = math.cos(t1), math.sin(t1)
            # боковая грань
            v0 = add(orient(a0 * radius, b0 * radius, -hh), orient(a0, b0, 0))
            v1 = add(orient(a1 * radius, b1 * radius, -hh), orient(a1, b1, 0))
            v2 = add(orient(a1 * radius, b1 * radius, hh), orient(a1, b1, 0))
            v3 = add(orient(a0 * radius, b0 * radius, hh), orient(a0, b0, 0))
            idx += [v0, v1, v2, v0, v2, v3]
            # торцы
            for sign in (1, -1):
                n = orient(0, 0, sign)
                c = add(orient(0, 0, sign * hh), n)
                p0 = add(orient(a0 * radius, b0 * radius, sign * hh), n)
                p1 = add(orient(a1 * radius, b1 * radius, sign * hh), n)
                idx += [c, p0, p1] if sign > 0 else [c, p1, p0]
        self.parts.append((pos, nor, idx, color, metallic, roughness))

    def save(self, path, scale=1.0):
        """scale — сколько метров в одной единице модели (glTF измеряется в метрах,
        реальный размер важен для AR)."""
        bin_data = bytearray()
        buffer_views, accessors, materials, primitives = [], [], [], []

        def add_view(data, target):
            while len(bin_data) % 4:
                bin_data.append(0)
            offset = len(bin_data)
            bin_data.extend(data)
            buffer_views.append({"buffer": 0, "byteOffset": offset,
                                 "byteLength": len(data), "target": target})
            return len(buffer_views) - 1

        for pos, nor, idx, color, metallic, roughness in self.parts:
            pos = [tuple(c * scale for c in p) for p in pos]
            p_bytes = b"".join(struct.pack("<3f", *p) for p in pos)
            n_bytes = b"".join(struct.pack("<3f", *n) for n in nor)
            i_bytes = b"".join(struct.pack("<I", i) for i in idx)
            mins = [min(p[k] for p in pos) for k in range(3)]
            maxs = [max(p[k] for p in pos) for k in range(3)]

            accessors.append({"bufferView": add_view(p_bytes, 34962), "componentType": 5126,
                              "count": len(pos), "type": "VEC3", "min": mins, "max": maxs})
            pa = len(accessors) - 1
            accessors.append({"bufferView": add_view(n_bytes, 34962), "componentType": 5126,
                              "count": len(nor), "type": "VEC3"})
            na = len(accessors) - 1
            accessors.append({"bufferView": add_view(i_bytes, 34963), "componentType": 5125,
                              "count": len(idx), "type": "SCALAR"})
            ia = len(accessors) - 1

            r, g, b = color
            materials.append({"pbrMetallicRoughness": {
                "baseColorFactor": [r / 255, g / 255, b / 255, 1.0],
                "metallicFactor": metallic, "roughnessFactor": roughness}})
            primitives.append({"attributes": {"POSITION": pa, "NORMAL": na},
                               "indices": ia, "material": len(materials) - 1})

        while len(bin_data) % 4:
            bin_data.append(0)

        gltf = {
            "asset": {"version": "2.0", "generator": "hardware-explorer generate_models.py"},
            "scene": 0,
            "scenes": [{"nodes": [0]}],
            "nodes": [{"mesh": 0}],
            "meshes": [{"primitives": primitives}],
            "materials": materials,
            "accessors": accessors,
            "bufferViews": buffer_views,
            "buffers": [{"byteLength": len(bin_data)}],
        }
        json_bytes = json.dumps(gltf, separators=(",", ":")).encode()
        while len(json_bytes) % 4:
            json_bytes += b" "

        total = 12 + 8 + len(json_bytes) + 8 + len(bin_data)
        with open(path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, total))
            f.write(struct.pack("<II", len(json_bytes), 0x4E4F534A))
            f.write(json_bytes)
            f.write(struct.pack("<II", len(bin_data), 0x004E4942))
            f.write(bin_data)


# Цвета
PCB_GREEN = (20, 90, 45)
PCB_BLACK = (25, 28, 32)
METAL = (190, 192, 198)
DARK = (40, 42, 48)
GOLD = (212, 175, 55)
CHIP = (30, 30, 34)
ACCENT = (0, 150, 255)


def cpu():
    m = Model()
    m.box((0, 0, 0), (4.0, 0.15, 4.0), PCB_GREEN)                      # подложка
    m.box((0, 0.2, 0), (3.2, 0.25, 3.2), METAL, metallic=0.9, roughness=0.3)  # крышка IHS
    m.box((0, 0.36, 0), (2.6, 0.06, 1.0), (150, 152, 158), metallic=0.9, roughness=0.4)  # гравировка
    for i in range(10):                                                 # контакты снизу
        for j in range(10):
            m.box((-1.8 + i * 0.4, -0.09, -1.8 + j * 0.4), (0.18, 0.03, 0.18), GOLD,
                  metallic=1.0, roughness=0.25)
    return m


def gpu():
    m = Model()
    m.box((0, 0, 0), (10.0, 0.12, 4.0), PCB_BLACK)                     # плата
    m.box((0, 0.75, 0), (10.2, 1.3, 4.2), DARK, metallic=0.4, roughness=0.5)  # кожух
    m.box((0, 1.2, 2.12), (9.0, 0.15, 0.04), ACCENT, metallic=0.2, roughness=0.3)  # подсветка
    for x in (-3.0, 0.0, 3.0):                                          # вентиляторы
        m.cylinder((x, 1.42, 0), 1.45, 0.06, (60, 62, 70), axis="y")
        m.cylinder((x, 1.47, 0), 1.35, 0.06, (15, 15, 18), axis="y")
        m.cylinder((x, 1.52, 0), 0.45, 0.06, (90, 92, 100), axis="y")
    m.box((5.25, 0.6, 0), (0.15, 1.8, 4.4), METAL, metallic=0.9, roughness=0.3)  # планка
    for i in range(14):                                                 # разъём PCIe
        m.box((-3.5 + i * 0.25, -0.15, -2.05), (0.12, 0.2, 0.1), GOLD, metallic=1.0, roughness=0.25)
    return m


def ram():
    m = Model()
    m.box((0, 0, 0), (13.3, 3.1, 0.12), PCB_GREEN)                     # плата
    m.box((0, 0.3, 0.12), (12.8, 2.6, 0.12), (180, 30, 40), metallic=0.6, roughness=0.4)  # радиатор
    m.box((0, 0.3, -0.12), (12.8, 2.6, 0.12), (180, 30, 40), metallic=0.6, roughness=0.4)
    m.box((0, 1.7, 0), (12.8, 0.3, 0.3), ACCENT, roughness=0.2)        # RGB-полоса
    for i in range(60):                                                 # контакты
        x = -6.3 + i * 0.215
        if abs(x - 0.6) < 0.2:                                          # ключ
            continue
        m.box((x, -1.45, 0), (0.12, 0.25, 0.14), GOLD, metallic=1.0, roughness=0.25)
    return m


def ssd():
    m = Model()
    m.box((0, 0, 0), (8.0, 0.08, 2.2), PCB_BLACK)                      # плата M.2 2280
    m.box((-1.2, 0.12, 0), (2.0, 0.15, 1.6), CHIP)                     # NAND
    m.box((1.4, 0.12, 0), (2.0, 0.15, 1.6), CHIP)
    m.box((3.2, 0.1, 0), (1.0, 0.12, 1.0), (60, 60, 66))               # контроллер
    m.box((-0.2, 0.22, 0), (5.4, 0.02, 1.8), (220, 220, 225), roughness=0.8)  # наклейка
    for i in range(12):
        m.box((-3.9, 0.0, -0.9 + i * 0.16), (0.3, 0.1, 0.08), GOLD, metallic=1.0, roughness=0.25)
    m.cylinder((3.9, 0, 0), 0.2, 0.1, METAL, axis="y", metallic=0.9)
    return m


def motherboard():
    m = Model()
    m.box((0, 0, 0), (12.0, 0.15, 12.0), PCB_BLACK)                    # плата ATX
    m.box((-1.5, 0.25, -2.5), (3.5, 0.35, 3.5), (70, 72, 80), metallic=0.5)  # сокет
    m.box((-1.5, 0.45, -2.5), (2.8, 0.05, 2.8), METAL, metallic=0.9, roughness=0.3)
    for k in range(4):                                                  # слоты DIMM
        m.box((2.3 + k * 0.45, 0.25, -2.5), (0.3, 0.35, 7.0), (30, 30, 30))
    for z in (1.5, 3.8):                                                # PCIe x16
        m.box((-1.0, 0.25, z), (8.0, 0.35, 0.4), (60, 60, 64), metallic=0.6)
    m.box((3.5, 0.35, 3.5), (2.0, 0.55, 2.0), (90, 95, 105), metallic=0.7)  # радиатор чипсета
    m.box((-5.2, 0.6, -2.0), (1.4, 1.0, 6.0), (90, 95, 105), metallic=0.7)  # радиатор VRM
    m.box((5.6, 0.35, 0.0), (0.5, 0.55, 2.5), (230, 230, 230))         # 24-pin
    m.cylinder((-3.5, 0.2, 5.0), 0.3, 0.2, (200, 200, 200), axis="y", metallic=0.9)  # батарейка
    return m


def psu():
    m = Model()
    m.box((0, 0, 0), (15.0, 8.6, 14.0), DARK, metallic=0.5, roughness=0.5)  # корпус
    m.cylinder((0, 4.32, 0), 5.5, 0.1, (20, 20, 22), axis="y")          # решётка
    for k in range(1, 6):
        m.cylinder((0, 4.36, 0), 5.5 - k * 0.9, 0.06, (120, 120, 125), axis="y", metallic=0.9)
    m.cylinder((0, 4.4, 0), 1.2, 0.1, ACCENT, axis="y")                # логотип
    m.box((0, 0, 7.05), (13.0, 7.0, 0.1), (25, 25, 28))                # торец с разъёмами
    for i in range(5):
        m.box((-4.5 + i * 2.2, -1.5, 7.15), (1.4, 0.9, 0.15), (230, 230, 230))
    m.box((-5.0, 2.0, -7.05), (2.5, 1.5, 0.1), (15, 15, 15))           # разъём питания
    return m


def cooler():
    m = Model()
    m.box((0, 0.1, 0), (4.0, 0.2, 4.0), (184, 115, 51), metallic=0.9, roughness=0.3)  # медное основание
    for i in range(30):                                                 # рёбра башни
        m.box((0, 2.5 + i * 0.17, 0), (12.0, 0.05, 5.0), METAL, metallic=0.9, roughness=0.35)
    for x in (-1.5, -0.5, 0.5, 1.5):                                    # тепловые трубки
        m.cylinder((x * 1.5, 4.0, 0), 0.3, 7.6, (184, 115, 51), axis="y", metallic=0.9, roughness=0.3)
    m.box((0, 5.0, 2.8), (12.0, 12.0, 0.6), (30, 30, 34))              # рамка вентилятора
    m.cylinder((0, 5.0, 3.0), 5.6, 0.4, (15, 15, 18), axis="z")
    m.cylinder((0, 5.0, 3.15), 1.8, 0.2, ACCENT, axis="z")
    return m


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    # (имя, функция, масштаб: метров в единице модели) — подобран под реальные размеры
    models = [
        ("cpu", cpu, 0.01),                  # 4 × 4 см (AM5 / LGA1700 ~ 4.0 × 3.75 см)
        ("gpu", gpu, 0.03),                  # ~30 см в длину
        ("ram", ram, 0.01),                  # 13.3 см — стандартный DIMM
        ("ssd", ssd, 0.01),                  # 8 см — M.2 2280
        ("motherboard", motherboard, 0.0254),  # ~30.5 см — ATX
        ("psu", psu, 0.01),                  # 15 × 8.6 × 14 см — ATX
        ("cooler", cooler, 0.0125),          # ~15 см
    ]
    for name, fn, scale in models:
        path = os.path.join(OUT_DIR, f"{name}.glb")
        fn().save(path, scale)
        print(f"{path}: {os.path.getsize(path) // 1024} KB")
