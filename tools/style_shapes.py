# 꾸미기 옷(유료)의 모양. make_style_models.py 가 불러와 실행함
#   옷 하나(geo)는 몸의 부위(region)마다 메시 하나. 면은 모두 (U, V) → 자리 로 정한 함수라서,
#   내보낼 때는 성기게, 텍스처를 구울 때는 픽셀마다 계산해 주름과 음영이 정확히 맞음
#   좌표는 표준 R15 몸의 부위 가운데가 (0,0,0). 앞 -Z, 위 +Y, 오른쪽 +X. 팔다리는 오른쪽만 만들고 왼쪽은 뒤집음
import numpy as np
S = 1024
# 텍스처에서의 자리 (픽셀 x0, y0, x1, y1). Top 장: 윗옷, Low 장: 나머지 전부
RECT = {
    'torso': ('Top', 0, 0, 1024, 512), 'inner': ('Top', 0, 512, 512, 704), 'arm': ('Top', 0, 704, 512, 960), 'hood': ('Top', 512, 512, 1024, 704), 'extra': ('Top', 512, 704, 1024, 960),
    'leg': ('Low', 0, 0, 512, 640), 'waist': ('Low', 0, 640, 512, 768), 'sock': ('Low', 512, 0, 896, 512), 'shoe': ('Low', 512, 512, 896, 768), 'warmer': ('Low', 896, 0, 1024, 256),
    'pocket': ('Low', 896, 256, 1024, 512), 'shaft': ('Low', 896, 512, 1024, 768), 'hat': ('Low', 0, 768, 256, 960), 'bag': ('Low', 256, 768, 640, 960), 'charm': ('Low', 640, 768, 1024, 960),
}
SPAN = {'leg': (-0.25, 1.98), 'sock': (-0.25, 1.98), 'arm': (-0.36, 1.56)}  # 팔다리의 텍스처는 위아래 부위가 이어지도록 길이 s 로 펼침
ROLES = ['Main', 'Dark', 'Accent', 'White', 'Black', 'Metal', 'MetalDark', 'Sole', 'Lace', 'Trim', 'Glass', 'Skin', 'Pink', 'Red', 'Green', 'Leather']  # 맨 아래 줄의 색 칸 16개

GEO = {}  # 이름 → {부위: [조각]}
CUR = ['', '']
def geo(name, region): CUR[0], CUR[1] = name, region; GEO.setdefault(name, {}).setdefault(region, [])
def surf(part, fn, nu, nv, axis=None): GEO[CUR[0]][CUR[1]].append(('surf', part, fn, nu, nv, axis))
def put(role, verts, faces): GEO[CUR[0]][CUR[1]].append(('mesh', role, np.array([tuple(v) for v in verts]), [tuple(f) for f in faces]))

# ---- 계산 도구 ----
def clip(x, a=0.0, b=1.0): return np.minimum(np.maximum(x, a), b)
def smooth(a, b, x): t = clip((x - a) / (b - a)); return t * t * (3 - 2 * t)
_perm = np.random.RandomState(5).permutation(256); _perm = np.concatenate([_perm, _perm, _perm])
_grad = np.random.RandomState(9).normal(size=(256, 3)); _grad /= np.linalg.norm(_grad, axis=1, keepdims=True)
def noise3(x, y, z):  # -0.7 ~ 0.7 쯤의 부드러운 무작위
    x, y, z = np.broadcast_arrays(np.asarray(x, float), np.asarray(y, float), np.asarray(z, float))
    i = [np.floor(a).astype(int) for a in (x, y, z)]; f = [a - b for a, b in zip((x, y, z), i)]; w = [t * t * t * (t * (t * 6 - 15) + 10) for t in f]; out = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                h = _perm[(_perm[(_perm[(i[0] + dx) & 255] + i[1] + dy) & 255] + i[2] + dz) & 255] & 255; g = _grad[h]
                out = out + (g[..., 0] * (f[0] - dx) + g[..., 1] * (f[1] - dy) + g[..., 2] * (f[2] - dz)) * (w[0] if dx else 1 - w[0]) * (w[1] if dy else 1 - w[1]) * (w[2] if dz else 1 - w[2])
    return out
def ridge(x, y, z): return (1 - np.abs(clip(2.2 * noise3(x, y, z), -1, 1))) ** 3  # 천의 접힌 줄처럼 가늘게 솟음
def sell(t, a, b, n):  # 둥근 네모의 점. t 는 각도
    c, s = np.cos(t), np.sin(t); r = (np.abs(c / a) ** n + np.abs(s / b) ** n) ** (-1 / n); return r * c, r * s
def around(U): return np.pi / 2 - 2 * np.pi * U  # U 0 과 1 은 등 뒤, 0.5 는 앞 가운데. U 가 커지면 오른쪽 → 앞 → 왼쪽
def push(x, z, d, cx=0.0, cz=0.0):  # 가운데에서 바깥으로 d 만큼
    r = np.sqrt((x - cx) ** 2 + (z - cz) ** 2) + 1e-6; return x + (x - cx) / r * d, z + (z - cz) / r * d

# ---- 윗옷의 몸통 ----
TX, TZ, TOP = 1.13, 0.66, 0.93
def torso_size(y, hem, add=0.0, blouse=0.06):  # 높이마다의 폭과 두께의 절반
    q = clip((y - 0.48) / (TOP - 0.48)); k = 1 - np.sqrt(np.maximum(0, 1 - q ** 2.3)); b = np.exp(-((y - hem - 0.34) / 0.24) ** 2)
    return (TX + add + blouse * b) * (1 - 0.5 * k), (TZ + add + blouse * 1.5 * b) * (1 - 0.32 * k)
def torso_folds(x, y, z, hem):  # 늘어진 천: 겨드랑이에서 아래로 비스듬히, 밑단 위에 고이는 가로 주름
    sx = np.abs(x); side = np.sign(z)
    a = ridge(x * 1.5 + side * 7, (y - sx * 0.9) * 1.7, z * 0.8 + 3) * 0.055
    b = ridge(x * 0.75 + 11, y * 3.4 + 0.5 * np.sin(x * 2.2), side * 4) * 0.06 * np.exp(-((y - hem - 0.3) / 0.28) ** 2)
    c = ridge(sx * 3.2 + 2, y * 1.0 - sx * 1.4, side * 9 + 0.3) * 0.05 * smooth(0.55, 0.95, sx) * (1 - smooth(0.2, 0.6, y) * 0.5)
    return a * (1 - 0.55 * smooth(0.1, 0.6, y)) + b + c + 0.02 * noise3(x * 1.4, y * 1.4, z * 1.4)
def make_torso(hem, rib=0.2, add=0.0, blouse=0.06, folds=1.0, ribs=64, bumps=None, n=3.3, flare=0.0):
    def fn(U, V):
        lip = clip(1 - V / 0.05); t = clip((V - 0.05) / 0.95); y = hem + (TOP - hem) * t
        hx, hz = torso_size(y, hem, add, blouse); hx = hx + flare * clip((0.2 - y)) ; hz = hz + flare * clip((0.2 - y))
        inrib = 1 - smooth(rib * 0.85, rib * 1.1, y - hem) if rib else 0.0; hx = hx * (1 - 0.075 * inrib); hz = hz * (1 - 0.1 * inrib)
        x, z = sell(around(U), hx, hz, n); d = folds * torso_folds(x, y, z, hem) * (1 - inrib) * (1 - smooth(0.7, 0.92, y))
        if rib: d = d + 0.012 * inrib * np.cos(2 * np.pi * U * ribs)
        if bumps is not None: d = d + bumps(x, y, z)
        x, z = push(x, z, d - 0.09 * smooth(0, 1, lip)); return x, y + 0.1 * lip ** 2, z
    return fn
def front_z(x, y, hem=-1.18, add=0.0):  # 가슴 앞면의 자리 (장식을 얹을 때)
    hx, hz = torso_size(np.asarray(float(y)), hem, add); return -float(hz * max(0.0, 1 - min(0.98, abs(x) / float(hx)) ** 3.3) ** (1 / 3.3))

# ---- 소매 (팔의 길이 s: 어깨 관절 0, 팔꿈치 0.728, 손목 1.488) ----
def limb_s(y, region): return {'UpperArm': 0.394, 'LowerArm': 0.987, 'UpperLeg': 0.421, 'LowerLeg': 1.201, 'Foot': 1.85}[region] - y
def ends(t, lo, hi):
    k = np.ones_like(t)
    if lo: k = np.where(t < lo, np.sqrt(np.maximum(0.0004, 1 - (1 - t / lo) ** 2)), k)
    if hi: k = np.where(t > 1 - hi, np.sqrt(np.maximum(0.0004, 1 - (1 - (1 - t) / hi) ** 2)), k)
    return k
def arm_folds(x, y, z, s):  # 팔꿈치와 손목에 모이는 주름
    bunch = np.exp(-((s - 0.75) / 0.28) ** 2) + 0.9 * np.exp(-((s - 1.25) / 0.2) ** 2) + 0.35
    return bunch * (0.075 * ridge(x * 1.1 + 5, s * 3.6 + 0.7 * x, z * 1.1) + 0.03 * ridge(x * 1.6, s * 5 - z, 8 + z)) + 0.02 * noise3(x * 2, y * 2, z * 2 + 4)
def make_sleeve(region, y0, y1, r0, r1, lo, hi, cuff=0.0, folds=1.0, open_end=False, n=2.5):  # r0: 아래 끝의 굵기, r1: 위
    def fn(U, V):
        if open_end: lip = clip(1 - V / 0.07); t = clip((V - 0.07) / 0.93)
        else: lip = 0.0; t = V
        y = y0 + (y1 - y0) * t; s = limb_s(y, region); r = (r0 + (r1 - r0) * t) * ends(t, 0 if open_end else lo, hi)
        c = (1 - smooth(cuff * 0.85, cuff * 1.15, y - y0)) if cuff else 0.0
        if cuff: r = r * (1 - c) + c * (0.52 + 0.012 * np.cos(2 * np.pi * U * 26)) * ends(t, lo, 0)
        x, z = sell(around(U) + np.pi / 2, r, r, n); x, z = push(x, z, folds * arm_folds(x, y, z, s) * (1 - c) * ends(t, 0 if open_end else 0.12, 0.35) - 0.12 * smooth(0, 1, lip) * 1.0); return x, y + 0.07 * lip ** 2, z
    fn.limb = (region, y0, y1, 0.07 if open_end else 0.0); return fn
def sleeves(r=0.565, wrist=0.61, cuff=0.17, folds=1.0, name=None):
    g = name or CUR[0]
    geo(g, 'UpperArm'); surf('arm', make_sleeve('UpperArm', -0.72, 0.63, r + 0.02, r, 0.22, 0.40, 0, folds), 16, 13)
    geo(g, 'LowerArm'); surf('arm', make_sleeve('LowerArm', -0.52, 0.72, wrist, r + 0.02, 0.05, 0.26, cuff, folds), 16, 15)
def short_sleeve(y0=-0.42, r0=0.68, r1=0.575): geo(CUR[0], 'UpperArm'); surf('arm', make_sleeve('UpperArm', y0, 0.63, r0, r1, 0, 0.45, 0, 0.7, True), 22, 16)

# ---- 목 둘레 ----
def cowl(U, V):  # 뒤로 젖힌 후드: 앞은 좁고 뒤로 갈수록 크게 늘어짐
    a = around(U); back = smooth(-0.35, 1.0, np.sin(a)); e = 2 * np.pi * V; fr = 1 - back
    w = 0.15 + 0.17 * back; h = 0.17 + 0.22 * back
    cx, cz = sell(a, 0.70, 0.62 + 0.12 * back, 2.3); y = 0.88 - 0.12 * back - 0.13 * fr ** 6
    out = np.cos(e) * w * (1 + 0.10 * ridge(U * 9, V * 2 + 1, 3.0)); L = np.sqrt(cx ** 2 + cz ** 2)
    return cx + cx / L * out, y + np.sin(e) * h - 0.10 * back * np.cos(e) + 0.03 * noise3(U * 8, V * 3, 1.0), cz + cz / L * out + 0.05 * back
def cowl_axis(P): x, y, z = P; L = np.sqrt(x ** 2 + z ** 2) + 1e-6; a = np.arctan2(z, x); cx, cz = sell(a, 0.72, 0.68, 2.3); return cx, 0.84 * np.ones_like(y), cz
def fold_collar(gap=0.26, drop=0.32, spread=0.2, stand=1.0):  # 접어 내린 깃. 앞에서 벌어지고 끝이 아래로 뾰족하지 않게 내려옴
    def fn(U, V):
        a = np.pi * 1.5 + gap + (2 * np.pi - 2 * gap) * U; near = np.exp(-(np.minimum(U, 1 - U) / 0.10) ** 2)  # 앞쪽 끝에 가까운 정도
        up = clip(V / 0.4); down = clip((V - 0.4) / 0.6); r = 0.60 + 0.05 * up + (0.13 + spread * near) * down
        y = 0.78 + 0.24 * stand * np.sin(up * np.pi / 2) - (0.20 + drop * near) * down ** 1.1; x, z = sell(a, r * 1.08, r * 1.0 + 0.06 * near * down, 2.4)
        return x, y - 0.10 * near * (1 - down), z
    return fn
def ring_neck(name_part='hood', r=0.095, y=0.88, hx=0.66, hz=0.6):  # 둥근 목단
    def fn(U, V):
        x, z = sell(around(U), hx, hz, 2.4); L = np.sqrt(x * x + z * z); e = 2 * np.pi * V; o = np.cos(e) * r * (1 + 0.05 * np.cos(U * 2 * np.pi * 40)); return x + x / L * o, y + np.sin(e) * r * 1.25 - 0.05 * np.exp(-(x / 0.4) ** 2) * (z < 0), z + z / L * o
    surf(name_part, fn, 36, 8, cowl_axis)
def shell_front(hem, gap0, gap1, add=0.10, rib=0.2, blouse=0.07, folds=1.1, bumps=None):  # 앞이 열린 겉옷. gap0: 아래쪽이 벌어진 폭, gap1: 가슴
    base = make_torso(hem, 0, add, blouse, 0.0)
    def fn(U, V):
        t = clip(V); y = hem + (TOP - hem) * t; g = gap0 + (gap1 - gap0) * smooth(0.1, 0.75, t); hx, hz = torso_size(y, hem, add, blouse)
        inrib = 1 - smooth(rib * 0.85, rib * 1.1, y - hem) if rib else 0.0; hx = hx * (1 - 0.07 * inrib); hz = hz * (1 - 0.09 * inrib)
        W = clip((U - 0.05) / 0.90); lip = clip(1 - np.minimum(U, 1 - U) / 0.05); start = np.arcsin(clip(g / hx, 0, 0.98)); a = -np.pi / 2 + start + (2 * np.pi - 2 * start) * W
        x, z = sell(a, hx, hz, 3.3); d = folds * torso_folds(x, y, z, hem) * (1 - inrib) * (1 - smooth(0.7, 0.92, y)) + (0.012 * inrib * np.cos(W * 380) if rib else 0)
        if bumps is not None: d = d + bumps(x, y, z)
        d = d + 0.035 * np.exp(-(np.minimum(W, 1 - W) / 0.012) ** 2)  # 앞섶의 두꺼운 가장자리
        x, z = push(x, z, d - 0.15 * lip); under = clip(1 - V / 0.05); x, z = push(x, z, -0.09 * under); return x, y + 0.08 * under ** 2, z
    surf('torso', fn, 46, 20)

# ---- 바지와 다리 ----
def leg_folds(x, s, z, baggy):  # 무릎과 발목에 쌓이는 주름
    stack = smooth(1.15, 1.7, s); knee = np.exp(-((s - 0.85) / 0.22) ** 2); crotch = np.exp(-((s + 0.0) / 0.35) ** 2)
    w = s + 0.10 * np.sin(np.arctan2(z, x) * 1.0 + s * 3) + 0.05 * noise3(x * 1.5, s * 2, z * 1.5)
    return baggy * (stack * (0.075 * np.abs(np.sin(w * 11.5)) ** 0.7 - 0.02 + 0.045 * ridge(x * 1.2, s * 4.2, z * 1.2)) + knee * 0.055 * ridge(x * 1.1 + 3, s * 3.8 + x, z) + crotch * 0.05 * ridge(x * 2.4 + z, s * 2 - x * 1.4, 5 + z * 0.4)
        + 0.045 * ridge(x * 1.9 + 9, s * 0.75, z * 1.9)) + 0.015 * noise3(x * 2, s * 2, z * 2)
def make_leg(region, y0, y1, prof, lo, hi, folds=1.0, lip_part=0.0, press=0.0, n=2.7):  # prof(s) → (안쪽, 바깥쪽, 앞뒤) 폭
    def fn(U, V):
        lip = clip(1 - V / lip_part) if lip_part else 0.0; t = clip((V - lip_part) / (1 - lip_part)); y = y0 + (y1 - y0) * t; s = limb_s(y, region); a, b, d = prof(s); k = ends(t, 0 if lip_part else lo, hi) * (1 - 0.05 * smooth(-0.15, 0.35, y) if region == 'LowerLeg' else 1)  # 무릎에서는 윗부분이 항상 바깥
        hx, cx = (a + b) / 2 * k, (b - a) / 2 * (0.4 + 0.6 * k); x, z = sell(around(U) + np.pi / 2, hx, d * k, n); f = leg_folds(x, s, z, folds) * ends(t, 0 if lip_part else 0.1, 0.25)
        if press: f = f + press * np.exp(-(x / 0.05) ** 2)  # 다림질한 앞줄
        x, z = push(x, z, f - 0.16 * smooth(0, 1, lip)); return x + cx, y + 0.12 * lip ** 2 + (0.03 * np.sin(np.arctan2(z, x) * 2 + 1) * (1 - t) if lip_part else 0), z
    fn.limb = (region, y0, y1, lip_part); return fn
def baggy(s): t = smooth(-0.1, 1.85, s); return 0.555 + 0.06 * t, 0.68 + 0.26 * t, 0.64 + 0.19 * t
def straight(s): t = smooth(-0.1, 1.85, s); return 0.545 + 0.03 * t, 0.62 + 0.12 * t, 0.62 + 0.08 * t
def flared(s): t = smooth(0.95, 1.95, s); return 0.545 + 0.06 * t, 0.57 + 0.40 * t, 0.59 + 0.36 * t
def slim(s): t = smooth(0, 1.7, s); return 0.525 * np.ones_like(s), 0.525 * np.ones_like(s), 0.53 - 0.0 * t
def waist(hx=1.06, hz=0.63, low=-0.42):
    def fn(U, V):
        y = low + (0.24 - low) * V; k = ends(V, 0.3, 0); x, z = sell(around(U), hx * (0.75 + 0.25 * k) - 0.0, hz * k + 0.0, 3.4); d = 0.02 * smooth(0.72, 0.76, V) + 0.03 * ridge(x * 2.4, y * 1.5 - np.abs(x), z) * (1 - smooth(0.6, 0.7, V)); x, z = push(x, z, d); return x, y, z
    geo(CUR[0], 'LowerTorso'); surf('waist', fn, 36, 10)
def pants(name, prof, folds=1.0, press=0.0, hem=-0.72):
    geo(name, 'UpperLeg'); surf('leg', make_leg('UpperLeg', -0.68, 0.62, prof, 0.36, 0.12, folds, 0, press), 18, 14)
    geo(name, 'LowerLeg'); surf('leg', make_leg('LowerLeg', hem, 0.76, prof, 0, 0.36, folds, 0.05, press), 20, 24)
    waist()
def box(part, at, size, r=0.05, lean=0.0, bulge=0.0):  # 바깥쪽 옆면에 붙는 주머니. 겉면만 텍스처를 넓게 씀
    def fn(U, V):
        a = 2 * np.pi * U; e = V; y, z = sell(a, size[1] / 2, size[2] / 2, 7); d = np.where(e < 0.45, e / 0.45, 1.0); q = clip((e - 0.45) / 0.55); k = 1 - q
        rr = 1 - r / max(size[1:]) * smooth(0.6, 1, d) * 1.5; X = (d - 0.25) * size[0] + bulge * np.sqrt(np.maximum(0, 1 - k ** 2)) * (e > 0.45); return at[0] + X + lean * y * k * rr, at[1] + y * k * rr, at[2] + z * k * rr
    surf(part, fn, 24, 8, lambda P: (np.full_like(P[0], at[0] - 0.05), np.full_like(P[0], at[1]), np.full_like(P[0], at[2])))

# ==== 윗옷 ====
KANGAROO = lambda hem: (lambda x, y, z: 0.05 * smooth(0.0, 0.03, np.minimum(np.minimum(y - hem - 0.24, hem + 0.86 - y), 0.62 - 0.5 * clip((y - hem - 0.5) / 0.36) - np.abs(x))) * (z < 0))
def cords(length=0.62, at=0.19):
    for x in (-1, 1):
        ys = [0.70 - length * i / 8 for i in range(9)]; tube('Lace', [(x * (at + 0.03 * math.sin(i * 0.8)), y, front_z(0.2, min(y, 0.6)) - 0.09 - (0.10 if i < 2 else 0.02)) for i, y in enumerate(ys)], 0.026, 7); y = ys[-1]; z = front_z(0.2, y) - 0.11; cyl('Metal', (x * at, y + 0.02, z), (x * at, y - 0.10, z), 0.036, 0.036, 8)
def hoodie(name, hem=-1.16, peek=True):
    geo(name, 'UpperTorso'); surf('torso', make_torso(hem, 0.2, bumps=KANGAROO(hem)), 46, 22); surf('hood', cowl, 30, 10, cowl_axis); cords()
    if peek: surf('inner', make_torso(hem - 0.20, 0, -0.02, 0.0, 0.4, flare=0.03), 44, 10)
    sleeves(name=name)
def knit(name, hem=-1.16): geo(name, 'UpperTorso'); surf('torso', make_torso(hem, 0.2, blouse=0.09), 46, 22); ring_neck(); sleeves(0.59, 0.65, 0.2, name=name)
def tee(name, hem=-1.22, under=False):
    geo(name, 'UpperTorso'); surf('torso', make_torso(hem, 0, 0.0, 0.03, 0.9, flare=0.05), 46, 20); ring_neck(r=0.07); short_sleeve()
    if under: geo(name, 'LowerArm'); surf('extra', make_sleeve('LowerArm', -0.52, 0.72, 0.575, 0.565, 0.05, 0.26, 0.12), 20, 20)
def shirt(name, hem=-1.24):
    PLACKET = lambda x, y, z: 0.025 * (z < 0) * smooth(0.0, 0.015, 0.10 - np.abs(x)) + 0.018 * (z < 0) * smooth(0.0, 0.02, np.minimum(0.24 - np.abs(x - 0.55), 0.26 - np.abs(y - 0.16)))
    geo(name, 'UpperTorso'); surf('torso', make_torso(hem, 0, 0.0, 0.05, 1.15, bumps=PLACKET), 46, 20); surf('hood', fold_collar(), 40, 9, lambda P: (P[0] * 0, P[1], P[2] * 0))
    for y in (0.42, 0.12, -0.18, -0.48, -0.78, -1.06): z = front_z(0, y, hem); cyl('Trim', (0, y, z - 0.03), (0, y, z - 0.075), 0.045, 0.04, 10)
    geo(name, 'UpperArm'); surf('arm', make_sleeve('UpperArm', -0.72, 0.63, 0.585, 0.565, 0.22, 0.40), 20, 18)
    geo(name, 'LowerArm'); surf('arm', make_sleeve('LowerArm', 0.12, 0.72, 0.62, 0.585, 0, 0.4, 0, 0.8, True), 20, 12)  # 걷어 올린 소매
    def roll(U, V): x, z = sell(around(U) + np.pi / 2, 0.575, 0.575, 2.5); L = np.sqrt(x * x + z * z); e = 2 * np.pi * V; return x + x / L * np.cos(e) * 0.085, 0.13 + np.sin(e) * 0.13 + 0.03 * np.sin(3 * U * 6.28), z + z / L * np.cos(e) * 0.085
    surf('extra', roll, 22, 8, lambda P: (lambda x, z, L: (x / L * 0.61, np.full_like(P[1], 0.13), z / L * 0.61))(P[0], P[2], np.sqrt(P[0] ** 2 + P[2] ** 2) + 1e-6))
def jacket(name, hem, hood, rib, inner_hem, gap0=0.42, gap1=0.34, pocket=True, r=0.60):
    POCKET = (lambda x, y, z: 0.045 * (z < 0) * smooth(0.0, 0.025, np.minimum(0.21 - np.abs(np.abs(x) - 0.72), np.minimum(0.44 - y, y - 0.02))) + 0.03 * (z < 0) * smooth(0.0, 0.02, np.minimum(0.235 - np.abs(np.abs(x) - 0.72), np.minimum(0.46 - y, y - 0.30)))) if pocket else None
    geo(name, 'UpperTorso'); surf('inner', make_torso(inner_hem, 0, -0.05, 0.02, 0.8), 34, 10); shell_front(hem, gap0, gap1, 0.09, rib, bumps=POCKET)
    if hood: surf('hood', cowl, 30, 10, cowl_axis)
    elif rib: ring_neck(r=0.12, y=0.9)
    else: surf('hood', fold_collar(0.42, 0.34, 0.26), 40, 9, lambda P: (P[0] * 0, P[1], P[2] * 0))
    sleeves(r, 0.65, 0.18 if rib else 0.12, 1.1, name)
hoodie('Hoodie'); hoodie('HoodieFull', -1.2, False)
knit('Knit'); knit('KnitCrop', -0.96)
tee('Tee'); tee('TeeLayer', under=True); tee('TeeCrop', -0.82)
shirt('Shirt')
geo('Tie', 'UpperTorso')
loft('Accent', [[(x * w, y, front_z(0, min(y, 0.6), -1.24) - 0.055 - (0.06 if y > 0.5 else 0.0) - dz) for x, dz in ((-1, 0), (-0.5, 0.035), (0, 0.045), (0.5, 0.035), (1, 0), (0, -0.03))] for y, w in ((-0.93, 0.03), (-0.88, 0.10), (-0.72, 0.17), (-0.2, 0.145), (0.3, 0.10), (0.5, 0.085))])
loft('Accent', [yring(y, w, 0.075, 3, 0, front_z(0, 0.6, -1.24) - 0.10, 14) for y, w in ((0.47, 0.07), (0.52, 0.10), (0.64, 0.14), (0.70, 0.12))])
jacket('Workwear', -1.32, False, 0, -1.2); jacket('ZipHoodCrop', -0.98, True, 0.18, -0.86, 0.40, 0.36, False); jacket('Bomber', -1.0, False, 0.2, -0.86, 0.46, 0.40, False, 0.635); jacket('Cardigan', -1.28, False, 0, -0.86, 0.50, 0.44, False, 0.62)
geo('ZipHoodCrop', 'UpperTorso'); cords(0.45, 0.50)
def half_zip():
    geo('HalfZip', 'UpperTorso'); surf('torso', make_torso(-1.16, 0.2, bumps=lambda x, y, z: 0.03 * (z < 0) * smooth(0, 0.015, np.minimum(0.07 - np.abs(x), y - 0.18))), 46, 22); surf('hood', fold_collar(0.30, 0.26, 0.22), 40, 9, lambda P: (P[0] * 0, P[1], P[2] * 0))
    z = front_z(0, 0.2); rbox('Metal', (0.07, 0.15, 0.04), (0, 0.15, z - 0.07), 0.015); sleeves()
half_zip()
def corset():
    geo('Corset', 'UpperTorso'); surf('inner', make_torso(-0.86, 0, -0.05, 0.0, 0.5), 36, 12)
    BONES = lambda x, y, z: 0.018 * np.exp(-((np.abs(np.abs(x) - 0.38)) / 0.025) ** 2) + 0.018 * np.exp(-((np.abs(np.abs(x) - 0.76)) / 0.025) ** 2)
    def fn(U, V):  # 가슴까지 오는 뷔스티에. 안에 긴소매 옷을 입음
        lip = clip((V - 0.95) / 0.05); lo = clip(1 - V / 0.05); t = clip((V - 0.05) / 0.90); a = around(U); front = clip(-np.sin(a)); top = 0.28 + 0.12 * front * np.abs(np.sin(2.0 * np.cos(a) * 1.55)) ; y = -0.92 + (top + 0.92) * t; hx, hz = torso_size(y, -2.0, 0.0, 0)
        x, z = sell(a, hx * (0.965 + 0.05 * t), hz * (0.98 + 0.07 * t), 3.3); x, z = push(x, z, BONES(x, y, z) + 0.02 * ridge(x * 2, y * 2.6, z) - 0.10 * lip - 0.08 * lo); return x, y, z
    surf('torso', fn, 46, 14); ring_neck(r=0.06); sleeves(0.535, 0.54, 0.1, 0.5)
    geo('Corset2', 'UpperTorso')
    for s in (-1, 1):  # 어깨끈
        for sg in (-1, 1): tube('Black', [(s * 0.52, y, sg * (abs(front_z(0.52, y)) + 0.05)) for y in (0.25, 0.4, 0.55, 0.68, 0.78)], 0.045, 6, False, 0, 0.6)
corset()
geo('Bow', 'UpperTorso')  # 가슴의 리본
z0 = front_z(0, 0.22) - 0.12
for s in (-1, 1):
    tube('Pink', [(s * 0.05, 0.24, z0), (s * 0.2, 0.36, z0 - 0.05), (s * 0.36, 0.33, z0 - 0.02), (s * 0.36, 0.2, z0 - 0.02), (s * 0.2, 0.17, z0 - 0.05), (s * 0.05, 0.22, z0)], lambda t: 0.055 + 0.04 * math.sin(math.pi * t), 8, False, 0, 0.6)
    tube('Pink', [(s * 0.03, 0.2, z0), (s * 0.12, 0.0, z0 - 0.02), (s * 0.2, -0.26, z0 - 0.0), (s * 0.18, -0.42, z0)], lambda t: 0.045 + 0.035 * t, 8, False, 0, 0.45)
ball('Pink', (0, 0.23, z0 - 0.03), (0.085, 0.085, 0.06))

# ==== 아래옷 ====
def cargo_pockets():
    for region, y, sx in (('UpperLeg', -0.16, 0.70), ('LowerLeg', 0.10, 0.80)):
        geo('Cargo', region); box('pocket', (sx, y, 0.02), (0.15, 0.62, 0.66), 0.06, 0, 0.05); box('pocket', (sx + 0.06, y + 0.24, 0.02), (0.14, 0.22, 0.74), 0.04, 0.12, 0.02); rbox('MetalDark', (0.05, 0.14, 0.10), (sx + 0.20, y + 0.14, 0.02), 0.015)
        tube('Dark', [(sx + 0.18, y + 0.14, 0.02), (sx + 0.20, y - 0.05, 0.02), (sx + 0.17, y - 0.24, 0.03)], 0.04, 6, False, 0, 0.5)
pants('Cargo', baggy, 1.0); cargo_pockets()
pants('Jeans', baggy, 0.95); pants('Track', baggy, 0.85); pants('Slacks', straight, 0.7, 0.03); pants('Flare', flared, 0.55, 0.0, -0.76)
geo('Strap', 'LowerLeg'); tube('Dark', [(0.92, 0.18, -0.1), (0.98, -0.05, -0.12), (1.0, -0.35, -0.08), (0.96, -0.62, -0.1)], 0.055, 6, False, 0, 0.4)
def chain(role, a, b, sag, count, r=0.055, out=0.0, side_=0.0):  # 고리를 번갈아 돌려 이은 사슬
    a, b = np.array(a, float), np.array(b, float); pts = [a + (b - a) * t + np.array([0, -sag * 4 * t * (1 - t), -out * 4 * t * (1 - t)]) for t in [i / count for i in range(count + 1)]]
    if side_: pts = [p + np.array([side_ * 4 * t * (1 - t), 0, 0]) for p, t in zip(pts, [i / count for i in range(count + 1)])]
    for i in range(count):
        p, q = Vector(pts[i]), Vector(pts[i + 1]); d = (q - p); L = d.length * 0.68; d.normalize(); u = d.orthogonal().normalized() if abs(d.z) > 0.9 else (Vector((0, 0, 1)) - d * d.z).normalized(); w = d.cross(u); side = u if i % 2 else w; m = (p + q) / 2
        tube(role, [m + d * (L * math.cos(k * math.pi / 4)) + side * (r * math.sin(k * math.pi / 4)) for k in range(8)], r * 0.38, 4, True)
geo('Chain', 'LowerTorso'); chain('Metal', (0.42, 0.06, -0.72), (1.12, 0.02, -0.22), 0.72, 17, 0.07, 0.30, 0.16)
rbox('Metal', (0.07, 0.14, 0.05), (0.42, 0.10, -0.70), 0.02); rbox('Metal', (0.05, 0.14, 0.07), (1.12, 0.08, -0.2), 0.02)
def skirt(name, low, hx, hz, pleat, count, tiers=1, wav=0.0):
    geo(name, 'LowerTorso')
    for k in range(tiers):
        y1 = 0.2 - k * (0.2 - low) / tiers * 0.92; y0 = low if tiers == 1 else 0.2 - (k + 1.18) * (0.2 - low) / tiers; f0 = k / tiers; f1 = (k + 1.0) / tiers
        def fn(U, V, y0=y0, y1=y1, f0=f0, f1=f1, k=k):
            out = V <= 0.72; t = np.where(out, V / 0.72, 1 - (V - 0.72) / 0.28); y = y1 + (y0 - y1) * t; g = (f0 + (f1 - f0) * t) ** 0.85 + 0.03 * k * 0; a = around(U)
            w = (U * count + 0.12 * k) % 1.0; saw = np.where(w < 0.82, w / 0.82, (1 - w) / 0.18) - 0.5; d = pleat * saw * (0.25 + 0.75 * t) + wav * np.sin(2 * np.pi * (U * count + 0.3 * np.sin(U * 25 + k * 2))) * t ** 1.3
            x, z = sell(a, 1.05 + (hx - 1.05) * g, 0.63 + (hz - 0.63) * g, 3.0 - 0.7 * g); x, z = push(x, z, d - np.where(out, 0, 0.035 + 0.03 * (1 - t))); return x, y + 0.02 * np.sin(a * 5 + k) * t * (tiers > 1), z
        surf('leg', fn, count * 3 if pleat else count * 3, 9)
    geo(name, 'UpperLeg'); surf('waist', make_leg('UpperLeg', -0.30, 0.62, lambda s: (0.535 + 0 * s, 0.54 + 0 * s, 0.55 + 0 * s), 0, 0.12, 0.2, 0.08), 18, 10)  # 안에 입는 반바지
skirt('Pleated', -0.98, 1.44, 1.16, 0.10, 24); skirt('DenimSkirt', -0.86, 1.36, 1.10, 0.0, 12); skirt('Ruffle', -0.98, 1.36, 1.08, 0.0, 15, 3, 0.06)
def train(U, V):  # 뒤로 길게 늘어진 레이스 자락
    out = V <= 0.5; t = np.where(out, V * 2, 2 - V * 2); a = np.pi * (1.02 - 1.04 * U) ; mid = np.sin(np.pi * clip(U)); y = 0.1 - (0.75 + 1.25 * mid ** 0.7) * t; g = t ** 0.8
    x, z = sell(a, 1.12 + 0.42 * g, 0.72 + 0.66 * g, 2.5); x, z = push(x, z, 0.075 * np.sin(U * 2 * np.pi * 9) * t + np.where(out, 0.02, -0.02)); return x, y, z
geo('Train', 'LowerTorso'); surf('charm', train, 46, 10)
geo('Belt', 'LowerTorso')
loft('Leather', [yring(y, 1.12 + e, 0.70 + e, 3.2, seg=40) for y, e in ((0.0, -0.03), (0.015, 0.01), (0.185, 0.01), (0.2, -0.03))])
for at, size in (((-0.12, 0), (0.05, 0.26)), ((0.12, 0), (0.05, 0.26)), ((0, 0.11), (0.28, 0.05)), ((0, -0.11), (0.28, 0.05)), ((0.03, 0), (0.2, 0.035))): rbox('Metal', (*size, 0.05), (at[0], at[1] + 0.1, -0.745), 0.015)
for k in range(28):
    x, _, z = yring(0.1, 1.13, 0.71, 3.2, seg=28)[k]
    if not (z < 0 and abs(x) < 0.25): ball('Metal', (x, 0.1, z), 0.035, seg=6)
geo('SkirtChains', 'LowerTorso'); chain('Metal', (-0.62, 0.02, -0.76), (0.62, 0.02, -0.76), 0.34, 17, 0.06, 0.36); chain('Metal', (-0.3, 0.02, -0.80), (1.0, 0.02, -0.56), 0.54, 18, 0.06, 0.46, 0.10)
def rose(at, r, role='Pink', leaf=True):  # 겹겹의 꽃잎
    for k in range(3):
        for j in range(5 - k): a = 2 * math.pi * (j + k * 0.5) / (5 - k); q = r * (0.62 - 0.2 * k); ball(role, (at[0] + q * math.cos(a), at[1] + q * math.sin(a), at[2] - r * 0.28 * k), (r * (0.5 - 0.09 * k), r * (0.5 - 0.09 * k), r * 0.3), seg=6)
    ball('Accent', (at[0], at[1], at[2] - r * 0.75), (r * 0.26, r * 0.26, r * 0.22), seg=6)
    if leaf:
        for s in (-1, 1): ball('Green', (at[0] + s * r * 1.0, at[1] - r * 0.6, at[2] + 0.02), (r * 0.5, r * 0.26, r * 0.12), seg=6)
geo('SkirtRose', 'LowerTorso'); rose((0.72, -0.2, -0.98), 0.2); rose((0.5, -0.02, -0.86), 0.13)
def teddy(at, k):
    b = lambda x, y, z, r, role='Pink': ball(role, (at[0] + x * k, at[1] + y * k, at[2] + z * k), tuple(q * k for q in r), seg=8)
    b(0, 0, 0, (0.2, 0.18, 0.17)); b(0, -0.3, 0, (0.17, 0.2, 0.15))
    for s in (-1, 1): b(s * 0.16, 0.16, 0, (0.08, 0.08, 0.05)); b(s * 0.2, -0.25, -0.03, (0.07, 0.13, 0.07)); b(s * 0.1, -0.5, -0.05, (0.08, 0.1, 0.1)); b(s * 0.07, 0.03, -0.155, (0.025, 0.03, 0.02), 'Black')
    b(0, -0.05, -0.15, (0.085, 0.065, 0.06), 'White'); b(0, -0.025, -0.2, (0.03, 0.022, 0.02), 'Black')
geo('Teddy', 'LowerTorso'); chain('Metal', (0.8, 0.06, -0.66), (0.86, -0.28, -0.98), 0.0, 5, 0.05); teddy((0.86, -0.46, -1.0), 0.72)

# ==== 다리와 팔 ====
geo('Tights', 'UpperLeg'); surf('sock', make_leg('UpperLeg', -0.66, 0.62, slim, 0.36, 0.12, 0.12, n=8), 18, 12); geo('Tights', 'LowerLeg'); surf('sock', make_leg('LowerLeg', -0.62, 0.76, slim, 0.05, 0.36, 0.12, n=8), 18, 14)
def thigh_top(s): e = 0.045 * np.exp(-((s - 0.42) / 0.05) ** 2); return 0.53 + e, 0.53 + e, 0.535 + e
geo('OverKnee', 'UpperLeg'); surf('sock', make_leg('UpperLeg', -0.66, 0.06, thigh_top, 0.4, 0.08, 0.15, n=8), 20, 14); geo('OverKnee', 'LowerLeg'); surf('sock', make_leg('LowerLeg', -0.62, 0.76, slim, 0.05, 0.36, 0.15, n=8), 20, 14)
def warmer(U, V):  # 발목에 쌓인 두툼한 레그워머
    t = V; y = -0.56 + 0.80 * t; r = (0.84 - 0.20 * t + 0.045 * np.sin(t * 24 + 0.7 * np.sin(U * 6.28))) * ends(t, 0.1, 0.1); x, z = sell(around(U) + np.pi / 2, r, r, 2.3); x, z = push(x, z, 0.022 * np.cos(2 * np.pi * U * 26)); return x + 0.03, y, z
geo('LegWarmer', 'LowerLeg'); surf('charm', warmer, 32, 18)
geo('ArmWarmer', 'LowerArm'); surf('warmer', make_sleeve('LowerArm', -0.56, 0.52, 0.57, 0.60, 0.05, 0.05, 0, 0.35), 18, 14)

# ==== 신발 ====
def sole(h, grow=0.0, heel=0.0):  # 두툼한 밑창. 땅(발의 아래, -0.15)보다 내려가지 않음
    def fn(U, V):
        t = V; y = -0.15 + h * smooth(0.12, 0.8, t); k = ends(t, 0.14, 0.12); x, z = sell(around(U), (0.60 + grow) * k, (0.76 + grow) * k, 2.7); d = 0.004 * np.cos(2 * np.pi * U * 40) * smooth(0.1, 0.2, t) * (1 - smooth(0.42, 0.5, t)); x, z = push(x, z, d); return x, y, z - 0.10
    surf('extra2', fn, 30, 8)
def upper(y0, y1, toe=0.17, open_top=True):  # 발등: 앞코는 낮고 둥글게, 뒤로 갈수록 발목을 감쌈
    def fn(U, V):
        a = around(U); t = V; h = t ** 0.9; y = y0 + (y1 - y0) * h; front = clip(-np.sin(a)); q = h ** 1.25; x, z = sell(a, 0.565 - 0.13 * q, 0.70 - 0.27 * q, 2.6); cz = -0.12 + 0.24 * q
        low = toe * front ** 2 * np.sin(np.pi * clip(t * 1.15)); x, z = push(x, z, 0.045 * np.sin(np.pi * clip(t * 1.5)) + 0.012 * ridge(x * 3, y * 4, z * 3)); return x, y + 0.25 * low, z + cz
    surf('shoe', fn, 28, 10)
def laces(rows, y0, dy, z0, dz, w=0.2, role='Lace'):
    for i in range(rows): tube(role, [(-w, y0 + dy * i, z0 + dz * i + 0.05), (-w * 0.5, y0 + dy * i + 0.02, z0 + dz * i), (0, y0 + dy * i + 0.03, z0 + dz * i - 0.02), (w * 0.5, y0 + dy * i + 0.02, z0 + dz * i), (w, y0 + dy * i, z0 + dz * i + 0.05)], 0.032, 6)
RECT['extra2'] = RECT['shoe'][:1] + (512, 700, 896, 768); RECT['shoe'] = ('Low', 512, 512, 896, 700)
geo('Sneaker', 'Foot'); sole(0.17); upper(0.0, 0.42); laces(4, 0.17, 0.065, -0.66, 0.10)
geo('Boot', 'Foot'); sole(0.27, 0.05); upper(0.09, 0.46); laces(3, 0.27, 0.06, -0.62, 0.10)
geo('Boot', 'LowerLeg')
def shaft(U, V): t = V; y = -0.62 + 0.74 * t; r = (0.60 + 0.05 * t + 0.03 * np.sin(t * 9)) * np.where(t > 0.97, 0.9, 1); x, z = sell(around(U), r, r * 1.02, 2.4); x, z = push(x, z, 0.035 * smooth(0.86, 0.9, t) + 0.018 * ridge(x * 2, y * 4, z * 2)); return x, y, z
surf('shaft', shaft, 28, 14); laces(5, -0.5, 0.12, -0.665, -0.008, 0.17)
geo('BootStraps', 'LowerLeg')
for y in (-0.42, -0.18, 0.05):
    tube('Trim', yring(y, 0.67, 0.69, 2.4, seg=26, tilt=0.04), 0.055, 6, True, 0, 0.5)
    for at, size in (((0, 0.055), (0.17, 0.03)), ((0, -0.055), (0.17, 0.03)), ((0.07, 0), (0.03, 0.13)), ((-0.07, 0), (0.03, 0.13))): rbox('Metal', (0.04, size[1], size[0]), (0.735, y + at[1], at[0] - 0.12), 0.01)
geo('MaryJane', 'Foot'); sole(0.27, 0.05); upper(0.09, 0.30, 0.10)
for z, y in ((-0.34, 0.28), (-0.10, 0.33)): tube('Main', [(0.5 * math.cos(q), y - 0.12 + 0.20 * math.sin(q), z) for q in (math.pi * i / 12 for i in range(13))], 0.05, 6, False, 0, 1.4); rbox('Metal', (0.05, 0.10, 0.12), (0.50, y - 0.06, z), 0.015)

# ==== 머리, 얼굴, 목 ====
geo('CatEars', 'Head')
tube('Black', [(0.69 * math.cos(q), -0.05 + 0.73 * math.sin(q), 0.02) for q in (math.pi * i / 22 for i in range(23))], 0.05, 6)
for s in (-1, 1):
    def ear(role, k, dz):  # 끝이 둥근 고양이 귀
        rings = []
        for i in range(12):
            t = i / 11; w = 0.27 * k * (1 - t ** 1.5) ** 0.75 + 0.02; c = (s * (0.40 + 0.10 * t), 0.56 + 0.52 * k * t, 0.02 + dz - 0.05 * t); rings.append(yring(0, w, 0.085 * k * (1 - 0.6 * t) + 0.012, 2.2, 0, 0, 14)); rings[-1] = [(x + c[0], c[1] - s * x * 0.35 * (1 - t), z + c[2]) for x, y, z in rings[-1]]
        loft(role, rings)
    ear('Black', 1.0, 0); ear('Pink', 0.72, -0.055); rose((s * 0.50, 0.58, -0.10), 0.085, 'Pink', False)
def hatdome(low, top, r, fat=0.0, sag=0.0):
    def fn(U, V):
        a = V * np.pi / 2 * 0.985; x, z = sell(around(U), r, r, 2.8 - 0.4 * min(1, fat * 4)); g = np.cos(a) ** 0.72 * (1 + fat * np.sin(np.pi * clip(V * 1.25))); y = low - 0.3 * (z / r) * (1 - np.sin(a)) ** 2.1 + (top - low) * np.sin(a) + sag * x * np.sin(a); return x * g + sag * 0.5 * np.sin(a), y, z * g
    return fn
geo('Cap', 'Head'); surf('hat', hatdome(0.14, 0.82, 0.70), 30, 11)
def brim(U, V):
    top = V <= 0.5; t = np.where(top, V * 2, 2 - V * 2); k = np.sin(np.pi / 2 * t); X = (2 * U - 1); w = 0.60 * np.sqrt(np.maximum(0, 1 - k ** 4)) + 0.05; x = X * w; z = -0.46 - 0.60 * k; return x, 0.45 - 0.30 * x * x - 0.14 * k * k + np.where(top, 0.03, -0.03) * (1 - 0.6 * k ** 6), z
surf('bag', brim, 18, 16, lambda P: (P[0], np.full_like(P[1], 0.45) - 0.30 * P[0] ** 2 - 0.14 * clip((-0.46 - P[2]) / 0.6) ** 2, P[2])); ball('Main', (0, 0.83, 0), (0.06, 0.035, 0.06), seg=10)
geo('Beret', 'Head'); surf('hat', hatdome(0.16, 0.86, 0.69, 0.22, 0.16), 30, 13); tube('Leather', yring(0.17, 0.70, 0.70, 2.8, seg=40, tilt=-0.42), 0.05, 7, True); tube('Black', [(0.09, 0.84, 0), (0.10, 0.92, 0), (0.12, 0.98, 0.01)], 0.035, 7)
def glasses(name, big):
    geo(name, 'Head'); w, h = (0.235, 0.17) if big else (0.20, 0.145)
    for s in (-1, 1):
        ring = lambda k, z: [(s * 0.27 + w * k * math.copysign(abs(math.cos(q)) ** 0.75, math.cos(q)), 0.10 + h * k * math.copysign(abs(math.sin(q)) ** 0.75, math.sin(q)), z) for q in (2 * math.pi * i / 22 for i in range(22))]
        tube('Trim', ring(1, -0.70), 0.034, 7, True); loft('Glass', [ring(0.97, -0.695), ring(0.97, -0.705), ring(0.6, -0.715)]); tube('Trim', [(s * 0.50, 0.13, -0.70), (s * 0.64, 0.13, -0.62), (s * 0.675, 0.12, -0.3), (s * 0.67, 0.08, 0.05)], 0.028, 6)
    tube('Trim', [(-0.06, 0.13, -0.70), (0, 0.155, -0.715), (0.06, 0.13, -0.70)], 0.028, 6)
glasses('Sunglasses', True)
def necklace(role, x0, low, r, count, y0=0.80):  # 어깨에서 가슴으로 늘어진 목걸이
    pts = [(x0 * math.cos(math.pi * i / count), y0 - (y0 - low) * math.sin(math.pi * i / count) ** 0.8) for i in range(count + 1)]; pts = [(x, y, front_z(x, min(y, 0.72)) - 0.065 + 0.9 * max(0, y - 0.58)) for x, y in pts]
    for i in range(count): chain(role, pts[i], pts[i + 1], 0, 1, r)
geo('Choker', 'UpperTorso'); loft('Leather', [yring(y, 0.70 + e, 0.655 + e, 2.4, seg=36) for y, e in ((0.80, -0.03), (0.82, 0.02), (0.95, 0.0), (0.97, -0.05))])
for k in range(18):
    x, _, z = yring(0.885, 0.715, 0.67, 2.4, seg=18)[k]
    if z < 0.35: ball('Metal', (x, 0.885, z), 0.038, seg=8)
tube('Metal', [(0.085 * math.cos(q), 0.79 + 0.085 * math.sin(q), -0.74) for q in (2 * math.pi * i / 14 for i in range(14))], 0.022, 6, True); necklace('Metal', 0.40, 0.50, 0.036, 16, 0.84); ball('Pink', (0, 0.44, front_z(0, 0.44) - 0.09), (0.07, 0.08, 0.05), seg=10)
geo('Necklace', 'UpperTorso'); necklace('Metal', 0.40, 0.22, 0.044, 22); z0 = front_z(0, 0.13) - 0.07; rbox('Metal', (0.10, 0.15, 0.04), (0, 0.11, z0), 0.02)
geo('Headphones', 'UpperTorso')
tube('Main', [(0.80 * math.cos(q), 0.90 + 0.05 * math.sin(q), 0.02 + 0.76 * math.sin(q)) for q in (-0.55 + (math.pi + 1.1) * i / 24 for i in range(25))], lambda t: 0.075, 8, False, 0, 1.0)
for s in (-1, 1): c = Vector((s * 0.50, 0.66, -0.80)); d = Vector((s * 0.25, 0.10, -1)).normalized(); cyl('Black', c - d * 0.08, c + d * 0.03, 0.25, 0.25, 22); cyl('Main', c + d * 0.02, c + d * 0.13, 0.235, 0.19, 22); cyl('Accent', c + d * 0.12, c + d * 0.15, 0.12, 0.11, 18); tube('Main', [(s * 0.68, 0.86, -0.42), (s * 0.66, 0.86, -0.62), c], 0.055, 7)

# ==== 가방 ====
def blob(part, at, half, n=4.0, flap=0.0):  # 속이 찬 둥근 상자. 앞면(-Z 또는 +Z)이 텍스처의 가운데
    def fn(U, V):
        b = (V - 0.5) * np.pi * 0.985; a = around(U); c = np.cos(b); x, z = sell(a, half[0], half[2], n); k = np.maximum(c, 0) ** (2 / n); return at[0] + x * k, at[1] + half[1] * np.sign(np.sin(b)) * np.abs(np.sin(b)) ** (2 / n), at[2] + z * k
    surf(part, fn, 24, 12, lambda P: tuple(np.full_like(P[0], q) for q in at))
def ribbon(role, pts, w, thick=0.045):  # 넓적한 끈
    pts = [Vector(p) for p in pts]; rings = []
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized(); out = Vector((0, 0, -1 if p.z < 0 else 1)) if abs(p.y) < 0.75 else Vector((0, 1, 0)) * 0.7 + Vector((0, 0, p.z)); out = (out - d * out.dot(d)).normalized(); side = d.cross(out).normalized(); rings.append([p - side * w - out * thick, p - side * w + out * thick * 0.4, p - side * w * 0.8 + out * thick, p + side * w * 0.8 + out * thick, p + side * w + out * thick * 0.4, p + side * w - out * thick])
    loft(role, rings)
geo('Backpack', 'UpperTorso'); blob('bag', (0, -0.15, 1.10), (0.74, 0.86, 0.40)); blob('bag', (0, -0.48, 1.42), (0.54, 0.38, 0.20))
for s in (-1, 1):
    ribbon('Dark', [(s * 0.74, y, front_z(0.74, y) - 0.15) for y in (-0.62, -0.4, -0.1, 0.2, 0.42, 0.6)] + [(s * 0.70, 0.82, -0.60), (s * 0.64, 1.0, -0.2), (s * 0.55, 1.0, 0.2), (s * 0.54, 0.80, 0.55), (s * 0.52, 0.55, 0.80)], 0.10); ribbon('Dark', [(s * 0.74, -0.62, front_z(0.74, -0.62) - 0.15), (s * 1.02, -0.72, -0.80), (s * 1.28, -0.80, -0.40), (s * 1.33, -0.85, 0.2), (s * 0.9, -0.85, 0.75)], 0.05)
    rbox('Metal', (0.25, 0.10, 0.04), (s * 0.74, 0.05, front_z(0.74, 0.05) - 0.205), 0.02); rbox('Metal', (0.25, 0.04, 0.04), (s * 0.74, -0.08, front_z(0.74, -0.08) - 0.205), 0.015)
tube('Dark', [(-0.16, 0.66, 1.08), (-0.12, 0.84, 1.1), (0.12, 0.84, 1.1), (0.16, 0.66, 1.08)], 0.045, 7)
geo('MiniBag', 'UpperTorso'); blob('bag', (-0.92, -1.16, -0.92), (0.36, 0.28, 0.17), 5.0); at = (-0.92, -1.14, -1.10)
pts = [(16 * math.sin(q) ** 3 / 17, (13 * math.cos(q) - 5 * math.cos(2 * q) - 2 * math.cos(3 * q) - math.cos(4 * q)) / 17) for q in (2 * math.pi * i / 26 for i in range(26))]
loft('Accent', [[(at[0] + x * k * 0.11, at[1] + y * k * 0.11, at[2] - dz) for x, y in pts] for k, dz in ((1, 0), (1, 0.03), (0.7, 0.06))])
P0 = [(0.62, 0.78), (0.42, 0.55), (0.15, 0.22), (-0.15, -0.15), (-0.45, -0.52), (-0.68, -0.86)]
ribbon('Main', [(0.60, 0.95, 0.15), (0.62, 0.93, -0.30)] + [(x, y, front_z(x, min(y, 0.7)) - 0.085) for x, y in P0] + [(-0.80, -0.95, -0.86)], 0.055); ribbon('Main', [(0.60, 0.95, 0.15), (0.55, 0.70, 0.66), (0.2, 0.2, 0.80), (-0.4, -0.45, 0.82), (-1.0, -0.86, 0.55), (-1.22, -0.98, 0.0), (-1.12, -0.98, -0.7)], 0.055)
chain('Metal', (-1.2, -1.0, -1.02), (-0.64, -1.0, -1.06), 0.34, 9, 0.05, 0.10)
