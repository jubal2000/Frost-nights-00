# 꾸미기의 날개. make_style_models.py 가 face_shapes.py 다음에 불러와 실행함
#   오른쪽 날개만 만들고 왼쪽은 뒤집어서 만듦. 다른 옷과 달리 몸에 맞춰 줄이지 않고 스터드 크기 그대로이고, (0, 0, 0)이 등에 붙는 자리. 뒤 +Z, 위 +Y, 바깥 +X
#   게임(ClothingView)이 두 날개를 (0, 0, 0)을 중심으로 천천히 퍼덕이게 함. 텍스처는 날개마다 한 장(Sheet_W01_Low, 1024)
import numpy as np
RECT['feather'] = ('Low', 0, 0, 256, 960); RECT['web'] = ('Low', 256, 0, 1024, 960)  # feather: 깃털이나 수정 하나, web: 날개 전체를 뒤에서 본 그림 (막과 나비 날개)
WEB = (-0.15, -1.55, 2.25, 1.45)  # web 의 그림이 덮는 자리 (x0, y0, x1, y1)
SWEEP = np.radians(24)  # 날개가 뒤로 젖혀진 각도
def fold(x, y, z=0.0): return (x * np.cos(SWEEP) - z * np.sin(SWEEP), y, x * np.sin(SWEEP) + z * np.cos(SWEEP))
def fix(part, V, F, UV): GEO[CUR[0]][CUR[1]].append(('fix', part, np.array([fold(*p) for p in V], float), F, UV))
def outward(V, F):  # 닫힌 모양의 면이 모두 바깥을 보게
    V = np.array(V, float); k = sum(np.dot(V[f[0]] - V[0], np.cross(V[f[i]] - V[0], V[f[i + 1]] - V[0])) for f in F for i in range(1, len(f) - 1)); return F if k > 0 else [f[::-1] for f in F]
def web_uv(x, y): return ((x - WEB[0]) / (WEB[2] - WEB[0]), (WEB[3] - y) / (WEB[3] - WEB[1]))
def feather(at, angle, length, w, z=0.0, bend=0.0, thick=0.022, n=9, tip=2.6):  # 끝이 둥근 깃털 하나. angle: 뻗는 방향(도, 0 이 바깥, -90 이 아래), bend: 끝으로 갈수록 휘는 각도
    V, UV, F = [], [], []; p = np.array(at, float); T = np.linspace(0, 1, n)
    for i, t in enumerate(T):
        a = np.radians(angle + bend * t); d = np.array([np.cos(a), np.sin(a)]); p = p + (d * length / (n - 1) if i else 0); s = np.array([-d[1], d[0]]); k = w * (0.45 + 0.55 * min(1, t / 0.35) ** 0.7) * max(0.0, 1 - t ** tip) ** 0.5 + 0.004; lift = 0.05 * np.sin(np.pi * t)
        for q, h, u in ((-1, 0, 0), (0, 1, 0.5), (1, 0, 1), (0, -1, 0.5)): V.append((*(p + s * q * k), z + lift + h * thick * (1 - 0.6 * t))); UV.append((0.04 + 0.92 * u, 0.02 + 0.96 * t))
    for i in range(n - 1): F += [(i * 4 + k, i * 4 + (k + 1) % 4, i * 4 + 4 + (k + 1) % 4, i * 4 + 4 + k) for k in range(4)]
    F += [(3, 2, 1, 0), tuple((n - 1) * 4 + k for k in range(4))]; fix('feather', V, outward(V, F), UV)
def bone(part, pts, radii, seg=8):  # 날개의 뼈대. pts: (x, y) 나 (x, y, z)
    P = np.array([(*p, 0.0)[:3] for p in pts], float); V, UV, F = [], [], []; n = len(P)
    for i in range(n):
        d = P[min(i + 1, n - 1)] - P[max(i - 1, 0)]; d /= np.linalg.norm(d); a = np.cross(d, (0, 0, 1)); a /= np.linalg.norm(a) + 1e-9; b = np.cross(d, a)
        for k in range(seg): q = 2 * np.pi * k / seg; V.append(P[i] + (a * np.cos(q) + b * np.sin(q)) * radii[i]); UV.append((0.5 + 0.3 * np.cos(q), 0.05 + 0.5 * i / n) if part == 'feather' else (0.5, 0.5))
    for i in range(n - 1): F += [(i * seg + k, i * seg + (k + 1) % seg, (i + 1) * seg + (k + 1) % seg, (i + 1) * seg + k) for k in range(seg)]
    F += [tuple(range(seg - 1, -1, -1)), tuple((n - 1) * seg + k for k in range(seg))]; fix(part, V, outward(V, F), UV)
def path(pts, n):  # 점들을 부드럽게 잇는 곡선
    P = np.array(pts, float); k = np.arange(len(P)); out = []
    for t in np.linspace(0, len(P) - 1, n):
        i = min(int(t), len(P) - 2); u = t - i; a, b, c, d = P[max(i - 1, 0)], P[i], P[i + 1], P[min(i + 2, len(P) - 1)]; out.append(0.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u ** 2 + (3 * b - a - 3 * c + d) * u ** 3))
    return np.array(out)

# ==== 깃털 날개: 위로 접힌 팔에서 긴 깃, 중간 깃, 짧은 깃이 겹겹이 늘어짐 ====
geo('WingFeather', 'UpperTorso'); ARM = path([(0.0, 0.0), (0.22, 0.42), (0.62, 0.80), (1.10, 0.84), (1.46, 0.60)], 41); on_arm = lambda t: tuple(ARM[int(round(np.clip(t, 0, 1) * 40))])
for i in range(12): t = i / 11; feather(on_arm(0.16 + 0.84 * t), -112 + 74 * t ** 1.25, 0.88 + 0.62 * np.sin(np.pi * (0.10 + 0.72 * t)), 0.125, 0.012 * (i % 2), bend=-10 + 6 * t)
for side in (1, -1):  # 앞뒤에 모두
    for i in range(11): t = i / 10; feather(on_arm(0.10 + 0.88 * t), -114 + 78 * t ** 1.2, 0.60 + 0.24 * np.sin(np.pi * t), 0.108, side * (0.045 + 0.008 * (i % 2)), bend=-8)
    for i in range(11): t = i / 10; feather(on_arm(0.05 + 0.93 * t), -116 + 84 * t ** 1.2, 0.36 + 0.12 * np.sin(np.pi * t), 0.092, side * (0.082 + 0.006 * (i % 2)), bend=-6)
    for i in range(12): t = i / 11; feather(on_arm(0.98 * t), -112 + 92 * t, 0.20 + 0.04 * np.sin(np.pi * t), 0.074, side * 0.108)
bone('feather', ARM[::4], np.interp(np.linspace(0, 1, 11), (0, 0.3, 0.8, 1), (0.085, 0.10, 0.085, 0.045)))

# ==== 박쥐 날개: 둥글게 굽은 뼈 사이의 막 ====
geo('WingBat', 'UpperTorso'); WRIST = (0.62, 0.86)
FINGERS = [path(p, 13) for p in ([WRIST, (1.25, 1.02), (1.95, 0.55)], [WRIST, (1.22, 0.55), (1.66, -0.28)], [WRIST, (0.92, 0.15), (1.02, -0.78)], [WRIST, (0.50, 0.10), (0.30, -0.72)], [WRIST, (0.24, 0.42), (0.0, -0.10)])]
for f, g in zip(FINGERS, FINGERS[1:]):  # 두 뼈 사이의 막. 끝이 안쪽으로 둥글게 파임
    n, m = 13, 9; V, UV, F = [], [], []
    for h in (1, -1):
        for i in range(n):
            for j in range(m):
                t = j / (m - 1); k = (i / (n - 1)) * (1 - 0.20 * np.sin(np.pi * t)) * 12; a = min(int(k), 11); u = k - a; p = (f[a] * (1 - u) + f[a + 1] * u) * (1 - t) + (g[a] * (1 - u) + g[a + 1] * u) * t; V.append((*p, 0.06 * np.sin(np.pi * t) * i / n + h * 0.008)); UV.append(web_uv(*p))
    size = n * m
    for i in range(n - 1):
        for j in range(m - 1): q = (i * m + j, i * m + j + 1, (i + 1) * m + j + 1, (i + 1) * m + j); F += [q, tuple(size + k for k in q[::-1])]
    a = np.array([fold(*p) for p in V]); q = F[(n - 2) * (m - 1) * 2]; up = np.cross(a[q[1]] - a[q[0]], a[q[2]] - a[q[0]]); F = F if up[2] > 0 else [f_[::-1] for f_ in F]
    edge = [(n - 1) * m + j for j in range(m)]; flip = up[2] > 0; F += [(b, a_, a_ + size, b + size) if flip else (a_, b, b + size, a_ + size) for a_, b in zip(edge, edge[1:])]; fix('web', V, F, UV)
bone('role:Dark', path([(0, 0), (0.18, 0.50), WRIST], 9), np.linspace(0.075, 0.062, 9))
for f in FINGERS[:4]: bone('role:Dark', f[::2], np.linspace(0.052, 0.020, 7))
bone('role:Trim', path([WRIST, (0.60, 1.02), (0.70, 1.14)], 5), (0.055, 0.05, 0.042, 0.032, 0.022))  # 손목의 둥근 발톱

# ==== 나비 날개: 위와 아래의 잎 두 장. 무늬는 텍스처 ====
LOBES = {'up': ((0.02, 0.10), [(-26, 1.10), (-8, 1.55), (14, 1.92), (32, 1.98), (50, 1.60), (68, 1.05), (88, 0.42)]), 'low': ((0.02, 0.02), [(-104, 0.55), (-88, 1.08), (-72, 1.45), (-56, 1.38), (-40, 1.30), (-24, 1.16), (-6, 0.72)])}
def lobe_r(which, a):  # 이 방향(도)의 가장자리까지의 거리
    A, R = zip(*LOBES[which][1]); fine = path(list(zip(A, R)), 121); return np.interp(a, fine[:, 0], fine[:, 1]) * (1 + 0.018 * np.sin(np.radians(a) * 22))
geo('WingButterfly', 'UpperTorso')
for which, z in (('low', -0.02), ('up', 0.03)):
    (cx, cy), table = LOBES[which]; n, m = 41, 9; V, UV, F = [], [], []; A = np.linspace(table[0][0], table[-1][0], n)
    for h in (1, -1):
        for a in A:
            for j in range(m): r = float(lobe_r(which, a)) * j / (m - 1); x, y = cx + r * np.cos(np.radians(a)), cy + r * np.sin(np.radians(a)); V.append((x, y, z + 0.10 * (j / (m - 1)) ** 2 * np.sin(np.radians(a) * 3) * 0.5 + h * 0.012)); UV.append(web_uv(x, y))
    size = n * m
    for i in range(n - 1):
        for j in range(m - 1): q = (i * m + j, i * m + j + 1, (i + 1) * m + j + 1, (i + 1) * m + j); F += [q, tuple(size + k for k in q[::-1])]
    ring = [i * m + m - 1 for i in range(n)] + list(range((n - 1) * m + m - 2, -1 + (n - 1) * m, -1)); F += [(b, a, a + size, b + size) for a, b in zip(ring, ring[1:])]; fix('web', V, F, UV)

# ==== 수정 날개: 부채처럼 펼쳐진 얼음 조각 ====
geo('WingCrystal', 'UpperTorso')
def shard(at, angle, length, w, z=0.0):  # 양 끝이 좁은 육각기둥
    d = np.array([np.cos(np.radians(angle)), np.sin(np.radians(angle))]); s = np.array([-d[1], d[0]]); V, UV, F = [], [], []
    for t, k in ((0, 0.25), (0.16, 0.72), (0.70, 1.0), (0.93, 0.42), (1.0, 0.08)):
        for i in range(6): q = np.pi * i / 3; p = np.array(at) + d * length * t + s * np.cos(q) * w * k; V.append((*p, z + np.sin(q) * w * k * 0.62)); UV.append((0.10 + 0.13 * i + 0.06, 0.02 + 0.96 * t))
    for j in range(4): F += [(j * 6 + i, j * 6 + (i + 1) % 6, j * 6 + 6 + (i + 1) % 6, j * 6 + 6 + i) for i in range(6)]
    F += [(5, 4, 3, 2, 1, 0), tuple(24 + i for i in range(6))]; F = outward(V, F)
    for f in F: k = len(V); pts = [V[i] for i in f]; uv = [UV[i] for i in f]; face_uv = [(0.16 + 0.12 * (F.index(f) % 6) + 0.03 * (n % 2), b) for n, (a, b) in enumerate(uv)]; FACES3.append((pts, face_uv))
FACES3 = []
for i, (a, l, w) in enumerate(((68, 1.55, 0.125), (47, 1.90, 0.15), (26, 1.85, 0.145), (5, 1.55, 0.13), (-18, 1.30, 0.12), (-44, 1.12, 0.11), (-72, 0.95, 0.095))): shard((0.16 * np.cos(np.radians(a)), 0.05 + 0.16 * np.sin(np.radians(a))), a, l, w, 0.03 * (i % 2))
for a, l, w in ((58, 0.95, 0.075), (36, 1.10, 0.08), (15, 1.0, 0.08), (-7, 0.85, 0.07), (-31, 0.75, 0.065), (-58, 0.62, 0.06)): shard((0.10 * np.cos(np.radians(a)), 0.05 + 0.10 * np.sin(np.radians(a))), a, l, w, 0.12)
V, F, UV = [], [], []
for pts, uv in FACES3: F.append(tuple(range(len(V), len(V) + len(pts)))); V += pts; UV += uv  # 면마다 따로 칠해서 각이 또렷하게
fix('feather', V, F, UV)

# ==== 날개마다의 모양과 색 ====
WINGS = {'W01': ('WingFeather', ('DDE6F2', 'FFFFFF', 'B9C9DE')), 'W02': ('WingFeather', ('17161D', '34323F', '5B4E78')), 'W03': ('WingBat', ('3A1D4A', '8E3F86', 'E07FB4')), 'W04': ('WingButterfly', ('F7B4D0', 'FFE3EE', '7A2F56')), 'W05': ('WingCrystal', ('5FA9DC', 'BDE8FA', 'FFFFFF')), 'W06': ('WingButterfly', ('2C4FA8', '7FD0F2', '10142E'))}
WING_ROLES = {'W03': {'Dark': '2A1636', 'Trim': 'E9D9E6'}}
for id, (g, colors) in WINGS.items(): SETS[id] = dict(slots={'Wings': [g]}, Top={}, Low={}, TopRoles=ROLE, LowRoles={**ROLE, **WING_ROLES.get(id, {})})
def paint_wing(id, part, w, h):
    U, V = np.meshgrid((np.arange(w) + 0.5) / w, (np.arange(h) + 0.5) / h); g, (one, two, three) = WINGS[id]; r = np.random.RandomState(4); base_ = np.ones((h, w, 3)) * rgb(one)
    if part == 'feather' and g == 'WingFeather':
        x = np.abs(U * 2 - 1); img = mix(base_, smooth(0.05, 0.75, V), two); barb = np.interp((V * 46 - x * 5.5) % 46, np.arange(47), r.uniform(-1, 1, 47)); img = img * (1 + 0.05 * barb + 0.03 * np.sin((V * 70 - x * 9) * 2 * np.pi))[..., None]
        img = mix(img, 0.55 * smooth(0.62, 1.0, x), three); img = mix(img, 0.45 * smooth(0.22, 0.0, V), three); img = mix(img, 0.6 * smooth(0.90, 1.0, V), three); return clip(mix(img, 0.75 * smooth(0.075, 0.02, x) * smooth(0.95, 0.75, V), three if id == 'W01' else '6E6788'))
    if part == 'feather' and g == 'WingCrystal':
        band = np.floor(U * 8) % 2; img = mix(base_, smooth(0.0, 0.85, V), two); img = mix(img, 0.20 * band, three); img = mix(img, 0.75 * smooth(0.80, 1.0, V), three); streak = np.interp(V * 9 + U * 5, np.arange(16), r.uniform(0, 1, 16)); img = mix(img, 0.35 * smooth(0.72, 0.95, streak), three); return clip(mix(img, 0.35 * smooth(0.15, 0.0, V), '2F6FA8'))
    if part == 'feather': return base_
    X, Y = WEB[0] + U * (WEB[2] - WEB[0]), WEB[3] - V * (WEB[3] - WEB[1])
    if g == 'WingBat':
        d = np.hypot(X - WRIST[0], Y - WRIST[1]); img = mix(base_, smooth(0.1, 1.5, d), two); img = mix(img, 0.65 * smooth(1.0, 1.9, d), three); a = np.arctan2(Y - WRIST[1], X - WRIST[0])
        vein = np.abs(((a * 7.5 + 0.35 * np.sin(d * 7)) % 1) - 0.5); return clip(mix(img, 0.35 * smooth(0.10, 0.02, vein * d) * smooth(0.15, 0.4, d), one))
    img = base_.copy()
    for which in ('low', 'up'):  # 나비: 뿌리에서 가장자리로 밝아지고, 짙은 테두리에 흰 점과 날개맥
        (cx, cy), table = LOBES[which]; a = np.degrees(np.arctan2(Y - cy, X - cx)); d = np.hypot(X - cx, Y - cy); f = d / np.maximum(lobe_r(which, np.clip(a, table[0][0], table[-1][0])), 0.05); inside = (a > table[0][0] - 3) & (a < table[-1][0] + 3) & (f < 1.08)
        q = mix(np.ones_like(img) * rgb(one), smooth(0.10, 0.70, f), two); count = 6; s = (a - table[0][0]) / (table[-1][0] - table[0][0]) * count; cell = np.abs((s % 1) - 0.5) * 2; wave = 0.80 - 0.05 * (1 - cell ** 2) * -1
        q = mix(q, 0.55 * smooth(0.45, 0.75, f) * smooth(0.95, 0.5, cell), one); q = mix(q, cover(f * -1 + wave, 0.02), three); q = mix(q, 0.9 * cover((1 - cell) * d * 0.28 - 0.016, 0.008) * smooth(0.12, 0.3, f), three)
        q = mix(q, cover(np.hypot((s % 1 - 0.5) * d * 0.30, (f - 0.905) * d) - 0.042, 0.012), 'FFFFFF'); q = mix(q, cover(np.hypot((s % 1 - 0.5) * d * 0.30, (f - 0.60) * d * 0.55) - 0.055, 0.02), 'FFFFFF' if id == 'W04' else 'C9F1FF'); img = np.where(inside[..., None], q, img)
    return clip(img)
