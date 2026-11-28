"""Мини-библиотека для процедурного построения 3D-моделей в формате GLB (glTF 2.0).

Только стандартная библиотека Python. Возможности:
  • примитивы: скруглённый параллелепипед, тело вращения (цилиндр, кольцо, купол),
    трубка вдоль кривой (тепловые трубки, шланги), рамка с круглым отверстием,
    лопасти вентилятора, плоские наклейки;
  • PBR-материалы (металличность, шероховатость), свечение (RGB-подсветка),
    стекло (прозрачность), перфорация (alpha mask);
  • процедурные PNG-текстуры: дорожки печатной платы, контакты, сетка;
  • надписи растровым шрифтом 5×7 (бренды, модели на крышках и наклейках).

Все размеры задаются в миллиметрах; при сохранении переводятся в метры —
реальный масштаб важен для AR.
"""
import json
import math
import random
import struct
import zlib
from contextlib import contextmanager

# ─────────────────────────── векторная математика ───────────────────────────


def vadd(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def vsub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def vmul(a, s):
    return (a[0] * s, a[1] * s, a[2] * s)


def vdot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def vcross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def vnorm(a):
    length = math.sqrt(vdot(a, a))
    if length < 1e-12:
        return (0.0, 0.0, 0.0)
    return (a[0] / length, a[1] / length, a[2] / length)


IDENT = ((1, 0, 0), (0, 1, 0), (0, 0, 1))


def mmul(a, b):
    return tuple(tuple(sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)) for i in range(3))


def mvec(m, v):
    return (m[0][0] * v[0] + m[0][1] * v[1] + m[0][2] * v[2],
            m[1][0] * v[0] + m[1][1] * v[1] + m[1][2] * v[2],
            m[2][0] * v[0] + m[2][1] * v[1] + m[2][2] * v[2])


def rotation(rx=0.0, ry=0.0, rz=0.0):
    """Поворот в градусах: сначала X, затем Y, затем Z."""
    cx, sx = math.cos(math.radians(rx)), math.sin(math.radians(rx))
    cy, sy = math.cos(math.radians(ry)), math.sin(math.radians(ry))
    cz, sz = math.cos(math.radians(rz)), math.sin(math.radians(rz))
    mx = ((1, 0, 0), (0, cx, -sx), (0, sx, cx))
    my = ((cy, 0, sy), (0, 1, 0), (-sy, 0, cy))
    mz = ((cz, -sz, 0), (sz, cz, 0), (0, 0, 1))
    return mmul(mz, mmul(my, mx))


def _axis(v, axis):
    """Переносит локальную ось Y на заданную ось."""
    if axis == "x":
        return (v[1], v[0], v[2])
    if axis == "z":
        return (v[0], v[2], v[1])
    return v


def bezier(p0, p1, p2, p3, steps=16):
    pts = []
    for i in range(steps + 1):
        t = i / steps
        u = 1 - t
        pts.append(tuple(u * u * u * p0[k] + 3 * u * u * t * p1[k] + 3 * u * t * t * p2[k]
                         + t * t * t * p3[k] for k in range(3)))
    return pts


def rounded_path(corners, radius, steps=8):
    """Ломаная со скруглёнными углами (для тепловых трубок)."""
    pts = [corners[0]]
    for i in range(1, len(corners) - 1):
        a, p, b = corners[i - 1], corners[i], corners[i + 1]
        da, db = vsub(a, p), vsub(b, p)
        la, lb = math.sqrt(vdot(da, da)), math.sqrt(vdot(db, db))
        r = min(radius, la / 2, lb / 2)
        p1 = vadd(p, vmul(vnorm(da), r))
        p2 = vadd(p, vmul(vnorm(db), r))
        for k in range(steps + 1):
            t = k / steps
            u = 1 - t
            pts.append(tuple(u * u * p1[j] + 2 * u * t * p[j] + t * t * p2[j] for j in range(3)))
    pts.append(corners[-1])
    return pts


# ─────────────────────────────── изображения ────────────────────────────────


class Image:
    """RGBA-изображение с простейшим рисованием и выводом в PNG."""

    def __init__(self, w, h, color=(0, 0, 0, 0)):
        self.w, self.h = w, h
        self.px = bytearray(bytes(color) * (w * h))

    def put(self, x, y, c, wrap=False):
        if wrap:
            x, y = x % self.w, y % self.h
        elif not (0 <= x < self.w and 0 <= y < self.h):
            return
        i = (y * self.w + x) * 4
        self.px[i:i + 4] = bytes(c)

    def rect(self, x, y, w, h, c):
        x0, y0 = max(0, int(x)), max(0, int(y))
        x1, y1 = min(self.w, int(x + w)), min(self.h, int(y + h))
        if x1 <= x0:
            return
        row = bytes(c) * (x1 - x0)
        for yy in range(y0, y1):
            i = (yy * self.w + x0) * 4
            self.px[i:i + len(row)] = row

    def disc(self, cx, cy, r, c, wrap=False):
        for yy in range(int(cy - r) - 1, int(cy + r) + 2):
            for xx in range(int(cx - r) - 1, int(cx + r) + 2):
                if (xx + 0.5 - cx) ** 2 + (yy + 0.5 - cy) ** 2 <= r * r:
                    self.put(xx, yy, c, wrap)

    def png(self):
        stride = self.w * 4
        raw = b"".join(b"\x00" + bytes(self.px[y * stride:(y + 1) * stride]) for y in range(self.h))

        def chunk(tag, data):
            return (struct.pack(">I", len(data)) + tag + data
                    + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))

        return (b"\x89PNG\r\n\x1a\n"
                + chunk(b"IHDR", struct.pack(">IIBBBBB", self.w, self.h, 8, 6, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 9))
                + chunk(b"IEND", b""))


class Texture:
    def __init__(self, image, repeat=True):
        self.data = image.png()
        self.repeat = repeat


# Растровый шрифт 5×7 (заглавные латинские буквы, цифры, знаки).
_FONT_ROWS = {
    "A": "01110 10001 10001 11111 10001 10001 10001",
    "B": "11110 10001 10001 11110 10001 10001 11110",
    "C": "01110 10001 10000 10000 10000 10001 01110",
    "D": "11110 10001 10001 10001 10001 10001 11110",
    "E": "11111 10000 10000 11110 10000 10000 11111",
    "F": "11111 10000 10000 11110 10000 10000 10000",
    "G": "01110 10001 10000 10111 10001 10001 01111",
    "H": "10001 10001 10001 11111 10001 10001 10001",
    "I": "01110 00100 00100 00100 00100 00100 01110",
    "J": "00111 00010 00010 00010 00010 10010 01100",
    "K": "10001 10010 10100 11000 10100 10010 10001",
    "L": "10000 10000 10000 10000 10000 10000 11111",
    "M": "10001 11011 10101 10101 10001 10001 10001",
    "N": "10001 10001 11001 10101 10011 10001 10001",
    "O": "01110 10001 10001 10001 10001 10001 01110",
    "P": "11110 10001 10001 11110 10000 10000 10000",
    "Q": "01110 10001 10001 10001 10101 10010 01101",
    "R": "11110 10001 10001 11110 10100 10010 10001",
    "S": "01111 10000 10000 01110 00001 00001 11110",
    "T": "11111 00100 00100 00100 00100 00100 00100",
    "U": "10001 10001 10001 10001 10001 10001 01110",
    "V": "10001 10001 10001 10001 10001 01010 00100",
    "W": "10001 10001 10001 10101 10101 10101 01010",
    "X": "10001 10001 01010 00100 01010 10001 10001",
    "Y": "10001 10001 01010 00100 00100 00100 00100",
    "Z": "11111 00001 00010 00100 01000 10000 11111",
    "0": "01110 10001 10011 10101 11001 10001 01110",
    "1": "00100 01100 00100 00100 00100 00100 01110",
    "2": "01110 10001 00001 00010 00100 01000 11111",
    "3": "11111 00010 00100 00010 00001 10001 01110",
    "4": "00010 00110 01010 10010 11111 00010 00010",
    "5": "11111 10000 11110 00001 00001 10001 01110",
    "6": "00110 01000 10000 11110 10001 10001 01110",
    "7": "11111 00001 00010 00100 01000 01000 01000",
    "8": "01110 10001 10001 01110 10001 10001 01110",
    "9": "01110 10001 10001 01111 00001 00010 01100",
    "-": "00000 00000 00000 11111 00000 00000 00000",
    ".": "00000 00000 00000 00000 00000 01100 01100",
    "!": "00100 00100 00100 00100 00100 00000 00100",
    "/": "00001 00010 00010 00100 01000 01000 10000",
    "_": "00000 00000 00000 00000 00000 00000 11111",
    "+": "00000 00100 00100 11111 00100 00100 00000",
    " ": "00000 00000 00000 00000 00000 00000 00000",
}
FONT = {ch: rows.split() for ch, rows in _FONT_ROWS.items()}


def text_image(lines, fg=(255, 255, 255, 255), bg=(0, 0, 0, 0), scale=4, pad=2, bold=False):
    """Строки: str или (str, множитель размера). Текст по центру."""
    lines = [(l, 1) if isinstance(l, str) else l for l in lines]
    widths = [(len(t) * 6 - 1) * k for t, k in lines]
    heights = [7 * k for _, k in lines]
    gap = 3
    max_w = max(widths)
    total_h = sum(heights) + gap * (len(lines) - 1)
    img = Image((max_w + 2 * pad) * scale, (total_h + 2 * pad) * scale, bg)
    y = pad
    for (text, k), w in zip(lines, widths):
        x0 = pad + (max_w - w) / 2
        for ci, ch in enumerate(text.upper()):
            glyph = FONT.get(ch, FONT[" "])
            for r in range(7):
                for c in range(5):
                    if glyph[r][c] == "1":
                        px = (x0 + (ci * 6 + c) * k) * scale
                        py = (y + r * k) * scale
                        extra = scale * k * 0.35 if bold else 0
                        img.rect(round(px), round(py), math.ceil(scale * k + extra), math.ceil(scale * k), fg)
        y += 7 * k + gap
    return img


# ─────────────────────────── процедурные текстуры ───────────────────────────


def pcb_image(base, trace, pad=(190, 190, 195, 255), seed=1, size=256):
    """Печатная плата: дорожки под 45°/90°, переходные отверстия, площадки."""
    rnd = random.Random(seed)
    img = Image(size, size, base + (255,) if len(base) == 3 else base)
    trace = trace + (255,) if len(trace) == 3 else trace
    dirs = [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)]
    for _ in range(90):
        x, y = rnd.randrange(size), rnd.randrange(size)
        d = rnd.randrange(8)
        for _ in range(rnd.randint(2, 5)):
            for _ in range(rnd.randint(8, 50)):
                x += dirs[d][0]
                y += dirs[d][1]
                img.put(x, y, trace, wrap=True)
                img.put(x + 1, y, trace, wrap=True)
            d = (d + rnd.choice([-1, 1, -2, 2])) % 8
        img.disc(x % size, y % size, 2.6, pad, wrap=True)
        img.disc(x % size, y % size, 1.0, (20, 20, 20, 255), wrap=True)
    for _ in range(25):
        x, y = rnd.randrange(size), rnd.randrange(size)
        for k in range(rnd.randint(2, 6)):
            img.rect(x + k * 4, y, 2, 4, pad)
    return img


def pads_image(base=(40, 110, 60), pad=(214, 176, 70), n=32, size=256):
    """Контактные площадки LGA (низ процессора)."""
    img = Image(size, size, base + (255,))
    step = size / n
    for i in range(n):
        for j in range(n):
            img.disc((i + 0.5) * step, (j + 0.5) * step, step * 0.32, pad + (255,))
    return img


def pins_image(base=(30, 30, 32), pin=(200, 165, 70), n=32, size=256):
    """Поле контактов сокета на материнской плате."""
    img = Image(size, size, base + (255,))
    step = size / n
    for i in range(n):
        for j in range(n):
            img.disc((i + 0.5) * step + (step * 0.25 if j % 2 else 0), (j + 0.5) * step,
                     step * 0.22, pin + (255,))
    return img


def contacts_image(base=(20, 80, 40), gold=(214, 176, 70), period=8, size=64):
    """Ламели разъёма (DIMM, M.2, PCIe): полоска повторяется по горизонтали."""
    img = Image(size, 16, base + (255,))
    for x in range(size):
        if x % period < period * 0.62:
            img.rect(x, 2, 1, 14, gold + (255,))
    return img


def holes_image(color=(255, 255, 255), hole=(0, 0, 0, 0), r=0.34, size=64):
    """Перфорация: шахматный порядок отверстий (бесшовно повторяется)."""
    img = Image(size, size, color + (255,))
    half = size / 2
    centers = [(half / 2, half / 2), (half * 1.5, half / 2), (0, half * 1.5),
               (half, half * 1.5), (size, half * 1.5)]
    for cx, cy in centers:
        img.disc(cx, cy, size * r / 2, hole, wrap=True)
    return img


def stripes_image(a=(20, 20, 22), b=(70, 72, 76), size=64, period=4, vertical=True):
    """Полосы — рёбра радиатора, видимые сквозь решётку."""
    img = Image(size, size, a + (255,))
    for k in range(0, size, period):
        if vertical:
            img.rect(k, 0, max(1, period // 2), size, b + (255,))
        else:
            img.rect(0, k, size, max(1, period // 2), b + (255,))
    return img


# ──────────────────────────────── материалы ─────────────────────────────────


class Mat:
    def __init__(self, color, metallic=0.0, roughness=0.5, emissive=None, strength=1.0,
                 tex=None, alpha=1.0, mode="OPAQUE", double=False, tile=50.0,
                 emissive_tex=False):
        self.color = color
        self.metallic = metallic
        self.roughness = roughness
        self.emissive = emissive
        self.strength = strength
        self.tex = tex
        self.alpha = alpha
        self.mode = mode
        self.double = double
        self.tile = tile
        self.emissive_tex = emissive_tex


_glow_cache = {}


def glow(rgb, strength=1.0):
    """Светящийся материал (RGB-подсветка)."""
    key = (tuple(rgb), strength)
    if key not in _glow_cache:
        dim = tuple(int(c * 0.25) for c in rgb)
        _glow_cache[key] = Mat(dim, 0.0, 0.4, emissive=rgb, strength=strength)
    return _glow_cache[key]


def hue(h, s=1.0, v=1.0):
    """HSV → RGB (0–255)."""
    i = int(h * 6) % 6
    f = h * 6 - int(h * 6)
    p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
    r, g, b = [(v, t, p), (q, v, p), (p, v, t), (p, q, v), (t, p, v), (v, p, q)][i]
    return (int(r * 255), int(g * 255), int(b * 255))


FACING = {
    "+y": ((1, 0, 0), (0, 0, -1)),
    "-y": ((1, 0, 0), (0, 0, 1)),
    "+z": ((1, 0, 0), (0, 1, 0)),
    "-z": ((-1, 0, 0), (0, 1, 0)),
    "+x": ((0, 0, -1), (0, 1, 0)),
    "-x": ((0, 0, 1), (0, 1, 0)),
}

# ────────────────────────────────── модель ──────────────────────────────────


class Model:
    def __init__(self):
        self.geo = {}
        self.order = []
        self.stack = [(IDENT, (0.0, 0.0, 0.0))]

    @contextmanager
    def at(self, offset=(0, 0, 0), rot=(0, 0, 0)):
        """Локальная система координат (сдвиг + поворот) для вложенных деталей."""
        r0, t0 = self.stack[-1]
        self.stack.append((mmul(r0, rotation(*rot)), vadd(mvec(r0, offset), t0)))
        try:
            yield
        finally:
            self.stack.pop()

    # Базовая операция: добавить треугольники в группу материала.
    def add(self, mat, pos, nor, idx, uv=None, center=(0, 0, 0), rot=None):
        r0, t0 = self.stack[-1]
        r = mmul(r0, rotation(*rot)) if rot else r0
        t = vadd(mvec(r0, center), t0)
        P = [vadd(mvec(r, p), t) for p in pos]
        N = [vnorm(mvec(r, n)) for n in nor]
        fixed = []
        for i in range(0, len(idx), 3):
            a, b, c = idx[i], idx[i + 1], idx[i + 2]
            g = vcross(vsub(P[b], P[a]), vsub(P[c], P[a]))
            s = vadd(vadd(N[a], N[b]), N[c])
            fixed += [a, c, b] if vdot(g, s) < 0 else [a, b, c]
        if uv is None:
            uv = []
            for p, n in zip(P, N):
                ax = max(range(3), key=lambda k: abs(n[k]))
                u, v = ((p[2], p[1]), (p[0], p[2]), (p[0], p[1]))[ax]
                uv.append((u / mat.tile, -v / mat.tile))
        if mat not in self.geo:
            self.geo[mat] = ([], [], [], [])
            self.order.append(mat)
        gp, gn, gu, gi = self.geo[mat]
        base = len(gp)
        gp += P
        gn += N
        gu += uv
        gi += [base + i for i in fixed]

    # ── примитивы ──

    def box(self, mat, center, size, r=0.0, seg=2, rot=None):
        """Параллелепипед; r > 0 — скруглённые рёбра (блики на гранях)."""
        h = [s / 2 for s in size]
        if r > 0:
            r = min(r, min(h) * 0.999)

        def samples(hh):
            if r <= 0:
                return [-hh, hh]
            inner = hh - r
            arc = [inner + r * math.tan(math.radians(45 * i / seg)) for i in range(seg + 1)]
            return [-a for a in reversed(arc)] + arc

        faces = [(0, 1, (1, 2)), (0, -1, (2, 1)), (1, 1, (2, 0)),
                 (1, -1, (0, 2)), (2, 1, (0, 1)), (2, -1, (1, 0))]
        pos, nor, idx = [], [], []
        for k, sign, (a, b) in faces:
            A, B = samples(h[a]), samples(h[b])
            start = len(pos)
            for va in A:
                for vb in B:
                    q = [0.0, 0.0, 0.0]
                    q[k], q[a], q[b] = sign * h[k], va, vb
                    if r > 0:
                        inner = [max(-(h[i] - r), min(h[i] - r, q[i])) for i in range(3)]
                        n = vnorm(vsub(q, inner))
                        p = vadd(inner, vmul(n, r))
                    else:
                        n = [0.0, 0.0, 0.0]
                        n[k] = float(sign)
                        n, p = tuple(n), tuple(q)
                    pos.append(p)
                    nor.append(n)
            nb = len(B)
            for i in range(len(A) - 1):
                for j in range(nb - 1):
                    v = start + i * nb + j
                    idx += [v, v + nb, v + nb + 1, v, v + nb + 1, v + 1]
        self.add(mat, pos, nor, idx, center=center, rot=rot)

    def lathe(self, mat, profile, center=(0, 0, 0), axis="y", seg=32, rot=None,
              a0=0.0, a1=360.0, smooth=40):
        """Тело вращения. Профиль [(радиус, высота)] — против часовой стрелки."""
        segs = []
        for i in range(len(profile) - 1):
            (r0, h0), (r1, h1) = profile[i], profile[i + 1]
            ln = math.hypot(r1 - r0, h1 - h0)
            segs.append(None if ln < 1e-9 else ((h1 - h0) / ln, -(r1 - r0) / ln))
        cos_t = math.cos(math.radians(smooth))

        def blend(sn, j):
            nb = segs[j] if 0 <= j < len(segs) else None
            if nb and sn[0] * nb[0] + sn[1] * nb[1] > cos_t:
                x, y = sn[0] + nb[0], sn[1] + nb[1]
                ln = math.hypot(x, y)
                return (x / ln, y / ln)
            return sn

        angles = [math.radians(a0 + (a1 - a0) * k / seg) for k in range(seg + 1)]
        pos, nor, idx = [], [], []
        for i, sn in enumerate(segs):
            if sn is None:
                continue
            ends = [(profile[i], blend(sn, i - 1)), (profile[i + 1], blend(sn, i + 1))]
            start = len(pos)
            for a in angles:
                ca, sa = math.cos(a), math.sin(a)
                for (r, hh), (nr, nh) in ends:
                    pos.append(_axis((r * ca, hh, r * sa), axis))
                    nor.append(_axis((nr * ca, nh, nr * sa), axis))
            for k in range(seg):
                v = start + k * 2
                idx += [v, v + 2, v + 3, v, v + 3, v + 1]
        self.add(mat, pos, nor, idx, center=center, rot=rot)

    def cyl(self, mat, center, radius, height, axis="y", seg=32, r_top=None, bevel=0.0,
            caps=True, rot=None):
        rt = radius if r_top is None else r_top
        hh = height / 2
        if bevel > 0:
            prof = [(0, -hh), (radius - bevel, -hh), (radius, -hh + bevel),
                    (rt, hh - bevel), (rt - bevel, hh), (0, hh)]
        else:
            prof = [(0, -hh), (radius, -hh), (rt, hh), (0, hh)]
        if not caps:
            prof = prof[1:-1]
        self.lathe(mat, prof, center, axis, seg, rot)

    def ring(self, mat, center, r_out, r_in, height, axis="y", seg=48, rot=None, a0=0.0, a1=360.0):
        hh = height / 2
        prof = [(r_in, -hh), (r_out, -hh), (r_out, hh), (r_in, hh), (r_in, -hh)]
        self.lathe(mat, prof, center, axis, seg, rot, a0, a1)

    def sweep(self, mat, pts, radius, seg=14, caps=True):
        """Трубка вдоль кривой (параллельный перенос сечения)."""
        n = len(pts)
        tangents = [vnorm(vsub(pts[min(i + 1, n - 1)], pts[max(i - 1, 0)])) for i in range(n)]
        up = (0, 1, 0) if abs(tangents[0][1]) < 0.9 else (1, 0, 0)
        nn = vnorm(vcross(tangents[0], up))
        frames = []
        for t in tangents:
            nn = vnorm(vsub(nn, vmul(t, vdot(nn, t))))
            frames.append((nn, vcross(t, nn)))
        pos, nor, idx = [], [], []
        for p, (fn, fb) in zip(pts, frames):
            for k in range(seg + 1):
                a = 2 * math.pi * k / seg
                d = vadd(vmul(fn, math.cos(a)), vmul(fb, math.sin(a)))
                pos.append(vadd(p, vmul(d, radius)))
                nor.append(d)
        for i in range(n - 1):
            for k in range(seg):
                v = i * (seg + 1) + k
                idx += [v, v + seg + 1, v + seg + 2, v, v + seg + 2, v + 1]
        if caps:
            for i, sign in ((0, -1), (n - 1, 1)):
                fn, fb = frames[i]
                nrm = vmul(tangents[i], sign)
                c = len(pos)
                pos.append(pts[i])
                nor.append(nrm)
                for k in range(seg + 1):
                    a = 2 * math.pi * k / seg
                    d = vadd(vmul(fn, math.cos(a)), vmul(fb, math.sin(a)))
                    pos.append(vadd(pts[i], vmul(d, radius)))
                    nor.append(nrm)
                for k in range(seg):
                    idx += [c, c + 1 + k, c + 2 + k]
        self.add(mat, pos, nor, idx)

    def rect_ring(self, mat, center, hx, hy, r_in, thick, rot=None, seg=64):
        """Прямоугольная пластина с круглым отверстием (рамка вентилятора, решётка).
        Лежит в плоскости XY, толщина — вдоль Z."""
        ca = math.atan2(hy, hx)
        angles = sorted(set([2 * math.pi * k / seg for k in range(seg)]
                            + [ca, math.pi - ca, math.pi + ca, 2 * math.pi - ca]))
        angles.append(angles[0] + 2 * math.pi)

        def outer(t):
            c, s = math.cos(t), math.sin(t)
            k = min(hx / abs(c) if abs(c) > 1e-9 else 1e9, hy / abs(s) if abs(s) > 1e-9 else 1e9)
            return (c * k, s * k)

        def side_normal(t):
            c, s = math.cos(t), math.sin(t)
            if abs(c) * hy > abs(s) * hx:
                return (1.0 if c > 0 else -1.0, 0.0, 0.0)
            return (0.0, 1.0 if s > 0 else -1.0, 0.0)

        hz = thick / 2
        pos, nor, idx = [], [], []

        def quad(ps, ns):
            v = len(pos)
            pos.extend(ps)
            nor.extend(ns)
            idx.extend([v, v + 1, v + 2, v, v + 2, v + 3])

        for k in range(len(angles) - 1):
            t0, t1 = angles[k], angles[k + 1]
            i0 = (r_in * math.cos(t0), r_in * math.sin(t0))
            i1 = (r_in * math.cos(t1), r_in * math.sin(t1))
            o0, o1 = outer(t0), outer(t1)
            for z, nz in ((hz, 1.0), (-hz, -1.0)):
                quad([(i0[0], i0[1], z), (i1[0], i1[1], z), (o1[0], o1[1], z), (o0[0], o0[1], z)],
                     [(0, 0, nz)] * 4)
            n0 = (-math.cos(t0), -math.sin(t0), 0)
            n1 = (-math.cos(t1), -math.sin(t1), 0)
            quad([(i0[0], i0[1], -hz), (i1[0], i1[1], -hz), (i1[0], i1[1], hz), (i0[0], i0[1], hz)],
                 [n0, n1, n1, n0])
            sn = side_normal((t0 + t1) / 2)
            quad([(o0[0], o0[1], -hz), (o1[0], o1[1], -hz), (o1[0], o1[1], hz), (o0[0], o0[1], hz)],
                 [sn] * 4)
        self.add(mat, pos, nor, idx, center=center, rot=rot)

    def blades(self, mat, center, r_hub, r_tip, n=9, depth=8.0, sweep=0.55, rot=None,
               fill=0.8):
        """Лопасти осевого вентилятора (изогнутые, с углом атаки). Ось — Z."""
        ns, nw = 6, 5
        span = 2 * math.pi / n * fill
        pos, nor, idx = [], [], []
        for b in range(n):
            base_a = 2 * math.pi * b / n

            def point(s, w):
                rad = r_hub + (r_tip - r_hub) * s
                sp = span * (0.6 + 0.4 * s)
                a = base_a + sweep * s * s + sp * (w - 0.5)
                z = depth * (0.5 - w) * (1 - 0.3 * s) + depth * 0.1 * math.sin(math.pi * w)
                return (rad * math.cos(a), rad * math.sin(a), z)

            grid = [[point(i / ns, j / nw) for j in range(nw + 1)] for i in range(ns + 1)]
            start = len(pos)
            for i in range(ns + 1):
                for j in range(nw + 1):
                    ds = vsub(grid[min(i + 1, ns)][j], grid[max(i - 1, 0)][j])
                    dw = vsub(grid[i][min(j + 1, nw)], grid[i][max(j - 1, 0)])
                    nn = vnorm(vcross(ds, dw))
                    if nn[2] < 0:
                        nn = vmul(nn, -1)
                    pos.append(grid[i][j])
                    nor.append(nn)
            for i in range(ns):
                for j in range(nw):
                    v = start + i * (nw + 1) + j
                    idx += [v, v + nw + 1, v + nw + 2, v, v + nw + 2, v + 1]
        self.add(mat, pos, nor, idx, center=center, rot=rot)

    def quad(self, mat, center, w, h, facing="+z", uv=((0, 0), (1, 1)), rot=None, offset=0.12):
        """Плоский прямоугольник (наклейка, надпись, сетка)."""
        r, u = FACING[facing]
        n = vcross(r, u)
        c = vadd(center, vmul(n, offset))
        hw, hh = w / 2, h / 2
        corners = [vadd(vmul(r, -hw), vmul(u, -hh)), vadd(vmul(r, hw), vmul(u, -hh)),
                   vadd(vmul(r, hw), vmul(u, hh)), vadd(vmul(r, -hw), vmul(u, hh))]
        (u0, v0), (u1, v1) = uv
        self.add(mat, corners, [n] * 4, [0, 1, 2, 0, 2, 3],
                 uv=[(u0, v1), (u1, v1), (u1, v0), (u0, v0)], center=c, rot=rot)

    def label(self, center, lines, facing="+z", height=None, width=None,
              fg=(255, 255, 255), bg=None, scale=4, glow_strength=0.0, bold=False, rot=None,
              offset=0.12, metallic=0.0, roughness=0.5):
        """Надпись: текстура с текстом на плоскости."""
        img = text_image(lines, fg + (255,), (bg + (255,)) if bg else (0, 0, 0, 0), scale, bold=bold)
        aspect = img.w / img.h
        if height is None and width is None:
            height = 5.0
        if height is None:
            height = width / aspect
        if width is None:
            width = height * aspect
        tex = Texture(img, repeat=False)
        mat = Mat((255, 255, 255), metallic, roughness, tex=tex,
                  mode="OPAQUE" if bg else "MASK",
                  emissive=(255, 255, 255) if glow_strength else None,
                  strength=glow_strength or 1.0, emissive_tex=bool(glow_strength))
        self.quad(mat, center, width, height, facing, rot=rot, offset=offset)

    # ── сохранение ──

    def save(self, path, name="model", scale=0.001):
        bin_data = bytearray()
        views, accessors, materials, primitives = [], [], [], []
        textures, images, tex_index = [], [], {}
        uses_strength = False

        def add_view(data, target=None):
            while len(bin_data) % 4:
                bin_data.append(0)
            view = {"buffer": 0, "byteOffset": len(bin_data), "byteLength": len(data)}
            if target:
                view["target"] = target
            bin_data.extend(data)
            views.append(view)
            return len(views) - 1

        def texture_of(t):
            if t not in tex_index:
                images.append({"bufferView": add_view(t.data), "mimeType": "image/png"})
                textures.append({"source": len(images) - 1, "sampler": 0 if t.repeat else 1})
                tex_index[t] = len(textures) - 1
            return tex_index[t]

        for mat in self.order:
            pos, nor, uv, idx = self.geo[mat]
            if not idx:
                continue
            # Share identical vertex attributes within each material. Keep UV and
            # normal seams intact, and preserve triangle order and dimensions.
            lookup, keep, remap = {}, [], []
            for vertex, point in enumerate(pos):
                key = (tuple(point), tuple(nor[vertex]), tuple(uv[vertex]) if mat.tex else ())
                if key not in lookup:
                    lookup[key] = len(keep)
                    keep.append(vertex)
                remap.append(lookup[key])
            pos = [vmul(pos[i], scale) for i in keep]
            nor = [nor[i] for i in keep]
            if mat.tex:
                uv = [uv[i] for i in keep]
            idx = [remap[i] for i in idx]
            attrs = {}
            p_bytes = struct.pack(f"<{len(pos) * 3}f", *[c for p in pos for c in p])
            accessors.append({"bufferView": add_view(p_bytes, 34962), "componentType": 5126,
                              "count": len(pos), "type": "VEC3",
                              "min": [min(p[k] for p in pos) for k in range(3)],
                              "max": [max(p[k] for p in pos) for k in range(3)]})
            attrs["POSITION"] = len(accessors) - 1
            n_bytes = struct.pack(f"<{len(nor) * 3}f", *[c for n in nor for c in n])
            accessors.append({"bufferView": add_view(n_bytes, 34962), "componentType": 5126,
                              "count": len(nor), "type": "VEC3"})
            attrs["NORMAL"] = len(accessors) - 1
            if mat.tex:
                u_bytes = struct.pack(f"<{len(uv) * 2}f", *[c for t in uv for c in t])
                accessors.append({"bufferView": add_view(u_bytes, 34962), "componentType": 5126,
                                  "count": len(uv), "type": "VEC2"})
                attrs["TEXCOORD_0"] = len(accessors) - 1
            if len(pos) < 65536:
                i_bytes, ctype = struct.pack(f"<{len(idx)}H", *idx), 5123
            else:
                i_bytes, ctype = struct.pack(f"<{len(idx)}I", *idx), 5125
            accessors.append({"bufferView": add_view(i_bytes, 34963), "componentType": ctype,
                              "count": len(idx), "type": "SCALAR"})

            r, g, b = mat.color
            pbr = {"baseColorFactor": [r / 255, g / 255, b / 255, mat.alpha],
                   "metallicFactor": mat.metallic, "roughnessFactor": mat.roughness}
            m = {"pbrMetallicRoughness": pbr}
            if mat.tex:
                pbr["baseColorTexture"] = {"index": texture_of(mat.tex)}
            if mat.emissive:
                er, eg, eb = mat.emissive
                m["emissiveFactor"] = [er / 255, eg / 255, eb / 255]
                if mat.emissive_tex and mat.tex:
                    m["emissiveTexture"] = {"index": texture_of(mat.tex)}
                if mat.strength != 1.0:
                    m["extensions"] = {"KHR_materials_emissive_strength":
                                       {"emissiveStrength": mat.strength}}
                    uses_strength = True
            if mat.mode != "OPAQUE":
                m["alphaMode"] = mat.mode
                if mat.mode == "MASK":
                    m["alphaCutoff"] = 0.5
            if mat.double:
                m["doubleSided"] = True
            materials.append(m)
            primitives.append({"attributes": attrs, "indices": len(accessors) - 1,
                               "material": len(materials) - 1})

        while len(bin_data) % 4:
            bin_data.append(0)
        gltf = {
            "asset": {"version": "2.0", "generator": "hardware-explorer gltf_kit.py"},
            "scene": 0,
            "scenes": [{"nodes": [0]}],
            "nodes": [{"mesh": 0, "name": name}],
            "meshes": [{"name": name, "primitives": primitives}],
            "materials": materials,
            "accessors": accessors,
            "bufferViews": views,
            "buffers": [{"byteLength": len(bin_data)}],
        }
        if textures:
            gltf["textures"] = textures
            gltf["images"] = images
            gltf["samplers"] = [
                {"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497},
                {"magFilter": 9729, "minFilter": 9729, "wrapS": 33071, "wrapT": 33071},
            ]
        if uses_strength:
            gltf["extensionsUsed"] = ["KHR_materials_emissive_strength"]
        js = json.dumps(gltf, separators=(",", ":")).encode()
        while len(js) % 4:
            js += b" "
        total = 12 + 8 + len(js) + 8 + len(bin_data)
        with open(path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, total))
            f.write(struct.pack("<II", len(js), 0x4E4F534A))
            f.write(js)
            f.write(struct.pack("<II", len(bin_data), 0x004E4942))
            f.write(bin_data)
