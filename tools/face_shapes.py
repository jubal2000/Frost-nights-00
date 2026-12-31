# 얼굴(머리, 눈, 눈썹, 입, 볼)과 꾸미기 헤어의 모양과 색. make_style_models.py 가 style_shapes.py 다음에 불러와 실행함
#   좌표는 표준 R15 몸의 머리 가운데가 (0, 0, 0). 앞 -Z, 위 +Y, 오른쪽 +X. 게임에서는 0.9배쯤으로 줄여서 입힘
#   얼굴은 가짜 세트 'Face' 로 냄: 칸 M(남)·F(여)의 눈과 눈썹, Mouth...(고를 수 있는 입)·Skin(피부색을 칠하는 머리)·Blush(반투명한 볼)
#   헤어는 모양마다 둘: HairShag(정수리에서 끝까지 이어지는 온전한 머리)와 HairShagLow(모자 아래로 보이는 부분). 둘 중 하나만 그림 (StyleCatalog 의 IsHairShown)
#   얼굴에 쓰는 일반 장비(고글, 마스크, 바라클라바)는 눈높이 EYE_Y 에 맞게 게임이 조금 내려서 그림 (ClothingView 의 FACE_FITS. 눈의 자리나 크기를 바꾸면 함께 맞출 것)
import numpy as np
RECT['hair'] = ('Hair', 0, 0, 1024, 960);  # 헤어는 세트마다 전용 장(1024)을 씀
RECT['eyeM'] = RECT['eyeF'] = ('Low', 0, 0, 448, 448)
def put_uv(part, verts, faces, uvs): GEO[CUR[0]][CUR[1]].append(('uv', part, np.array(verts, float), [tuple(f) for f in faces], np.array(uvs, float)))  # uvs: 꼭짓점마다의 자리 (왼쪽 위가 0, 0)

# ==== 머리: 통통한 볼과 넓고 둥근 턱 ====
CROWN, WIDEST, CHIN, HX, HZ, SQUARE = 0.52, -0.13, -0.585, 0.585, 0.565, 2.35
def head_size(y):  # 높이마다의 폭과 두께의 절반
    up = clip((y - WIDEST) / (CROWN - WIDEST)); down = clip((WIDEST - y) / (WIDEST - CHIN)); k = (1 - up ** 2.4) ** (1 / 2.4)
    return HX * k * (1 - down ** 3.0) ** 0.50, HZ * k * (1 - down ** 3.2) ** 0.48
def face_z(x, y):  # 얼굴 앞면의 자리
    hx, hz = head_size(np.asarray(y, float)); return -hz * (1 - clip(np.abs(x) / hx, 0, 0.98) ** SQUARE) ** (1 / SQUARE)
NOSE_Y = -0.285
geo('Head', 'Head')
def _head():
    rings, seg = [], 44
    for q in np.linspace(0.02, np.pi - 0.02, 34): y = (CROWN + CHIN) / 2 + (CROWN - CHIN) / 2 * np.cos(q); hx, hz = head_size(y); t = np.arange(seg) / seg * 2 * np.pi; x, z = sell(t, hx, hz, SQUARE); rings.append([(a, y, b) for a, b in zip(x, z)])
    loft('Skin', rings)
    for s in (-1, 1):  # 귀
        rings = []
        for q in np.linspace(0.05, np.pi - 0.05, 9): t = np.arange(14) / 14 * 2 * np.pi; r = np.sin(q); rings.append([(s * (0.548 + 0.04 * np.cos(a) * r + 0.02 * np.cos(q)), -0.12 + 0.125 * np.cos(q), 0.03 + 0.085 * np.sin(a) * r) for a in t])
        loft('Skin', rings)
    rings = []  # 코: 그늘만 살짝 지는 작은 언덕
    for q in np.linspace(0.05, np.pi - 0.05, 9): t = np.arange(14) / 14 * 2 * np.pi; y = NOSE_Y + 0.036 * np.cos(q); rings.append([(0.030 * np.cos(a) * np.sin(q), y, float(face_z(0, y)) + 0.024 + 0.030 * np.sin(a) * np.sin(q)) for a in t])
    loft('Skin', rings)
_head()

# ==== 눈, 눈썹 ====
EYE_X, EYE_Y = 0.278, -0.150
EYES = {'M': dict(w=0.106, up=0.085, down=0.083), 'F': dict(w=0.115, up=0.096, down=0.090)}
IRIS = (-0.07, 0.03, 0.83, 1.00)  # 눈동자의 가운데 x, y 와 반지름 x, y (눈의 크기에 견준 비율)
MOUTH_Y, BLUSH_LAYERS = -0.412, 7
def on_face(pts, lift): return [(x, y, float(face_z(x, y)) - lift) for x, y in pts]
def patch(role, outline, lift, uv=None, rings=7, sides=(1, -1)):  # 얼굴에 붙은 얇은 조각. outline: 둘레의 점 (오른쪽 눈 기준). sides: 양쪽에 하나씩, (1,)이면 하나만
    c = np.mean(outline, 0); n = len(outline); pts = [tuple(c)] + [tuple(c + (np.array(p) - c) * k / rings) for k in range(1, rings + 1) for p in outline]; faces = [(0, 1 + (i + 1) % n, 1 + i) for i in range(n)]
    for k in range(rings - 1): a, b = 1 + k * n, 1 + (k + 1) * n; faces += [(a + i, a + (i + 1) % n, b + (i + 1) % n, b + i) for i in range(n)]
    for s in sides:
        P = [Vector(p) for p in on_face([(x * s, y) for x, y in pts], lift)]; F = faces; f = F[0]; normal = (P[f[1]] - P[f[0]]).cross(P[f[2]] - P[f[0]])
        flat = [f_ if len(f_) == 3 else f_ for f_ in F]; good = normal.z < 0
        first = [f_ if good else f_[::-1] for f_ in flat[:n]]; f = flat[n] if len(flat) > n else None; more = []
        if f: q = (P[f[1]] - P[f[0]]).cross(P[f[2]] - P[f[0]]); more = [f_ if q.z < 0 else f_[::-1] for f_ in flat[n:]]
        put_uv(uv or 'role:' + role, P, first + more, [uv_eye(x, y) for x, y in pts] if uv else [(0.5, 0.5)] * len(pts))
def stroke(role, path, widths, lift):  # 얼굴에 그은 굵은 선. path: (x, y) 들 (오른쪽 기준)
    path = np.array(path, float); d = np.gradient(path, axis=0); d /= np.linalg.norm(d, axis=1, keepdims=True) + 1e-9; side = np.stack([-d[:, 1], d[:, 0]], 1); w = np.array(widths)[:, None]; n = len(path); pts = np.concatenate([path + side * w, path, path - side * w])
    F = [(k * n + i, k * n + i + 1, (k + 1) * n + i + 1, (k + 1) * n + i) for k in range(2) for i in range(n - 1)]
    for s in (1, -1):
        P = [Vector(p) for p in on_face([(x * s, y) for x, y in pts], lift)]; q = sum(((P[f[1]] - P[f[0]]).cross(P[f[2]] - P[f[0]]).z for f in F)); put_uv('role:' + role, P, F if q < 0 else [f[::-1] for f in F], [(0.5, 0.5)] * len(P))
def curve(pts, n=16): return np.array(_bezier(pts, n))
def _bezier(pts, n):
    out = []
    for t in np.linspace(0, 1, n):
        q = [np.array(p, float) for p in pts]
        while len(q) > 1: q = [a * (1 - t) + b * t for a, b in zip(q, q[1:])]
        out.append(q[0])
    return out
for kind, e in EYES.items():
    geo('Face' + kind, 'Head'); w, up, down = e['w'], e['up'], e['down']; cx, cy = EYE_X, EYE_Y; ts = np.arange(40) / 40 * 2 * np.pi
    def uv_eye(x, y, w=w, up=up, down=down): return (0.5 + (x - EYE_X) / w * 0.46, 0.5 - (y - EYE_Y) / (up if y > EYE_Y else down) * 0.46)
    def edge(t):  # 눈의 둘레 (t: 각도, 0 이 바깥쪽 끝). 위는 둥근 아치, 아래는 조금 납작하고, 바깥쪽 끝이 살짝 처짐
        c, q = np.cos(t), np.sin(t); return cx + w * np.sign(c) * abs(c) ** 0.86, cy + (up * abs(q) ** 0.90 if q > 0 else -down * abs(q) ** 0.84) - 0.010 * c
    def iris(t):  # 눈동자의 둘레. 흰자는 없고 눈동자만 얼굴에 붙이므로 그 둘레에는 피부색이 그대로 보임
        y = IRIS[1] + IRIS[3] * 0.985 * np.sin(t); return cx + w * (IRIS[0] + IRIS[2] * 0.985 * np.cos(t)), cy + y * (up if y > 0 else down)
    patch('', [iris(t) for t in ts], 0.006, 'eye' + kind)
    along = lambda a, b, n, out=0.0, lift=0.0: [(x + (x - cx) * out, y + (y - cy) * out + lift) for x, y in (edge(t) for t in np.linspace(a, b, n))]; swell = lambda n, p=0.7: np.sin(np.linspace(0.12, np.pi - 0.12, n)) ** p
    # 윗눈꺼풀: 눈의 둘레를 따라가는 가는 선. 바깥쪽이 조금 더 두꺼움
    stroke('Black', along(np.pi * 0.985, -0.10, 26, 0.02), (0.0098 if kind == 'F' else 0.0106) * swell(26, 0.6) * np.linspace(0.65, 1.25, 26), 0.012)
    stroke('Trim', along(np.pi * 0.90, 0.10, 20, 0.10, 0.018), 0.0048 * swell(20), 0.009)  # 쌍꺼풀
    stroke('Red', along(-0.10, -np.pi * 0.80, 20, 0.015), 0.0042 * swell(20), 0.010)  # 아랫눈꺼풀
    if kind == 'F':  # 바깥쪽의 짧은 속눈썹
        for t, long_ in ((0.10, 0.040), (0.42, 0.037), (0.74, 0.027)): x, y = edge(t); q = t * 0.75 + 0.22; stroke('Black', curve([(x, y), (x + long_ * 0.6 * np.cos(q - 0.25), y + long_ * 0.6 * np.sin(q - 0.25)), (x + long_ * np.cos(q), y + long_ * np.sin(q) + 0.006)], 8), 0.0075 * (1 - np.linspace(0, 1, 8) ** 1.5) + 0.0012, 0.013)
    stroke('Dark', curve([(cx - 0.075, cy + up + 0.090), (cx + 0.012, cy + up + 0.119), (cx + 0.106, cy + up + 0.066)], 14), (0.0068 if kind == 'F' else 0.0105) * swell(14), 0.008)  # 눈썹: 가늘고 바깥쪽이 처져 순한 느낌
# 입: 고를 수 있는 모양마다 모델 하나 (StyleCatalog 의 Mouths 와 같은 이름). 색은 아래 LowRoles 의 Lace(선), MetalDark(입안), Pink(혀), White(이)
def lip(pts, wide=0.0052, n=12): stroke('Lace', curve(pts, n), np.linspace(0.75, 1, n) * wide * np.minimum(1, np.linspace(3.2, 0.3, n)), 0.0095)  # 오른쪽 반만 그리면 뒤집어서 이음
def opened(w, up, down, tongue=0.55, teeth=False):  # 벌린 입: 윗선은 거의 곧고 아래는 둥글게. 안에 혀와 이
    t = np.arange(36) / 36 * 2 * np.pi; ring = lambda k, a, b, y=0.0: [(k * w * np.sign(np.cos(q)) * abs(np.cos(q)) ** 0.85, MOUTH_Y + y + (a if np.sin(q) > 0 else b) * np.sin(q)) for q in t]
    patch('Lace', ring(1.10, up + 0.006, down + 0.006), 0.006, rings=4, sides=(1,)); patch('MetalDark', ring(1, up, down), 0.0075, rings=4, sides=(1,))
    if tongue: patch('Pink', ring(0.62, down * 0.36, down * 0.40, -down * 0.52), 0.009, rings=3, sides=(1,))
    if teeth: patch('White', ring(0.80, up * 0.75, down * 0.22), 0.009, rings=3, sides=(1,))
geo('MouthSmile', 'Head'); lip([(-0.002, MOUTH_Y), (0.033, MOUTH_Y - 0.004), (0.060, MOUTH_Y + 0.015)])
geo('MouthFlat', 'Head'); lip([(-0.002, MOUTH_Y), (0.030, MOUTH_Y), (0.052, MOUTH_Y - 0.001)])
geo('MouthLaugh', 'Head'); opened(0.085, 0.012, 0.078)
geo('MouthGrin', 'Head'); opened(0.090, 0.020, 0.050, 0, True)
geo('MouthCat', 'Head'); lip([(-0.001, MOUTH_Y + 0.012), (0.010, MOUTH_Y - 0.030), (0.048, MOUTH_Y - 0.026), (0.058, MOUTH_Y + 0.014)], 0.0058, 16)
geo('MouthSad', 'Head'); lip([(-0.002, MOUTH_Y + 0.010), (0.032, MOUTH_Y + 0.012), (0.056, MOUTH_Y - 0.014)])
geo('MouthOh', 'Head'); opened(0.034, 0.036, 0.042, 0)
geo('MouthTongue', 'Head'); patch('Lace', [(0.036 * np.cos(q), MOUTH_Y - 0.010 + 0.060 * min(np.sin(q), 0.1)) for q in np.arange(28) / 28 * 2 * np.pi], 0.006, rings=3, sides=(1,)); patch('Pink', [(0.030 * np.cos(q), MOUTH_Y - 0.010 + 0.052 * min(np.sin(q), 0.1)) for q in np.arange(28) / 28 * 2 * np.pi], 0.0080, rings=3, sides=(1,)); lip([(-0.002, MOUTH_Y), (0.040, MOUTH_Y - 0.006), (0.072, MOUTH_Y + 0.018)], 0.0060)
geo('MouthFang', 'Head'); patch('White', [(0.026, MOUTH_Y + 0.001), (0.038, MOUTH_Y - 0.036), (0.045, MOUTH_Y - 0.036), (0.057, MOUTH_Y + 0.010)], 0.0085, rings=2); lip([(-0.002, MOUTH_Y), (0.036, MOUTH_Y - 0.004), (0.070, MOUTH_Y + 0.018)], 0.0058)
geo('Blush', 'Head')
for i, k in enumerate(np.linspace(1.0, 0.25, BLUSH_LAYERS)): patch('Skin', [(0.345 + 0.150 * k * np.cos(t), -0.325 + 0.080 * k * np.sin(t)) for t in np.arange(28) / 28 * 2 * np.pi], 0.0022 + 0.0005 * i, rings=3)  # 얇은 겹을 여러 장 겹쳐 가장자리가 번진 것처럼

# ==== 안경: 렌즈가 얼굴의 곡면을 따라가고, 다리는 귀 위로 머리에 붙음 ====
GLASSES_GAP = 0.052  # 얼굴과 안경 사이 (속눈썹이 뚫고 나오지 않을 만큼만)
def glasses(name, big):
    geo(name, 'Head'); w, h = (0.215, 0.155) if big else (0.185, 0.135); level = EYE_Y + 0.005; at = lambda x, y, more=0.0: (x, y, float(face_z(x * 0.88, y * 0.6 + level * 0.4)) - GLASSES_GAP - more)
    def rim(s, k, more=0.0): return [at(s * EYE_X + w * k * np.sign(np.cos(q)) * abs(np.cos(q)) ** 0.75, level + h * k * np.sign(np.sin(q)) * abs(np.sin(q)) ** 0.75, more) for q in np.arange(22) / 22 * 2 * np.pi]
    side = lambda y, z: 0.022 + float(head_size(np.array(y))[0]) * (1 - min(0.999, abs(z) / float(head_size(np.array(y))[1])) ** SQUARE) ** (1 / SQUARE)  # 머리 옆면의 자리
    for s in (-1, 1):
        tube('Trim', rim(s, 1), 0.028, 7, True); loft('Glass', [rim(s, 0.97, -0.005), rim(s, 0.97, 0.005), rim(s, 0.6, 0.012)]); start = at(s * (EYE_X + w), level + 0.03)
        tube('Trim', [start] + [(s * max(side(y, z), abs(start[0]) if z < -0.3 else 0), y, z) for y, z in ((level + 0.032, -0.32), (level + 0.036, -0.20), (level + 0.042, -0.05), (level + 0.045, 0.08))], 0.022, 6)
    x = EYE_X - w; tube('Trim', [at(-x, level + 0.03), at(0, level + 0.05, 0.008), at(x, level + 0.03)], 0.022, 6)
glasses('Sunglasses', True)

# 고를 수 있는 눈: 번호(StyleCatalog 의 Faces 와 같은 순서와 이름) → (위쪽, 가운데, 아래쪽, 테두리와 눈동자의 색). Star 는 별빛이 도는 눈, Flat 은 반사광 없이 평평하고 진한 눈
EYE_COLORS = {
    '01': ('1B1230', '463768', '9080BE', '140D22'), '02': ('0F1A3A', '274A8C', '7FA8E6', '0A1026'), '03': ('123247', '2F84A8', '9BDDF0', '0B2030'), '04': ('0C2E2E', '1F7A72', '86D8C6', '071E1E'), '05': ('12291A', '2F6B3C', '93CF8E', '0A1A10'),
    '06': ('3A1F08', 'A8641A', 'F2C35E', '241204'), '07': ('24140E', '5E3A28', 'B98562', '160B07'), '08': ('360C14', '96222F', 'EE7F78', '20060B'), '09': ('3A1430', 'B04A82', 'F6A9CC', '240A1D'), '10': ('16181E', '464C5A', 'A9B2C2', '0C0D11'),
}
FACES = [kind + n for kind in ('Star', 'Flat') for n in EYE_COLORS]  # 처음 것(Star01)이 기본이고 'Face' 장에 그림. 나머지는 'FaceStar02' 처럼 한 장씩
def paint_eye(face, w, h):  # 눈 한쪽의 그림 (직접 그림)
    X, Y = np.meshgrid((np.arange(w) + 0.5) / w * 2 - 1, 1 - (np.arange(h) + 0.5) / h * 2); X, Y = X / 0.92, Y / 0.92; soft = 0.03; top, middle, low_, ring_ = EYE_COLORS[face[4:]]
    ix, iy, rx, ry = IRIS; d = np.hypot((X - ix) / rx, (Y - iy) / ry); ang = np.arctan2(Y - iy, X - ix); r = np.random.RandomState(7)
    img = plain(types.SimpleNamespace(x=X), ring_)  # 눈동자의 바깥은 게임에 나오지 않음. 가장자리에 밝은 색이 비치지 않게 테두리의 색으로 채움
    if face[:4] == 'Flat':  # 그러데이션과 반짝임 없이 색을 또렷하게 나눠 칠함
        half = cover(0.10 - (Y - iy) - 0.16 * ((X - ix) / rx) ** 2, soft)[..., None]  # 위쪽 절반은 더 진하게
        img = mix(img, cover(d - 1, soft), ring_); img = mix(img, cover(d - 0.90, soft), rgb(middle) * (1 - half) + rgb(top) * half)
        return clip(mix(img, cover(np.hypot((X - ix) / 0.36, (Y - iy - 0.02) / 0.46) - 1, soft * 2), ring_))
    pale = lambda k: rgb(low_) * (1 - k) + k; t = clip((iy + ry * 0.75 - Y) / (ry * 1.7))[..., None]; iris = np.where(t < 0.5, rgb(top) + (rgb(middle) - rgb(top)) * smooth(0, 0.5, t), rgb(middle) + (rgb(low_) - rgb(middle)) * smooth(0.5, 1.0, t))
    ray = np.interp(ang, np.linspace(-np.pi, np.pi, 72), np.append(q := r.uniform(-1, 1, 71), q[0])); iris = iris * (1 + 0.20 * ray * smooth(0.35, 0.85, d))[..., None]
    img = mix(img, cover(d - 1, soft), clip(iris)); img = mix(img, 0.85 * smooth(0.80, 1.0, d) * cover(d - 1.01, soft), ring_)
    img = mix(img, 0.90 * cover(np.hypot((X - ix) / 0.34, (Y - iy - 0.02) / 0.42) - 1, 0.35), ring_)  # 눈동자
    img = mix(img, 0.55 * cover(np.hypot((X - ix) / 0.52, (Y - iy + 0.60) / 0.20) - 1, 0.8), pale(0.35))  # 아래쪽에 고인 빛
    img = mix(img, 0.35 * cover(np.hypot((X - ix + 0.36) / 0.22, (Y - iy + 0.12) / 0.34) - 1, 0.9), pale(0.15))
    def star(x, y, size, k=1.0):  # 네 갈래로 빛나는 별과 그 둘레의 은은한 빛
        a, b = np.abs(X - x) / size, np.abs(Y - y) / size; return clip(cover(a ** 0.55 + b ** 0.55 - 1, 0.10) + 0.9 * cover(np.hypot(a, b) - 0.30, 0.16) + 0.35 * np.exp(-(np.hypot(a, b) / 0.7) ** 2)) * k
    for x, y, size, k in ((-0.30, 0.36, 0.30, 1), (0.36, -0.34, 0.17, 0.95), (0.02, 0.56, 0.12, 0.9), (-0.52, 0.02, 0.10, 0.85), (0.30, 0.24, 0.09, 0.8), (-0.30, -0.44, 0.09, 0.8), (0.05, -0.62, 0.08, 0.7)): img = mix(img, star(x, y, size, k) * cover(d - 0.98, soft), 'FFFFFF')
    img = mix(img, 0.45 * smooth(0.62, 1.0, Y + 0.12 * X ** 2), ring_)  # 속눈썹의 그늘
    return clip(img)

# ==== 헤어 ====
SPLIT = set()  # 오른쪽과 왼쪽의 색이 다를 수 있는 헤어. 가닥 그림 8개 가운데 앞의 4개는 왼쪽, 뒤의 4개는 오른쪽에만 씀
COLUMNS = 8  # 머리 텍스처에 나란히 그린 가닥 그림의 수. 가닥마다 하나를 무작위로 골라 써서 같은 무늬가 되풀이되지 않게 함
def line_noise(r, u, v, count, bend=0.0, rows=5):  # 세로로 긴 결. u, v: 자리(0~1), count: 가로의 결 수, bend: 결이 옆으로 휘는 정도, rows: 위아래로 달라지는 마디 수
    shift = np.interp(v[:, 0] * 6, np.arange(8), r.uniform(-1, 1, 8))[:, None] * bend; x = clip(u + shift, 0, 0.9999) * count; g = r.uniform(-1, 1, (rows + 2, count + 2)); y = v * rows; i, j = x.astype(int), y.astype(int); fx, fy = x - i, y - j; fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy)
    return (g[j, i] * (1 - fx) + g[j, i + 1] * fx) * (1 - fy) + (g[j + 1, i] * (1 - fx) + g[j + 1, i + 1] * fx) * fy
def paint_strand(root, tip, w, h, seed):  # 가닥 하나의 그림. 가로: 가닥의 폭, 세로: 뿌리에서 끝까지
    r = np.random.RandomState(seed); U, V = np.meshgrid((np.arange(w) + 0.5) / w, (np.arange(h) + 0.5) / h); root, tip = rgb(root), rgb(tip); light = float(tip.mean())
    clump = line_noise(r, U, V, 5, 0.05, 2); wide = line_noise(r, U, V, 13, 0.035, 3); fine = line_noise(r, U, V, 38, 0.02, 5); thin = line_noise(r, U, V, 90, 0.012, 7)
    t = clip(V * 1.1 - 0.06 + 0.09 * wide + 0.05 * fine)[..., None]; c = root * (1 - t) + tip * t  # 결마다 뿌리의 색이 내려온 길이가 다름
    warm = np.array([1.05, 1.0, 0.93]); c = c * warm ** (wide * 0.8 + fine * 0.5)[..., None]  # 결마다 색이 조금씩 다름
    k = 1 + 0.10 * clump + 0.10 * wide + 0.12 * fine + 0.08 * thin; k -= 0.22 * smooth(0.30, 0.75, -wide - 0.35 * fine) + 0.12 * smooth(0.35, 0.8, -fine)  # 가닥 사이의 어두운 틈
    k *= 1 - 0.24 * np.abs(U * 2 - 1) ** 3.5; k *= 1 - 0.14 * smooth(0.22, 0, V)
    at = 0.35 + 0.050 * wide + 0.030 * fine + 0.018 * thin; size = 0.075 + 0.03 * clump; ring = np.exp(-((V - at) / size) ** 2) * smooth(-0.35, 0.55, fine + 0.5 * thin + 0.3 * wide)  # 윤기: 매끈한 띠가 아니라 결마다 끊기고 높이가 다름
    low = 0.45 * np.exp(-((V - 0.72 - 0.06 * wide) / 0.09) ** 2) * smooth(0.0, 0.7, fine + 0.4 * thin); glow = (ring + low)[..., None]
    return clip(c * k[..., None] + glow * (0.05 + 0.15 * light) * (0.45 + tip / max(light, 0.12) * 0.55))
def paint_hair(root, tip, w, h, root2=None, tip2=None): return np.concatenate([paint_strand(root if i >= 4 or not root2 else root2, tip if i >= 4 or not tip2 else tip2, w // COLUMNS, h, 100 + i) for i in range(COLUMNS)], 1)  # root2, tip2: 왼쪽 절반의 색 (SPLIT 헤어만)
def s_of(y): return 0.6 * np.arccos(clip(y / 0.53, 0, 1)) if y >= 0 else 0.942 - y  # 정수리에서 이 높이까지 머리를 따라 내려온 길이
def scalp(a, s, lift):  # a: 앞이 0, 오른쪽이 + (라디안). lift: 머리에서 떨어진 거리
    f = np.minimum(s / 0.6, np.pi / 2); r = (0.592 + lift) * np.sin(f); return np.array([np.sin(a) * r, (0.53 + lift) * np.cos(f) - np.maximum(s - 0.942, 0), -np.cos(a) * r * 0.975])
def lock(a0, s0, a1, s1, half, lift=0.07, flick=0.0, wave=0.0, thick=0.045, steps=13, sharp=4.0, sway=0.0, flare=0.0, tuck=False, fine=2):  # 정수리에서 끝까지 한 번에 내려오는 가닥 하나
    # half: 폭의 절반(라디안)이라 정수리에서는 한 점에 모이고 내려올수록 넓어짐. lift: 머리에서 떨어진 거리, flick: 끝이 밖으로 뻗침(음수면 안으로 말림), sway: 끝이 옆으로 휨, flare: 내려갈수록 벌어짐
    T = np.linspace(0, 1, steps); T = T if s1 - s0 < 1.3 else 1 - (1 - T) ** 0.9; S_ = s0 + (s1 - s0) * T; low_ = np.maximum(S_ - 0.942, 0)
    P = np.array([scalp(a0 + (a1 - a0) * min(1, t / 0.55) ** 0.8 + sway * t ** 2.5 + wave * 0.5 * np.sin(q * 6 + a0 * 3) * min(1, q), q, lift * ((0.55 + 0.45 * smooth(0.25, 0.9, t)) if tuck else 1) * (0.55 + 0.45 * smooth(0.0, 0.32, q)) + flare * w + flick * t ** 3 + wave * np.sin(q * 6.5 + a0) * min(1, q)) for t, q, w in zip(T, S_, low_)])
    width = np.maximum(0.592 * np.sin(np.minimum(S_ / 0.6, np.pi / 2)), 0.05) * half * (1 + 0.25 * low_); V_ = np.where(S_ < 0.55, 0.36 * S_ / 0.55, 0.36 + 0.64 * (S_ - 0.55) / max(0.1, s1 - 0.55)); strand(P, width, thick, sharp, along=V_, fine=fine)  # 윤기가 모든 가닥에서 같은 높이에 고리처럼 이어지게
HR = np.random.RandomState(1)  # 가닥의 잔 모양을 정하는 난수. 헤어마다 다시 시작함
def strand(P, w, thick, sharp=2.2, center=(0, -0.05, 0), along=None, fine=2):  # 큰 가닥 하나와, 그 위에 같은 길을 따라 흐르는 가는 가닥 fine 개
    P = np.asarray(P, float); n = len(P); T = np.linspace(0, 1, n); whole = along is not None; along = T if along is None else np.asarray(along); w = np.ones(n) * w; d = np.gradient(P, axis=0); d /= np.linalg.norm(d, axis=1, keepdims=True) + 1e-9; O = P - np.array(center); O[:, 1] = np.maximum(O[:, 1], 0) * 1.2; O = O - d * (O * d).sum(1, keepdims=True); O /= np.linalg.norm(O, axis=1, keepdims=True) + 1e-9; Z = np.cross(d, O)
    ridge_strip(P, Z, O, T, w, thick, sharp, whole, along, 6)
    for _ in range(fine):
        x = HR.uniform(-0.72, 0.72); drift = HR.uniform(-0.22, 0.22); long = HR.uniform(0.86, 1.07); m = max(6, n - 4); q = np.linspace(0.02 if whole else 0.0, long, m); stray = HR.uniform() < 0.16  # 몇 가닥은 살짝 뜬 잔머리
        def at(A):  # 길을 따라 다시 고름. 끝을 지나면 곧게 이어짐
            B = np.stack([np.interp(q, T, A[:, k]) for k in range(A.shape[1])], 1); return B + np.maximum(q - 1, 0)[:, None] * (A[-1] - A[-2]) * (n - 1)
        W = np.interp(q, T, w); z, o = at(Z), at(O); lift = thick * (0.62 * (1 - 0.6 * x * x) + 0.12) * np.minimum(1, 0.3 + q * 2.4) + (0.045 * q ** 2 if stray else 0.012 * q); k = np.interp(q, T, np.maximum(0.0, 1 - T ** sharp) ** 0.65)
        path = at(P) + z * ((x * (0.35 + 0.65 * k) + drift * q ** 2) * W)[:, None] + o * lift[:, None]
        ridge_strip(path, z, o, q / long, W * (0.13 if stray else HR.uniform(0.22, 0.36)), thick * (0.35 if stray else 0.6), min(sharp, 3.0), whole, np.clip(np.interp(q, T, along), 0, 1), 3)
def ridge_strip(P, Z, O, T, w, thick, sharp, whole, along, top):  # 위쪽에 점 top 개로 골이 진 가닥. 아래는 평평하게 막음
    X = np.linspace(-1, 1, top); X[1:-1] += HR.uniform(-0.10, 0.10, top - 2) * (6 / top if top > 3 else 1); H = (1 - np.abs(X) ** 2.2) * np.array([1.0] + [HR.uniform(0.62, 1.12) for _ in range(top - 2)] + [1.0]); H[0] = H[-1] = -0.10; col = HR.randint(COLUMNS); col = col % 4 + (4 if np.mean([p[0] for p in P]) > 0 else 0) if CUR[0] in SPLIT else col; flip = HR.uniform() < 0.5; V, F, UV = [], [], []
    for i in range(len(P)):
        k = (1 if whole else min(1, (T[i] + 0.12) / 0.3) ** 0.5) * max(0.0, 1 - T[i] ** sharp) ** 0.65 + 0.02; h_ = thick * k ** 0.6 * (min(1, 0.08 + T[i] * 3) if whole else 1)
        for x, h in zip(X, H): u = (x + 1) / 2; V.append(P[i] + Z[i] * x * w[i] * k + O[i] * h * h_); UV.append(((col + 0.05 + 0.90 * (1 - u if flip else u)) / COLUMNS, 0.01 + 0.98 * along[i]))
    F = [(i * top + k, i * top + (k + 1) % top, i * top + top + (k + 1) % top, i * top + top + k) for i in range(len(P) - 1) for k in range(top)]; f = F[top * (len(P) // 2)]; q = np.cross(V[f[1]] - V[f[0]], V[f[2]] - V[f[0]])  # 면이 바깥을 보게
    if q.dot(O[len(P) // 2]) < 0: F = [f[::-1] for f in F]
    put_uv('hair', V, F, UV)
def cap(line, lift, top=0.0):  # 두피를 덮는 얇은 바탕. line(a): 머리카락이 시작되는 높이
    seg, rows = 48, 12; V, F, UV = [], [], []
    for j in range(rows + 1):
        for i in range(seg + 1): a = -np.pi + 2 * np.pi * i / seg; s1 = s_of(line(a)); s = top + (s1 - top) * j / rows; p = scalp(a, max(s, 0.01), lift); hx, hz = head_size(np.array(p[1])); k = min(1.0, (float(hx) + lift) / 0.592) if p[1] < WIDEST else 1.0; V.append(p * np.array([k, 1, k])); u = abs((i / 12) % 2 - 1); UV.append(((0.02 + 0.96 * u if CUR[0] not in SPLIT else (0.52 if a > 0 else 0.02) + 0.46 * u), 0.02 + 0.6 * j / rows))
    n = seg + 1; F = [(j * n + i, j * n + i + 1, (j + 1) * n + i + 1, (j + 1) * n + i) for j in range(rows) for i in range(seg)]; f = F[rows // 2 * seg]; q = np.cross(V[f[1]] - V[f[0]], V[f[2]] - V[f[0]]); F = F if q.dot(V[f[0]]) > 0 else [f[::-1] for f in F]; put_uv('hair', V, F, UV)
def hairline(front, side, back):  # 앞, 귀 앞, 뒤의 높이
    return lambda a: float(np.interp(abs(a), (0, 0.75, 1.15, 1.45, 1.9, np.pi), (front, front - 0.06, side + 0.12, side, (side + back) / 2, back)))
deg = np.radians
UNDER_HAT = 0.36  # 모자를 썼을 때 머리카락이 시작되는 높이
def hair(name, seed, draw, line=(0.30, -0.16, -0.40)):  # 헤어 하나를 둘로 냄: 정수리부터 끝까지 한 덩어리인 것과, 모자 아래로 보이는 부분만 있는 것(Low). 둘은 함께 그리지 않음
    for suffix in ('', 'Low'):
        geo('Hair' + name + suffix, 'Head'); HR.seed(seed); draw(np.random.RandomState(seed), bool(suffix)); cap(hairline(*line), 0.022)  # 바탕은 모자를 써도 정수리까지. 베레모처럼 들린 모자 아래로 두피가 보이지 않게
def flow(r, hat, count, spread, end, over=1.30, lift=0.07, jitter=0.03, turn=0.0, sway=0.0, flick=0.0, rows=1, part=None, uneven=0.012, **kw):
    # 정수리에서 spread(도, 앞이 0) 쪽으로 나란히 흘러내리는 가닥들. 층을 나누지 않아 바가지를 얹은 것처럼 보이지 않음. end(각도): 끝의 높이, part: 가르마의 각도, rows: 2 면 안쪽에 조금 더 긴 한 겹을 더해 틈을 막음
    step = (spread[1] - spread[0]) / count
    for row in range(rows):
        for i in range(count + row):
            g = spread[0] + step * (i + 0.5 - 0.5 * row); g = min(max(g, spread[0] + step * 0.3), spread[1] - step * 0.3); g += step * HR.uniform(-0.12, 0.12); a = deg(g); y = end(g) + r.uniform(-jitter, jitter) - 0.05 * row; s0, a0 = 0.02, a + r.uniform(-turn, turn)
            if part is not None: a0, s0 = deg(part + (4 if g > part else -4)), 0.20
            if hat: s0, a0 = s_of(UNDER_HAT), a
            pull = sway(g) if callable(sway) else r.uniform(-sway, sway); lock(a0, s0, a, s_of(y), deg(step) * 0.5 * over * HR.uniform(1.0, 1.25), (lift + (uneven if i % 2 else -uneven) + HR.uniform(-0.010, 0.010)) * (0.55 if hat else 1) - 0.03 * row, (flick * r.uniform(0.5, 1.4) if row == 0 else flick * 0.5), sway=pull + HR.uniform(-0.03, 0.03), fine=2 if row == 0 else 0, **kw)
def parted(r, hat, count, spread, end, part, **kw):  # 가르마를 탄 앞머리. 가르마 옆의 틈으로 두피가 보이지 않게 얇은 한 겹을 밑에 깖
    flow(r, hat, count + 4, (spread[0] - 14, spread[1] + 14), lambda g: max(end(g), 0.0) + 0.06, over=1.5, lift=kw['lift'] - 0.028, jitter=0.01, sharp=4); flow(r, hat, count, spread, end, part=part, **kw)
flat = lambda v: (lambda g: v)
def both(r, hat, spread, count, end, **kw):  # 얼굴 양옆에 같은 모양으로
    for s in (-1, 1): flow(r, hat, count, tuple(sorted((s * spread[0], s * spread[1]))), end, **kw)
# 남: 덥수룩한 머리, 늑대 머리, 가르마, 짧은 머리
hair('Shag', 11, lambda r, h: (flow(r, h, 9, (-52, 52), lambda g: 0.03 + 0.05 * np.sin(g * 0.21), sway=0.16, flick=0.05, turn=0.25, sharp=2.4, lift=0.085, jitter=0.04, uneven=0.022), both(r, h, (50, 112), 5, lambda g: -0.30, sway=0.10, flick=0.10, turn=0.25, sharp=2.4, lift=0.085, jitter=0.07, uneven=0.022), flow(r, h, 12, (108, 252), flat(-0.52), sway=0.14, flick=0.13, turn=0.25, sharp=2.4, lift=0.09, jitter=0.08, rows=2, uneven=0.022)))
hair('Wolf', 23, lambda r, h: (flow(r, h, 8, (-52, 52), lambda g: 0.00 - 0.0016 * abs(g), sway=0.12, flick=0.03, turn=0.1, sharp=2.4, lift=0.075), both(r, h, (50, 112), 5, lambda g: -0.62 if abs(g) < 72 else -0.46, sway=0.05, flick=0.05, sharp=2.6, lift=0.075, jitter=0.05), flow(r, h, 11, (108, 252), flat(-0.86), sway=0.08, flick=0.13, sharp=2.8, lift=0.08, jitter=0.08, rows=2)))
hair('Curtain', 31, lambda r, h: (parted(r, h, 10, (-62, 62), lambda g: 0.16 - 0.0065 * abs(g), 0, sway=lambda g: 0.10 * np.sign(g), flick=0.05, sharp=2.8, lift=0.085, jitter=0.015, over=1.45), both(r, h, (58, 112), 4, flat(-0.34), flick=0.03, sharp=3, lift=0.08), flow(r, h, 11, (108, 252), flat(-0.48), flick=0.02, sharp=3.5, lift=0.085, rows=2)))
hair('Crop', 47, lambda r, h: (flow(r, h, 11, (-54, 54), lambda g: 0.14 + 0.03 * np.sin(g * 0.3), sway=lambda g: -0.12, flick=0.05, turn=0.2, sharp=2.4, lift=0.06, uneven=0.016), both(r, h, (52, 112), 6, flat(-0.10), flick=0.02, turn=0.15, sharp=3, lift=0.05), flow(r, h, 13, (108, 252), flat(-0.34), flick=0.04, turn=0.15, sharp=3, lift=0.055, rows=2)), (0.30, -0.06, -0.34))
# 여: 일자 앞머리의 긴 머리, 단발, 양 갈래, 높이 묶은 머리, 긴 웨이브
blunt = lambda r, h, y=0.045: flow(r, h, 9, (-50, 50), lambda g: y - 0.05 * deg(abs(g)) ** 2, jitter=0.008, sharp=10, lift=0.06, uneven=0.005)
def long_end(front, back): return lambda g: front + (back - front) * float(smooth(62, 118, abs(g) if g <= 180 else 360 - g))  # 옆에서 뒤로 갈수록 길어져 한 덩어리로 이어짐
hair('Long', 5, lambda r, h: (blunt(r, h), both(r, h, (49, 116), 6, long_end(-0.72, -1.55), sharp=8, lift=0.062, uneven=0.006, flare=0.02, steps=16), flow(r, h, 13, (113, 247), flat(-1.60), sharp=8, lift=0.066, uneven=0.006, flare=0.05, steps=16, rows=2)))
hair('Bob', 9, lambda r, h: (blunt(r, h, 0.03), both(r, h, (49, 112), 6, flat(-0.60), sharp=9, lift=0.075, uneven=0.006, flare=0.12, flick=-0.09, jitter=0.012), flow(r, h, 13, (110, 250), flat(-0.62), sharp=9, lift=0.078, uneven=0.006, flare=0.12, flick=-0.10, jitter=0.015, rows=2)))
def tails(r, at, tip, count, w, spread, wave):  # 묶은 머리: at 에서 tip 으로 늘어짐
    at, tip = np.array(at, float), np.array(tip, float)
    for i in range(count):
        q = 2 * np.pi * i / count; o = np.array([np.cos(q), 0, np.sin(q)]); T = np.linspace(0, 1, 11)[:, None]; out = np.array([np.sign(at[0]) * 0.16 if abs(at[0]) > 0.1 else 0, 0.10, 0.16 if abs(at[0]) < 0.1 else 0.04]); P = at + (tip - at) * T + out * np.sin(np.pi * T ** 0.7) + o * spread * np.sin(np.pi * np.minimum(1, T * 0.9 + 0.06)) ** 0.8 + o[[2, 1, 0]] * wave * np.sin(T * 8 + q); strand(P, w, 0.05, 3.0, tuple(at + (tip - at) * 0.5))
def band(role, at, axis, r0): d = Vector(axis).normalized() * 0.05; cyl(role, Vector(at) - d, Vector(at) + d, r0, r0, 16)
hair('Twin', 15, lambda r, h: (flow(r, h, 9, (-50, 50), lambda g: 0.02 - 0.02 * np.cos(g * 0.1), sharp=6, lift=0.06, uneven=0.006, jitter=0.015), both(r, h, (49, 72), 2, flat(-0.62), sharp=4, lift=0.06, uneven=0.004), both(r, h, (70, 112), 4, flat(-0.22), sharp=7, lift=0.052, uneven=0.004), flow(r, h, 12, (110, 250), flat(-0.38), sharp=7, lift=0.052, uneven=0.004, rows=2), [tails(r, (s * 0.62, 0.16, 0.16), (s * 0.92, -1.15, 0.22), 7, 0.13, 0.13, 0.03) for s in (-1, 1)], [band('Pink', (s * 0.66, 0.16, 0.16), (s, 0.15, 0.1), 0.12) for s in (-1, 1)]))
hair('Pony', 19, lambda r, h: (flow(r, h, 8, (-50, 50), lambda g: 0.02 - 0.0013 * abs(g), sway=0.08, sharp=3.5, lift=0.06, uneven=0.01, jitter=0.02), both(r, h, (49, 72), 2, flat(-0.56), sharp=3, lift=0.06, flick=0.03, uneven=0.004), both(r, h, (70, 112), 4, flat(-0.20), sharp=7, lift=0.05, uneven=0.004), flow(r, h, 12, (110, 250), flat(-0.36), sharp=7, lift=0.05, uneven=0.004, rows=2), tails(r, (0, 0.12, 0.60), (0, -1.05, 0.86), 8, 0.14, 0.15, 0.05), band('Pink', (0, 0.12, 0.66), (0, 0.2, 1), 0.13)))
hair('Wave', 27, lambda r, h: (parted(r, h, 9, (-54, 54), lambda g: 0.10 - 0.0045 * abs(g + 12), -12, sway=lambda g: 0.08 * np.sign(g + 12), flick=0.03, sharp=4, lift=0.08, jitter=0.015, over=1.45), both(r, h, (50, 116), 5, long_end(-0.85, -1.35), wave=0.035, over=1.6, steps=16, sharp=5, lift=0.08, flare=0.05), flow(r, h, 12, (113, 247), flat(-1.40), wave=0.04, over=1.6, steps=16, sharp=5, lift=0.085, flare=0.08, rows=2)))

# 세트마다의 헤어: { 모양, 뿌리의 색, 끝의 색 }
HAIR_OF = {
    'S01': ('Shag', '6E7178', 'C3C6CC'), 'S02': ('Curtain', '4A3022', '8A5F42'), 'S03': ('Wolf', '17171B', '3C3C45'), 'S04': ('Crop', 'B9B4AA', 'F1ECE2'), 'S05': ('Shag', '3B2C22', '6F5540'),
    'S06': ('Wolf', '5F7F9E', 'C6E2F2'), 'S07': ('Crop', '3A3B40', '7C7F88'), 'S08': ('Curtain', '141418', '34343D'), 'S09': ('Shag', '9A7440', 'E3C487'), 'S10': ('Wolf', '2A1418', '9B2F3C'),
    'P01': ('Wave', 'C97C9A', 'F6C3D6'), 'P02': ('Twin', '2A2228', 'E88FB0'), 'P03': ('Bob', '161519', '3A3640'), 'P04': ('Long', '3E2A22', '7A543F'), 'P05': ('Wave', '1A181C', '4A434D'),
    'P06': ('Twin', 'B08A52', 'F2DDA8'), 'P07': ('Pony', '3A1622', '8F3650'), 'P08': ('Bob', 'D983A5', 'FAD0DF'),
}
HAIR_ROLES = {'Skin': 'F2D3BC'}
def give_hair(id, shape, root, tip, *left): SETS[id]['slots'] = {'Hair': ['Hair' + shape, 'Hair' + shape + 'Low'], **SETS[id]['slots']}; SETS[id]['Hair'] = {'hair': (root, tip, *left)}; SETS[id]['HairRoles'] = SETS[id]['LowRoles']  # left: 왼쪽 절반의 뿌리와 끝의 색 (SPLIT 헤어만)
def add_hair():
    for id, look in HAIR_OF.items(): give_hair(id, *look)
    SETS['Face'] = dict(slots=dict(M=['FaceM'], F=['FaceF'], Skin=['Head'], Blush=['Blush'], **{g: [g] for g in GEO if g[:5] == 'Mouth'}), Top={}, Low={}, TopRoles=ROLE, LowRoles={**ROLE, 'Black': '2B1B20', 'Dark': '8A6A60', 'Red': 'B98078', 'Trim': 'B48678', 'Lace': '6E3F3E', 'MetalDark': '7E2F3A', 'Pink': 'EE8C94', 'White': 'FFFFFF'})
add_hair()
