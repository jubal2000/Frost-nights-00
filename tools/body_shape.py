# 캐릭터의 체형. 옷과 몸의 모델을 만드는 두 도구(make_gear_models.py, make_style_models.py)가 함께 씀
#   몸의 크기는 src/server/GameConfig.luau 의 Body 를 읽음 (게임의 BodyService 와 같은 값)
#   옷의 모양은 표준 R15 몸에 맞춰 만든 뒤 warp 로 실루엣을 바꿈: 처진 어깨, 잘록한 허리, 넓은 골반, 가는 소매
#   body() 는 맨몸의 모델: 네모난 다리(발이 따로 없음), 가는 팔, 고리 모양의 손, 목
#   실루엣을 바꾸면 두 glb 를 모두 다시 만들고 다시 가져와야 함
import math, os, re
import numpy as np
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
_text = open(ROOT + '/src/server/GameConfig.luau', encoding='utf-8').read()
_body = re.search(r'\nGameConfig\.Body = \{(.*?)\n\}', _text, re.S)[1]
STANDARD = {'Head': (1.2, 1.2, 1.2), 'UpperTorso': (2, 1.6, 1), 'LowerTorso': (2, 0.4, 1), 'UpperArm': (1, 1.17, 1), 'LowerArm': (1, 1.05, 1), 'Hand': (1, 0.3, 1), 'UpperLeg': (1, 1.2, 1), 'LowerLeg': (1, 1.2, 1), 'Foot': (1, 0.3, 1)}
_male = re.search(r'\n\tMale = \{(.*?)\n\t\}', _body, re.S)[1]; _body = _body.replace(_male, '')
def _sizes(text): return {k: tuple(float(v) for v in vs) for k, *vs in re.findall(r'(\w+) = \{ ([\d.]+), ([\d.]+), ([\d.]+) \}', text)}
SIZE = _sizes(_body); SIZES = {'F': SIZE, 'M': {**SIZE, **_sizes(_male)}}  # 남녀의 체형. 성별을 적지 않은 것은 모두 F
assert set(SIZE) == set(STANDARD), 'GameConfig.Body.Size 를 읽지 못함'
RATIOS = {g: {k: tuple(a / b for a, b in zip(s[k], STANDARD[k])) for k in STANDARD} for g, s in SIZES.items()}; RATIO = RATIOS['F']  # 표준 몸에 견준 배율
SHOULDER_IN, ARM_TILT, SHOULDER_DOWN, SHOULDER_WIDTH, NECK = (float(re.search(r'%s = ([\d.]+)' % k, _body)[1]) for k in ('ShoulderIn', 'ArmTilt', 'ShoulderDown', 'ShoulderWidth', 'NeckLength'))
# 게임(ClothingView 의 fitJoints)이 모델을 입히는 배율과 높이. 윗몸은 목에서 다리가 시작되는 곳까지에 맞춤
SHOULDER_WIDTHS = {'F': SHOULDER_WIDTH, 'M': float(re.search(r'ShoulderWidth = ([\d.]+)', _male)[1])}
FITS = {g: {k: (*v, 0.0) for k, v in r.items()} for g, r in RATIOS.items()}; FIT = FITS['F']
_t = (SIZE['UpperTorso'][1] + SIZE['LowerTorso'][1]) / 2; 
for _g in FITS: FITS[_g]['UpperTorso'] = (RATIOS[_g]['UpperTorso'][0], _t, RATIOS[_g]['UpperTorso'][2], SIZE['UpperTorso'][1] / 2 - 0.8 * _t)

HEM = 1.06  # 윗옷 밑단의 폭 배율 (바꾸면 ClothingView 의 getLegRoom 도 맞출 것)
def _curve(x, *points): return np.interp(x, [p[0] for p in points], [p[1] for p in points])
def _smooth(x, *points):  # 꺾이지 않는 곡선
    xs, ys = np.array(points, float).T; x = np.clip(np.asarray(x, float), xs[0], xs[-1]); m = np.gradient(ys, xs); i = np.clip(np.searchsorted(xs, x) - 1, 0, len(xs) - 2); h = xs[i + 1] - xs[i]; t = (x - xs[i]) / h
    return (2 * t ** 3 - 3 * t ** 2 + 1) * ys[i] + (t ** 3 - 2 * t ** 2 + t) * h * m[i] + (-2 * t ** 3 + 3 * t ** 2) * ys[i + 1] + (t ** 3 - t ** 2) * h * m[i + 1]
_START = {'UpperArm': 0.394, 'LowerArm': 0.987, 'UpperLeg': 0.421, 'LowerLeg': 1.201}  # 팔다리의 길이 s: 어깨나 골반이 0
# 윗옷의 높이마다의 폭과 두께. 여자는 허리가 잘록하고, 남자는 어깨가 넓고 허리가 덜 들어감
_WAIST = {'F': (((-1.3, HEM + 0.01), (-1.05, HEM), (-0.75, 0.92), (-0.4, 0.72), (0.0, 0.78), (0.4, 0.87), (0.72, 0.86), (1.0, 0.96)), ((-1.3, 1.08), (-1.05, 1.07), (-0.4, 0.86), (0.15, 1.0), (0.5, 1.0), (1.0, 1.0))),
    'M': (((-1.3, 0.96), (-1.05, 0.95), (-0.75, 0.88), (-0.4, 0.81), (0.0, 0.84), (0.4, 0.90), (0.72, 0.88), (1.0, 0.92)), ((-1.3, 1.04), (-1.05, 1.03), (-0.4, 0.94), (0.15, 1.0), (0.5, 1.0), (1.0, 1.0)))}
# 윗옷이 목에서 가슴까지 비스듬히 내려오게 하는 두께의 배율. 앞, 뒤. 없으면 가슴 위쪽이 네모난 상자처럼 앞으로 튀어나옴
NECK_SLOPE = ((0.15, 1.0), (0.40, 0.94), (0.65, 0.76), (0.88, 0.56), (1.1, 0.50)), ((0.25, 1.0), (0.50, 0.96), (0.75, 0.84), (0.95, 0.74), (1.1, 0.72))
def _relief(gender, t, x, z, deep):  # 가슴과 엉덩이의 완만한 곡선. t: 목(0)에서 다리가 시작되는 곳(1)까지, 나머지는 스터드. 앞뒤로 더할 두께. 과장하지 않고 옆에서 볼 때의 실루엣만 다르게 함
    chest, hip = ((0.078, 0.32, 0.13, 0.42, 2), (0.082, 0.88, 0.15, 0.56, 2)) if gender == 'F' else ((0.032, 0.27, 0.16, 0.52, 5), (0.025, 0.88, 0.15, 0.56, 2)); out = 0.0
    for (amount, at, wide, side, n), face in ((chest, -1), (hip, 1)): out = out + face * amount * np.exp(-((t - at) / wide) ** 2) * np.maximum(0, 1 - np.minimum(1, np.abs(x) / side) ** n) * np.clip(face * z / deep, 0, 1)
    return out
def _down(region, y):  # 윗몸이나 골반의 높이(표준 몸의 좌표) → t
    up, low = SIZE['UpperTorso'][1], SIZE['LowerTorso'][1]; real = y * FIT[region][1] + FIT[region][3]; return ((up / 2 - real) if region == 'UpperTorso' else (up + low / 2 - real)) / (up + low)
def male(region): return region + 'M' if region in ('UpperTorso', 'LowerTorso') else None  # 남자용을 따로 만드는 옷의 부위. 게임(ClothingView)이 이름의 UpperTorso 를 UpperTorsoM 으로 (LowerTorso 도) 바꿔 찾음
def warp(region, points, legs=False, gender='F'):  # points: (개수, 3). 부위의 가운데가 (0, 0, 0). legs: 곧은 바지의 통도 넓힘
    p = np.array(points, float).reshape(-1, 3); x, y, z = p.T
    if region == 'UpperTorso':
        wide = _smooth(y, *_WAIST[gender][0]); deep = _smooth(y, *_WAIST[gender][1])
        drop = 0.17 * np.minimum(np.abs(x) / 1.1, 1.1) ** 2.2 * _curve(y, (0.1, 0), (0.7, 1))  # 처진 어깨
        back = 0.5 + 0.5 * np.tanh(z / 0.15); deep = deep * (_smooth(y, *NECK_SLOPE[0]) * (1 - back) + _smooth(y, *NECK_SLOPE[1]) * back)  # 목 둘레로 갈수록 얇아지는 경사
        fx, _, fz, _ = FITS[gender][region]; z = z * deep; z = z + _relief(gender, _down(region, y), x * wide * fx, z * fz, 0.22) / fz
        return np.stack([x * wide, y - drop, z], 1)
    if region == 'LowerTorso':
        fx, _, fz, _ = FITS[gender][region]; return np.stack([x * _curve(y, (-0.1, 1.0), (0.3, 0.93)), y, z + _relief(gender, _down(region, y), x * fx, z * fz, 0.22) / fz], 1)
    if region in ('UpperArm', 'LowerArm'):
        s = _START[region] - y; k = _curve(s, (-0.35, 0.66), (-0.1, 0.80), (0.2, 0.88), (0.7, 0.88), (1.1, 0.95), (1.3, 0.94), (1.42, 0.90), (1.6, 0.90))
        return np.stack([x * k, np.where(s < 0, y - (-s) * 0.6, y), z * k], 1)
    if region in ('UpperLeg', 'LowerLeg'):
        s = _START[region] - y; kx, kz = (_curve(s, (0.0, 1.0), (0.5, 0.88), (1.8, 0.88)), _curve(s, (0.1, 1.0), (0.8, 1.0), (1.8, 1.06))) if legs else (1, 1); x, z = x * kx, z * kz
        # 네모난 다리를 항상 감싸게 함. 다리의 단면(모서리가 둥근 네모)보다 안쪽에 있는 점을 밖으로 밀어냄
        a, _, b, _ = FIT[region]; real = s * RATIO[region][1]; hx, hz = _leg_half(real); shift = (hx - 0.247) * 0.8; hx, hz = hx / a, hz / b; cx = shift / a
        if legs: hx, cx = np.full_like(hx, 0.43), 0 * cx  # 왼쪽과 오른쪽이 같은 모델인 일반 바지(다리는 숨김): 두 다리가 붙어 치마처럼 보이지 않게
        dx = x - cx * _curve(s, (0, 0), (0.3, 1)); r = np.hypot(dx, z) + 1e-9; box = ((np.abs(dx / r) / hx) ** 9 + (np.abs(z / r) / hz) ** 9) ** (-1 / 9)
        new = np.maximum(r, box * 1.10 + 0.25 * (r - 0.5)); w = _curve(r, (0.40, 0), (0.45, 1)) * _curve(s, (-0.1, 0), (0.12, 1)); new = r + (new - r) * w
        return np.stack([x + dx * (new / r - 1), y, z * new / r], 1)
    if region == 'Foot':  # 신발의 앞코: 다리보다 앞으로 나온 길이를 줄임
        edge = -0.30 / FIT['Foot'][2]; return np.stack([x, y, np.where(z < edge, edge + (z - edge) * TOE, z)], 1)
    return p
TOE = 0.5  # 신발이 다리보다 앞으로 튀어나온 길이의 배율

def _leg_half(s):  # 골반에서부터의 길이(스터드)마다 다리의 폭과 두께의 절반
    knee = SIZE['UpperLeg'][1] * 0.822 / 1.2; end = knee + SIZE['LowerLeg'][1] * 0.926 / 1.2 + FOOT_DROP
    return _curve(s, (0, 0.247), (knee, 0.26), (end, 0.30)), _curve(s, (0, 0.255), (knee, 0.262), (end, 0.30))
FOOT_DROP = 0.102 * RATIO['Foot'][1] + SIZE['Foot'][1] / 2  # 발목 관절에서 바닥까지

# ==== 맨몸의 모델 ====
def _oval(hx, hz, n, seg=32):  # 둥근 네모의 둘레
    t = (np.arange(seg) + 0.5) / seg * 2 * np.pi; c, s = np.cos(t), np.sin(t); r = (np.abs(c / hx) ** n + np.abs(s / hz) ** n) ** (-1 / n); return r * c, r * s
def _box(hx, hz, r, k=4):  # 모서리만 조금 둥근 네모의 둘레
    out = []
    for sx, sz, a0 in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        for i in range(k + 1): a = math.radians(a0 + 90 * i / k); out.append((sx * (hx - r) + r * math.cos(a), sz * (hz - r) + r * math.sin(a)))
    return tuple(np.array(out).T)
def _loft(rings):  # rings: (개수, 둘레, 3). 양 끝을 막음
    R = np.array(rings, float); m, n = R.shape[:2]; V = [tuple(p) for p in R.reshape(-1, 3)]; F = [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k) for i in range(m - 1) for k in range(n)]
    for i in (0, m - 1): V.append(tuple(R[i].mean(0))); F += [(len(V) - 1, i * n + k, i * n + (k + 1) % n) for k in range(n)]
    return V, F
def _level(shape, y): x, z = shape; return np.stack([x, np.full_like(x, y), z], 1)
def body():  # 이름 → (꼭짓점, 면). 크기는 스터드로 정하고, 끝에서 표준 몸의 좌표로 바꿈
    out = {}
    def add(name, parts):
        region = name.split('_')[1]; sx, sy, sz, lift = FITS['M' if region[-1] == 'M' else 'F'][region.rstrip('M')]; verts, faces = [], []
        for v, f in parts: faces += [tuple(i + len(verts) for i in q) for q in f]; verts += [(x / sx, (y - lift) / sy, z / sz) for x, y, z in v]
        out[name] = (verts, faces)
    top = SIZE['UpperTorso'][1] / 2; hip = -top - SIZE['LowerTorso'][1]  # 목과 다리가 시작되는 높이
    H = top - hip  # 1.52. 아래의 t 는 목에서부터의 비율
    SHAPE = {'F': (((0.0, 0.13), (0.05, 0.27), (0.11, 0.36), (0.22, 0.385), (0.36, 0.365), (0.57, 0.305), (0.75, 0.41), (0.88, 0.49), (1.0, 0.505), (1.1, 0.505)), ((0.0, 0.12), (0.05, 0.16), (0.12, 0.20), (0.28, 0.235), (0.57, 0.185), (0.8, 0.245), (0.95, 0.262), (1.1, 0.262))),
        'M': (((0.0, 0.14), (0.05, 0.31), (0.11, 0.43), (0.22, 0.465), (0.36, 0.455), (0.57, 0.405), (0.75, 0.445), (0.88, 0.49), (1.0, 0.505), (1.1, 0.505)), ((0.0, 0.12), (0.05, 0.17), (0.12, 0.215), (0.28, 0.25), (0.57, 0.215), (0.8, 0.245), (0.95, 0.262), (1.1, 0.262)))}
    def torso(t0, t1, count, shift=0.0, g='F'):
        rings = []
        for t in np.linspace(t0, t1, count):
            hx = float(_smooth(t, *SHAPE[g][0])); hz = float(_smooth(t, *SHAPE[g][1]))
            x, z = _oval(hx, hz, 2.6 + 1.8 * float(_curve(t, (0.7, 0), (1.0, 1)))); rings.append(_level((x, z + _relief(g, t, x, z, hz)), top - t * H + shift))
        return _loft(rings)
    add('Body_UpperTorso_Skin', [torso(0.0, 0.80, 26)]); add('Body_UpperTorsoM_Skin', [torso(0.0, 0.80, 26, 0.0, 'M')])
    mid = -top - SIZE['LowerTorso'][1] / 2  # LowerTorso 의 가운데
    v, f = torso(0.70, 1.045, 12, -mid); add('Body_LowerTorso_Skin', [(v, f)]); add('Body_LowerTorsoM_Skin', [torso(0.70, 1.045, 12, -mid, 'M')])
    for m in ('', 'M'): add('BodyNeck_UpperTorso%s_Skin' % m, [_loft([_level(_oval(r, r * 0.95, 2), y) for r, y in ((0.18, top - 0.10), (0.145, top - 0.03), (0.122, top + 0.02), (0.115, top + NECK), (0.115, top + NECK + 0.16))])])
    def limb(size, n, y0, y1, r0, r1, round0, round1):  # 가는 팔: 위아래 끝은 공처럼 둥긂 (관절에서 접혀도 틈이 없게)
        rings = []
        for i in range(7): a = i / 6 * math.pi / 2; rings.append(_level(_oval(max(r0 * math.sin(a), 1e-3), max(r0 * math.sin(a), 1e-3) * size, n), y0 + round0 * math.cos(a)))
        for i in range(1, 7): t = i / 6; r = r0 + (r1 - r0) * t; rings.append(_level(_oval(r, r * size, n), y0 + (y1 - y0) * t))
        for i in range(1, 7): a = i / 6 * math.pi / 2; rings.append(_level(_oval(max(r1 * math.cos(a), 1e-3), max(r1 * math.cos(a), 1e-3) * size, n), y1 - round1 * math.sin(a)))
        return _loft(rings)
    ry = lambda k: RATIO[k][1]
    add('Body_UpperArm_Skin', [limb(1.04, 2.8, 0.394 * ry('UpperArm'), -0.334 * ry('UpperArm'), 0.155, 0.142, 0.10, 0.14)])
    add('Body_LowerArm_Skin', [limb(1.04, 2.8, 0.259 * ry('LowerArm'), -0.501 * ry('LowerArm'), 0.142, 0.128, 0.14, 0.05)])
    # 손: 아래 안쪽이 열린 두툼한 고리. 구멍의 가운데가 도구를 쥐는 자리. 오른손 기준 (왼손은 돌려서 씀)
    cx, cy, R, rings = 0.0, -0.125, 0.142, []; a0, a1 = math.radians(-75), math.radians(205)
    for i in range(31):
        t = i / 30; a = a0 + (a1 - a0) * t; end = min(t, 1 - t) * 30; e = 1 if end >= 3 else 0.55 + 0.45 * math.sqrt(max(0.0, 1 - (1 - end / 3) ** 2))  # 손가락 끝은 둥글게
        thick = (0.072 + 0.018 * math.sin((a + 0.2) / 1.0) * (0 < a < math.pi)) * e; u, w = _oval(thick, 0.15 * (0.75 + 0.25 * e), 3.4, 20); rings.append(np.stack([cx + (R + u) * math.cos(a), cy + (R * 1.12 + u) * math.sin(a), w], 1))
    add('Body_Hand_Skin', [_loft(rings), limb(1.1, 2.6, 0.13, 0.05, 0.122, 0.135, 0.03, 0.03)])
    # 다리: 모서리만 조금 둥근 네모 기둥. 무릎에서 접히는 끝은 옆에서 보면 반원. 아래로 갈수록 바깥쪽으로 넓어짐 (오른쪽 다리 기준)
    LEG = SIZE['UpperLeg'][1] * 0.822 / 1.2; SHIN = SIZE['LowerLeg'][1] * 0.926 / 1.2 + FOOT_DROP
    def leg(s): return tuple(float(v) for v in _leg_half(s))
    def post(s0, s1, y0, round0, round1, bevel=0.0):  # s: 골반에서부터의 길이, y0: s0 의 높이
        rings = []
        def ring(s, zk=1.0, y=None, inset=0.0, wide=1.0):
            hx, hz = leg(s); hx, hz = hx * wide - inset, max(hz * zk - inset, 0.004); x, z = _box(hx, hz, min(0.045, hz * 0.6)); outer = leg(s)[0] - leg(0)[0]; rings.append(_level((x + outer * 0.8, z), y0 - (s - s0) if y is None else y))
        if round0:
            for i in range(8): a = i / 8 * math.pi / 2; k = 0.75 if s0 == 0 else 1.0; ring(s0, math.sin(a), y0 + leg(s0)[1] * k * math.cos(a), wide=1 - 0.55 * math.cos(a) ** 2 if s0 == 0 else 1.0)
        for i in range(7): ring(s0 + (s1 - s0 - bevel) * i / 6)
        for i in range(1, 4) if bevel else (): a = i / 3 * math.pi / 2; ring(s1, 1.0, y0 - (s1 - s0) + bevel * (1 - math.sin(a)), bevel * (1 - math.cos(a)))
        if round1:
            for i in range(7, -1, -1): a = i / 8 * math.pi / 2; ring(s1, math.sin(a), y0 - (s1 - s0) - leg(s1)[1] * math.cos(a))
        return _loft(rings)
    add('Body_UpperLeg_Skin', [post(0, LEG, 0.421 * ry('UpperLeg'), True, True)])
    knee = 0.379 * ry('LowerLeg'); ankle = SHIN - FOOT_DROP
    add('Body_LowerLeg_Skin', [post(LEG, LEG + ankle + 0.02, knee, True, False)])
    add('BodyLong_LowerLeg_Skin', [post(LEG, LEG + SHIN, knee, True, False, 0.03)])  # 맨발: 바닥까지 하나로 이어진 다리
    add('BodyFoot_LowerLeg_Skin', [post(LEG + ankle - 0.02, LEG + SHIN, knee - ankle + 0.02, False, False, 0.03)])  # 양말만 신었을 때의 발
    # 일반 신발: 앞코가 조금 나온 낮은 신발
    rings = []; hy = SIZE['Foot'][1] / 2
    for y, k in ((-hy, 0.95), (-hy + 0.02, 1.0), (-hy + 0.09, 1.0), (-hy + 0.095, 0.95), (-hy + 0.16, 0.95), (-hy + 0.23, 0.92), (-hy + 0.29, 0.90), (hy - 0.02, 0.89), (hy + 0.04, 0.88)):
        front = float(_curve(y, (-hy + 0.12, 0.37), (-hy + 0.22, 0.35), (-hy + 0.30, 0.315), (hy, 0.31))); x, z = _oval(0.272 * k, 1.0, 4.5); back = 0.31; rings.append(_level((x, np.where(z < 0, z * front, z * back) * (k if k > 0.94 else 1)), y))
    add('BodyShoe_Foot_Skin', [_loft(rings)])
    return out

# 미리보기용: 부위마다 { 부모, 부모에서의 관절, 자기에서의 관절 }. 게임의 BodyService 와 같은 방법으로 줄인 자리
def joints(gender='F'):
    RATIO, SHOULDER_WIDTH = RATIOS[gender], SHOULDER_WIDTHS[gender]
    J = {'LowerTorso': (None, (0, 0, 0), (0, 0.2, 0)), 'UpperTorso': ('LowerTorso', (0, 0.2, 0), (0, -0.8, 0)), 'Head': ('UpperTorso', (0, 0.8, 0), (0, -0.6 - NECK / RATIO['Head'][1], 0))}
    for s, x in (('Left', -1), ('Right', 1)):
        J[s + 'UpperArm'] = ('UpperTorso', (x * SHOULDER_WIDTH / 2 / RATIO['UpperTorso'][0], 0.8 - SHOULDER_DOWN / RATIO['UpperTorso'][1], 0), (-x * 0.5 * SHOULDER_IN, 0.394, 0)); J[s + 'LowerArm'] = (s + 'UpperArm', (0, -0.334, 0), (0, 0.259, 0)); J[s + 'Hand'] = (s + 'LowerArm', (0, -0.501, 0), (0, 0.125, 0))
        J[s + 'UpperLeg'] = ('LowerTorso', (x * 0.5, -0.2, 0), (0, 0.421, 0)); J[s + 'LowerLeg'] = (s + 'UpperLeg', (0, -0.401, 0), (0, 0.379, 0)); J[s + 'Foot'] = (s + 'LowerLeg', (0, -0.547, 0), (0, 0.102, 0))
    r = lambda n: RATIO[n.replace('Left', '').replace('Right', '')]
    return {n: (up, tuple(p * q for p, q in zip(a, r(up))) if up else a, tuple(p * q for p, q in zip(b, r(n)))) for n, (up, a, b) in J.items()}
def tilt(name): return math.radians(ARM_TILT) * (-1 if name[:4] == 'Left' else 1) if 'UpperArm' in name else 0.0  # 팔을 몸에서 조금 벌림 (Z 축)
