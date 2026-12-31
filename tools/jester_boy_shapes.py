# 어릿광대 꾸미기의 남자용 세 벌(J04~J06)의 모양. make_style_models.py 가 jester_shapes.py 다음에 불러와 실행함 (도구는 jester_shapes.py 의 것을 함께 씀)
#   J01~J03 과 짝이 되는 바지 차림: J04 세 뿔 모자와 풍선 바지, J05 중산모와 통 넓은 바지, J06 실크해트와 연미복
#   재킷과 조끼는 허리가 잘록하지 않은 곧은 모양(suit)이고, 바지는 밑단 아래로 보이는 양말이나 부츠까지 한 모양에 들어 있음 (긴 바지를 입으면 게임이 부츠의 목을 감춤)

# ---- 도구 ----
def suit_half(y):  # 높이마다의 재킷의 폭과 두께의 절반
    k = 1.12 - y; return body_shape._smooth(k, (0.0, 0.13), (0.076, 0.27), (0.17, 0.375), (0.34, 0.415), (0.57, 0.410), (0.87, 0.392), (1.12, 0.425), (1.32, 0.465), (1.52, 0.480)), body_shape._smooth(k, (0.0, 0.12), (0.076, 0.16), (0.17, 0.205), (0.34, 0.250), (0.57, 0.262), (0.87, 0.245), (1.12, 0.262), (1.32, 0.280), (1.52, 0.290))
def suit(name, hem, folds=0.4):  # hem(앞이 0 인 각도의 절댓값): 밑단의 높이
    def fn(U, V):
        a = around(U); deg_ = np.abs(np.degrees(np.arctan2(np.cos(a), -np.sin(a)))); lip = clip(1 - V / 0.05); t = clip((V - 0.05) / 0.95); y = hem(deg_) + (1.10 - hem(deg_)) * t; hx, hz = suit_half(y); x, z = sell(a, hx, hz, 2.7)
        d = folds * 0.02 * (ridge(np.abs(x) * 6, y * 5 - np.abs(x) * 3, np.sign(z) * 4) - 0.35) * (1 - smooth(0.85, 1.0, y)) - 0.05 * smooth(0, 1, lip); x, z = push(x, z, d); return x, y + 0.03 * lip ** 2, z
    geo(name, 'UpperTorso'); add('torso', fn, 48, 26)
def chest(x, y): hx, hz = suit_half(y); return -hz * (1 - np.minimum(0.98, np.abs(x) / hx) ** 2.7) ** (1 / 2.7)  # 재킷 앞면의 z
def lapels(part, opening, outer, y0, y1, gap=0.026, thick=0.016):  # 재킷의 깃. opening(y): 안쪽 가장자리, outer(t): 폭 (t 0 은 목, 1 은 단추)
    for s in (1, -1):
        def mid(U, t, s=s): y = y0 + (y1 - y0) * t; x = opening(y) + outer(t) * U; return s * x, y + 0.05 * U * (1 - t), chest(x, y) - gap - 0.012 * np.sin(np.pi * clip(U))
        sheet(part, mid, 8, 18, thick, False)
def leg_pair(name, thigh, shin, waves=0, amp=0.0, nu=44):  # 바지 한쪽. 점: (안쪽 폭, 바깥쪽 폭, 앞뒤 폭, 높이), 아래에서 위로. 안쪽이 0.275 를 넘으면 두 다리가 겹침
    def knee(p, up): lo, hi, hz, w = p; return tuple((lo * k, hi * k, hz * k, w + up * q) for k, q in ((0.93, 0.035), (0.72, 0.075), (0.03, 0.095)))  # 무릎과 골반 쪽 끝은 둥글게 막음. 다리를 굽혀도 통 안이 뚫려 보이지 않게
    for region, part, pts, base, nv in (('UpperLeg', 'dthigh', knee(thigh[0], -1)[::-1] + thigh + knee(thigh[-1], 1), -0.842, 28), ('LowerLeg', 'dshin', shin + knee(shin[-1], 1), -1.661, 44)):
        def fn(U, V, pts=pts, base=base):
            lo, hi, hz, w = spline(pts, V); x, z = sell(around(U), (lo + hi) / 2, hz, 2.6); a = np.arctan2(z, x); big = smooth(0.29, 0.40, hi); d = 0.014 * (ridge(x * 4, w * 1.6, z * 4) - 0.35) * smooth(0.24, 0.29, hi); d = d + amp * big * np.sin(a * waves) if waves else d; x, z = push(x, z, d); return (hi - lo) / 2 + x, w - base, z
        geo(name, region); add(part, fn, nu, nv, lambda U, V, pts=pts, base=base: (0 * U + 0.04, spline(pts, V)[3] - base, 0 * U))
def hips(name): geo(name, 'LowerTorso'); lathe('waist', ((0.31, 0.16), (0.345, 0.10), (0.44, -0.05), (0.525, -0.20), (0.520, -0.34), (0.42, -0.46), (0.05, -0.48)), 36, 12, 0.60, n=2.8)
def sweep(role, pts, radii, seg=10, steps=18):  # 굵기가 변하는 굽은 막대. 양 끝은 둥글게 닫음
    P = np.stack(spline(pts, np.linspace(0, 1, steps)), -1); R = np.interp(np.linspace(0, 1, steps), np.linspace(0, 1, len(radii)), radii); d = np.gradient(P, axis=0); d /= np.linalg.norm(d, axis=1, keepdims=True); up = np.array([0.93, 0.2, 0.31]); vs = []
    for p, t, r in zip(P, d, R): s = unit(np.cross(t, up)); n = np.cross(s, t); vs += [p + (s * math.cos(PI2 * i / seg) + n * math.sin(PI2 * i / seg)) * r for i in range(seg)]
    vs += [P[0] - d[0] * R[0] * 0.5, P[-1] + d[-1] * R[-1] * 0.5]; e = steps * seg; fs = [(j * seg + i, j * seg + (i + 1) % seg, (j + 1) * seg + (i + 1) % seg, (j + 1) * seg + i) for j in range(steps - 1) for i in range(seg)] + [(e, (i + 1) % seg, i) for i in range(seg)] + [(e + 1, e - seg + i, e - seg + (i + 1) % seg) for i in range(seg)]
    return [(role, np.array(vs), fs)]
def heart_wire(role, at, axes, r, wire):  # 하트 모양의 테
    s, u, n = axes; pts = [np.array(at) + s * x + u * y for x, y in heart2(r)]; k, m = len(pts), 6; vs = []
    for i in range(k): t = unit(pts[(i + 1) % k] - pts[i - 1]); q = np.cross(t, n); vs += [pts[i] + (q * math.cos(PI2 * j / m) + n * math.sin(PI2 * j / m)) * wire for j in range(m)]
    return [(role, np.array(vs), [(i * m + j, i * m + (j + 1) % m, ((i + 1) % k) * m + (j + 1) % m, ((i + 1) % k) * m + j) for i in range(k) for j in range(m)])]
def daisy(at, axes, r, petal_='White', heart_='Metal', count=8):  # 둥근 꽃잎의 꽃
    s, u, n = axes; at = np.array(at, float); out = []
    for j in range(count): a = PI2 * j / count; d = s * math.cos(a) + u * math.sin(a); e = -s * math.sin(a) + u * math.cos(a); out += oval(petal_, at + d * r * 0.66, (r * 0.26, r * 0.42, r * 0.10), (e, d, np.cross(e, d)), 10, 6)
    return out + oval(heart_, at + n * r * 0.08, (r * 0.32, r * 0.32, r * 0.20), axes, 12, 7)

# ==== J04: 세 뿔 모자, 반쪽 가면, 짧은 재킷과 풍선 바지, 코가 말린 신발 ====
geo('TrioCap', 'Head')
def trio_dome(U, V):  # 앞머리가 보이게 눌러쓴 모자. 앞은 들리고 뒤는 내려옴
    a = V * np.pi / 2; r = 0.022 * smooth(0.0, 0.03, V) * (1 - smooth(0.17, 0.20, V)) - 0.035 * smooth(0.03, 0.0, V); x, z = sell(around(U), 0.668 + r, 0.650 + r, 2.4); g = np.maximum(0, np.cos(a)) ** 0.72; return x * g, 1.80 - 0.15 * (z / 0.65) * (1 - np.sin(a)) ** 1.6 + 0.60 * np.sin(a), z * g + 0.01
add('big', trio_dome, 44, 20, lambda U, V: (0 * U, 0 * U + 1.75, 0 * U))
SIDE_HORN = ((0.12, 1.98, 0.02, 0.44), (0.34, 2.26, 0.03, 0.40), (0.62, 2.42, 0.03, 0.31), (0.90, 2.34, 0.02, 0.235), (1.09, 2.07, 0.0, 0.17), (1.16, 1.78, -0.02, 0.11), (1.17, 1.54, -0.03, 0.055))
BACK_HORN = ((0.02, 2.04, 0.0, 0.42), (0.20, 2.32, 0.0, 0.37), (0.44, 2.52, 0.0, 0.29), (0.74, 2.54, 0.0, 0.22), (0.95, 2.38, 0.0, 0.16), (1.02, 2.10, 0.0, 0.105), (1.02, 1.90, 0.0, 0.055))
def bent_horn(part, pts, yaw):  # yaw: 뿔이 뻗는 쪽. 오른쪽이 0, 뒤가 90도
    c0, s0 = math.cos(math.radians(yaw)), math.sin(math.radians(yaw)); at = lambda t: spline(pts, t); spin = lambda x, y, z: (x * c0 - z * s0, y, x * s0 + z * c0)
    def fn(U, V):
        x, y, z, r = at(V); e = 1e-3; x1, y1, *_ = at(np.minimum(V + e, 1)); x0, y0, *_ = at(np.maximum(V - e, 0)); L = np.hypot(x1 - x0, y1 - y0) + 1e-9; nx, ny = -(y1 - y0) / L, (x1 - x0) / L; a = PI2 * U; r = r * np.where(V > 0.97, 0.7, 1); c, d = np.cos(a), np.sin(a)
        r = r * (1 + 0.10 * (ridge(V * 7 + 0.6 * c, d * 1.3, 2.0 + yaw) - 0.35) * smooth(0.1, 0.3, V)); return spin(x + nx * c * r, y + ny * c * r, z + d * r * (0.86 - 0.20 * smooth(0.25, 0, V)))
    add(part, fn, 22, 22, lambda U, V: spin(*at(V)[:3]))
bent_horn('hornR', SIDE_HORN, 0); bent_horn('hornL', SIDE_HORN, 180); bent_horn('leg', BACK_HORN, 90)
def trio_bits(g):
    out = []
    for tip, deg_, roll_ in (((1.17, 1.52, -0.03), 14, -7), ((-1.17, 1.52, -0.03), -14, 7), ((0.0, 1.88, 1.03), 180, 0)): tip = np.array(tip); ax = rolled(facing(deg_), roll_); out += loop('Metal', tip - ax[1] * 0.02, ax, 0.045, 0.014) + bell(tip - ax[1] * 0.205, 0.150, ax)
    p = np.array([0, 2.00, -0.70]); ax = facing(0, 12); return out + slab('Metal', p, ax, gem(0.082), 0.03, 0.01) + slab('Red', p + ax[2] * 0.014, ax, gem(0.058), 0.03, 0.03)
bits('TrioCap', 'Head', trio_bits)
def half_mask(U, V):  # 얼굴의 왼쪽 절반만 가리는 매끈한 가면
    y = 0.30 - 0.86 * V; hx, hz = head_size(y); q = np.pi / 2 + 0.02 + U * np.radians(80 - 10 * smooth(0.5, 0.85, V)); x, z = sell(q, hx, hz, SQUARE); z = -z; edge = np.minimum(np.minimum(U, 1 - U) / 0.10, np.minimum(V, 1 - V) / 0.05); x, z = push(x, z, 0.004 + 0.044 * smooth(0, 1, edge)); return x, y, z
geo('HalfMask', 'Head'); surf('mask', half_mask, 32, 44, lambda P: (0 * P[0], P[1], 0 * P[2]))
geo('NeatRuff', 'UpperTorso'); frill('collar', 1.09, 0.165, 0.16, 0.36, 14, 12, 0.055, 110, 8, droop=0.38, fold=0.5)
bits('NeatRuff', 'UpperTorso', lambda g: bow('Black', (0, 1.03, -0.42), facing(0, 24), 0.34, 0.9, 'Red') + bell((0, 0.93, -0.475), 0.060))
JOKER_OPEN = lambda y: 0.015 + 0.17 * smooth(0.34, 0.98, y) + 0.17 * smooth(0.30, -0.12, y)
suit('JokerBodice', lambda d: -0.06 - 0.16 * np.maximum(0, 1 - d / 26) ** 1.2 - 0.06 * np.maximum(0, (d - 120) / 60))
lapels('collar2', JOKER_OPEN, lambda t: 0.155 * smooth(1.02, 0.35, t) * (0.75 + 0.25 * smooth(0, 0.25, t)), 0.98, 0.36)
def joker_buttons(g): return [q for s in (1, -1) for y, d in ((0.30, 0.085), (0.14, 0.115), (-0.02, 0.150)) for q in oval('Metal', (s * (d * 1.35 + 0.02), y, float(chest(d * 1.35 + 0.02, y)) - 0.012), (0.034, 0.034, 0.018), EYE3, 12, 7)]
bits('JokerBodice', 'UpperTorso', joker_buttons)
upper_arm('JokerBodice', ((0.02, 0.45), (0.17, 0.44), (0.285, 0.32), (0.305, 0.14), (0.245, -0.01), (0.178, -0.06), (0.175, -0.20), (0.165, -0.42), (0.10, -0.52)), 11, 0.017)
forearm('JokerBodice', ((0.10, 0.52), (0.165, 0.42), (0.172, 0.12), (0.168, -0.15), (0.158, -0.40), (0.12, -0.42)))
frill('dcuff', -0.27, 0.165, 0.17, 0.20, -58, 6, 0.010, 48, 6, hem=lambda d: 0.78 + 0.30 * np.abs(np.sin(np.radians(d * 3))), fold=0.1); frill('dfrill', -0.36, 0.150, 0.155, 0.14, 52, 9, 0.024, 72, 6)
geo('JokerBodice', 'LowerTorso')  # 재킷의 뒷자락: 끝에 방울을 단 두 갈래
for deg_ in (150, -150): petal('under', deg_, 0.62, 1.30, 0.44, 1.0, 0.06, True, 0.02, (0.44, 0.275), 0.04)
for deg_ in (96, -96): petal('extraskirt', deg_, 0.50, 0.78, 0.34, 1.0, 0.03, True, 0.02, (0.44, 0.275))
def joker_tails(g):
    out = []
    for deg_, L, o in ((150, 1.30, 0.50), (-150, 1.30, 0.50), (96, 0.78, 0.37), (-96, 0.78, 0.37)): ax = facing(deg_); bx, bz = sell(np.array(math.atan2(ax[2][2], ax[2][0])), 0.44, 0.275, 2.3); out += bell(np.array([float(bx), 0.02 - L - 0.05, float(bz)]) + ax[2] * o, 0.062, ax)
    return out
bits('JokerBodice', 'LowerTorso', joker_tails)
hips('BalloonTrousers')
leg_pair('BalloonTrousers', ((0.25, 0.36, 0.35, -1.46), (0.272, 0.42, 0.40, -1.20), (0.272, 0.42, 0.39, -0.90), (0.268, 0.37, 0.36, -0.62), (0.264, 0.315, 0.335, -0.42), (0.250, 0.268, 0.27, -0.27)),
    ((0.10, 0.10, 0.10, -2.32), (0.215, 0.225, 0.23, -2.28), (0.225, 0.235, 0.245, -2.02), (0.255, 0.268, 0.283, -1.985), (0.258, 0.272, 0.287, -1.87), (0.238, 0.252, 0.262, -1.845), (0.270, 0.37, 0.35, -1.77), (0.274, 0.455, 0.435, -1.60), (0.274, 0.460, 0.440, -1.35), (0.273, 0.425, 0.405, -1.08)), 10, 0.020, 60)
bits('BalloonTrousers', 'LowerLeg', lambda g: bow('Black|Red', (0.20, -0.27, -0.24), facing(42), 0.26, 0.9) + bell(np.array([0.20, -0.27, -0.24]) + facing(42)[2] * 0.05 - np.array([0, 0.08, 0]), 0.042, facing(42)))
boots('CurlShoes', 0.20, 0.42, 0.12, 0.10, 0.62)
bits('CurlShoes', 'Foot', lambda g: sweep('Black|Red', ((0.03, 0.12, -0.22), (0.03, 0.115, -0.40), (0.03, 0.14, -0.55), (0.03, 0.24, -0.65), (0.03, 0.37, -0.64), (0.03, 0.42, -0.55), (0.03, 0.38, -0.49)), (0.20, 0.185, 0.145, 0.105, 0.078, 0.056, 0.036), 16, 28) + bell((0.03, 0.30, -0.475), 0.060))

# ==== J05: 서커스 소년. 데이지를 꽂은 중산모, 빨간 코, 물방울 셔츠와 조끼, 통 넓은 바지, 커다란 신발 ====
BOWLER_AT = perched(np.array([0.08, 2.23, -0.08]), math.radians(11), 0.385, 1.10)
BOWLER = np.array(((0.25, 0.03), (0.35, 0.022), (0.44, 0.032), (0.482, 0.062), (0.488, 0.090), (0.462, 0.092), (0.405, 0.066), (0.335, 0.066), (0.308, 0.085), (0.306, 0.15), (0.305, 0.22), (0.298, 0.29), (0.272, 0.36), (0.222, 0.415), (0.150, 0.450), (0.075, 0.465), (0.008, 0.468)))
geo('BowlerHat', 'Head')
def bowler(U, V): k = V * (len(BOWLER) - 1); n = np.arange(len(BOWLER)); r, y = np.interp(k, n, BOWLER[:, 0]), np.interp(k, n, BOWLER[:, 1]); x, z = ring(U, r, r, 2); return BOWLER_AT(x, y - 0.045 + 0.05 * smooth(0.36, 0.48, r) * smooth(0.14, 0.09, y) * (np.abs(x) / 0.48) ** 2, z)
add('big', bowler, 44, (len(BOWLER) - 1) * 2, lambda U, V: BOWLER_AT(0 * U, 0 * U + 0.05 + 0.3 * smooth(0.35, 0.9, V), 0 * U))
def bowler_bits(g):
    P = lambda x, y, z: np.array(BOWLER_AT(x, y - 0.045, z)); a = math.radians(-48); q = P(0.315 * math.sin(a), 0.13, -0.315 * math.cos(a)); top = q + np.array([-0.16, 0.62, -0.04]); ax = rolled(facing(-14, 14), 10)
    out = sweep('Black', (q, q + np.array([-0.10, 0.16, -0.03]), q + np.array([-0.03, 0.34, -0.03]), top), (0.022, 0.018, 0.017, 0.016), 8, 20) + daisy(top, ax, 0.185) + bow('Red', q, facing(-48, 10), 0.36, 0.8)
    return out + daisy(P(0.325 * math.sin(math.radians(4)), 0.115, -0.325 * math.cos(math.radians(4))), facing(4, 20), 0.085, 'White', 'Red', 6)
bits('BowlerHat', 'Head', bowler_bits)
bits('ClownNose', 'Head', lambda g: oval('Red', (0, 1.455, -0.545), (0.078, 0.074, 0.070), EYE3, 18, 12))
geo('BigBow', 'UpperTorso'); frill('collar', 1.07, 0.165, 0.16, 0.25, 30, 8, 0.030, 96, 7, droop=0.35, fold=0.4)
def big_bow(g): p, ax = np.array([0, 0.93, -0.375]), facing(0, 12); return bow('White', p + ax[2] * -0.02, ax, 0.62, 0.0) + bow('Red', p + ax[2] * 0.035, ax, 0.54, 0.0, 'Black')
bits('BigBow', 'UpperTorso', big_bow)
suit('BoyBodice', lambda d: 0.00 - 0.15 * np.maximum(0, 1 - np.abs(d - 13) / 20) - 0.04 * np.maximum(0, (d - 120) / 60))
def boy_bits(g):
    out = [q for y, r in ((0.60, 0.066), (0.41, 0.064), (0.22, 0.062)) for q in pom('White' if y == 0.41 else 'Red', (0, y, float(chest(0, y)) - r * 0.5), r, int(y * 100))]; at = np.array([0, PLACE_Y['UpperTorso'], 0]); skin = cloth('UpperTorso', ('BoyBodice',), g)
    return out + [(r, v + at, f) for r, v, f in hanging(skin, (6, 0.22 - at[1]), (46, 0.20 - at[1]), 0.10, 0.052, 0.021, 0.0068, 8, 4)]  # 조끼 주머니의 시곗줄
bits('BoyBodice', 'UpperTorso', boy_bits)
upper_arm('BoyBodice', ((0.02, 0.45), (0.17, 0.44), (0.262, 0.34), (0.275, 0.16), (0.262, -0.02), (0.228, -0.18), (0.200, -0.36), (0.12, -0.50)), 12, 0.018)
forearm('BoyBodice', ((0.12, 0.52), (0.205, 0.42), (0.238, 0.26), (0.258, 0.05), (0.246, -0.14), (0.190, -0.25), (0.158, -0.275), (0.158, -0.36), (0.12, -0.38)), 12, 0.018)
frill('dfrill', -0.33, 0.150, 0.155, 0.17, 44, 10, 0.028, 80, 6)
hips('BaggyTrousers')
leg_pair('BaggyTrousers', ((0.25, 0.35, 0.34, -1.46), (0.272, 0.39, 0.37, -1.20), (0.270, 0.36, 0.350, -0.80), (0.264, 0.320, 0.338, -0.42), (0.250, 0.268, 0.27, -0.27)),
    ((0.10, 0.10, 0.10, -2.32), (0.222, 0.232, 0.24, -2.28), (0.225, 0.235, 0.245, -2.06), (0.262, 0.375, 0.36, -2.045), (0.280, 0.425, 0.405, -2.02), (0.280, 0.420, 0.400, -1.86), (0.268, 0.385, 0.37, -1.835), (0.274, 0.400, 0.38, -1.50), (0.274, 0.395, 0.375, -1.08)))
def baggy_bits(g):
    out = []
    for s in (1, -1):  # 옆으로 내린 멜빵과 단추
        path = [on('LowerTorso', ('BaggyTrousers',), g, s * (38 + 74 * t), 0.06 - 0.40 * 4 * t * (1 - t) * (0.9 + 0.1 * t), 0.035) for t in np.linspace(0, 1, 13)]; out += strip('Red' if s > 0 else 'Black', path, 0.040, facing(s * 75)[2]); ax = facing(s * 38); out += oval('Metal', path[0] + ax[2] * 0.02, (0.045, 0.045, 0.022), ax, 12, 7)
    return out
bits('BaggyTrousers', 'LowerTorso', baggy_bits)
boots('ClownShoes', 0.20, 0.42, 0.24, 0.10, 0.62)
bits('ClownShoes', 'Foot', lambda g: oval('Red|Black', (0.03, 0.105, -0.40), (0.272, 0.165, 0.215), EYE3, 22, 14) + bow('White', (0.03, 0.29, -0.23), facing(0, 40), 0.30, 0.7))

# ==== J06: 하트 신사. 실크해트, 하트 외알 안경, 레이스 크라바트, 연미복, 승마 바지와 긴 부츠 ====
GENT_AT = perched(np.array([-0.06, 2.23, -0.06]), math.radians(-8), 0.385, 1.10)
geo('GentTopHat', 'Head')
def gent_hat(U, V): k = V * (len(TOP_HAT) - 1); n = np.arange(len(TOP_HAT)); r, y = np.interp(k, n, TOP_HAT[:, 0]), np.interp(k, n, TOP_HAT[:, 1]); x, z = ring(U, r, r, 2); return GENT_AT(x, y * 1.06 - 0.045 + 0.045 * smooth(0.33, 0.48, r) * smooth(0.10, 0.05, y) * (np.abs(x) / 0.48) ** 2, z)
add('big', gent_hat, 44, len(TOP_HAT) - 1, lambda U, V: GENT_AT(0 * U, 0 * U + 0.05 + 0.5 * smooth(0.35, 0.9, V), 0 * U))
def gent_hat_bits(g):
    P = lambda x, y, z: np.array(GENT_AT(x, y - 0.045, z)); a = math.radians(40); ax = rolled(facing(40, 6), -22); q = P(0.318 * math.sin(a), 0.16, -0.318 * math.cos(a)); out = []
    for k, (dx, h, role) in enumerate(((0.10, 0.66, 'White'), (0.30, 0.52, 'Red'), (-0.06, 0.40, 'Black'))):  # 둥글게 휜 깃털 세 가닥
        path = [q + ax[0] * (dx * t + 0.20 * t * t) + ax[1] * h * math.sin(t * 1.9) + ax[2] * (0.03 + 0.03 * k) for t in np.linspace(0, 1, 12)]; vs, fs = [], []
        for i, p in enumerate(path): t = i / 11; d = unit(path[min(i + 1, 11)] - path[max(i - 1, 0)]); side = unit(np.cross(d, ax[2])); w = 0.075 * max(0.12, math.sin(math.pi * (0.10 + 0.84 * t)) ** 0.6); vs += [p - side * w, p + ax[2] * 0.018, p + side * w, p - ax[2] * 0.012]
        for i in range(11): fs += [(4 * i + j, 4 * i + (j + 1) % 4, 4 * i + 4 + (j + 1) % 4, 4 * i + 4 + j) for j in range(4)]
        out.append((role, np.array(vs), fs + [(3, 2, 1, 0), (44, 45, 46, 47)]))
    h = q + ax[2] * 0.075; return out + slab('Metal', h, ax, heart2(0.120), 0.03, 0.0) + slab('Red', h + ax[2] * 0.014, ax, heart2(0.092), 0.03, 0.035)
bits('GentTopHat', 'Head', gent_hat_bits)
def monocle(g): ax = facing(-14); p = np.array([-0.250, 1.565, -0.548]); return heart_wire('Metal', p, ax, 0.170, 0.0125) + loop('Metal', p + ax[0] * 0.150 + ax[1] * 0.03, ax, 0.022, 0.007, 8) + drop(p + ax[0] * 0.165 + ax[1] * 0.01, 0.30, 9, ax, 0.016, 0.0055) + slab('Red', p + ax[0] * 0.165 - ax[1] * 0.335, ax, heart2(0.042), 0.018, 0.012)
bits('HeartMonocle', 'Head', monocle)
geo('Cravat', 'UpperTorso'); lathe('inner', ((0.12, 1.205), (0.160, 1.195), (0.172, 1.13), (0.182, 1.05), (0.14, 1.03)), 30, 6, 1.0, n=2)
for y0, w, L, out_ in ((0.62, 0.42, 0.26, 0.030), (0.78, 0.38, 0.25, 0.048), (0.93, 0.33, 0.24, 0.062)):  # 가슴에 세 겹으로 늘어진 레이스
    def tier(U, t, y0=y0, w=w, L=L, out_=out_): x = U * 2 - 1; X = x * w / 2 * (0.40 + 0.60 * t ** 0.7); y = y0 - L * t * (1 - 0.18 * x * x) + 0.012 * np.cos(x * 15) * t; return X, y, chest(np.abs(X), np.minimum(y, 0.9)) - out_ - 0.045 * t - 0.030 * np.sin(x * 9.5) * t ** 0.8
    sheet('collar', tier, 36, 8, 0.010, False)
bits('Cravat', 'UpperTorso', lambda g: slab('Metal', (0, 0.965, -0.335), facing(0, 18), heart2(0.100), 0.03, 0.0) + slab('Red', np.array([0, 0.965, -0.335]) + facing(0, 18)[2] * 0.014, facing(0, 18), heart2(0.076), 0.03, 0.032))
GENT_OPEN = lambda y: 0.05 + 0.15 * smooth(0.30, 0.98, y) + 0.22 * smooth(0.26, -0.08, y)
suit('GentBodice', lambda d: -0.02 - 0.13 * np.maximum(0, 1 - np.abs(d - 14) / 18) - 0.06 * np.maximum(0, (d - 120) / 60), 0.3)
lapels('collar2', GENT_OPEN, lambda t: 0.165 * smooth(1.02, 0.30, t) * (0.80 + 0.20 * smooth(0, 0.3, t)), 0.99, 0.28)
def gent_bits(g):
    out = [q for y in (0.40, 0.26, 0.12) for q in oval('Metal', (0, y, float(chest(0, y)) - 0.012), (0.028, 0.028, 0.017), EYE3, 12, 7)]; at = np.array([0, PLACE_Y['UpperTorso'], 0]); skin = cloth('UpperTorso', ('GentBodice',), g)
    for sag in (0.10, 0.20): out += [(r, v + at, f) for r, v, f in hanging(skin, (-24, 0.30 - at[1]), (-62, 0.80 - at[1]), sag, 0.056, 0.022, 0.0072, 8, 4)]
    return out
bits('GentBodice', 'UpperTorso', gent_bits)
upper_arm('GentBodice', ((0.02, 0.46), (0.17, 0.45), (0.222, 0.34), (0.218, 0.12), (0.200, -0.12), (0.185, -0.42), (0.10, -0.52)), 0, 0.0)
def epaulet(g):  # 어깨의 술 장식
    out = oval('Red', (0.05, 0.435, 0), (0.225, 0.050, 0.225), EYE3, 20, 8) + [('Metal', *torus(np.array([0.05, 0.425, 0]), np.array([1.0, 0, 0]), np.array([0, 0, 1.0]), 0.222, 0.222, 0.018, 24, 5))]
    for i in range(13): a = math.radians(-96 + 16 * i); out += oval('Metal', (0.05 + 0.232 * math.cos(a), 0.355, 0.232 * math.sin(a)), (0.021, 0.070, 0.021), EYE3, 7, 5)
    return out
bits('GentBodice', 'UpperArm', epaulet)
forearm('GentBodice', ((0.10, 0.52), (0.186, 0.42), (0.182, 0.10), (0.180, -0.06), (0.222, -0.085), (0.236, -0.12), (0.224, -0.33), (0.200, -0.36), (0.12, -0.37))); frill('dfrill', -0.33, 0.150, 0.155, 0.17, 50, 10, 0.026, 80, 6)
bits('GentBodice', 'LowerArm', lambda g: [q for y in (-0.15, -0.23, -0.31) for q in oval('Metal', (0.236, y, -0.045), (0.016, 0.024, 0.024), EYE3, 10, 6)])
geo('GentBodice', 'LowerTorso')  # 연미복의 긴 뒷자락 둘
for deg_ in (152, -152): petal('under', deg_, 0.66, 1.72, 0.46, 1.0, 0.08, True, 0.02, (0.44, 0.275), 0.05)
for deg_ in (108, -108): petal('extraskirt', deg_, 0.42, 1.05, 0.36, 1.0, 0.04, True, 0.02, (0.44, 0.275))
hips('RidingTrousers')
leg_pair('RidingTrousers', ((0.235, 0.25, 0.26, -1.46), (0.258, 0.292, 0.292, -1.24), (0.268, 0.352, 0.330, -0.92), (0.268, 0.345, 0.335, -0.64), (0.264, 0.315, 0.335, -0.42), (0.250, 0.268, 0.27, -0.27)),
    ((0.10, 0.10, 0.10, -2.32), (0.228, 0.238, 0.25, -2.28), (0.226, 0.236, 0.250, -2.10), (0.236, 0.252, 0.264, -1.92), (0.256, 0.282, 0.292, -1.62), (0.268, 0.305, 0.312, -1.42), (0.274, 0.322, 0.328, -1.365), (0.272, 0.318, 0.324, -1.335), (0.254, 0.286, 0.290, -1.325), (0.266, 0.305, 0.304, -1.20), (0.270, 0.330, 0.318, -1.06)))
bits('RidingTrousers', 'LowerLeg', lambda g: slab('Metal', (0.03, 0.205, -0.345), facing(0), heart2(0.078), 0.024, 0.0) + slab('Red|White', (0.03, 0.205, -0.357), facing(0), heart2(0.058), 0.026, 0.022) + bow('White|Red', (0.36, 0.24, 0.02), facing(90), 0.26, 0.9))
boots('GentBoots', 0.24, 0.46, 0.14, 0.10, 0.62)

# ==== 헤어: 양쪽 색이 다른 짧고 풍성한 곱슬머리 ====
SPLIT.add('HairTousle'); SPLIT.add('HairTousleLow')
def tousle(r, h):
    flow(r, h, 9, (-52, 52), lambda g: 0.06 + 0.05 * np.sin(g * 0.23), sway=0.24, flick=0.10, turn=0.35, sharp=2.6, lift=0.105, jitter=0.04, uneven=0.030, wave=0.045); both(r, h, (50, 112), 5, lambda g: -0.20, sway=0.18, flick=0.16, turn=0.35, sharp=2.6, lift=0.110, jitter=0.07, uneven=0.030, wave=0.05); flow(r, h, 12, (108, 252), flat(-0.40), sway=0.18, flick=0.18, turn=0.35, sharp=2.6, lift=0.115, jitter=0.08, rows=2, uneven=0.030, wave=0.05)
hair('Tousle', 53, tousle)
