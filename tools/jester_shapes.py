# 어릿광대 꾸미기 세 벌(J01~J03)의 모양과 무늬. make_style_models.py 가 face_shapes.py 다음에 불러와 실행함
#   다른 옷과 다른 점: 1) 자리를 실제 크기(스터드)로 정함(fn.real). 서 있는 몸의 골반 위쪽 끝이 0, 바닥이 -2.54. 팔은 그 부위의 가운데가 0
#                    2) 팔다리와 신발은 전용 장(Duo)에 오른쪽과 왼쪽을 따로 칠함. 칠하는 함수는 c.side('R', 'L')로 구분
#   작은 부품의 색에 'Red|Black' 처럼 적으면 오른쪽은 Red, 왼쪽은 Black
#   광대 옷의 공통 요소(마름모 무늬, 주름 깃, 방울, 카드)만 쓰고 배치와 장식은 새로 디자인한 것. 특정 캐릭터의 얼굴·이름·로고는 넣지 않음
for part, (x, y, w, h) in dict(dthigh=(0, 0, 256, 320), dshin=(0, 320, 256, 384), darm=(512, 0, 256, 224), dfore=(512, 224, 256, 224), dshoe=(512, 448, 256, 192), dcuff=(512, 640, 256, 128), dfrill=(512, 768, 256, 96), dsole=(512, 864, 256, 96), dshaft=(0, 704, 256, 256)).items():
    RECT[part + 'R'] = ('Duo', x, y, x + w, y + h); RECT[part + 'L'] = ('Duo', x + w, y, x + 2 * w, y + h); RECT[part] = RECT[part + 'R']
RECT.update({'big': ('Low', 512, 0, 1024, 512), 'hornR': ('Low', 512, 512, 768, 768), 'hornL': ('Low', 768, 512, 1024, 768), 'under': ('Low', 0, 768, 512, 960), 'extraskirt': ('Low', 512, 768, 1024, 960), 'collar': ('Top', 512, 512, 1024, 704), 'collar2': ('Top', 0, 704, 512, 960), 'edge': ('Top', 512, 704, 1024, 960), 'mask': ('Top', 512, 704, 1024, 960)})
PI2 = 2 * np.pi

# ---- 모양 도구 ----
def spline(pts, t):  # 점들을 지나는 부드러운 곡선 위의 자리. t: 0~1 (길이에 비례)
    pts = np.array(pts, float); run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]); run /= run[-1]; return [body_shape._smooth(t, *zip(run, pts[:, k])) for k in range(pts.shape[1])]
def add(part, fn, nu, nv, mid=None): fn.real = True; fn.mid = mid; surf(part, fn, nu, nv)
def sheet(part, mid, nu, nv, thick=0.012, closed=True):  # 얇은 천 한 장. mid(U, t): 가운데 면. V 0~0.5 는 겉, 0.5~1 은 안감 (칠할 때 c.V 로 구분). t 0 은 허리 쪽, 1 은 밑단
    def split(V): return np.where(V <= 0.5, V * 2, 2 - V * 2)
    def point(U, t): return np.stack(np.broadcast_arrays(*mid(U, t)), -1).astype(float)
    def fn(U, V):
        t = split(V); e = 1e-3; u0, u1 = (U - e, U + e) if closed else (np.maximum(U - e, 0), np.minimum(U + e, 1)); n = np.cross(point(u1, t) - point(u0, t), point(U, np.minimum(t + e, 1)) - point(U, np.maximum(t - e, 0))); n /= np.linalg.norm(n, axis=-1, keepdims=True) + 1e-12
        k = thick * np.minimum(1, np.sqrt(np.maximum(0, 1 - t)) * 3 + 0.0) * (1 if closed else np.minimum(1, np.sin(np.pi * clip(U)) * 12)) * np.where(V <= 0.5, 1, -1) * fn.turn; p = point(U, t) + n * k[..., None]; return p[..., 0], p[..., 1], p[..., 2]
    fn.turn = 1.0; u = np.array([[0.31]]); t = np.array([[0.6]]); a = np.stack([q[0, 0] for q in fn(u, t * 0.5)]); m = point(u, t)[0, 0]; fn.turn = 1.0 if (a - m)[0] * m[0] + (a - m)[2] * m[2] + (a - m)[1] * 0.9 > 0 else -1.0  # 겉이 바깥이나 위를 보게
    add(part, fn, nu, nv, lambda U, V: mid(U, split(V)))
def ring(U, rx, rz, n=2.3): return sell(around(U), rx, rz, n)
def frill(part, y, rx, rz, length, down, waves, amp, nu, nv=8, span=None, fold=0.35, hem=None, droop=0.0, lift=0.0, limb=0.0, thick=0.012):
    # 주름 잡힌 자락. down: 아래로 처진 각도(0 이면 옆으로 퍼짐), waves·amp: 물결의 수와 크기, span: (시작, 끝) 각도(도, 앞이 0, 오른쪽이 +)만 있는 자락, hem(각도): 길이의 배율, droop: 끝으로 갈수록 더 처짐
    def mid(U, t):
        deg_ = 180 - 360 * U if span is None else span[1] + (span[0] - span[1]) * U; w = deg_ / 360 * waves * PI2; g = np.radians(deg_) + fold * np.sin(2 * w) / waves * t; L = length * (hem(deg_) if hem else 1.0) * t; q = math.radians(down) + droop * t; bx, bz = np.sin(g), -np.cos(g)
        x, z = sell(np.arctan2(bz, bx), rx, rz, 2.3); r = np.hypot(x, z) + 1e-9; wave = amp * t ** 0.8 * np.sin(w); ox = np.cos(q) * L + np.sin(q) * wave; oy = -np.sin(q) * L + np.cos(q) * wave
        return x + x / r * ox + limb, y + oy + lift * np.cos(g) * t, z + z / r * ox
    sheet(part, mid, nu, nv, thick, span is None)
def lathe(part, pts, nu, nv, deep=1.0, gather=0, amp=0.0, n=2.3, cx=0.0, wide=None, folds=0.0, where=None):  # 둥글게 돌려 만든 통. pts: (반지름, 높이) 들
    pts = np.array(pts, float); low_ = pts[:, 0].min(); top_ = pts[:, 0].max()
    def fn(U, V):
        r, y = spline(pts, V); r = np.maximum(r, 1e-3); swell = clip((r - low_) / (top_ - low_ + 1e-9)); x, z = sell(around(U), r, r * deep, n); d = amp * swell ** 0.6 * np.sin(PI2 * U * gather + 0.6 * np.sin(PI2 * U * 3)) if gather else 0.0
        if folds: d = d + folds * swell * (ridge(x * 5, y * 6, z * 5) - 0.3)
        x, z = push(x, z, d); return x + (cx(y) if callable(cx) else cx), y, z
    add(part, fn, nu, nv, (lambda U, V: (0 * U + (cx(spline(pts, V)[1]) if callable(cx) else cx), spline(pts, V)[1], 0 * U)))
def bits(name, region, make):  # 작은 입체 장식. make(성별) → [(색, 점, 면)], 자리는 실제 크기
    y = PLACE_Y.get(region, 0.0); at = np.array([0, y, 0])
    def pieces(gender): fit = np.array(body_shape.FITS[gender][region][:3]); return [(role, (np.asarray(vs) - at) / fit, fs) for role, vs, fs in make(gender)]
    geo(name, region); GEO[name][region].append(('hang', '', pieces))
def on(region, owners, gender, deg_, y, gap=0.0):  # 옷의 겉면 위의 자리
    p = on_cloth(cloth(region, owners, gender), deg_, y - PLACE_Y.get(region, 0.0), gap); return p + np.array([0, PLACE_Y.get(region, 0.0), 0])
EYE3 = tuple(np.eye(3))
def facing(deg_, lean=0.0):  # (옆, 위, 밖) 세 방향. deg_: 앞이 0, 오른쪽이 +
    a, b = math.radians(deg_), math.radians(lean); n = np.array([math.sin(a), 0, -math.cos(a)]); up = np.array([0, 1.0, 0]) * math.cos(b) - n * math.sin(b); n = n * math.cos(b) + np.array([0, 1.0, 0]) * math.sin(b); return np.cross(up, n), up, n
def rolled(axes, turn): c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn)); return axes[0] * c + axes[1] * s, axes[1] * c - axes[0] * s, axes[2]
def pom(role, at, r, seed=3, seg=13, rows=9):  # 털실 방울
    vs, fs = ellipsoid(np.array(at, float), (r, r, r), EYE3, seg, rows); k = np.random.RandomState(seed).uniform(0.90, 1.08, len(vs))[:, None]; return [(role, np.array(at) + (vs - np.array(at)) * k, fs)]
def oval(role, at, half, axes=EYE3, seg=12, rows=8): return [(role, *ellipsoid(np.array(at, float), half, axes, seg, rows))]
def loop(role, at, axes, r, wire, seg=12): return [(role, *torus(np.array(at, float), axes[1], axes[0], r, r, wire, seg, 5))]
def bell(at, r, axes=EYE3): at = np.array(at, float); s, u, n = axes; return oval('Metal', at, (r, r, r), axes, 10, 7) + [('Metal', *torus(at, s, n, r * 1.01, r * 1.01, r * 0.10, 12, 4))] + loop('Metal', at + u * r * 1.15, axes, r * 0.24, r * 0.09, 8) + oval('MetalDark', at - u * r * 0.55 + n * r * 0.62, (r * 0.13, r * 0.30, r * 0.22), axes, 8, 5) + oval('MetalDark', at - u * r * 0.92, (r * 0.32, r * 0.13, r * 0.32), axes, 8, 5)
def slab(role, at, axes, outline, thick, puff=0.0, rings=(1.0, 0.82, 0.45)):  # 납작한 도형. puff: 가운데가 부풀어 오른 두께
    s, u, n = axes; at = np.array(at, float); o = np.array(outline, float); mid = o.mean(0); vs = []; k = len(o); half = thick / 2
    for face in (1, -1):
        for q in rings: vs += [at + s * p[0] + u * p[1] + n * face * (half + puff * math.sqrt(max(0, 1 - q ** 2))) for p in mid + (o - mid) * q]
        vs.append(at + s * mid[0] + u * mid[1] + n * face * (half + puff))
    size = len(rings) * k + 1; fs = []
    for face in (0, 1):
        b = face * size; tri = []
        for j in range(len(rings) - 1): tri += [(b + j * k + i, b + j * k + (i + 1) % k, b + (j + 1) * k + (i + 1) % k, b + (j + 1) * k + i) for i in range(k)]
        tri += [(b + (len(rings) - 1) * k + i, b + (len(rings) - 1) * k + (i + 1) % k, b + size - 1) for i in range(k)]; fs += tri if face == 0 else [f[::-1] for f in tri]
    fs += [(i, size + i, size + (i + 1) % k, (i + 1) % k) for i in range(k)]; return [(role, np.array(vs), fs)]
def soft(outline, times=2):  # 모서리를 둥글게 (뾰족하지 않게)
    for _ in range(times): outline = [((a[0] * (1 - k) + b[0] * k), (a[1] * (1 - k) + b[1] * k)) for a, b in zip(outline, list(outline[1:]) + [outline[0]]) for k in (0.22, 0.78)]
    return outline
gem = lambda r, tall=1.35: soft([(0, r * tall), (-r, 0), (0, -r * tall), (r, 0)], 2)
heart2 = lambda r: heart(0, 0, r, 22)
def corners(w, h, r): return [(sx * (w / 2 - r) + r * math.cos(math.radians(a0 + a)), sy * (h / 2 - r) + r * math.sin(math.radians(a0 + a))) for sx, sy, a0 in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)) for a in (0, 45, 90)]
def card(at, axes, w=0.20, pip='heart', role='Red'):  # 카드 한 장: 앞뒤에 큰 무늬 하나와 모서리의 작은 무늬 (글자 없음)
    h = w * 1.42; s, u, n = axes; at = np.array(at, float); out = slab('White', at, axes, corners(w, h, w * 0.10), 0.016, 0, (1.0, 0.5)); shape = heart2 if pip == 'heart' else gem
    for f in (1, -1):
        q = at + n * f * 0.010; out += slab(role, q, axes, shape(w * 0.23), 0.010, 0.006, (1.0, 0.6))
        for k in (1, -1): out += slab(role, q - s * w * 0.33 * k * f + u * h * 0.36 * k, axes, shape(w * 0.070), 0.008, 0, (1.0,))
    return out
def bow(role, at, axes, k, tails=1.0, knot=None, droop=0.0):  # 묶은 리본: 부푼 고리 둘, 매듭, 늘어진 끝 둘
    s, u, n = axes; at = np.array(at, float); out = []
    for q in (-1, 1):
        rings, seg = [], 14
        for t in np.linspace(0, 1, 11):  # 매듭에서 바깥으로: 가운데가 접힌 통통한 고리
            hy = (0.07 + 0.30 * math.sin(min(1, t * 1.05) * math.pi * 0.62) ** 1.1) * (math.sqrt(max(0.02, 1 - max(0, (t - 0.72) / 0.28) ** 2))); hz = (0.06 + 0.13 * math.sin(t * math.pi) ** 0.8) * (math.sqrt(max(0.05, 1 - max(0, (t - 0.8) / 0.2) ** 2))); cx = q * (0.05 + 0.58 * t); cy = 0.10 * t - droop * t * t; ring_ = []
            for i in range(seg): a = PI2 * i / seg; y, z = hy * math.cos(a), hz * math.sin(a); z *= 1 - 0.55 * math.exp(-(y / (0.09 + 0.05 * t)) ** 2) * (1 - t) ** 0.5; ring_.append(at + (s * cx + u * (cy + y) + n * z) * k)
            rings.append(ring_)
        vs = [p for r in rings for p in r]; fs = [(j * seg + i, j * seg + (i + 1) % seg, (j + 1) * seg + (i + 1) % seg, (j + 1) * seg + i) for j in range(10) for i in range(seg)] + [tuple(range(seg))[::-1], tuple(range(10 * seg, 11 * seg))]; out.append((role, np.array(vs), fs))
        if tails: L = 0.62 * tails; out += slab(role, at - n * 0.03 * k, axes, [(q * a * k, b * k) for a, b in ((0.02, 0.0), (0.15, -0.02), (0.24 + 0.14 * tails, -L), (0.17 + 0.09 * tails, -L + 0.07), (0.08 + 0.07 * tails, -L - 0.03))], 0.05 * k, 0.02 * k, (1.0, 0.6))
    return out + oval(knot or role, at + n * 0.02 * k, (0.095 * k, 0.125 * k, 0.12 * k), axes, 12, 8)
def rosette(role, at, axes, r):  # 천으로 만든 장미
    s, u, n = axes; at = np.array(at, float); out = oval(role, at + n * r * 0.28, (r * 0.34, r * 0.34, r * 0.40), axes, 8, 6)
    for R, m, w, up, turn in ((0.66, 5, 0.46, 0.0, 0.0), (0.36, 4, 0.34, 0.20, 0.5)):
        for j in range(m): a = turn + PI2 * j / m; d = s * math.cos(a) + u * math.sin(a); e = -s * math.sin(a) + u * math.cos(a); tilt_ = unit(d * 0.75 + n * 0.65); out += oval(role, at + d * r * R + n * r * up, (r * w, r * w * 0.95, r * 0.13), (e, tilt_, np.cross(e, tilt_)), 8, 6)
    return out
def drop(p, length, count, axes, r=0.021, wire=0.0070, role='Metal'):  # 아래로 똑바로 늘어진 사슬
    s, u, n = axes; out = []; step = length / count
    for i in range(count): t = math.radians(20 if i % 2 else 110); out.append((role, *torus(np.array(p, float) - u * step * (i + 0.5), u, s * math.cos(t) + n * math.sin(t), step * 0.5 + wire * 1.4, r, wire, 8, 4)))
    return out
def strip(role, pts, w, n, thick=0.014):  # 구불구불 늘어진 리본 끈
    pts = np.array(pts, float); d = np.gradient(pts, axis=0); d /= np.linalg.norm(d, axis=1, keepdims=True); n = np.array(n, float); vs, fs = [], []
    for p, t, i in zip(pts, d, range(len(pts))): side = unit(np.cross(t, n)); out = np.cross(side, t); ww = w * (1 if i < len(pts) - 1 else 0.55); vs += [p - side * ww + out * thick, p + side * ww + out * thick, p + side * ww - out * thick, p - side * ww - out * thick]
    for i in range(len(pts) - 1): fs += [(4 * i + j, 4 * i + (j + 1) % 4, 4 * i + 4 + (j + 1) % 4, 4 * i + 4 + j) for j in range(4)]
    return [(role, np.array(vs), fs + [(3, 2, 1, 0), tuple(4 * (len(pts) - 1) + j for j in range(4))])]

# ---- 몸통: 몸의 곡선에 꼭 맞는 윗옷 ----
def figure(y):  # 높이마다의 몸의 폭과 두께의 절반 (body_shape 의 맨몸과 같은 값)
    t = (1.12 - y) / 1.52; return body_shape._smooth(t, (0.0, 0.13), (0.05, 0.27), (0.11, 0.36), (0.22, 0.385), (0.36, 0.365), (0.57, 0.305), (0.75, 0.41), (0.88, 0.49), (1.1, 0.505)), body_shape._smooth(t, (0.0, 0.12), (0.05, 0.16), (0.12, 0.20), (0.28, 0.235), (0.57, 0.185), (0.8, 0.245), (1.1, 0.262)), t
def bodice(name, hem, add_=0.035, folds=0.4):  # hem(앞이 0 인 각도의 절댓값): 밑단의 높이
    def fn(U, V):
        a = around(U); deg_ = np.abs(np.degrees(np.arctan2(np.cos(a), -np.sin(a)))); lip = clip(1 - V / 0.05); t = clip((V - 0.05) / 0.95); y = hem(deg_) + (1.10 - hem(deg_)) * t; hx, hz, k = figure(y); x, z = sell(a, hx + add_, hz + add_, 2.7); z = z + body_shape._relief('F', k, x, z, hz)
        d = folds * 0.02 * (ridge(np.abs(x) * 6, y * 5 - np.abs(x) * 3, np.sign(z) * 4) - 0.35) * smooth(0.1, 0.35, y) * (1 - smooth(0.85, 1.0, y)) - 0.05 * smooth(0, 1, lip); x, z = push(x, z, d); return x, y + 0.03 * lip ** 2, z
    geo(name, 'UpperTorso'); add('torso', fn, 48, 24)
def upper_arm(name, pts, gather, amp, folds=0.012): geo(name, 'UpperArm'); lathe('darm', pts, 40 if gather else 22, 22, 1.05, gather, amp, 2.4, folds=folds)
def forearm(name, pts, gather=0, amp=0.0, folds=0.01): geo(name, 'LowerArm'); lathe('dfore', pts, 40 if gather else 20, 20, 1.05, gather, amp, 2.4, folds=folds)
SHORTS = lambda name: (geo(name, 'UpperLeg'), surf('waist', make_leg('UpperLeg', -0.30, 0.62, lambda s: (0.535 + 0 * s, 0.54 + 0 * s, 0.55 + 0 * s), 0, 0.12, 0.2, 0.08), 18, 10))
def boots(name, thick, top, toe=0.17, shaft_top=0.12, fat=0.645, waves=0.02):  # 신발: 밑창, 발등, 발목
    geo(name, 'Foot'); sole(thick, 0.05); upper(thick * 0.35, top, toe); geo(name, 'LowerLeg')
    def fn(U, V): t = V; y = -0.62 + (shaft_top + 0.62) * t; r = (fat + 0.05 * t + waves * np.sin(t * 9)) * np.where(t > 0.97, 0.9, 1); x, z = sell(around(U), r, r * 1.02, 2.4); x, z = push(x, z, 0.03 * smooth(0.86, 0.9, t) + 0.008 * ridge(x * 2, y * 4, z * 2)); return x, y, z
    surf('shaft', fn, 28, 12)
    for region in GEO[name]: GEO[name][region] = [(p[0], {'shoe': 'dshoe', 'extra2': 'dsole', 'shaft': 'dshaft'}[p[1]], *p[2:]) for p in GEO[name][region]]
def tights(name):
    for region, a, b, lo, hi in (('UpperLeg', -0.66, 0.62, 0.36, 0.12), ('LowerLeg', -0.62, 0.76, 0.05, 0.36)): geo(name, region); surf('dthigh' if region == 'UpperLeg' else 'dshin', make_leg(region, a, b, slim, lo, hi, 0.12, n=8), 18, 14)

# ==== J01: 반반 나뉜 큰 어릿광대. 두 뿔 후드, 커다란 주름 깃, 나팔바지 ====
FACE_EDGE = lambda q: np.radians(57 + 9 * np.cos(q) ** 2 - 20 * np.minimum(np.sin(q), 0) - 2 * np.maximum(np.sin(q), 0))  # 얼굴이 나오는 구멍의 크기. q: 오른쪽이 0, 위가 90도
def coif(U, V):  # 머리를 감싸는 두건. V 0 은 얼굴 둘레, 1 은 뒤통수
    q = PI2 * U; lip = clip(1 - V / 0.06); t = clip((V - 0.06) / 0.94); f = FACE_EDGE(q) + (np.pi - 0.03 - FACE_EDGE(q)) * t; s, c = np.sin(f), np.cos(f); low_ = clip(-np.sin(q)) * s; k = (np.abs(s) ** 2.35 + np.abs(c) ** 2.35) ** (-1 / 2.35)
    r = k * (1 + 0.012 * noise3(np.cos(q) * s * 4, np.sin(q) * s * 4, c * 4)) * (1 - 0.09 * smooth(0, 1, lip)); return 0.620 * s * np.cos(q) * r * (1 - 0.12 * low_ ** 2), 1.675 + s * np.sin(q) * r * 0.60 - 0.05 * low_ ** 3, -0.605 * c * r + 0.03 * (1 - lip) * 0
geo('JesterHood', 'Head'); add('big', coif, 44, 20, lambda U, V: (0 * U, 0 * U + 1.675, 0 * U))
HORN = ((0.10, 1.86, 0.02, 0.44), (0.30, 2.13, 0.03, 0.42), (0.58, 2.33, 0.03, 0.33), (0.86, 2.28, 0.02, 0.25), (1.05, 2.02, 0.0, 0.185), (1.13, 1.70, -0.02, 0.12), (1.14, 1.44, -0.03, 0.055))
def horn(s):
    at = lambda t: spline(HORN, t)
    def fn(U, V):
        x, y, z, r = at(V); e = 1e-3; x1, y1, *_ = at(np.minimum(V + e, 1)); x0, y0, *_ = at(np.maximum(V - e, 0)); L = np.hypot(x1 - x0, y1 - y0) + 1e-9; nx, ny = -(y1 - y0) / L, (x1 - x0) / L; a = PI2 * U; r = r * np.where(V > 0.97, 0.7, 1); c, d = np.cos(a), np.sin(a)
        r = r * (1 + 0.10 * (ridge(V * 7 + 0.6 * c, d * 1.3, 2.0 + s) - 0.35) * smooth(0.1, 0.3, V)); return s * (x + nx * c * r), y + ny * c * r, z + d * r * (0.86 - 0.20 * smooth(0.25, 0, V)) + 0.05 * smooth(0.25, 0, V)
    add('hornR' if s > 0 else 'hornL', fn, 22, 22, lambda U, V: (s * at(V)[0], at(V)[1], at(V)[2]))
horn(1); horn(-1)
def hood_bits(gender):
    out = []
    for s in (1, -1):
        tip = np.array([s * 1.14, 1.42, -0.03]); ax = rolled(facing(14 * s), -9 * s); out += loop('Metal', tip - ax[1] * 0.02, ax, 0.045, 0.014) + bell(tip - ax[1] * 0.205, 0.150, ax)
    return out + pom('White', (0, 2.12, -0.40), 0.085, 8)
bits('JesterHood', 'Head', hood_bits)
geo('GrandRuff', 'UpperTorso')
frill('collar', 1.10, 0.17, 0.165, 0.56, 6, 11, 0.075, 110, 9, droop=0.42, fold=0.5); frill('collar2', 1.03, 0.20, 0.19, 0.52, 32, 9, 0.060, 90, 8, droop=0.35, fold=0.45)
bits('GrandRuff', 'UpperTorso', lambda g: bow('Black', (0, 1.085, -0.30), facing(0, 30), 0.27, 0.0, 'Red') + bell((0, 0.985, -0.40), 0.055))
bodice('JesterBodice', lambda d: -0.02 - 0.20 * np.maximum(0, 1 - d / 42) ** 1.3 - 0.10 * np.maximum(0, (d - 130) / 50))
upper_arm('JesterBodice', ((0.02, 0.44), (0.17, 0.43), (0.265, 0.30), (0.275, 0.12), (0.215, -0.02), (0.172, -0.06), (0.168, -0.20), (0.158, -0.42), (0.10, -0.52)), 11, 0.016)
forearm('JesterBodice', ((0.10, 0.52), (0.160, 0.42), (0.166, 0.12), (0.160, -0.15), (0.150, -0.40), (0.12, -0.42)))
frill('dcuff', -0.25, 0.155, 0.16, 0.19, 38, 6, 0.012, 48, 6, hem=lambda d: 0.78 + 0.30 * np.abs(np.sin(np.radians(d * 3))), fold=0.1); frill('dfrill', -0.36, 0.145, 0.15, 0.17, 42, 9, 0.028, 72, 6)
bits('JesterBodice', 'LowerArm', lambda g: bell((0.19, -0.44, -0.06), 0.048) + strip('Red|Black', [(0.20 + 0.03 * math.sin(i * 1.1), -0.40 - 0.052 * i, 0.03 + 0.03 * math.sin(i * 0.9)) for i in range(11)], 0.028, (1, 0, 0)) + bell((0.21, -0.98, 0.03), 0.04))
def poms(gender): return [q for role, y, r in (('Black', 0.80, 0.088), ('Black', 0.50, 0.085), ('Red', 0.20, 0.085)) for q in pom(role, on('UpperTorso', ('JesterBodice',), gender, 0, y, r * 0.55), r, int(y * 10))]
bits('JesterBodice', 'UpperTorso', poms)
geo('JesterTrousers', 'LowerTorso'); lathe('waist', ((0.31, 0.16), (0.345, 0.10), (0.44, -0.05), (0.535, -0.22), (0.55, -0.40), (0.42, -0.50), (0.05, -0.50)), 36, 12, 0.60, n=2.8)
# 허리 둘레의 하얀 주름 자락: 앞이 벌어지고 옆과 뒤로 갈수록 길어지는 세 겹
WING_HEM = lambda near, far: (lambda d: near + (far - near) * smooth(30, 150, np.abs(d)) + 0.10 * np.sin(np.radians(d * 5)))
frill('leg', 0.13, 0.335, 0.225, 0.52, 40, 12, 0.062, 88, 7, span=(-166, 166), hem=WING_HEM(0.78, 1.0), droop=0.35)
frill('extraskirt', 0.06, 0.40, 0.27, 0.98, 58, 8, 0.075, 72, 8, span=(38, 322), hem=lambda d: 0.62 + 0.38 * smooth(40, 120, np.minimum(d, 360 - d)) + 0.06 * np.sin(np.radians(d * 4)), droop=0.30)
frill('under', 0.02, 0.44, 0.27, 1.42, 66, 6, 0.085, 64, 9, span=(66, 294), hem=lambda d: 0.62 + 0.38 * smooth(66, 150, np.minimum(d, 360 - d)) + 0.07 * np.sin(np.radians(d * 5)), droop=0.20)
def trousers_bits(gender):
    out = []
    for s, deg_ in ((1, 62), (-1, -62)):
        p = on('LowerTorso', ('JesterTrousers',), gender, deg_, -0.12, 0.03); ax = facing(deg_); q = p + ax[2] * 0.05; out += bow('Black' if s > 0 else 'Red', q, ax, 0.30, 0.9, 'Red' if s > 0 else 'Black')
        path = [q + np.array([0, -0.10 - 0.085 * i, 0]) + ax[2] * (0.05 + 0.010 * i) + ax[0] * 0.035 * math.sin(i * 0.9 + s) for i in range(12)]; out += strip('Red' if s > 0 else 'Black', path, 0.036, ax[2]) + bell(path[-1] - np.array([0, 0.07, 0]), 0.055, ax)
        side = q + ax[0] * 0.17 * s + ax[2] * 0.10; out += drop(side, 0.42, 6, ax) + card(side - ax[1] * 0.57, rolled(ax, 8 * s), 0.19, 'gem' if s > 0 else 'heart')
    return out
bits('JesterTrousers', 'LowerTorso', trousers_bits)
def flare_leg_real(region, y0, y1, hem):  # 바닥으로 갈수록 크게 퍼지는 바지통. 안쪽은 두 다리가 겹치지 않을 만큼만
    base = {'UpperLeg': -0.842, 'LowerLeg': -1.661}[region]
    def fn(U, V):
        inner = clip(1 - V / 0.10) if hem else 0 * V; t = clip((V - 0.10) / 0.90) if hem else V; y = y0 + (y1 - y0) * t; w = y + base; g = smooth(-0.75, -2.3, w); g = g * (0.35 + 0.65 * g); lo = 0.268 + 0.03 * g; hi = 0.292 + 0.50 * g; hz = 0.300 + 0.42 * g; k = 1 - (0 if hem else 0.45 * (1 - ends(t, 0.12, 0))) - (0.35 * (1 - ends(t, 0, 0.14)) if hem else 0.12 * (1 - ends(t, 0, 0.08)))
        k = k * (1.035 if hem else 1); x, z = sell(around(U), (lo + hi) / 2 * k, hz * k, 2.6); a = np.arctan2(z, x); d = 0.055 * g * np.sin(a * 7 + 0.8 * np.sin(a * 2)) + 0.014 * (ridge(x * 4, w * 1.4, z * 4) - 0.35) + 0.02 * np.exp(-((w + 0.62) / 0.16) ** 2) * ridge(x * 5 + z, w * 6 - x * 4, z * 3); x, z = push(x, z, d); k2 = 1 - 0.82 * smooth(0, 1, inner); return (hi - lo) / 2 + x * k2, y + 0.22 * np.sin(inner * np.pi / 2) + 0.018 * np.sin(a * 3) * (1 - t) * (hem > 0) + 0.10 * clip(-np.sin(a)) * (1 - t) ** 4 * (hem > 0), z * k2
    geo('JesterTrousers', region); add('dthigh' if region == 'UpperLeg' else 'dshin', fn, 40, 22 if hem else 12, lambda U, V: (0 * U + 0.05, y0 + (y1 - y0) * V, 0 * U))
flare_leg_real('UpperLeg', -0.64, 0.50, 0); flare_leg_real('LowerLeg', -0.40, 0.62, 1)  # 무릎을 굽혀도 틈이 안 보이게 위아래가 겹침
boots('JesterShoes', 0.20, 0.50, 0.20, 0.16, 0.655)
bits('JesterShoes', 'Foot', lambda g: pom('Black|Red', (0.0, 0.17, -0.50), 0.095))
def mask_point(U, V):  # 가면의 겉면. 코나 눈의 굴곡이 없는 매끄러운 곡면 하나. U 는 옆으로, V 는 위(0)에서 아래(1)로. 가장자리는 두건 안으로 들어감
    y = 0.485 - 1.050 * V; hx, hz = head_size(y); q = np.pi / 2 + (U - 0.5) * 2 * np.radians(80 - 10 * smooth(0.5, 0.85, V)); x, z = sell(q, hx, hz, SQUARE); z = -z; edge = np.minimum(np.minimum(U, 1 - U) / 0.13, np.minimum(V, 1 - V) / 0.03)
    x, z = push(x, z, 0.006 + 0.044 * smooth(0, 1, edge)); return x, y, z
def full_mask(): geo('FullMask', 'Head'); surf('mask', mask_point, 56, 48)  # 얼굴을 모두 가리는 매끈한 가면. 눈 자리는 검은 눈구멍을 그려서 막음
full_mask()

# ==== J02: 서커스 소녀. 고깔모자, 물방울 치마, 짝짝이 스타킹 ====
TILT = math.radians(-13); HAT_AT = np.array([-0.10, 2.23, -0.12])
def hair_top(x, z, lift=0.100):  # 정수리 근처에서 머리카락 겉면의 높이
    rho = (np.abs(x / (0.527 + lift)) ** SQUARE + np.abs(z / (0.509 + lift)) ** SQUARE) ** (1 / SQUARE); return PLACE_Y['Head'] + lift + 0.933 * (WIDEST + (CROWN - WIDEST) * (1 - clip(rho, 0, 0.99) ** 2.4) ** (1 / 2.4))
def perched(at, tilt, grip=9.0, k=1.0):  # 머리 위에 기울여 쓴 작은 모자. grip: 여기까지만 머리에 붙고 바깥의 챙은 빳빳함, k: 크기. 밑동은 머리의 곡면을 따라 휘어서 어느 쪽도 뜨지 않고, 위로 갈수록 곧음
    def fn(x, y, z):
        x, y, z = x * k, y * k, z * k; X, Y, Z = at[0] + x * math.cos(tilt) - y * math.sin(tilt), at[1] + x * math.sin(tilt) + y * math.cos(tilt), at[2] + z - y * 0.05
        g = np.minimum(1, grip / (np.hypot(x, z) + 1e-9)); gx = (X - at[0]) * g; return X, Y + (hair_top(at[0] + gx, at[2] + (Z - at[2]) * g) - at[1] - gx * math.tan(tilt)) * smooth(0.40, 0.04, y), Z
    return fn
tilted = perched(HAT_AT, TILT)
geo('PartyHat', 'Head')
def cone(U, V): r = 0.255 * (1 - V) ** 0.92 + 0.012; x, z = ring(U, r, r, 2); return tilted(x + 0.09 * V ** 2.2, 0.66 * V, z)
add('big', cone, 30, 14, lambda U, V: tilted(0 * U + 0.09 * V ** 2.2, 0.66 * V, 0 * U))
for part, y, L, d_, waves in (('hornR', 0.035, 0.21, 2, 13), ('hornL', 0.075, 0.13, -14, 11)):
    frill(part, y, 0.235, 0.235, L, d_, waves, 0.026, 84, 5, fold=0.4); f = GEO['PartyHat']['Head'][-1][2]
    def leaned(U, V, f=f): return tilted(*f(U, V))
    m = f.mid; GEO['PartyHat']['Head'].pop(); add(part, leaned, 84, 5, lambda U, V, m=m: tilted(*m(U, V)))
def party_bits(gender):
    P = lambda *p: np.array(tilted(*p)); out = pom('Red', P(0.09, 0.69, 0), 0.115, 4, 15, 11); ax = facing(0, 20)
    for deg_, role, r in ((-34, 'Red', 0.085), (4, 'White', 0.080), (38, 'Black', 0.085)): a = math.radians(deg_); out += rosette(role, P(0.32 * math.sin(a), 0.13, -0.32 * math.cos(a)), facing(deg_, 25), r * 1.25)
    for deg_ in (-60, -14, 22, 62): a = math.radians(deg_); out += oval('Metal', P(0.30 * math.sin(a), 0.055, -0.30 * math.cos(a)), (0.026,) * 3, EYE3, 8, 6)
    return out
bits('PartyHat', 'Head', party_bits)
geo('CircusRuff', 'UpperTorso'); frill('collar', 1.08, 0.165, 0.16, 0.30, 12, 13, 0.050, 110, 7, droop=0.35, fold=0.5); frill('collar2', 1.02, 0.19, 0.18, 0.30, 38, 12, 0.034, 96, 6, droop=0.25, fold=0.45)
lathe('inner', ((0.12, 1.19), (0.148, 1.18), (0.150, 1.14), (0.148, 1.10), (0.12, 1.09)), 30, 5, 1.0, n=2)
bits('CircusRuff', 'UpperTorso', lambda g: loop('Metal', (0, 1.10, -0.18), facing(0), 0.035, 0.010) + pom('Black', (0, 0.955, -0.36), 0.075, 6))
bodice('CircusBodice', lambda d: 0.02 - 0.17 * np.maximum(0, 1 - d / 38) ** 1.2 - 0.05 * np.maximum(0, (d - 130) / 50))
upper_arm('CircusBodice', ((0.02, 0.44), (0.17, 0.43), (0.245, 0.32), (0.235, 0.20), (0.180, 0.145), (0.255, 0.06), (0.290, -0.06), (0.255, -0.17), (0.165, -0.215), (0.155, -0.42), (0.10, -0.52)), 14, 0.018)
forearm('CircusBodice', ((0.10, 0.52), (0.158, 0.42), (0.158, 0.10), (0.150, -0.15), (0.142, -0.42), (0.11, -0.44)))
frill('dfrill', -0.24, 0.142, 0.148, 0.18, 48, 10, 0.028, 80, 6); frill('dcuff', -0.33, 0.142, 0.148, 0.16, 40, 10, 0.026, 80, 6)
geo('CircusBodice', 'UpperArm'); frill('dcuff', 0.13, 0.185, 0.19, 0.085, 10, 14, 0.018, 98, 5)
bits('CircusBodice', 'LowerArm', lambda g: bow('Black|Red', (0.17, -0.22, 0), facing(90), 0.16, 0.8))
bits('CircusBodice', 'UpperTorso', lambda g: [q for y, r in ((0.80, 0.082), (0.63, 0.078), (0.46, 0.070)) for q in pom('Red', on('UpperTorso', ('CircusBodice',), g, 0, y, r * 0.5), r, int(y * 100))])
geo('PeakSkirt', 'LowerTorso')
def points(count, low_, high, turn=0.0): return lambda d: low_ + (high - low_) * (1 - np.abs(((d + turn) / 360 * count) % 1 - 0.5) * 2) ** 1.15  # 손수건처럼 뾰족뾰족한 밑단
_top, _side = points(8, 0.74, 1.02, 22.5), lambda d: smooth(18, 95, np.abs(d))
frill('leg', 0.17, 0.33, 0.215, 1.06, 36, 10, 0.050, 112, 9, hem=lambda d: _top(d) * (0.84 + 0.28 * _side(d)), droop=0.42, fold=0.25)
_long = points(10, 0.70, 1.0, 0)
frill('extraskirt', 0.08, 0.38, 0.25, 1.80, 52, 10, 0.075, 100, 10, span=(48, 312), hem=lambda d: _long(d) * (0.55 + 0.45 * smooth(48, 120, np.minimum(d, 360 - d))), droop=0.28, fold=0.3)
frill('under', 0.10, 0.36, 0.24, 0.90, 44, 12, 0.045, 96, 7, droop=0.42, fold=0.3, hem=lambda d: 0.96 + 0.16 * _side(d))
SHORTS('PeakSkirt')
def skirt_bits(owner, y=0.02):
    def make(gender):
        skin = cloth('LowerTorso', (owner,), gender); at = np.array([0, PLACE_Y['LowerTorso'], 0]); out = [(r, v + at, f) for a, b, sag in ((14, 72, 0.20), (-72, -14, 0.20)) for r, v, f in hanging(skin, (a, y - PLACE_Y['LowerTorso']), (b, y - PLACE_Y['LowerTorso']), sag, 0.060, 0.024, 0.0075, 8, 4)]
        for deg_, low_, kind, role in ((41, -0.38, 'heart', 'Red'), (-41, -0.38, 'gem', 'White')):
            ax = facing(deg_, 28); p = on('LowerTorso', (owner,), gender, deg_, low_, 0.085); out += slab('MetalDark', p, ax, [(q[0] * 1.18, q[1] * 1.18) for q in (heart2(0.095) if kind == 'heart' else gem(0.080))], 0.030, 0.0) + slab(role, p + ax[2] * 0.012, ax, heart2(0.095) if kind == 'heart' else gem(0.080), 0.030, 0.028)
        for deg_, length, n, role in ((78, 0.98, 15, 'Red'), (-78, 0.98, 15, 'Black'), (108, 0.66, 10, 'White'), (-108, 0.66, 10, 'Red')):  # 옆에 길게 늘어진 사슬과 방울, 끝의 별
            ax = facing(deg_); p = on('LowerTorso', (owner,), gender, deg_, -0.52, 0.03); out += drop(p, length, n, ax) + pom(role, p - ax[1] * length * 0.55 + ax[2] * 0.01, 0.045, n, 10, 7) + bell(p - ax[1] * (length + 0.055), 0.048, ax) + slab('Metal', p - ax[1] * (length + 0.20), ax, soft(star(0, 0, 0.085, 0.5), 1), 0.022, 0.012)
        return out
    return make
bits('PeakCharms', 'LowerTorso', skirt_bits('PeakSkirt'))
tights('CircusTights'); geo('CircusTights', 'UpperLeg'); frill('dfrill', 0.02, 0.272, 0.285, 0.075, 20, 16, 0.014, 112, 4, limb=0.01)
bits('CircusTights', 'UpperLeg', lambda g: bow('Red|Black', (0.03, 0.0, -0.325), facing(0), 0.17, 0.7) + pom('White', (0.03, 0.0, -0.35), 0.026, 2, 8, 6))
boots('CircusBoots', 0.30, 0.50, 0.20, 0.16, 0.655)
bits('CircusBoots', 'LowerLeg', lambda g: bow('Black|Red', (0.03, -0.10, -0.40), facing(0, 8), 0.36, 0.85))
bits('CircusBoots', 'Foot', lambda g: pom('Red|Black', (0.10, 0.12, -0.44), 0.070, 9, 12, 8))

# ==== J03: 하트 인형. 작은 실크해트, 풍선 소매와 호박 치마, 갈라진 긴 자락 ====
HAT3 = perched(np.array([0.09, 2.23, -0.06]), math.radians(9), 0.385, 0.86); LACE3 = perched(np.array([0.09, 2.23, -0.06]), math.radians(9), 9.0, 0.86)  # 챙은 머리를 따라 살짝 휘고, 레이스는 끝까지 머리에 붙음
geo('HeartTopHat', 'Head')  # 작은 실크해트: 챙에서 정수리까지 한 면
TOP_HAT = np.array(((0.25, 0.03), (0.36, 0.022), (0.455, 0.028), (0.478, 0.045), (0.470, 0.064), (0.40, 0.066), (0.315, 0.070), (0.288, 0.085), (0.278, 0.14), (0.272, 0.21), (0.270, 0.28), (0.276, 0.36), (0.290, 0.44), (0.310, 0.52), (0.330, 0.585), (0.334, 0.606), (0.322, 0.622), (0.27, 0.628), (0.14, 0.622), (0.008, 0.620)))
def top_hat(U, V):
    k = V * (len(TOP_HAT) - 1); n = np.arange(len(TOP_HAT)); r, y = np.interp(k, n, TOP_HAT[:, 0]), np.interp(k, n, TOP_HAT[:, 1]); x, z = ring(U, r, r, 2); return HAT3(x, y - 0.045 + 0.030 * smooth(0.33, 0.48, r) * smooth(0.10, 0.05, y) * (np.abs(x) / 0.48) ** 2, z)
add('big', top_hat, 44, len(TOP_HAT) - 1, lambda U, V: HAT3(0 * U, 0 * U + 0.05 + 0.5 * smooth(0.35, 0.9, V), 0 * U))
frill('hornR', -0.002, 0.30, 0.30, 0.245, 3, 15, 0.022, 96, 5, fold=0.4); lace = GEO['HeartTopHat']['Head'].pop()[2]  # 챙 아래의 레이스
add('hornR', lambda U, V: LACE3(*lace(U, V)), 96, 5, lambda U, V: LACE3(*lace.mid(U, V)))
def top_hat_bits(gender):
    P = lambda x, y, z: np.array(HAT3(x, y - 0.045, z)); a = math.radians(-36); ax = facing(-36, 10); q = P(0.315 * math.sin(a), 0.155, -0.315 * math.cos(a)); out = bow('Red', q, ax, 0.44, 1.0)
    h = q + ax[2] * 0.075; out += slab('White', h, ax, heart2(0.098), 0.03, 0.02) + slab('Red', h + ax[2] * 0.016, ax, heart2(0.070), 0.03, 0.03)
    for g in (22, 58): b_ = math.radians(g); out += rosette('White' if g == 22 else 'Black', P(0.33 * math.sin(b_), 0.115, -0.33 * math.cos(b_)), facing(g, 25), 0.088)
    return out
bits('HeartTopHat', 'Head', top_hat_bits)
geo('HeartCollar', 'UpperTorso'); frill('collar', 1.06, 0.18, 0.17, 0.30, 52, 12, 0.020, 108, 7, droop=0.10, fold=0.2, hem=lambda d: 0.86 + 0.16 * np.abs(np.sin(np.radians(d * 6)))); frill('collar2', 1.10, 0.150, 0.145, 0.085, -62, 14, 0.018, 98, 5)
def collar_bits(g): ax = facing(0, 16); p = np.array([0, 0.955, -0.345]); return bow('Red', p, ax, 0.46, 0.95) + oval('Metal', p + ax[2] * 0.055, (0.055, 0.055, 0.03), ax, 14, 7) + oval('Red', p + ax[2] * 0.075, (0.040, 0.040, 0.03), ax, 12, 7)
bits('HeartCollar', 'UpperTorso', collar_bits)
bodice('HeartBodice', lambda d: 0.06 - 0.17 * np.maximum(0, 1 - np.abs(d - 0) / 26) - 0.12 * np.maximum(0, 1 - np.abs(d - 62) / 26) - 0.12 * np.maximum(0, 1 - np.abs(d - 128) / 26))
frill('edge', 0.165, 0.315, 0.205, 0.40, 2, 10, 0.024, 100, 7, hem=lambda d: 0.84 + 0.18 * np.abs(np.sin(np.radians(d * 6))), droop=0.95, fold=0.2)
upper_arm('HeartBodice', ((0.02, 0.44), (0.17, 0.43), (0.262, 0.30), (0.270, 0.13), (0.215, 0.01), (0.160, -0.03), (0.158, -0.42), (0.10, -0.52)), 12, 0.018)
frill('dcuff', -0.02, 0.165, 0.17, 0.115, 28, 10, 0.026, 80, 5)
forearm('HeartBodice', ((0.10, 0.52), (0.160, 0.40), (0.185, 0.30), (0.275, 0.16), (0.315, -0.06), (0.290, -0.24), (0.200, -0.345), (0.145, -0.37), (0.135, -0.44), (0.10, -0.45)), 12, 0.018)
frill('dfrill', -0.355, 0.145, 0.15, 0.13, 32, 10, 0.026, 80, 5)
bits('HeartBodice', 'LowerArm', lambda g: bow('White', (0.24, -0.33, -0.02), facing(78), 0.27, 0.75) + slab('Red', np.array([0.24, -0.33, -0.02]) + facing(78)[2] * 0.045, facing(78), heart2(0.035), 0.02, 0.012))
geo('PumpkinSkirt', 'LowerTorso'); lathe('leg', ((0.31, 0.16), (0.40, 0.09), (0.60, -0.08), (0.725, -0.32), (0.700, -0.54), (0.575, -0.70), (0.545, -0.735), (0.545, -0.80), (0.50, -0.80), (0.30, -0.70), (0.02, -0.66)), 72, 26, 0.80, 18, 0.020, 2.4)
SHORTS('PumpkinSkirt')
def petal(part, deg_, width, length, out_, down, curl=0.0, pointed=False, y=0.08, r=(0.335, 0.225), ripple=0.0):  # 허리에서 늘어뜨린 자락 한 장. width: 끝쪽의 폭
    s, u, n = facing(deg_); a0 = math.radians(deg_); bx, bz = sell(np.array(math.atan2(n[2], n[0])), r[0], r[1], 2.3); base_ = np.array([float(bx), y, float(bz)])
    def mid(U, t):
        x = (U * 2 - 1); L = length * t * ((1 - 0.30 * np.abs(x) ** 1.4) if pointed else (1 - 0.20 * np.abs(x) ** 2.6)); w = width / 2 * (0.42 + 0.58 * smooth(0, 0.55, t)); o = out_ * np.sin(np.minimum(1, t * 1.25) * np.pi / 2) ** 0.9 + curl * t ** 2 - 0.075 * width * x ** 2 * (0.3 + t) + ripple * t * np.sin(x * 5.2 + 0.6); return tuple(base_[k] + s[k] * x * w + n[k] * o + (0, -1, 0)[k] * L * down for k in range(3))
    sheet(part, mid, 10, 18, 0.014, False)
geo('HeartTails', 'LowerTorso')
for i, (deg_, w) in enumerate(((36, 0.46), (-36, 0.46), (80, 0.50), (-80, 0.50))): petal('extraskirt', deg_, w, 0.80 if i < 2 else 0.86, 0.60 if i < 2 else 0.60, 1.0)
for deg_, w, L, o in ((112, 0.66, 1.95, 0.80), (-112, 0.66, 1.95, 0.80), (152, 0.70, 1.72, 0.74), (-152, 0.70, 1.72, 0.74)): petal('under', deg_, w, L, o, 1.0, 0.10, True, 0.08, (0.40, 0.25), 0.07)
def tail_bits(gender):
    out = []
    for s in (1, -1):
        ax = facing(36 * s, 20); p = on('LowerTorso', ('PumpkinSkirt', 'HeartTails'), gender, 36 * s, -0.10, 0.03); out += slab('White', p, ax, heart2(0.098), 0.02, 0.01) + slab('Red', p + ax[2] * 0.012, ax, heart2(0.080), 0.025, 0.026) + drop(p - ax[1] * 0.07 + ax[2] * 0.02, 0.18, 4, ax, 0.022, 0.008) + oval('Metal' if s > 0 else 'Red', p - ax[1] * 0.29 + ax[2] * 0.03, (0.042,) * 3, ax, 10, 7)
        out += bow('Red', on('LowerTorso', ('PumpkinSkirt', 'HeartTails'), gender, 100 * s, 0.02, 0.05), facing(100 * s, 12), 0.40, 1.0, 'White')
        for deg_, L, o in ((112, 1.95, 0.90), (152, 1.72, 0.84)):  # 자락 끝에 매단 마름모 추
            ax = facing(deg_ * s); bx, bz = sell(np.array(math.atan2(ax[2][2], ax[2][0])), 0.40, 0.25, 2.3); p = np.array([float(bx), 0.08 - L, float(bz)]) + ax[2] * (o + 0.045); out += loop('Metal', p, ax, 0.032, 0.010) + oval('Black', p - ax[1] * 0.075, (0.045, 0.045, 0.045), ax, 10, 7) + slab('Metal', p - ax[1] * 0.235, ax, gem(0.098), 0.020, 0.004) + slab('Black', p - ax[1] * 0.235, ax, gem(0.078), 0.036, 0.022) + oval('Metal', p - ax[1] * 0.385, (0.020, 0.028, 0.020), ax, 8, 6)
    return out
bits('HeartTails', 'LowerTorso', tail_bits)
tights('HeartTights'); boots('HeartBoots', 0.24, 0.46, 0.17, -0.02, 0.62)
geo('HeartBoots', 'LowerLeg'); frill('dcuff', -0.34, 0.335, 0.35, 0.21, 62, 5, 0.020, 60, 7, limb=0.02, droop=0.35, fold=0.1)
bits('HeartBoots', 'LowerLeg', lambda g: bow('Red|Black', (0.40, -0.42, 0.04), facing(90), 0.28, 1.0) + slab('Black|Red', (0.03, -0.45, -0.475), facing(0, 24), heart2(0.055), 0.02, 0.016))

# ==== 헤어: 양쪽 색이 다른 풍성한 곱슬 양 갈래 ====
SPLIT.add('HairCurl'); SPLIT.add('HairCurlLow')
def ringlets(s, hat):  # 묶은 곳에서 부풀었다가 구불구불 말려 내려오는 다발
    at = np.array([s * 0.60, 0.20, 0.10]); r = np.random.RandomState(77)
    for i in range(10):
        q = PI2 * i / 10 + 0.3; ring_ = np.array([math.cos(q), 0.0, math.sin(q)]); long = r.uniform(0.85, 1.12); T = np.linspace(0, 1, 23); n = r.uniform(1.7, 2.2); phase = r.uniform(0, PI2); far = 0.23 + 0.07 * (i % 3); swell = np.sin(np.pi * np.minimum(1, T * 0.80 + 0.10)) ** 0.8; curl_ = (0.035 + 0.115 * T ** 0.8)
        P = at + np.outer(T, (s * 0.42, -1.18 * long, 0.10)) + np.outer(np.sin(np.pi * np.minimum(1, T * 1.35)) ** 0.9, (s * 0.24, 0.27, 0.0)) + np.outer(swell, ring_ * far * (1, 0, 0.9)) + np.stack([np.cos(T * n * PI2 + phase) * curl_, np.sin(T * n * PI2 + phase) * curl_ * 0.45, np.sin(T * n * PI2 + phase) * curl_], 1); strand(P, 0.112 - 0.045 * T, 0.050, 3.5, tuple(at + np.array([s * 0.25, -0.45, 0.05])), fine=i % 2)
def curl(r, h):
    flow(r, h, 9, (-50, 50), lambda g: 0.03 - 0.05 * np.cos(g * 0.12), sharp=3.2, lift=0.066, uneven=0.012, jitter=0.03, sway=0.10); both(r, h, (49, 72), 2, flat(-0.70), sharp=3, lift=0.066, uneven=0.004, wave=0.03, flick=0.05); both(r, h, (70, 112), 4, flat(-0.18), sharp=7, lift=0.052, uneven=0.004); flow(r, h, 10, (110, 250), flat(-0.38), sharp=7, lift=0.052, uneven=0.004, rows=2)
    for s in (-1, 1): ringlets(s, h)
hair('Curl', 41, curl)
for name in ('HairCurl', 'HairCurlLow'):  # 묶은 곳의 리본
    geo(name, 'Head')
    for s in (-1, 1):
        for role, v, f in bow('Red', (s * 0.68, 0.23, -0.06), facing(32 * s), 0.36, 0.95): put(role, v, f)
