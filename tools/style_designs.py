# 꾸미기 옷(유료)의 디자인: 세트마다 쓰는 모양(style_shapes.py 의 geo)과 색, 무늬, 프린트
#   받은 참고 그림 두 장의 분위기(스트리트 10벌, 핑크·블랙 8벌)를 따르되, 글자·로고·프린트는 모두 직접 그린 것
#   세트의 이름과 파는 순서는 src/replicated/StyleCatalog.luau. 무늬를 바꾸면 make_style_models.py 를 다시 실행하고 glb 도 다시 가져와야 함
import types
import numpy as np
PX = 0.0035  # 글자와 선의 가장자리를 부드럽게 하는 폭 (스터드)
def rgb(h): return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])
def cover(d, soft=PX): return clip(0.5 - d / soft)  # 거리(안쪽이 음수) → 칠해지는 정도
def mix(base, mask, color): m = np.asarray(mask)[..., None]; return base * (1 - m) + (rgb(color) if isinstance(color, str) else color) * m
def plain(c, color): return np.ones(c.x.shape + (3,)) * rgb(color)

# ---- 도형까지의 거리 ----
def d_line(x, y, pts, taper=None):  # 꺾은선까지의 거리. taper: 끝으로 갈수록 굵기를 줄임
    best = np.full(x.shape, 9.0)
    for i, ((ax, ay), (bx, by)) in enumerate(zip(pts, pts[1:])):
        dx, dy = bx - ax, by - ay; t = clip(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy + 1e-9)); d = np.hypot(x - ax - dx * t, y - ay - dy * t); best = np.minimum(best, d + (taper * (i + t) / (len(pts) - 1) if taper else 0))
    return best
def d_poly(x, y, pts):  # 다각형. 안쪽은 음수
    d = d_line(x, y, list(pts) + [pts[0]]); inside = np.zeros(x.shape, bool)
    for (ax, ay), (bx, by) in zip(pts, list(pts[1:]) + [pts[0]]):
        if ay != by: inside ^= ((ay > y) != (by > y)) & (x < (bx - ax) * (y - ay) / (by - ay) + ax)
    return np.where(inside, -d, d)
def star(cx, cy, r, k=0.42, n=5, turn=0.0): return [(cx + (r if i % 2 == 0 else r * k) * np.sin(np.pi * i / n + turn), cy + (r if i % 2 == 0 else r * k) * np.cos(np.pi * i / n + turn)) for i in range(2 * n)]
def heart(cx, cy, r, count=60): return [(cx + r * 16 * np.sin(q) ** 3 / 17, cy + r * (13 * np.cos(q) - 5 * np.cos(2 * q) - 2 * np.cos(3 * q) - np.cos(4 * q)) / 17) for q in np.linspace(0, 2 * np.pi, count, endpoint=False)]
def bezier(pts, n=14):
    pts = [np.array(p, float) for p in pts]; out = []
    for t in np.linspace(0, 1, n):
        q = pts
        while len(q) > 1: q = [a * (1 - t) + b * t for a, b in zip(q, q[1:])]
        out.append(tuple(q[0]))
    return out
LETTERS = {  # 획으로 쓴 글자 (0~1 칸)
    'F': [[(0.85, 1), (0.1, 0.95), (0.12, 0)], [(0.12, 0.52), (0.7, 0.56)]], 'R': [[(0.1, 0), (0.12, 1), (0.6, 0.98), (0.8, 0.76), (0.6, 0.52), (0.14, 0.5)], [(0.4, 0.5), (0.92, -0.04)]],
    'O': [[(0.5, 1.02), (0.16, 0.84), (0.08, 0.4), (0.4, 0), (0.78, 0.14), (0.9, 0.6), (0.5, 1.02)]], 'S': [[(0.88, 0.86), (0.5, 1.02), (0.14, 0.78), (0.5, 0.52), (0.86, 0.26), (0.5, -0.02), (0.1, 0.16)]],
    'T': [[(0.0, 0.94), (1.0, 1.0)], [(0.5, 0.97), (0.46, -0.04)]], 'N': [[(0.1, 0), (0.12, 1), (0.85, 0.02), (0.9, 1)]], 'I': [[(0.5, 0), (0.5, 1)]], 'G': [[(0.9, 0.84), (0.5, 1.02), (0.1, 0.6), (0.24, 0.06), (0.8, 0.06), (0.86, 0.46), (0.52, 0.46)]],
    'H': [[(0.12, 0), (0.12, 1)], [(0.88, 0), (0.88, 1)], [(0.12, 0.5), (0.88, 0.5)]], 'L': [[(0.14, 1), (0.14, 0.02), (0.84, 0.02)]], 'E': [[(0.85, 1), (0.12, 1), (0.12, 0), (0.88, 0)], [(0.12, 0.52), (0.7, 0.52)]], 'A': [[(0.04, 0), (0.5, 1), (0.96, 0)], [(0.2, 0.36), (0.8, 0.36)]],
    'D': [[(0.12, 0), (0.12, 1), (0.6, 0.94), (0.9, 0.5), (0.6, 0.06), (0.12, 0)]], 'M': [[(0.08, 0), (0.14, 1), (0.5, 0.36), (0.86, 1), (0.92, 0)]], 'W': [[(0.04, 1), (0.28, 0), (0.5, 0.66), (0.72, 0), (0.96, 1)]], '0': [[(0.5, 1), (0.12, 0.7), (0.12, 0.3), (0.5, 0), (0.88, 0.3), (0.88, 0.7), (0.5, 1)]], '7': [[(0.08, 1), (0.9, 1), (0.4, 0)]], ' ': []}
def round_off(pts, times=3):  # 꺾인 곳을 둥글게 다듬음
    for _ in range(times): pts = [pts[0]] + [(a[0] * (1 - k) + b[0] * k, a[1] * (1 - k) + b[1] * k) for a, b in zip(pts, pts[1:]) for k in (0.25, 0.75)] + [pts[-1]]
    return pts
LETTERS['O'] = [[(0.5 + 0.41 * np.cos(q), 0.5 + 0.52 * np.sin(q)) for q in np.linspace(0, 2 * np.pi, 28)]]; LETTERS['R'][0] = LETTERS['R'][0][:2] + round_off(LETTERS['R'][0][1:])[1:]  # 둥근 글자가 각지지 않게
for ch in 'SG': LETTERS[ch] = [round_off(p) for p in LETTERS[ch]]
def text(x, y, word, cx, cy, size, width, gap=0.28, arch=0.0, slant=0.0, rough=0.0):  # 앞에서 보면 +X 가 왼쪽이라 좌우를 뒤집어 씀
    xx = -(x - cx); step = size * (0.72 + gap); x0 = -step * len(word) / 2; best = np.full(x.shape, 9.0)
    for i, ch in enumerate(word):
        left = x0 + step * i + gap * size / 2; mid = left + size * 0.36; lift = arch * (1 - (mid / (abs(x0) + 1e-6)) ** 2)
        for stroke in LETTERS[ch]: best = np.minimum(best, d_line(xx - slant * (y - cy), y, [(left + px * size * 0.72, cy - size / 2 + lift + py * size) for px, py in stroke]))
    return best - width / 2 + (rough * (noise3(x * 26, y * 26, 0.5) + 0.6 * noise3(x * 60, y * 60, 1.5)) if rough else 0)
def front(c, mask): return mask * (c.z < 0)
def stitch(c, d, along, color, base, size=26):  # 점선 바느질. d: 줄까지의 거리, along: 줄을 따라가는 길이
    return mix(base, cover(np.abs(d) - 0.007) * (np.sin(along * size * np.pi) > -0.35) * 0.85, color)
def seam(base, d, w=0.012, dark=0.55): return base * (1 - dark * cover(np.abs(d) - w / 2, 0.012))[..., None]

# ---- 천의 재질 ----
def grain(c, amount, f=30): return 1 + amount * noise3(c.x * f, c.y * f, c.z * f)[..., None]
def fleece(color, stitch_color=None):
    def f(c): return plain(c, color) * grain(c, 0.05, 34)
    return f
def ribbing(base, c, on, count=64, amount=0.10): return base * (1 + amount * on * np.cos(2 * np.pi * c.U * count))[..., None]
def knit_tex(c, base, n=30, rows=15): u = c.U * n * 2; k = np.abs((u % 1) - 0.5) * 2; return base * (0.93 + 0.09 * np.sin((c.y * rows + k * 0.55) * 2 * np.pi) + 0.05 * (k - 0.5))[..., None]
def denim(base, fade, seams, thread, tear=()):
    def f(c):
        b = plain(c, base); s = c.s; ang = np.arctan2(c.z, c.x); fr = clip(-np.sin(ang)); w = 0.62 * np.exp(-((s - 0.35) / 0.42) ** 2) * fr ** 2 + 0.35 * np.exp(-((s - 1.15) / 0.25) ** 2) * fr ** 2 + 0.18 * noise3(c.x * 2.2, s * 2.2, c.z * 2.2)
        streak = noise3(ang * 26, s * 2.6, 3.0) * 0.35 + noise3(ang * 60, s * 60, 5.0) * 0.25; b = mix(b, clip(w + streak * 0.5) * 0.9, fade); b = b * (0.96 + 0.05 * np.sin((ang * 0.62 + s) * 260))[..., None]
        for a0 in (0.0, np.pi):  # 옆선의 두 줄 바느질
            d = np.abs(np.angle(np.exp(1j * (ang - a0)))) * 0.55; b = seam(b, d, 0.02, 0.4); b = stitch(c, d - 0.04, s, thread, b)
        b = stitch(c, s - 1.86, ang * 0.6, thread, b); return b
    return f
def twill(color, thread=None, stripe=None, patch=None, press=False):  # 면바지
    def f(c):
        b = plain(c, color) * grain(c, 0.05, 40); ang = np.arctan2(c.z, c.x); s = c.s; side = np.abs(np.angle(np.exp(1j * ang))) * 0.62
        b = seam(b, side, 0.014, 0.45); b = seam(b, np.abs(np.angle(np.exp(1j * (ang - np.pi)))) * 0.6, 0.014, 0.45)
        if thread:
            b = stitch(c, side - 0.035, s, thread, b); b = stitch(c, s - 1.84, ang * 0.6, thread, b)
            for k in (0.42, 0.70): b = stitch(c, (np.abs(ang + np.pi / 2) - k) * 0.6, s, thread, b, 22) if patch else b
        if patch: b = stitch(c, s - 0.25, ang * 0.6, thread or patch, b)
        if stripe: b = mix(b, cover(np.abs(side - 0.10) - 0.022) + cover(np.abs(side) * 0 + 1), stripe)
        return b
    return f
def leather(color, shine='FFFFFF', gloss=0.35):
    def f(c): b = plain(c, color); n = c.n; h = clip(n[..., 1] * 0.55 - n[..., 2] * 0.55 + 0.25 * n[..., 0]) ** 5 * gloss * (0.75 + 0.6 * noise3(c.x * 5, c.y * 5, c.z * 5)); return mix(b, clip(h), shine)
    return f

# ---- 프린트 ----
def print_star(c, b): x, y = c.x + 0.42, c.y - 0.18; d = d_poly(x, y, star(0, 0, 0.17)); b = mix(b, front(c, cover(d)), 'F2F2F4'); lines = np.minimum.reduce([d_line(x, y, [(0, 0), p]) for p in star(0, 0, 0.155)[::2]]); return mix(b, front(c, cover(lines - 0.006) * (d < 0)), '26262B')
def print_brush(c, b):
    d = text(c.x, c.y, 'FROST', 0, 0.10, 0.31, 0.062, 0.12, 0.05, 0.08, 0.004)
    b = mix(b, front(c, cover(d)), '1D1D21'); return mix(b, front(c, cover(text(c.x, c.y, 'NIGHT ISLE', 0, -0.20, 0.095, 0.017, 0.34))), '1D1D21')
def print_thorns(color, y0=0.12, size=0.36):  # 좌우 대칭의 가시 덩굴 로고
    def f(c, b):
        k_ = 0.80; c = types.SimpleNamespace(**{**vars(c), 'x': c.x / k_, 'y': y0 + (c.y - y0) / k_}); x, y = np.abs(c.x), c.y - y0; d = text(c.x, c.y, 'FROST', 0, y0, size, 0.042, 0.10, 0.03, 0, 0.003)
        for pts in ([(0.0, 0.2), (0.0, 0.52)], [(0.0, -0.18), (0.0, -0.58)], [(0.2, 0.18), (0.26, 0.42)], [(0.42, 0.16), (0.56, 0.38)], [(0.2, -0.18), (0.24, -0.42)], [(0.44, -0.18), (0.58, -0.34)], [(0.66, 0.12), (0.92, 0.30)], [(0.66, -0.10), (0.95, -0.2)], [(0.66, 0.02), (1.0, 0.04)], [(0.1, -0.2), (0.13, -0.34)], [(0.32, 0.18), (0.36, 0.3)]): d = np.minimum(d, d_line(x, y, bezier([pts[0], ((pts[0][0] + pts[1][0]) / 2 + 0.03, (pts[0][1] + pts[1][1]) / 2), pts[1]], 8), 0.024) - 0.024)
        return mix(b, front(c, cover(d)), color)
    return f
def print_flames(c, b, hem=-1.22):  # 밑단에서 타오르는 불꽃
    a = np.arctan2(c.x, -c.z) / np.pi; w = a * 9 + 0.35 * np.sin(c.y * 5 + a * 11); k = np.floor(w); f = w - k - 0.5; rnd = 0.5 + 0.5 * np.sin(k * 2.7 + 0.6) ; h = 0.42 + 0.62 * rnd; t = clip((c.y - hem) / h); half = 0.52 * (1 - t) ** 0.65 * (0.8 + 0.35 * np.sin(t * 7 + k)); sway = 0.20 * np.sin(t * 5.2 + k * 1.7) * t
    d = (np.abs(f - sway) - half) * 0.4; on = cover(d, 0.02) * (t < 1); b = mix(b, on, 'EDEDF0'); inner = (np.abs(f - sway) - (half - 0.13)) * 0.4 + 0.12 * clip((t - 0.62) * 5); b = mix(b, cover(inner, 0.02) * (t < 0.7) * smooth(0.12, 0.2, t), 'B9BBC2')
    drop = d_poly(f, t, [(-0.10, 0.80), (0.0, 1.0), (0.09, 0.80), (0.0, 0.72)]); return b
def print_varsity(c, b):
    x, y = -(c.x + 0.42), c.y - 0.14; blocks = [(-0.13, -0.20, -0.03, 0.20), (-0.18, 0.13, 0.19, 0.20), (-0.18, -0.20, 0.03, -0.14), (-0.13, -0.03, 0.11, 0.04), (0.13, 0.07, 0.19, 0.20), (0.07, -0.07, 0.12, 0.08)]
    d = np.minimum.reduce([np.maximum(np.maximum(x0 - x, x - x1), np.maximum(y0 - y, y - y1)) for x0, y0, x1, y1 in blocks]); b = mix(b, front(c, cover(d - 0.055)), '17171B'); b = mix(b, front(c, cover(d - 0.032)), 'EDE7DC'); return mix(b, front(c, cover(d)), '17171B')
def rose_art(c, b, cx, cy, r, main, dark, light):  # 선으로 그린 장미
    x, y = c.x - cx, c.y - cy; q = np.hypot(x, y) / r; a = np.arctan2(y, x)
    for s in (-1, 1): b = mix(b, front(c, cover((np.hypot((x - s * r * 1.05) * 0.62 + (y + r * 0.62) * s * 0.35, (y + r * 0.62) * 1.25) - r * 0.42), 0.012)), dark)
    edge = 1 + 0.09 * np.cos(5 * a + 0.6); on = front(c, cover((q - edge) * r)); b = mix(b, on, main); shade_ = clip(0.5 + 0.5 * np.sin(q * 15 - a * 2 + 0.8 * np.sin(3 * a))) ; b = mix(b, on * 0.55 * smooth(0.55, 0.95, shade_), light); b = mix(b, on * cover(np.abs(np.sin(q * 7.5 - a + 0.4 * np.sin(5 * a))) * 0.05 - 0.007, 0.01), dark); return mix(b, front(c, cover(np.abs(q - edge) * r - 0.008)), dark)
def print_roses(word, many):
    def f(c, b):
        P, D, L = 'E58AAE', '5E2C41', 'F7BBD0'
        d = text(c.x, c.y, word, 0, 0.20, 0.30, 0.052, 0.12, 0.10, 0, 0.0025); b = mix(b, front(c, cover(d)), P)
        for s in (-1, 1): b = mix(b, front(c, cover(d_line(c.x, c.y, bezier([(0, -0.70), (s * 0.45, -0.66), (s * 0.70, -0.25), (s * 0.80, 0.05)]), 0.012) - 0.022)), 'B9688A')
        for cx, cy, r in ((((0.0, -0.20, 0.23), (0.40, -0.34, 0.19), (-0.40, -0.32, 0.20), (0.04, -0.62, 0.17)) if many else ((0.08, -0.26, 0.29), (-0.38, -0.50, 0.17)))): b = rose_art(c, b, cx, cy, r, P, D, L)
        return b
    return f
def print_heart(c, b):  # 날개 달린 하트
    c = types.SimpleNamespace(**{**vars(c), 'x': c.x / 1.3, 'y': (c.y + 0.12) / 1.3}); x, y = np.abs(c.x), c.y; K = '1C1A20'; d = d_poly(c.x, y, heart(0, 0.02, 0.24))
    for k in range(4): d = np.minimum(d, d_line(x, y, bezier([(0.14, 0.02 - 0.05 * k), (0.34, 0.30 - 0.13 * k), (0.62 - 0.08 * k, 0.30 - 0.15 * k)]), 0.035) - 0.040)
    b = mix(b, front(c, cover(d)), K); b = mix(b, front(c, cover(d_poly(c.x, y, heart(0, 0.03, 0.15)))), 'F49DBE'); b = mix(b, front(c, cover(d_poly(c.x, y, star(0, 0.03, 0.10, 0.25, 4)))), 'FFF3F8')
    return mix(b, front(c, cover(d_line(c.x, y, [(0, -0.24), (0, -0.48)], 0.02) - 0.022)), K)
def print_cross(c, b):  # 가슴의 작은 문양
    x, y = np.abs(c.x), c.y - 0.05; d = np.minimum(d_line(x, y, [(0, 0.26), (0, -0.34)], 0.022) - 0.026, d_line(x, y, bezier([(0, 0.06), (0.16, 0.16), (0.34, 0.06)]), 0.02) - 0.022); d = np.minimum(d, d_line(x, y, bezier([(0, -0.04), (0.12, -0.02), (0.20, -0.14)]), 0.018) - 0.018); d = np.minimum(d, d_poly(c.x, y, star(0, 0.06, 0.09, 0.35, 4))); return mix(b, front(c, cover(d)), 'E88FB1')

# ---- 장식: 입체 모델 대신 텍스처에 그림 (사슬, 꽃, 리본, 버클, 끈). X, Y 는 게임에서 보이는 크기(스터드) ----
CX, CY = 0.53, 0.94  # 몸통의 좌우와 위아래가 게임에서 줄어드는 정도 (GameConfig.Body)
def shrink(art, k=0.64, y0=0.0):  # 좁은 몸통에서 글자와 그림이 홀쭉해지지 않게, 비율을 지켜 줄여서 그림
    def f(c, b): return art(types.SimpleNamespace(**{**vars(c), 'x': c.x * CX / CY / k, 'y': y0 + (c.y - y0) / k}), b)
    return f
def path_dist(X, Y, pts):  # 길까지의 거리(한쪽은 음수)와 길을 따라간 길이
    best, along, start = np.full(X.shape, 9.0), np.zeros(X.shape), 0.0
    for (ax, ay), (bx, by) in zip(pts, pts[1:]):
        dx, dy = bx - ax, by - ay; L = np.hypot(dx, dy) + 1e-9; t = clip(((X - ax) * dx + (Y - ay) * dy) / L ** 2); d = np.hypot(X - ax - dx * t, Y - ay - dy * t); side = np.sign((X - ax) * dy - (Y - ay) * dx); on = d < np.abs(best); best = np.where(on, d * np.where(side == 0, 1, side), best); along = np.where(on, start + L * t, along); start += L
    return best, along
def shadow(b, d, dark=0.45): return b * (1 - dark * cover(d, 0.05))[..., None]
def metal(b, d, h, soft=0.008):  # 어두운 테두리와 밝은 윤이 있는 쇠. h: 밝기 0~1
    b = mix(b, cover(d - 0.010, soft), '1A1B20'); h = clip(h)[..., None]; return mix(b, cover(d, soft), rgb('7F8590') * (1 - h) + rgb('F6F8FB') * h)
def rose(b, X, Y, cx, cy, r, on=1.0, main='E8799F', leaf=True):  # 겹겹의 꽃잎과 잎
    x, y = X - cx, Y - cy; far = lambda d: np.where(on, d, 9); b = shadow(b, far(np.hypot(x + 0.02, y + 0.04) - r * 1.0), 0.5)
    for t in ((-0.5, -2.5, 1.35) if leaf else ()):  # 잎
        u, v = x * np.cos(t) + y * np.sin(t), -x * np.sin(t) + y * np.cos(t); d = np.hypot((u - r * 1.02) / 1.0, v * 1.9 / (1.15 - clip(u / r / 1.9) * 0.6)) - r * 0.55; b = mix(b, cover(far(d - 0.008), 0.01), '22301F'); b = mix(b, cover(far(d), 0.01), '6F9660'); b = mix(b, cover(far(np.maximum(np.abs(v) - 0.006, d)), 0.008), '3E5B36')
    M = rgb(main)
    for k, (R, n, w, turn) in enumerate(((0.62, 5, 0.50, 0.3), (0.42, 5, 0.40, 0.95), (0.24, 4, 0.30, 0.2), (0.09, 3, 0.20, 0.8))):  # 바깥 꽃잎부터 안쪽으로
        for j in range(n):
            t = turn + 2 * np.pi * j / n; px, py = x - r * R * np.cos(t), y - r * R * np.sin(t); q = np.hypot(px, py) / (r * w); out = (px * np.cos(t) + py * np.sin(t)) / (r * w)
            b = mix(b, cover(far((q - 1) * r * w - 0.007), 0.008), M * 0.42); b = mix(b, cover(far((q - 1) * r * w), 0.008), np.minimum(1, M * (0.70 + 0.14 * k * 0.5 + 0.40 * clip(out * 0.6 + 0.4))[..., None] + 0.10 * clip(out)[..., None]))
    return b
def ribbon_bow(b, X, Y, cx, cy, k, color='F3A3C0', on=1.0):  # 묶은 리본
    x, y = np.abs(X - cx) / k, (Y - cy) / k; C = rgb(color); far = lambda d: np.where(on, d * k, 9)
    tail = d_poly(x, y, [(0.02, 0.0), (0.12, 0.02), (0.34, -0.66), (0.22, -0.60), (0.14, -0.70)]); loop = d_poly(x, y, bezier([(0.04, 0.03), (0.22, 0.34), (0.52, 0.34), (0.50, 0.02)], 12) + bezier([(0.50, 0.02), (0.50, -0.24), (0.24, -0.16), (0.04, -0.05)], 12)); knot = np.maximum(x - 0.075, np.abs(y) - 0.095) - 0.02
    b = shadow(b, far(np.minimum(np.minimum(tail, loop), knot) - 0.02))
    for d, h in ((tail, 0.86 + 0.18 * np.sin(x * 40)), (loop, 0.88 + 0.30 * smooth(0.05, 0.4, x) - 0.35 * np.exp(-((y - 0.06 * np.sin(x * 9)) / 0.035) ** 2) * (x < 0.36)), (knot, 1.05 - 0.2 * np.abs(y) * 8)): b = mix(b, cover(far(d - 0.022)), C * 0.45); b = mix(b, cover(far(d)), np.minimum(1, C * h[..., None]))
    return b
def with_cords(torso, color, at=0.19, low=0.08):  # 후드의 끈
    def f(c):
        b = torso(c); X, Y = np.abs(c.x) * CX, c.y * CY; d = np.where(c.z < 0, d_line(X, Y, [(at * CX, 0.72), (at * CX + 0.012, 0.40), (at * CX, low)]), 9); b = shadow(b, d - 0.03, 0.4); b = mix(b, cover(d - 0.026), rgb(color) * 0.55); b = mix(b, cover(d - 0.018), rgb(color) * (0.95 + 0.12 * np.sin(Y * 150))[..., None])
        return metal(b, np.where(c.z < 0, np.maximum(np.abs(X - at * CX) - 0.020, np.abs(Y - low + 0.03) - 0.045), 9), 0.8 - np.abs(X - at * CX) * 14)
    return f
def with_buttons(torso, color, ys=(0.42, 0.12, -0.18, -0.48, -0.78, -1.06)):
    def f(c):
        b = torso(c); X = c.x * CX
        for y0 in ys: Y = (c.y - y0) * CY; q = np.hypot(X, Y); d = np.where(c.z < 0, q - 0.036, 9); b = shadow(b, d - 0.012); b = mix(b, cover(d), rgb(color) * (0.86 + 0.24 * clip(Y / 0.05 + 0.5))[..., None]); b = mix(b, cover(np.where(c.z < 0, np.minimum(np.hypot(np.abs(X) - 0.011, Y), 9) - 0.005, 9)), '1D1D21')
        return b
    return f
def with_tie(torso, color):
    def f(c):
        b = torso(c); X, Y = np.abs(c.x) * CX, c.y * CY; far = lambda d: np.where(c.z < 0, d, 9); C = rgb(color); blade = d_poly(X, Y, [(0.0, 0.52), (0.045, 0.52), (0.095, -0.66), (0.035, -0.80), (0.0, -0.82)]); knot = d_poly(X, Y, [(0.0, 0.68), (0.075, 0.67), (0.050, 0.50), (0.0, 0.49)]) - 0.01
        b = shadow(b, far(np.minimum(blade, knot) - 0.02)); b = mix(b, cover(far(blade)), np.minimum(1, C * (1.0 + 0.55 * np.exp(-((c.x * CX - 0.025) / 0.02) ** 2) + 0.12 * (np.sin((c.x * CX + Y) * 90) > 0.6))[..., None])); b = mix(b, cover(far(knot - 0.008)), C * 0.5); return mix(b, cover(far(knot)), np.minimum(1, C * (1.25 + 0.8 * np.exp(-((c.x * CX) / 0.02) ** 2))[..., None]))
    return f
def belt(color, buckle=True):  # 징을 박은 허리띠와 가운데의 버클
    def f(c):
        b = plain(c, color) * (0.92 + 0.35 * np.exp(-((c.y - 0.14) / 0.03) ** 2))[..., None]; Y = c.y - 0.1; X = (0.5 - c.U) * 3.7; b = seam(b, np.abs(Y) - 0.082, 0.008, 0.5); u = ((c.U * 30) % 1 - 0.5) * 3.7 / 30; d = np.where(np.abs(X) < 0.22, 9, np.hypot(u, Y) - 0.030); b = metal(b, d, 0.65 + (Y - u) * 9)
        if buckle: frame = np.maximum(np.abs(X) - 0.115, np.abs(Y) - 0.080); b = metal(b, np.abs(frame + 0.012) - 0.012, 0.7 + (Y - X * 0.5) * 3); b = metal(b, np.maximum(np.abs(X + 0.03) - 0.07, np.abs(Y) - 0.010), 0.8 + Y * 0)
        return b
    return f
def choker(c):  # 목에 두른 띠: 징과 가운데의 고리
    b = plain(c, '1F1E22') * (0.95 + 0.35 * np.exp(-((c.V - 0.8) / 0.12) ** 2))[..., None]; X, Y = (0.5 - c.U) * 2.5, (c.V - 0.5) * 0.18; u = ((c.U * 22) % 1 - 0.5) * 2.5 / 22; b = metal(b, np.where(np.abs(X) < 0.10, 9, np.hypot(u, Y) - 0.026), 0.65 + (Y - u) * 10); return metal(b, np.abs(np.hypot(X, Y) - 0.052) - 0.012, 0.7 + Y * 6)
def skirt_roses(base):  # 치마 앞의 장미 (사슬과 곰 인형 키링은 입체라서 style_shapes.py 에 있음)
    def f(c):
        b = base(c); X, Y = (0.5 - c.U) * 4.4, c.y * 0.8; on = (c.V < 0.72) & (np.abs(X) < 1.2)
        b = rose(b, X, Y, 0.36, -0.10, 0.115, on, 'F08FB0', False); b = rose(b, X, Y, 0.52, -0.27, 0.17, on)
        return b
    return f
def tier_roses(base):  # 층이 진 치마: 층마다 같은 텍스처를 쓰므로, 한 층 안에 다 들어가는 작은 장미를 옆으로 늘어놓음
    def f(c):
        b = base(c); X, Y = (0.5 - c.U) * 4.4, (0.40 - c.V) * 0.51; on = c.V < 0.72
        for x0 in (-0.75, 0.0, 0.75): b = rose(b, X, Y, x0, 0.0, 0.095, on & (np.abs(X - x0) < 0.3))
        return b
    return f
def leg_deco(base, strapped=False):  # 바지 옆에 늘어뜨린 끈 (양쪽 다리에 똑같이)
    def f(c):
        b = base(c); X, Y = np.arctan2(c.z, c.x) * 0.37, -c.s; on = np.abs(X) < 0.9
        if strapped:
            d = np.where(on, np.maximum(np.abs(X + 0.05 * np.sin(Y * 5)) - 0.034, np.abs(Y + 1.42) - 0.36), 9); b = shadow(b, d - 0.02); b = mix(b, cover(d - 0.006), '101013'); b = mix(b, cover(d), '2E2E34'); b = metal(b, np.where(on, np.maximum(np.abs(X) - 0.05, np.abs(Y + 1.10) - 0.045), 9), 0.7 + X * 5)
        return b
    return f
def with_laces(shoe, color, rows, y0, dy, z0, dz):  # 발등을 가로지르는 신발 끈
    def f(c):
        b = shoe(c)
        for i in range(rows): d = np.where((c.y > y0 - 0.12) & (c.z < 0.1), np.maximum(np.abs(c.z - z0 - dz * i - 0.35 * np.abs(c.x) ** 2) - 0.026, np.abs(c.x) - 0.20), 9); b = shadow(b, d - 0.012, 0.5); b = mix(b, cover(d, 0.012), color)
        return b
    return f
def shaft_deco(shaft, lace=None, straps=None):  # 부츠의 목: 엇갈린 끈과 버클을 단 띠
    def f(c):
        b = shaft(c); X, Z = c.x * 0.55, c.z * 0.55
        if lace:
            for i in range(5):
                for s in (-1, 1): d = np.where(c.z < 0, d_line(X, c.y, [(-0.11 * s, -0.54 + 0.12 * i), (0.11 * s, -0.44 + 0.12 * i)]) - 0.017, 9); b = shadow(b, d - 0.01, 0.4); b = mix(b, cover(d, 0.01), rgb(lace) * (0.94 if s < 0 else 1.0))
        if straps:
            for y0 in (-0.42, -0.18, 0.04):
                d = np.abs(c.y - y0 - 0.04 * c.z) - 0.050; b = shadow(b, d - 0.02); b = mix(b, cover(d - 0.006), rgb(straps) * 0.5); b = mix(b, cover(d), np.minimum(1, rgb(straps) * (0.95 + 0.3 * np.exp(-((c.y - y0 - 0.02) / 0.014) ** 2))[..., None])); x = np.where(c.x > 0, Z + 0.07, 9); b = metal(b, np.abs(np.maximum(np.abs(x) - 0.066, np.abs(c.y - y0) - 0.058)) - 0.011, 0.7 + (c.y - y0) * 5); b = metal(b, np.maximum(np.abs(x - 0.02) - 0.05, np.abs(c.y - y0) - 0.008), 0.85 + x * 0)
        return b
    return f
def janes(shoe, color):  # 발등의 두 줄 끈과 버클
    def f(c):
        b = shoe(c)
        for z0 in (-0.36, -0.10): d = np.where(c.y > 0.13, np.abs(c.z - z0) - 0.055, 9); b = shadow(b, d - 0.015); b = mix(b, cover(d - 0.008), '0C0C0E'); b = mix(b, cover(d), rgb(color) * (1.0 + 0.8 * np.exp(-((c.z - z0 + 0.02) / 0.015) ** 2))[..., None]); b = metal(b, np.where(c.x > 0.2, np.abs(np.maximum(np.abs(c.z - z0) - 0.07, np.abs(c.y - 0.21) - 0.045)) - 0.013, 9), 0.75 + (c.y - 0.2) * 4)
        return b
    return f
def bag_heart(bag, color):  # 작은 가방 앞의 하트
    def f(c):
        b = bag(c); X, Y = (c.x + 1.0) * CX * 1.12, (c.y + 1.16) * CY; d = np.where(c.z < -1.05, d_poly(X, Y, heart(0, -0.075, 0.125)), 9); b = shadow(b, d - 0.012); b = mix(b, cover(d - 0.010), rgb(color) * 0.45)
        return mix(b, cover(d), np.minimum(1, rgb(color) * (0.92 + 0.3 * np.exp(-(((X + 0.05) / 0.035) ** 2 + ((Y + 0.03) / 0.03) ** 2)))[..., None]))
    return f

# ---- 부위마다의 칠 ----
def hoodie(color, art=None, dark=None, peek='EDEDF0', cord=None, low=0.08):  # low: 끈의 끝 높이. 가슴에 글자가 있으면 가리지 않게 짧게
    def torso(c):
        b = plain(c, color) * grain(c, 0.045, 36); hem = -1.16; b = ribbing(b, c, (c.y < hem + 0.19) * 1.0); b = seam(b, c.y - (hem + 0.2), 0.016)
        P = np.minimum(np.minimum(c.y - hem - 0.24, hem + 0.86 - c.y), 0.62 - 0.5 * clip((c.y - hem - 0.5) / 0.36) - np.abs(c.x)); b = np.where((c.z < 0)[..., None], seam(b, P, 0.012, 0.5), b); b = np.where(((c.z < 0) & (P > 0))[..., None], stitch(c, P - 0.035, c.x + c.y, dark or color, b), b); b = seam(b, np.abs(np.abs(c.x) - 1.02) + (c.y < 0.2) * 9, 0.014, 0.4)
        return shrink(art)(c, b) if art else b
    def hood(c): b = plain(c, color) * grain(c, 0.045, 36); inside = smooth(0.12, 0.4, np.abs(c.V - 0.5) ) ; b = b * (1 - 0.28 * inside)[..., None]; b = seam(b, c.V - 0.30, 0.02, 0.4); return seam(b, (c.U - 0.0) * 4, 0.02, 0.4)
    return {'torso': with_cords(torso, cord or 'E9E6E0', low=low), 'hood': hood, 'arm': sleeve(color), 'inner': lambda c: plain(c, peek) * grain(c, 0.03)}
def sleeve(color, cuff=1.31, line=None, art=None):
    def f(c):
        b = plain(c, color) * grain(c, 0.045, 36)
        if cuff: b = b * (1 + 0.10 * (c.s > cuff) * np.cos(2 * np.pi * c.U * 26))[..., None]; b = seam(b, c.s - cuff, 0.016)
        b = seam(b, np.minimum(c.U, 1 - c.U) * 4, 0.012, 0.35); return art(c, b) if art else b
    return f
def stripes(a, b_, width, phase=0.0, fuzzy=0.0):  # 가로줄 니트. 소매는 팔을 내린 높이에 맞춤
    def f(c): y = (0.957 - c.s if c.s is not None and c.limb else c.y) + phase; y = y + fuzzy * noise3(c.x * 9, y * 9, c.z * 9); q = np.abs(((y / width) % 2) - 1) - 0.5; b = mix(plain(c, a), cover(q * width, 0.012), b_); return knit_tex(c, b) * grain(c, 0.10 if fuzzy else 0.03, 26)
    return f
def striped(a, b_, width, trim, hem, phase=0.0, fuzzy=0.0):
    s = stripes(a, b_, width, phase, fuzzy); rib = lambda c, b, on: ribbing(mix(b, on, trim), c, on, 64)
    return {'torso': lambda c: rib(c, s(c), (c.y < hem + 0.19) * 1.0), 'arm': lambda c: rib(c, s(c), (c.s > 1.30) * 1.0), 'hood': lambda c: ribbing(plain(c, trim), c, 1.0, 40)}
def jersey(color, art=None, hem=-1.22, wash=0.0, ring=None):  # 티셔츠
    def torso(c):
        b = plain(c, color) * grain(c, 0.03, 40)
        if wash: b = b * (1 + wash * (noise3(c.x * 2.5, c.y * 2.5, c.z * 2.5) + 0.5 * noise3(c.x * 7, c.y * 7, c.z * 7)))[..., None]
        b = seam(b, c.y - hem - 0.07, 0.008, 0.3); return (art if art is print_flames else shrink(art, 0.74))(c, b) if art else b
    def arm(c): b = plain(c, color) * grain(c, 0.03, 40); b = b * (1 + wash * noise3(c.x * 3, c.y * 3, c.z * 3))[..., None]; return seam(b, c.s - 0.74, 0.008, 0.3)
    return {'torso': torso, 'arm': arm, 'hood': lambda c: ribbing(plain(c, ring or color), c, 1.0, 40)}
def shirt(color, thread, button, pocket=True):
    def torso(c):
        b = plain(c, color) * grain(c, 0.03, 44); f = c.z < 0; b = np.where(f[..., None], seam(b, np.abs(c.x) - 0.10, 0.010, 0.45), b); b = np.where(f[..., None], stitch(c, np.abs(c.x) - 0.082, c.y, thread, b), b); b = seam(b, c.y - 0.62 + 0.1 * (c.z > 0), 0.010, 0.35)
        if pocket: P = np.minimum(0.24 - np.abs(c.x - 0.55), 0.26 - np.abs(c.y - 0.16)); b = np.where(f[..., None], seam(b, P, 0.010, 0.5), b); b = np.where((f & (P > -0.02))[..., None], stitch(c, P - 0.03, c.x + c.y, thread, b), b); b = np.where((f & (P > 0))[..., None], seam(b, c.y - 0.34, 0.008, 0.35), b)
        return b
    collar = lambda c: stitch(c, c.V - 0.94, c.U * 5, thread, seam(plain(c, color) * grain(c, 0.03, 44), c.V - 0.40, 0.02, 0.25))
    return {'torso': with_buttons(torso, button), 'hood': collar, 'arm': sleeve(color, None), 'extra': lambda c: seam(plain(c, color) * grain(c, 0.03, 44), c.V - 0.5, 0.02, 0.3)}
def pocket(color, thread):
    def f(c): b = plain(c, color) * grain(c, 0.05, 40); e = 0.93 - c.V; a = c.U * 6; k = np.abs(c.V - 0.62); b = stitch(c, k - 0.02, a, thread, seam(b, c.V - 0.46, 0.05, 0.6), 14); Z, Y = (c.z - 0.02) * 0.55, c.y + 0.16; d = np.where(c.V > 0.45, np.abs(Z) - 0.034, 9); b = shadow(b, d - 0.01, 0.4); b = mix(b, cover(d), rgb(color) * 0.72); return metal(b, np.where(c.V > 0.45, np.maximum(np.abs(Z) - 0.05, np.abs(Y - 0.02) - 0.06), 9), 0.35 + Y * 2)
    return f
def waist(color, thread):
    def f(c): b = plain(c, color) * grain(c, 0.05, 40); b = seam(b, c.y - 0.075, 0.014, 0.5); b = stitch(c, c.y - 0.05, c.U * 5, thread, b); fly = (c.z < 0) & (c.y < 0.07); b = np.where(fly[..., None], seam(b, c.x, 0.014, 0.5), b); loop = np.abs(((c.U * 8) % 1) - 0.5) - 0.06; return mix(b, cover(loop * 0.6) * (c.y > 0.06), rgb(color) * 1.25)
    return f
def bottoms(leg, color, thread): return {'leg': leg, 'waist': waist(color, thread), 'pocket': pocket(color, thread)}
def sneaker(main, toe, stripe, lace='F4F4F6'):
    def f(c):
        b = leather(main, gloss=0.15)(c); t = c.V; fr = -c.z
        cap_ = np.minimum(fr - 0.45, 0.40 - t + 0.10 * np.cos(c.x * 5)); b = mix(b, cover(-cap_, 0.02), toe); b = seam(b, cap_, 0.02, 0.6); b = mix(b, cover(np.abs(np.abs((c.z + 0.02) * 1.0 + (c.y - 0.2) * 0.9) - 0.09) - 0.032) * (np.abs(c.x) > 0.28), stripe); b = mix(b, cover(0.90 - t, 0.02), toe); b = seam(b, t - 0.90, 0.03, 0.5); b = mix(b, cover(np.abs(c.x) - 0.19, 0.02) * (fr > 0.0) * (fr < 0.60) * (t > 0.45) * (c.y > 0.12), main); return stitch(c, np.abs(c.x) - 0.225, c.y + c.z, stripe, b)
    def rim(c): b = plain(c, 'DCD9D2'); b = b * (1 - 0.16 * (np.cos(2 * np.pi * c.U * 40) < -0.3) * (c.V < 0.45))[..., None]; b = seam(b, c.V - 0.62, 0.05, 0.35); return mix(b, cover(np.abs(c.V - 0.80) - 0.04, 0.02), stripe if stripe != 'F4F4F6' else '1D1D21') * (0.86 + 0.14 * smooth(0.1, 0.5, c.V))[..., None]
    return {'shoe': with_laces(f, lace, 4, 0.17, 0.065, -0.66, 0.10), 'extra2': rim}
def boot(main, sole, thread, shine='FFFFFF', lace='F4F4F6', straps=None, jane=False):
    hide = leather(main, shine, 0.55)
    def f(c): b = hide(c); fr = -c.z; b = seam(b, fr - 0.36, 0.02, 0.6); b = stitch(c, fr - 0.33, c.x, thread, b); return stitch(c, c.V - 0.10, c.U * 5, thread, b)
    def shaft(c): b = hide(c); b = seam(b, np.abs(c.U - 0.5) * 4 - 0.27, 0.02, 0.6); b = stitch(c, np.abs(c.U - 0.5) * 4 - 0.32, c.y, thread, b); return seam(b, c.y - 0.06, 0.015, 0.5)
    def rim(c): b = plain(c, sole); b = b * (0.75 + 0.35 * smooth(0.1, 0.6, c.V))[..., None]; b = b * (1 - 0.35 * (np.cos(2 * np.pi * c.U * 40) < -0.2) * (c.V < 0.42))[..., None]; return stitch(c, c.V - 0.80, c.U * 5, thread, b, 20)
    return {'shoe': janes(f, main) if jane else with_laces(f, lace, 3, 0.27, 0.06, -0.62, 0.10), 'shaft': shaft_deco(shaft, lace, straps), 'extra2': rim}
def pleats(color, art=None, count=24):
    def f(c):
        b = plain(c, color) * grain(c, 0.03, 40); b = art(c, b) if art else b; w = (c.U * count) % 1; b = b * (1 - 0.42 * np.exp(-((w - 0.90) / 0.07) ** 2) * (c.V < 0.72) + 0.12 * np.exp(-((w - 0.74) / 0.06) ** 2))[..., None]; return b * np.where(c.V < 0.72, 1, 0.45)[..., None] * (1 - 0.12 * np.exp(-((c.V - 0.69) / 0.01) ** 2))[..., None]
    return f
def plaid(main, line1, line2, base2):
    def f(c, b): u, v = c.U * 24 / 1.5, c.y * 4.2; k = lambda q, w: cover(np.abs((q % 1) - 0.5) - w, 0.05); b = mix(b, 0.5 * k(u, 0.20), base2); b = mix(b, 0.5 * k(v, 0.20), base2); b = mix(b, 0.85 * k(u + 0.5, 0.035), line1); b = mix(b, 0.85 * k(v + 0.5, 0.035), line1); b = mix(b, 0.7 * k(u, 0.03), line2); return mix(b, 0.7 * k(v, 0.03), line2)
    return f
def fishnet(base, net, size=11, holes=()):
    def f(c):
        b = plain(c, base) * grain(c, 0.02); a = np.round(2 * np.pi * 0.55 * size) ; p, q = c.U * a + c.s * size * 0.62, c.U * a - c.s * size * 0.62; k = np.minimum(np.abs((p % 1) - 0.5), np.abs((q % 1) - 0.5)); return mix(b, cover(k - 0.06, 0.06), net)
    return f
def sock(color, band=None, marks=None, top=0.42):
    def f(c): b = plain(c, color) * (1 + 0.05 * np.cos(2 * np.pi * c.U * 40))[..., None] * grain(c, 0.03, 40); b = mix(b, cover(np.abs(c.s - top) - 0.06, 0.012), band) if band else b; return marks(c, b) if marks else b
    return f
def torn(c, b):  # 올이 나간 스타킹: 안에 신은 회색 속스타킹이 보임
    for a0, s0, w, h in ((-1.5, 0.30, 0.16, 0.05), (-1.2, 0.62, 0.20, 0.06), (-1.9, 0.98, 0.17, 0.05), (-1.4, 1.30, 0.13, 0.04)): a = np.arctan2(c.z, c.x) - a0; d = np.hypot(a * 0.55 / w, (c.s - s0) / h) - 1 + 0.35 * noise3(c.x * 14, c.s * 14, c.z * 14); b = mix(b, cover(d * h, 0.012) * (0.55 + 0.45 * (np.sin(c.s * 150) > 0)), '8B8088')
    return b
def patches(c, b):  # 양말의 작은 반창고와 별
    a = np.arctan2(c.z, c.x) + np.pi / 2; x = a * 0.55
    for x0, s0 in ((0.12, 1.02), (-0.2, 1.36)): d = np.maximum(np.abs(x - x0) - 0.11, np.abs(c.s - s0) - 0.055); b = mix(b, cover(d), 'F6B3CB'); b = mix(b, cover(np.maximum(np.abs(x - x0) - 0.04, np.abs(c.s - s0) - 0.035)), 'FFF4F8')
    return mix(b, cover(d_poly(x + 0.14, c.s - 0.80, star(0, 0, 0.09))), '2A272D')
def wool(color, dark): return lambda c: mix(plain(c, color), 0.55 * clip(0.5 + 0.5 * np.cos(2 * np.pi * c.U * 26 + np.pi)) ** 2, dark) * grain(c, 0.14, 24)
def lace(color, hole):  # 레이스 자락: 비치는 구멍 대신 어두운 바탕에 밝은 무늬
    def f(c):
        t = np.where(c.V <= 0.5, c.V * 2, 2 - c.V * 2); u, v = c.U * 22, t * 9; b = plain(c, hole); r = np.hypot((u % 1) - 0.5, (v % 1) - 0.5); a = np.arctan2((v % 1) - 0.5, (u % 1) - 0.5); b = mix(b, cover(np.abs(r - 0.30 - 0.07 * np.cos(6 * a)) - 0.05, 0.05), color); b = mix(b, cover(r - 0.10, 0.05), color); b = mix(b, cover(np.abs(np.abs((u % 1) - 0.5) - 0.5) - 0.03, 0.04), color); return mix(b, cover(0.90 - t + 0.035 * np.abs(np.sin(c.U * np.pi * 44)), 0.012) + cover(t - 0.06, 0.012), color)
    return f
def bagcloth(color, thread, heart_=False): return lambda c: stitch(c, np.abs(c.V - 0.62) - 0.0, c.U * 6, thread, seam(leather(color, 'FFFFFF', 0.25)(c), c.V - 0.64, 0.03, 0.55), 12)
def cap(color, thread, art=None):
    def f(c): b = plain(c, color) * grain(c, 0.05, 40); w = np.abs(((c.U * 6) % 1) - 0.5) * 0.7; b = seam(b, 0.35 - w, 0.02, 0.5); b = stitch(c, 0.31 - w, c.V * 1.2, thread, b); return art(c, b) if art else b
    return f
def print_cap(c, b): return mix(b, front(c, cover(text(c.x, c.y, 'FROST', 0, 0.50, 0.17, 0.028, 0.10, 0.02, 0, 0.001))), 'F2F2F4')

# ==== 세트 ====
BLACK, INK, CREAM, WHITE, PINK, HOT, CHAR = '26262B', '1B1B1F', 'E9E3D8', 'F1F1F3', 'F3A3C0', 'E97FA6', '45434A'
ROLE = dict(Main=BLACK, Dark=INK, Accent=HOT, White=WHITE, Black='1D1D21', Metal='D3D7DE', MetalDark='6C717B', Sole='EFEDE8', Lace='F4F4F6', Trim='26262B', Glass='EE8FB2', Skin='EBC3A8', Pink=PINK, Red='B8324C', Green='6B8A5A', Leather='1F1E22')
SETS = {}
# slots: 칸 → 쓰는 모양들. top / low: 두 장에 칠할 무늬, roles: 작은 부품의 색
def style(id, slots, top, low, top_roles={}, low_roles={}): SETS[id] = dict(slots=slots, Top={'choker': choker, **top}, Low=low, TopRoles={**ROLE, **top_roles}, LowRoles={**ROLE, **low_roles})
def low(*parts):
    out = {'belt': belt('222126')}; [out.update(p) for p in parts]; return out
def deco(part, **kw): return {**part, 'leg': leg_deco(part['leg'], **kw)}
jane = boot('222126', '1B1A1E', '8A8890', jane=True)
PACK = {'bag': bagcloth('29292E', '55555D')}
BW, WB = sneaker('222226', 'DEDBD4', 'E8E8EA'), sneaker('DAD7D0', 'E2DFD8', '9C9A96')
cargo = lambda color, thread: bottoms(twill(color, thread), color, thread)

style('S01', dict(Top=['Hoodie'], Bottom=['Cargo'], Shoes=['Sneaker'], Bag=['Backpack']), hoodie(BLACK, print_star, cord='55555D'), low(deco(cargo('323237', '77777F'), strapped=True), BW, PACK), dict(Lace='3A3A40'), dict(Dark='1F1F23'))
def vneck(c):
    b = plain(c, CREAM); b = knit_tex(c, b); y = c.y; hem = -1.16
    for y0, w in ((-0.94, 0.03), (-1.03, 0.03), (-1.12, 0.03)): b = mix(b, cover(np.abs(y - y0) - w, 0.01), '1D1D21')
    v = (c.z < 0) * 1.0; d = np.abs(c.x) - (y - 0.30) * 0.85
    b = mix(b, v * cover(d - 0.17, 0.01), CREAM); b = mix(b, v * cover(np.abs(d - 0.12) - 0.022, 0.01), '1D1D21'); b = mix(b, v * cover(np.abs(d - 0.05) - 0.022, 0.01), '1D1D21'); b = mix(b, v * cover(d, 0.01), WHITE); b = seam(b, np.where(c.z < 0, d, 9), 0.014, 0.5); return shrink(print_varsity, 0.72)(c, b)
def varsity_arm(c): b = knit_tex(c, plain(c, CREAM)); return mix(mix(b, cover(np.abs(c.s - 1.36) - 0.028, 0.01), '1D1D21'), cover(np.abs(c.s - 1.45) - 0.028, 0.01), '1D1D21')
style('S02', dict(Top=['Knit'], Bottom=['Jeans'], Shoes=['Sneaker'], Bag=['Backpack']), {'torso': vneck, 'arm': varsity_arm, 'hood': lambda c: ribbing(plain(c, WHITE), c, 1.0, 40)}, low({'leg': denim('7489A2', 'AEBFD0', True, 'E4DCC6'), 'waist': waist('7489A2', 'E4DCC6')}, WB, PACK), {}, dict(Dark='1F1F23', Lace='FFFFFF'))
style('S03', dict(Top=['Shirt'], Bottom=['Cargo', 'LegChain'], Shoes=['Sneaker'], Neck=['Necklace']), shirt('242428', '3C3C43', '8A8A94'), low(cargo('28282C', '3C3C43'), BW), dict(Trim='6C6C74'), dict(Dark='1D1D21'))
style('S04', dict(Top=['HoodieFull'], Bottom=['Track'], Shoes=['Sneaker'], Neck=['Headphones'], Bag=['Backpack']), hoodie('E6E0D6', print_brush, 'C9C1B4', cord='C4BCAF', low=0.40), low({'leg': twill('242428', None, 'F1F1F3'), 'waist': waist('242428', '3C3C43')}, BW, PACK), dict(Lace='D6CFC3'), dict(Main='2A2A2F', Accent='B9BDC6', Dark='1F1F23'))
def workwear(c):
    b = plain(c, '61644C') * grain(c, 0.06, 40); f = c.z < 0; P = np.minimum(0.21 - np.abs(np.abs(c.x) - 0.72), np.minimum(0.44 - c.y, c.y - 0.02)); F = np.minimum(0.235 - np.abs(np.abs(c.x) - 0.72), np.minimum(0.46 - c.y, c.y - 0.30))
    b = np.where(f[..., None], seam(seam(b, P, 0.012, 0.5), F, 0.012, 0.5), b); b = np.where((f & (P > -0.02))[..., None], stitch(c, P - 0.03, c.x + c.y, '8F9275', b), b); b = seam(b, c.y - 0.56, 0.012, 0.4); b = stitch(c, c.y - 0.53, c.U * 5, '8F9275', b); W = np.minimum(c.U - 0.05, 0.95 - c.U) * 4.6; b = stitch(c, W - 0.16, c.y, '8F9275', seam(b, W - 0.18, 0.010, 0.4))
    for y0 in (-1.1, -0.8, -0.5, -0.2, 0.1, 0.4): b = mix(b, cover(np.hypot(W - 0.08, c.y - y0) - 0.030), '3C3E30')
    return b
style('S05', dict(Top=['Workwear'], Bottom=['Cargo'], Shoes=['Sneaker'], Neck=['Necklace'], Bag=['Backpack']), {'torso': workwear, 'inner': lambda c: plain(c, '222226') * grain(c, 0.03), 'arm': sleeve('61644C', 1.40), 'hood': lambda c: stitch(c, c.V - 0.93, c.U * 5, '8F9275', plain(c, '585B45') * grain(c, 0.05))}, low(cargo('D3C8B8', 'A99C89'), BW, PACK), {}, dict(Dark='1F1F23', MetalDark='8D8371'))
flame = jersey('242428', print_flames); flame['extra'] = lambda c: ribbing(plain(c, WHITE) * grain(c, 0.03), c, (c.V < 0.12) * 1.0, 26)
style('S06', dict(Top=['TeeLayer'], Bottom=['Cargo', 'LegChain'], Shoes=['Sneaker'], Neck=['Necklace']), {**flame, 'hood': lambda c: ribbing(plain(c, WHITE), c, 1.0, 40)}, low(cargo('26262A', 'C9C9CF'), BW), {}, dict(Dark='1D1D21'))
def halfzip(c):
    b = plain(c, '85858A') * grain(c, 0.07, 30); b = ribbing(b, c, (c.y < -0.97) * 1.0); b = seam(b, c.y + 0.96, 0.016); f = (c.z < 0) & (c.y > 0.16); b = np.where(f[..., None], mix(b, cover(np.abs(c.x) - 0.022), '2A2A2F'), b); b = np.where(f[..., None], seam(b, np.abs(c.x) - 0.07, 0.010, 0.45), b)
    b = metal(b, np.where(c.z < 0, np.maximum(np.abs(c.x * CX) - 0.024, np.abs(c.y - 0.13) - 0.06), 9), 0.8 - np.abs(c.x) * 9)  # 지퍼 손잡이
    x, y = c.x + 0.36, c.y - 0.10; d = np.hypot(x / 0.13, y / 0.055) - 1; b = mix(b, front(c, cover(np.abs(d) * 0.055 - 0.008)), '2A2A2F'); return mix(b, front(c, cover(np.hypot(x, y) - 0.026)), '2A2A2F')
style('S07', dict(Top=['HalfZip'], Bottom=['Cargo'], Shoes=['Sneaker'], Bag=['Backpack']), {'torso': halfzip, 'arm': sleeve('85858A'), 'hood': lambda c: seam(plain(c, '7C7C81') * grain(c, 0.06, 30), c.V - 0.40, 0.02, 0.3)}, low(cargo('252529', '45454C'), BW, PACK), {}, dict(Dark='1F1F23'))
white_shirt = shirt('F0F0F2', 'C3C5CC', 'FFFFFF'); white_shirt['torso'] = with_tie(white_shirt['torso'], '232329')
style('S08', dict(Top=['Shirt'], Bottom=['Slacks'], Shoes=['Sneaker'], Bag=['Backpack']), white_shirt, low({'leg': twill('242428'), 'waist': waist('242428', '3C3C43')}, BW, PACK), dict(Accent='1F1F24', Trim='FFFFFF'), dict(Dark='1F1F23'))
style('S09', dict(Top=['Knit'], Bottom=['Jeans'], Shoes=['Sneaker'], Neck=['Necklace'], Bag=['Backpack']), striped('2C2B2E', 'CFC6B8', 0.27, '2C2B2E', -1.16, 0.05), low({'leg': denim('8DA3BA', 'C4D4E2', True, 'F0EADB'), 'waist': waist('8DA3BA', 'F0EADB')}, BW, PACK), {}, dict(Dark='1F1F23'))
style('S10', dict(Top=['Hoodie'], Bottom=['Cargo', 'LegChain'], Shoes=['Sneaker'], Bag=['Backpack']), hoodie('222226', print_thorns('EDEDF0'), cord='55555D', low=0.42), low(deco(cargo('5A585B', '8E8B90'), strapped=True), BW, PACK), dict(Lace='3A3A40'), dict(Dark='252528'))

CHOKER = dict(Pink=HOT)
RED = dict(Trim=HOT)
arm_stripes = lambda c: knit_tex(c, mix(plain(c, '222024'), cover((np.abs(((c.y / 0.085) % 2) - 1) - 0.5) * 0.085, 0.01), 'EC93B3'), 18, 22)
black_boot, pink_boot = boot('222126', '1B1A1E', '8A8890'), boot('F29DBB', 'EE93B3', 'FFD9E6', lace='FFE3EC', straps='E884A7')
HIDE = dict(Leather='222126')
style('P01', dict(Top=['TeeCrop'], Bottom=['Pleated', 'Belt', 'RoseChain'], Legs=['Tights', 'LegWarmer'], Shoes=['MaryJane'], Arms=['ArmWarmer'], Neck=['Choker']), jersey('55525A', print_roses('FROST', False), -0.82, 0.35), low({'leg': skirt_roses(pleats('28272C')), 'waist': fleece('1F1E22'), 'sock': fishnet('6A5B60', '1F1C20'), 'charm': wool('F29CBB', 'D9779B'), 'warmer': arm_stripes}, jane), {}, {**CHOKER, **HIDE})
def zip_sleeve(c, b):
    a = np.abs(c.U - 0.5) * 3.4  # 팔 바깥쪽의 두 줄
    return mix(b, (cover(np.abs(a - 0.09) - 0.035, 0.012)) * (c.s < 1.36), PINK)
def zip_torso(c): b = plain(c, '242328') * grain(c, 0.05, 36); b = ribbing(b, c, (c.y < -0.81) * 1.0); b = seam(b, c.y + 0.80, 0.016); W = np.minimum(c.U - 0.05, 0.95 - c.U) * 4.6; b = mix(b, cover(np.abs(W - 0.025) - 0.018), 'C9CCD4'); d = d_poly(c.x + 0.68, c.y - 0.12, star(0, 0, 0.11)); return mix(b, front(c, cover(d)), PINK)
def swirl(c): b = plain(c, 'F0A0BE'); q = noise3(c.x * 3.2, c.y * 3.2, c.z * 3.2) + 0.5 * noise3(c.x * 7, c.y * 7, c.z * 7); return mix(b, cover(np.abs(q * 0.5) - 0.045, 0.02), '3A2530')
style('P02', dict(Top=['ZipHoodCrop'], Bottom=['DenimSkirt', 'Belt', 'BearRing'], Legs=['OverKnee'], Shoes=['Boot'], Neck=['Choker']), {'torso': zip_torso, 'inner': swirl, 'arm': sleeve('242328', art=zip_sleeve), 'hood': lambda c: plain(c, '2B2A30') * grain(c, 0.05) * (1 - 0.3 * smooth(0.12, 0.4, np.abs(c.V - 0.5)))[..., None]}, low({'leg': None, 'waist': fleece('1F1E22'), 'sock': sock('3A3439', '1D1B1F', lambda c, b: fishnet('4A4046', '19171B')(c) * (np.abs(c.s - 0.42) > 0.06)[..., None] + b * (np.abs(c.s - 0.42) <= 0.06)[..., None])}, pink_boot), dict(Lace=PINK), {**CHOKER, **HIDE, 'Lace': 'FFE3EC', 'Trim': 'E884A7'})
def denim_skirt(base, fade, thread):
    def f(c):
        b = plain(c, base); fr = clip(-c.n[..., 2]); b = mix(b, clip(0.55 * fr * np.exp(-((c.y + 0.5) / 0.3) ** 2) + 0.3 * noise3(c.U * 90, c.y * 3, 1.0) + 0.2 * noise3(c.x * 3, c.y * 3, c.z * 3)), fade); b = b * (0.96 + 0.05 * np.sin((c.U * 5 + c.y) * 200))[..., None]; f_ = c.z < 0; b = np.where(f_[..., None], stitch(c, np.abs(c.x) - 0.05, c.y, thread, seam(b, c.x, 0.012, 0.5)), b)
        for k in (-1, 1): d = np.hypot(c.x - k * 0.72, (c.y - 0.12) * 1.1) - 0.36; b = np.where(f_[..., None], stitch(c, d + 0.03, np.arctan2(c.y - 0.12, c.x - k * 0.72) * 0.4, thread, seam(b, d, 0.012, 0.5)), b)
        fray = cover(-0.79 - c.y + 0.06 * noise3(c.U * 160, 0.3, c.y * 3), 0.02) * 0; b = mix(b, clip((-0.74 - c.y) / 0.1) * (0.35 + 0.9 * noise3(c.U * 220, c.y * 5, 2.0)) * (c.V < 0.72), 'E6E2E4'); return b * np.where(c.V < 0.72, 1, 0.45)[..., None]
    return f
SETS['P02']['Low']['leg'] = denim_skirt('2C2B31', '5A5860', '8A8890')
SETS['P02']['Top']['torso'] = with_cords(zip_torso, PINK, 0.52, 0.24)
style('P03', dict(Hat=['CatEars'], Top=['KnitCrop'], Bottom=['Pleated', 'Belt', 'SkirtChain'], Legs=['OverKnee'], Shoes=['MaryJane'], Neck=['Choker'], Bag=['MiniBag']), striped('29262B', 'EFA0BC', 0.24, '29262B', -0.96, 0.0, 0.035), low({'leg': (pleats('26252A', lambda c, b: mix(b, cover(np.abs(c.y + 0.78) - 0.02, 0.01) * (c.V < 0.72), HOT))), 'waist': fleece('1F1E22'), 'sock': sock('F0EBEE', 'F6BDD0', patches), 'bag': bag_heart(bagcloth('26252A', '6E6C74'), HOT)}, jane), {}, {**CHOKER, **HIDE, 'Accent': HOT})
def corset_top(c):
    b = leather('2B282E', 'FFFFFF', 0.14)(c); a = np.abs(c.x)
    for x0 in (0.38, 0.76): b = np.where((c.z < 0)[..., None], stitch(c, np.abs(a - x0) - 0.03, c.y, '6E6870', seam(b, a - x0, 0.014, 0.5)), b)
    lace_ = (c.z < 0) & (a < 0.13) & (c.y < 0.1); q = ((c.y * 7) % 1); b = np.where(lace_[..., None], mix(b, cover(np.minimum(np.abs(a - q * 0.12), np.abs(a - (1 - q) * 0.12)) - 0.012), PINK), b); edge = c.V - 0.90 + 0.02 * np.abs(np.sin(c.U * np.pi * 50)); b = mix(b, cover(-edge, 0.01), PINK); return ribbon_bow(b, c.x * CX, c.y * CY, 0, 0.17, 0.52, on=c.z < 0)
mesh_top = lambda c: mix(plain(c, '3A363C'), cover(np.minimum(np.abs(((c.U * 60 + c.y * 9) % 1) - 0.5), np.abs(((c.U * 60 - c.y * 9) % 1) - 0.5)) - 0.09, 0.08), '1E1C20')
style('P04', dict(Hat=['Beret'], Top=['Corset'], Bottom=['Pleated', 'Belt', 'SkirtChain'], Legs=['OverKnee'], Shoes=['Boot'], Neck=['Choker'], Bag=['MiniBag']), {'torso': corset_top, 'inner': lambda c: mix(shadow(mesh_top(c), np.abs(np.abs(c.x) - 0.52) - 0.09, 0.4), cover(np.abs(np.abs(c.x) - 0.52) - 0.075, 0.012), '1D1D21'), 'arm': mesh_top, 'hood': lambda c: plain(c, '222024')}, low({'leg': (pleats('2B292E', plaid('2B292E', 'E9B9C9', 'F5DCE5', '5C4D56'))), 'waist': fleece('1F1E22'), 'sock': sock('232126', '3D3940', lambda c, b: mix(b, cover(np.abs(c.s - 0.62) - 0.05, 0.01) * 0.6, '5D565E')), 'hat': fleece('232226'), 'bag': bag_heart(bagcloth('F2A0BD', 'FFE3EC'), 'FFF3F8')}, black_boot), {}, {**CHOKER, **HIDE, 'Main': '232226', 'Accent': 'FFD3E1'})
SETS['P04']['LowRoles']['Main'] = 'F2A0BD'
def tiers(c): b = plain(c, '27252A') * grain(c, 0.03, 40); return mix(b, cover(np.abs(c.V - 0.66) - 0.012 + 0.012 * np.abs(np.sin(c.U * np.pi * 70)), 0.01), 'D98AA6') * np.where(c.V < 0.72, 1, 0.45)[..., None]
cardigan = lambda c: plain(c, '2A272C') * (1 + 0.30 * noise3(c.x * 9, c.y * 9, c.z * 9) + 0.22 * noise3(c.x * 22, c.y * 22, c.z * 22))[..., None]
def lace_top(c): b = leather('2A262C', 'FFFFFF', 0.12)(c); f = c.z < 0; b = np.where(f[..., None], mix(b, cover(np.abs(np.abs(c.x) - 0.30) - 0.012), 'D98AA6'), b); e = c.y - 0.34 + 0.07 * np.abs(np.sin(c.x * 9)); b = np.where(f[..., None], mix(b, cover(np.abs(e) - 0.045, 0.01), PINK), b); b = np.where((f & (e > 0.045))[..., None], mesh_top(c), b); return b
style('P05', dict(Top=['Cardigan'], Bottom=['Ruffle', 'Train', 'Belt'], Legs=['Tights'], Shoes=['MaryJane'], Neck=['Choker'], Bag=['MiniBag']), {'torso': cardigan, 'inner': lace_top, 'arm': lambda c: cardigan(c) * (1 + 0.08 * (c.s > 1.36) * np.cos(2 * np.pi * c.U * 26))[..., None], 'hood': cardigan}, low({'leg': tier_roses(tiers), 'waist': fleece('1F1E22'), 'charm': lace('4A454C', '211F23'), 'sock': sock('38323A', None, torn), 'bag': bag_heart(bagcloth('26252A', '6E6C74'), 'D5D8E0')}, jane), {}, {**CHOKER, **HIDE, 'Accent': 'C9CCD4'})
style('P06', dict(Face=['Sunglasses'], Top=['TeeCrop'], Bottom=['DenimSkirt', 'Belt', 'DenimChain'], Legs=['OverKnee'], Shoes=['Boot'], Arms=['ArmWarmer'], Neck=['Choker'], Bag=['MiniBag']), jersey('F2A5C2', print_heart, -0.82, 0.0, 'E58CAD'), low({'leg': denim_skirt('4E5A6E', '93A1B4', 'E4DCC6'), 'waist': fleece('1F1E22'), 'sock': sock('2A272C', 'E58CAD', torn), 'warmer': arm_stripes, 'bag': bag_heart(bagcloth('F2A0BD', 'FFE3EC'), 'FFF3F8')}, pink_boot), {}, {**CHOKER, **HIDE, 'Main': 'F2A0BD', 'Accent': 'FFF3F8', 'Trim': 'E884A7', 'Lace': '29262B'})
style('P07', dict(Top=['TeeCrop'], Bottom=['Pleated', 'Belt', 'RoseChain'], Legs=['OverKnee'], Shoes=['Boot'], Neck=['Choker']), jersey('4D4A50', print_roses('ROSE', True), -0.82, 0.45), low({'leg': skirt_roses(pleats('2A292D')), 'waist': fleece('1F1E22'), 'sock': sock('3A3439', '1D1B1F', lambda c, b: fishnet('54474D', '19171B', 12)(c) * (np.abs(c.s - 0.42) > 0.06)[..., None] + b * (np.abs(c.s - 0.42) <= 0.06)[..., None])}, black_boot), {}, {**CHOKER, **HIDE})
def bomber(c): b = plain(c, 'F0A3BF') * grain(c, 0.03, 40); on = (c.y < -0.81) * 1.0; b = ribbing(mix(b, on, '26252A'), c, on); W = np.minimum(c.U - 0.05, 0.95 - c.U) * 4.6; b = mix(b, cover(np.abs(W - 0.03) - 0.025), '26252A'); b = np.where((c.y > 0.50)[..., None], mix(b, cover(0.53 - c.y, 0.01), '26252A'), b); return b
def bomber_arm(c): b = plain(c, 'F0A3BF') * grain(c, 0.03, 40); a = np.abs(c.U - 0.5) * 3.4; b = mix(b, cover(np.abs(a - 0.02) - 0.13, 0.012), '26252A'); b = mix(b, cover(np.abs(a - 0.19) - 0.018, 0.012), '26252A'); return ribbing(mix(b, (c.s > 1.30) * 1.0, '26252A'), c, (c.s > 1.30) * 1.0, 26)
def flare_leg(c):
    b = denim('2B2A30', '55535C', True, '77757E')(c); a = np.arctan2(c.z, c.x) + np.pi / 2; x = a * 0.6; d = d_poly(x, -(c.s - 0.62), heart(0, 0, 0.15)) + 0.012 * noise3(x * 40, c.s * 40, 0.5); b = mix(b, cover(np.abs(d) - 0.02, 0.015), 'C9C5CC'); b = mix(b, cover(d, 0.01), 'E58CAD')
    for k in range(3): b = mix(b, cover(d_line(x, c.s, bezier([(0.10, 1.25 + 0.18 * k), (0.28 - 0.1 * k, 1.3 + 0.18 * k), (0.16, 1.45 + 0.15 * k)]), 0.008) - 0.012), HOT)
    return b
style('P08', dict(Hat=['Cap'], Face=['Sunglasses'], Top=['Bomber'], Bottom=['Flare', 'Belt'], Shoes=['Boot'], Neck=['Headphones']), {'torso': bomber, 'inner': jersey('242328', print_cross, -0.86)['torso'], 'arm': bomber_arm, 'hood': lambda c: ribbing(plain(c, '26252A'), c, 1.0, 40)}, low({'leg': flare_leg, 'waist': waist('2B2A30', '77757E'), 'hat': cap('26252A', '5A5860', print_cap), 'bag': cap('26252A', '5A5860')}, black_boot), {}, {**HIDE, 'Main': '29282D', 'Accent': HOT, 'Trim': 'E58CAD', 'Glass': 'F7C6D8'})
