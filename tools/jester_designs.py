# 어릿광대 꾸미기 세 벌(J01~J03)의 무늬와 색. 모양은 jester_shapes.py, 칠하는 도구는 style_designs.py
#   c.x, c.y, c.z 는 실제 크기(스터드). 얇은 천(sheet, frill)은 c.V 가 0.5 보다 작으면 겉, 크면 안감이고 허리 쪽이 0, 밑단이 0.5
RED, WINE, COAL, IVORY, GOLD, SILVER = '9C1A28', '5E101B', '231F26', 'EFE8DA', 'D8A344', 'C9CDD6'
def cloth_(c, color, weave=0.05): return plain(c, color) * grain(c, weave, 46) * (1 + 0.02 * np.sin((c.x + c.y + c.z) * 420))[..., None]
def turn_(c): return np.arctan2(c.x, -c.z)  # 앞이 0, 바깥(오른쪽)이 +
def where(on, a, b): return np.where(np.asarray(on)[..., None], a, b)
def lattice(u, v, soft=9.0): return clip(0.5 + soft * np.sin(np.pi * (u + v)) * np.sin(np.pi * (u - v)))  # 마름모 무늬: 1 과 0 이 번갈아
def checks(u, v, soft=9.0): return clip(0.5 + soft * np.sin(np.pi * u) * np.sin(np.pi * v))
def shape(b, d, color, edge=None, on_=True):  # 도형 하나. edge: 바느질한 테두리의 색
    d = np.where(on_, d, 9); b = shadow(b, d - 0.012, 0.35)
    if edge: b = mix(b, cover(d - 0.010), edge)
    return mix(b, cover(d), color)
def crosses(b, X, Y, spots, r=0.040, color='EDE6DA', on_=True):  # X 모양으로 꿰맨 자국
    for x, y, t in spots:
        p, q = X - x, Y - y; p, q = p * math.cos(t) + q * math.sin(t), q * math.cos(t) - p * math.sin(t); d = np.minimum(d_line(p, q, [(-r, -r), (r, r)]), d_line(p, q, [(-r, r), (r, -r)])) - 0.0085; d = np.where(on_, d, 9); b = shadow(b, d - 0.006, 0.4); b = mix(b, cover(d), color)
    return b
def sewn(b, d, along, color='D9D2C6', size=20, w=0.0055): return mix(b, cover(np.abs(d) - w) * (np.sin(along * size * np.pi) > -0.2) * 0.9, color)  # 점선 바느질
def ladder(b, d, along, color='EDE6DA', gap=0.075, half_=0.026):  # 솔기를 가로지르는 짧은 땀
    k = (along / gap) % 1 - 0.5; q = np.maximum(np.abs(d) - half_, np.abs(k) * gap - 0.0065); return mix(shadow(b, q - 0.004, 0.35), cover(q), color)
def lacing(b, X, Y, y0, y1, half_, step, color, w=0.011):  # 엇갈려 묶은 끈과 쇠구멍
    n = int(round((y1 - y0) / step)); best = np.full(X.shape, 9.0)
    for i in range(n): a, e = y0 + step * i, y0 + step * (i + 1); best = np.minimum(best, np.minimum(d_line(X, Y, [(-half_, a), (half_, e)]), d_line(X, Y, [(half_, a), (-half_, e)])))
    b = shadow(b, best - w - 0.006, 0.5); b = mix(b, cover(best - w - 0.003), rgb(color) * 0.45); b = mix(b, cover(best - w), color)
    for i in range(n + 1):
        for s in (-1, 1): b = metal(b, np.abs(np.hypot(X - s * half_, Y - y0 - step * i) - 0.015) - 0.006, 0.8 + (Y - y0 - step * i) * 8, 0.005)
    return b
def edging(b, c, color, w=0.05, line=None, scallop=0, lace_=False):  # 밑단의 띠, 바느질, 레이스 구멍 (t 로 잰 폭)
    t = np.where(c.V <= 0.5, c.V * 2, 2 - c.V * 2); e = 1 - t + (0.030 * np.abs(np.sin(c.U * np.pi * scallop)) if scallop else 0); b = mix(b, cover(e - w, 0.012), color)
    if line: b = mix(b, cover(np.abs(e - w * 1.35) - 0.008, 0.008) * (np.sin(c.U * PI2 * 90) > -0.3), line)
    if lace_: u = (c.U * scallop) % 1 - 0.5; b = mix(b, cover(np.hypot(u * 0.12, e - w * 0.62) - 0.014, 0.012), rgb(color) * 0.45)
    return b
def ruffled(color, lining, edge=None, w=0.05, scallop=0, lace_=False, art=None, line=None, weave=0.04):  # 주름 자락: 겉과 안감의 색이 다르고, 잡은 주름의 결이 있음
    def f(c):
        out = c.V <= 0.5; t = np.where(out, c.V * 2, 2 - c.V * 2); b = where(out, cloth_(c, color, weave), cloth_(c, lining, weave)); b = b * (1 - (0.16 * (1 - t) ** 2 + 0.05) * (0.5 + 0.5 * np.sin(c.U * PI2 * 110 + 2 * np.sin(c.U * PI2 * 9))))[..., None]
        if art: b = where(out, art(c, b), b)
        b = edging(b, c, edge, w, line, scallop, lace_) if edge else b; return b * (1 - 0.30 * np.exp(-(t / 0.10) ** 2))[..., None]
    return f
def dots(b, u, v, r, color, row=0.5, keep=None):  # 줄마다 어긋난 물방울. keep: 몇 개만 남길 때의 규칙
    j = np.floor(v); uu = u + row * (j % 2); i = np.floor(uu); d = np.hypot(uu - i - 0.5, v - j - 0.5) - r; on_ = keep(i, j) if keep else 1.0; return mix(b, cover(d, 0.05) * on_, color)
def pair(r, l): return lambda c: r(c) if c.side == 'R' else l(c)  # 오른쪽과 왼쪽을 다르게
def dsole(main, line, tooth='151317'):
    def f(c): b = plain(c, main) * (0.78 + 0.30 * smooth(0.1, 0.6, c.V))[..., None]; b = b * (1 - 0.35 * (np.cos(PI2 * c.U * 34) < -0.2) * (c.V < 0.42))[..., None]; b = mix(b, cover(np.abs(c.V - 0.62) - 0.05, 0.02), line); return stitch(c, c.V - 0.82, c.U * 5, 'EDE6DA', b, 20)
    return f
def heart_at(X, Y, x, y, r): return d_poly(X, Y, [(x + a, y + b_) for a, b_ in heart(0, 0, r, 40)])
def gem_at(X, Y, x, y, r, tall=1.45): return (np.abs(X - x) + np.abs(Y - y) / tall - r) * 0.8
def club_at(X, Y, x, y, r): d = np.minimum.reduce([np.hypot(X - x - a * r, Y - y - b_ * r) - 0.50 * r for a, b_ in ((-0.48, -0.10), (0.48, -0.10), (0, 0.55))]); return np.minimum(d, d_poly(X, Y, [(x - 0.10 * r, y), (x + 0.10 * r, y), (x + 0.34 * r, y - 0.95 * r), (x - 0.34 * r, y - 0.95 * r)]))

# ==== J01 반반 나뉜 큰 어릿광대 ====
def two_tone(c, right, left, d=None): return mix(cloth_(c, right), cover(c.x if d is None else d), left)  # 오른쪽과 왼쪽의 색
def jester_coif(c):
    b = two_tone(c, RED, COAL); X, Y = c.x, c.y - 1.675; back = c.z > 0.05
    k = lattice(c.x * 2.3 + 0.5, c.y * 1.7); b = where(back, mix(two_tone(c, RED, COAL), k * 0.85, two_tone(c, WINE, '4A1620')), b); b = seam(b, c.x, 0.014, 0.6); b = ladder(b, c.x, c.y + c.z, gap=0.085)
    b = crosses(b, np.abs(c.x), c.y, ((0.36, 2.02, 0.2), (0.50, 1.72, -0.3), (0.22, 1.80, 0.1), (0.40, 1.42, 0.35)), 0.034, on_=back | (c.y > 1.9)); e = c.V - 0.075; b = mix(b, cover(np.abs(e) - 0.030, 0.008), IVORY); b = mix(b, cover(np.abs(e) - 0.012, 0.008) * (np.sin(c.U * PI2 * 60) > 0), GOLD); return mix(b, cover(c.V - 0.045, 0.01), '1A1118')
def jester_horn(first, second):
    def f(c):
        U, V = c.U, c.V; b = cloth_(c, first); w = np.abs((U * 2) % 1 - 0.5) * 2; band_ = V - 0.44 - 0.05 * np.sin(U * PI2 * 2); b = mix(b, cover(-band_, 0.01), second); b = mix(b, cover(0.74 + 0.04 * np.cos(U * PI2 * 2) - V, 0.01), first); q = (U * 2) % 1 - 0.5
        b = mix(b, cover(gem_at(q * 0.9, V, 0, 0.60, 0.085, 1.1), 0.012), IVORY); b = mix(b, cover(gem_at(q * 0.9, V, 0, 0.60, 0.060, 1.1), 0.012), first); b = seam(b, (w - 0.02) * 0.4, 0.014, 0.55); b = ladder(b, (w - 0.02) * 0.35, V * 1.4, gap=0.07, half_=0.022)
        b = mix(b, cover(np.abs(band_) - 0.006, 0.006) * (np.sin(U * PI2 * 26) > -0.2), 'E9E2D6'); b = crosses(b, q * 1.2, V * 1.5, ((0.24, 0.28, 0.1), (-0.26, 0.42, 0.5), (0.02, 0.24, -0.2), (0.22, 1.22, 0.3), (-0.2, 1.28, 0)), 0.042); return mix(b, cover(np.abs(V - 0.955) - 0.022, 0.008), GOLD)
    return f
def jester_torso(c):
    b = two_tone(c, RED, COAL); X, Y, f = c.x, c.y, c.z < 0; a = np.abs(X); panel = 0.155 + 0.05 * smooth(0.5, 0.95, Y) - 0.055 * np.exp(-((Y - 0.2) / 0.2) ** 2); d = np.where(f, a - panel, 9)
    k = lattice(a * 3.4 + 0.5, Y * 2.2); b = where(~f, mix(b, k, two_tone(c, COAL, RED)), b)  # 등은 마름모 조각
    b = mix(b, cover(d), IVORY); b = b * (1 - 0.10 * (d < 0) * (0.5 + 0.5 * np.sin(X * 95 + 1.5 * np.sin(Y * 9))))[..., None]; b = seam(b, d, 0.012, 0.6); b = ladder(b, d, Y, '2B252C', 0.062, 0.022)
    p = np.where(f, a - panel - 0.095 - 0.02 * Y, 9); b = seam(b, p, 0.011, 0.5); b = sewn(b, p - 0.018, Y); b = mix(b, cover(np.abs(np.where(f, a - panel - 0.040, 9)) - 0.006), GOLD)
    b = crosses(b, X, Y, ((0.30, 0.86, 0.1), (-0.30, 0.78, 0.4), (0.25, 0.42, -0.2), (-0.27, 0.36, 0.2), (0.33, 0.12, 0.3), (-0.34, 0.08, -0.1)), 0.030, on_=f); b = where(~f, seam(b, a, 0.012, 0.6), b); b = where((~f) & (Y < 0.95), lacing(b, X, Y, 0.0, 0.88, 0.075, 0.11, IVORY, 0.009), b); e = c.V - 0.085; b = mix(b, cover(np.abs(e) - 0.020, 0.006), GOLD); return b * (1 - 0.25 * cover(np.abs(e) - 0.004, 0.006))[..., None]
def jester_arm(main, second, strip_):
    def f(c):
        a = turn_(c); b = cloth_(c, main); k = np.abs(((a / PI2 * 6) % 1) - 0.5) - 0.25; up = c.y > -0.045; b = where(up, mix(b, cover(k * 0.3), second), b); b = where(up, sewn(b, k * 0.3, c.y, size=26), b); low_ = ~up
        X = (a - np.pi / 2) * 0.165; b = where(low_, mix(b, cover(np.abs(X) - 0.052), strip_), b); b = where(low_, ladder(b, np.abs(X) - 0.052, c.y, gap=0.05, half_=0.016), b); return mix(b, cover(np.abs(c.y + 0.052) - 0.014), GOLD)
    return f
def jester_fore(main, strip_):
    def f(c):
        a = turn_(c); X = (a - np.pi / 2) * 0.165; b = cloth_(c, main); b = mix(b, cover(np.abs(X) - 0.052), strip_); b = ladder(b, np.abs(X) - 0.052, c.y, gap=0.05, half_=0.016)
        for y in (0.20, 0.08, -0.04, -0.16): b = metal(b, np.hypot(X, c.y - y) - 0.017, 0.75 + (c.y - y) * 12)
        for y in (0.14, -0.08): b = seam(b, np.where(np.abs(X) > 0.07, c.y - y + 0.02 * np.cos(a * 2), 9), 0.008, 0.45)
        return b
    return f
def jester_leg(main, second, up, spots):  # 나팔바지의 한쪽. up: 허벅지인지
    def f(c):
        a = turn_(c); w = c.y - (0.842 if up else 1.661); g = smooth(-0.75, -2.3, w); R = 0.30 + 0.33 * g; X = a * R; b = cloth_(c, main, 0.06)
        for q in (0.95, -0.95): b = seam(b, (a - q) * R, 0.012, 0.5); b = sewn(b, (a - q) * R - 0.022, w)
        side = np.abs(np.abs(a - np.pi / 2) - 0.0) * R; pw = 0.085 + 0.13 * g; k = lattice((a - np.pi / 2) * R / (pw * 1.15), w * 2.9 + 0.5); b = mix(b, cover(side - pw), second); b = where(side < pw, mix(b, k, main), b); b = where(side < pw, mix(b, clip(1 - np.abs(k - 0.5) * 6) * 0.8, GOLD), b); b = mix(b, cover(np.abs(side - pw) - 0.009), GOLD)
        for x, y, r in spots: b = shape(b, d_poly(X, w, star(x, y, r, 0.5)), second if second != main else IVORY, IVORY)
        b = crosses(b, X, w, ((0.10, -0.72, 0.1), (-0.13, -0.95, 0.4), (0.05, -1.42, 0.0), (0.22, -1.58, 0.3), (-0.19, -1.52, -0.2), (-0.12, -1.76, 0.1)), 0.045)
        if not up: e = c.V; b = mix(b, cover(np.abs(e - 0.175) - 0.040, 0.006), second); b = mix(b, cover(np.abs(np.abs(e - 0.175) - 0.040) - 0.006, 0.006), GOLD); b = where(e < 0.10, plain(c, '17131A'), b)
        return b
    return f
def jester_waist(c): b = two_tone(c, RED, COAL); return seam(b, c.x, 0.012, 0.55)
def jester_shoe(main, second):
    def f(c): b = leather(main, 'FFFFFF', 0.4)(c); b = mix(b, cover(-(-c.z - 0.34 - 0.10 * np.abs(c.x)), 0.02), second); b = seam(b, -c.z - 0.34 - 0.10 * np.abs(c.x), 0.02, 0.6); return stitch(c, -c.z - 0.30 - 0.10 * np.abs(c.x), c.x, 'EDE6DA', b)
    return f
def jester_mask(c):  # 단순한 가면: 가운데에서 하양과 검정으로 나뉘고(두건의 색과 엇갈림), 비스듬한 검은 눈과 가는 웃음선만 있음
    X, Y = c.x, c.y; a = np.abs(X); b = mix(plain(c, 'F3EDE2'), cover(-X, 0.003), '2A262E'); b = b * (1 - 0.10 * smooth(0.36, 0.56, a))[..., None]
    t = math.radians(20); p, q = a - 0.285, Y + 0.135; u, v = (p * math.cos(t) + q * math.sin(t)) / 0.150, (q * math.cos(t) - p * math.sin(t)); half_ = 0.082 * np.sqrt(clip(1 - u ** 2)) * (1 - 0.30 * np.where(v > 0, -u, u)); k = np.where(np.abs(u) < 1, np.abs(v) - half_, 9)  # 바깥쪽이 올라간 눈
    b = shadow(b, k - 0.012, 0.35); b = mix(b, cover(np.where(X > 0, np.abs(k - 0.006) - 0.0055, 9), 0.004), 'F3EDE2'); b = mix(b, cover(k), '08070A')  # 검은 쪽은 눈이 묻히지 않게 하얀 테두리
    line = -0.425 + 0.075 * smooth(0.0, 0.25, a) ** 1.4; w = 0.0085 * smooth(0.235, 0.12, a) + 0.0015; return mix(b, cover(np.where(a < 0.235, np.abs(Y - line) - w, 9), 0.004), where(X > 0, plain(c, 'F3EDE2'), plain(c, '1A1015')))  # 웃음선: 하얀 쪽은 검게, 검은 쪽은 하얗게
def points_up(color, edge): return lambda c: edging(where(c.V <= 0.5, cloth_(c, color), cloth_(c, edge)), c, edge, 0.10, 'EDE6DA')
def stripes_in(c, b): return mix(b, 0.55 * cover(np.abs(((c.U * 22) % 1) - 0.5) * 0.5 - 0.035, 0.02), 'BDB2A2')
J_ROLES = dict(Red=RED, Black=COAL, White=IVORY, Metal=GOLD, MetalDark='4A3518', Lace=IVORY, Trim=WINE, Pink=RED)
def jester(id, slots, top, low_, duo, roles, hair_): style(id, slots, top, low_, roles, roles); SETS[id]['Duo'] = duo; SETS[id]['DuoRoles'] = SETS[id]['LowRoles']; give_hair(id, *hair_)
jester('J01', dict(Hat=['JesterHood'], Face=['FullMask'], Neck=['GrandRuff'], Top=['JesterBodice'], Bottom=['JesterTrousers'], Shoes=['JesterShoes']),
    {'mask': jester_mask, 'torso': jester_torso, 'collar': ruffled(IVORY, 'C9BFB0', COAL, 0.045, line=RED), 'collar2': ruffled('E2D9C9', 'B8AD9E', RED, 0.06)},
    {'big': jester_coif, 'hornR': jester_horn(RED, COAL), 'hornL': jester_horn(COAL, RED), 'waist': jester_waist, 'leg': ruffled(IVORY, 'BDB2A3', 'D9CFBE', 0.05, line=COAL, art=stripes_in), 'extraskirt': ruffled('DDD3C3', WINE, RED, 0.045, line=IVORY), 'under': ruffled(COAL, RED, RED, 0.05, line=GOLD)},
    {'darm': pair(jester_arm(RED, COAL, COAL), jester_arm(COAL, RED, RED)), 'dfore': pair(jester_fore(RED, COAL), jester_fore(COAL, RED)), 'dcuff': pair(points_up(COAL, RED), points_up(RED, COAL)), 'dfrill': ruffled(IVORY, 'C9BFB0', 'D9CFBE', 0.08),
     'dthigh': pair(jester_leg(RED, COAL, True, ()), jester_leg(COAL, RED, True, ())), 'dshin': pair(jester_leg(RED, COAL, False, ((-0.03, -1.60, 0.065), (0.14, -1.74, 0.050))), jester_leg(COAL, RED, False, ((-0.03, -1.60, 0.065), (0.14, -1.74, 0.050)))),
     'dshoe': pair(jester_shoe(COAL, RED), jester_shoe(RED, COAL)), 'dshaft': pair(leather(COAL), leather(RED)), 'dsole': dsole('1D191F', GOLD)}, J_ROLES, ('Wolf', '1C181D', '8E2230'))

# ==== J02 서커스 소녀 ====
ROSE = 'A02233'
def party_cone(c): t = c.V; k = np.abs(((t * 4.5 + c.U * 1.0) % 1) - 0.5) - 0.25; b = mix(cloth_(c, ROSE), cover(k * 0.15), COAL); b = mix(b, cover(np.abs(np.abs(k)) * 0.15 - 0.003, 0.005) * 0.8, GOLD); return mix(b, cover(np.abs(t - 0.13) - 0.055, 0.008), '17141A')
def circus_torso(c):
    X, Y, f = c.x, c.y, c.z < 0; a = np.abs(X); b = leather(COAL, 'FFFFFF', 0.10)(c) * grain(c, 0.04, 40); top_ = np.where(f, 0.44 + 0.10 * (a / 0.36) ** 2 + 0.022 * np.abs(np.sin(X * 26)), 0.52)  # 코르셋의 윗선
    cream = plain(c, IVORY) * grain(c, 0.03, 40) * (1 - 0.13 * (0.5 + 0.5 * np.sin(X * 120 + 2 * np.sin(Y * 11))) * smooth(0.95, 0.5, Y))[..., None]; yoke = np.where(f, a - 0.265 - 0.10 * smooth(0.6, 1.0, Y), 9); upper_ = Y > top_
    side = cloth_(c, COAL); side = dots(side, X * 9, Y * 9, 0.13, ROSE); up_ = mix(side, cover(yoke), cream); up_ = mix(up_, cover(np.abs(yoke) - 0.017), ROSE); up_ = mix(up_, cover(np.abs(yoke) - 0.004) * (np.sin(Y * 90) > 0), IVORY)
    line = np.where(f, Y - 0.90 + 0.35 * a ** 2, 9); up_ = mix(up_, cover(np.abs(line + 0.012 * np.abs(np.sin(X * 45))) - 0.012) * (yoke < 0), rgb(IVORY) * 0.72); b = where(upper_, up_, b)
    for x0 in (0.115, 0.215, 0.30): d = np.where(~upper_, a - x0 - 0.10 * smooth(0.1, 0.6, Y) * x0 / 0.3 - 0.05 * smooth(0.15, -0.15, Y), 9); b = seam(b, d, 0.010, 0.5); b = mix(b, cover(np.abs(d - 0.014) - 0.0055), ROSE)
    b = where(~upper_, lacing(b, X, Y, -0.09, 0.37, 0.068, 0.0767, ROSE, 0.0095), b); e = np.where(f | True, Y - top_, 9); b = mix(b, cover(np.abs(e) - 0.018), ROSE); b = mix(b, cover(np.abs(e) - 0.004) * (np.sin(X * 110) > 0), IVORY); return mix(b, cover(np.abs(c.V - 0.075) - 0.018, 0.006), ROSE)
def circus_arm(c):
    y, a = c.y, turn_(c); u = c.U * 12; dark = mix(cloth_(c, COAL), cover(gem_at((u % 1 - 0.5) * 0.12, (y * 7) % 1 / 7 - 0.071, 0, 0, 0.024), 0.006), ROSE)
    cream = dots(dots(cloth_(c, IVORY), c.U * 11, y * 9.5, 0.17, COAL, keep=lambda i, j: (i + j * 2) % 3 != 0), c.U * 11, y * 9.5, 0.17, ROSE, keep=lambda i, j: (i + j * 2) % 3 == 0); b = where(y > 0.145, dark, cream); b = where(y < -0.215, striped_(c, ROSE, COAL), b); return mix(b, cover(np.abs(y + 0.212) - 0.018), ROSE)
def striped_(c, one, two, width=0.072): k = np.abs(((c.y / width / 2) % 1) - 0.5) - 0.25; return mix(cloth_(c, one), cover(k * width * 2), two) * (1 + 0.04 * np.cos(PI2 * c.U * 50))[..., None]
def spotted(main, one, two, size=(26, 6.0)):  # 물방울이 크고 작게 흩어진 천
    def f(c, b): t = c.V * 2; b = dots(b, c.U * size[0], t * size[1], 0.19, one, keep=lambda i, j: (i * 3 + j * 5) % 4 != 0); b = dots(b, c.U * size[0], t * size[1], 0.13, two, keep=lambda i, j: (i * 3 + j * 5) % 4 == 0); return dots(b, c.U * size[0] * 1.5 + 0.4, t * size[1] * 1.5 + 0.3, 0.07, one, keep=lambda i, j: (i + j) % 3 == 0)
    return f
def circus_skirt(c):  # 오른쪽은 검정에 크림 물방울, 왼쪽은 크림에 검정·빨강 물방울
    side = c.x + 0.05; dark = ruffled(COAL, WINE, ROSE, 0.030, line=IVORY, art=spotted(COAL, IVORY, ROSE))(c); pale = ruffled(IVORY, ROSE, COAL, 0.030, line=ROSE, art=spotted(IVORY, COAL, ROSE))(c); b = where(side > 0, dark, pale); on_ = (c.V <= 0.5) & (c.z < 0); b = where(on_, ladder(seam(b, side, 0.012, 0.5), side, c.y, ROSE, 0.07, 0.026), b); t = c.V * 2
    return where(on_, crosses(b, c.x, c.y, ((0.42, -0.30, 0.2), (-0.50, -0.34, 0.1), (0.22, -0.52, 0.4), (-0.26, -0.55, -0.2)), 0.032, ROSE), b)
def ragged(c, b): t = c.V * 2; b = dots(b, c.U * 40, t * 9, 0.10, 'B9AFA2', keep=lambda i, j: (i * 7 + j * 3) % 5 == 0); return mix(b, cover(np.abs(t - 0.80) - 0.010, 0.006), ROSE)
def long_skirt(c): dark = ruffled(COAL, WINE, ROSE, 0.028, line=IVORY, art=ragged)(c); pale = ruffled('D8CEC0', '8E2434', ROSE, 0.028, line=COAL, art=ragged)(c); return where(c.x > 0, dark, pale)
def garter(c, b, color, trim):  # 허벅지의 넓은 띠
    b = where(c.s < 0.43, cloth_(c, color), b); b = mix(b, cover(np.abs(c.s - 0.43) - 0.022), trim); X = turn_(c) * 0.27
    for x in (-0.12, 0.12): d = np.where(c.s < 0.43, np.abs(X - x) - 0.015, 9); b = mix(b, cover(d), trim); b = metal(b, np.where(c.s < 0.60, np.maximum(np.abs(X - x) - 0.022, np.abs(c.s - 0.32) - 0.026), 9), 0.8 - np.abs(X - x) * 10)
    return b
def tights_stripe(c): w = 0.115; k = np.abs(((c.s / w / 2) % 1) - 0.5) - 0.25; b = mix(cloth_(c, ROSE), cover(k * w * 2), COAL) * (1 + 0.045 * np.cos(PI2 * c.U * 44))[..., None]; return garter(c, b, COAL, ROSE)
def tights_gems(c):  # 마름모와 하트를 세로로 늘어놓은 크림색 스타킹
    X = turn_(c) * 0.27; b = cloth_(c, IVORY) * (1 + 0.03 * np.cos(PI2 * c.U * 44))[..., None]
    for x0, col, off in ((0.0, COAL, 0.0), (0.27, ROSE, 0.16), (-0.27, ROSE, 0.16), (0.54, COAL, 0.0), (-0.54, COAL, 0.0), (0.80, ROSE, 0.16), (-0.80, ROSE, 0.16)):
        k = np.floor((c.s + off) / 0.32); Y = (c.s + off) - (k + 0.5) * 0.32; d = gem_at(X, Y, x0, 0, 0.062, 1.9); is_heart = (k % 2 == 1) & (x0 == 0.0); b = mix(b, cover(np.where(is_heart, 9, d)), col); b = mix(b, cover(np.where(is_heart, heart_at(X, -Y, x0, 0.0, 0.080), 9)), ROSE); b = mix(b, cover(np.where(is_heart, np.abs(heart_at(X, -Y, x0, 0.0, 0.080) + 0.016) - 0.004, 9)), 'E9A0A6')
        b = mix(b, cover(np.where(np.abs(Y) > 0.125, np.abs(X - x0) - 0.004, 9)) * 0.8, '6F6460')
    return garter(c, b, '2A252C', ROSE)
def boot_front(main, cap_, lace_, spots):
    def f(c):
        b = leather(main, 'FFFFFF', 0.45)(c); fr = -c.z; b = mix(b, cover(0.36 + 0.10 * np.cos(c.x * 4) - fr, 0.02), cap_); d = fr - 0.36 - 0.10 * np.cos(c.x * 4); b = seam(b, d, 0.02, 0.6); b = stitch(c, d - 0.035, c.x, 'EDE6DA' if cap_ != IVORY else '3A333A', b); b = stitch(c, c.V - 0.12, c.U * 5, 'EDE6DA' if main != IVORY else '3A333A', b)
        for x, z, r in ((0.24, -0.52, 0.045), (-0.20, -0.60, 0.035), (0.02, -0.66, 0.040), (-0.30, -0.46, 0.030)): b = mix(b, cover(np.where(c.y > 0.05, np.hypot(c.x - x, c.z - z) - r, 9)), spots)
        return b
    return with_laces(f, lace_, 3, 0.30, 0.06, -0.62, 0.10)
def boot_shaft(main, lace_, band_): return lambda c: mix(shaft_deco(lambda q: seam(leather(main, 'FFFFFF', 0.45)(q), np.abs(q.U - 0.5) * 4 - 0.27, 0.02, 0.6), lace_)(c), cover(np.abs(c.V - 0.90) - 0.055, 0.01), band_)
jester('J02', dict(Hat=['PartyHat'], Neck=['CircusRuff'], Top=['CircusBodice'], Bottom=['PeakSkirt', 'PeakCharms'], Legs=['CircusTights'], Shoes=['CircusBoots']),
    {'torso': circus_torso, 'collar': ruffled(IVORY, 'C9BFB0', ROSE, 0.045, 104, True), 'collar2': ruffled('E2D9C9', 'B8AD9E', COAL, 0.05, 96), 'inner': lambda c: mix(leather('1B181D')(c), cover(np.abs(np.abs(c.y - 1.14) - 0.030) - 0.004), ROSE)},
    {'big': party_cone, 'hornR': ruffled(IVORY, 'C9BFB0', ROSE, 0.07, 78, True), 'hornL': ruffled(COAL, WINE, ROSE, 0.10), 'leg': circus_skirt, 'extraskirt': long_skirt, 'under': ruffled('2B262E', WINE, ROSE, 0.10, 90, True), 'waist': fleece('1F1B21')},
    {'darm': circus_arm, 'dfore': lambda c: striped_(c, ROSE, COAL), 'dcuff': ruffled(IVORY, 'C9BFB0', ROSE, 0.09, 60), 'dfrill': ruffled(IVORY, 'C9BFB0', COAL, 0.09, 60), 'dthigh': pair(tights_stripe, tights_gems), 'dshin': pair(tights_stripe, tights_gems),
     'dshoe': pair(boot_front(COAL, IVORY, ROSE, ROSE), boot_front(IVORY, COAL, COAL, ROSE)), 'dshaft': pair(boot_shaft(COAL, ROSE, ROSE), boot_shaft(IVORY, COAL, COAL)), 'dsole': pair(dsole(WINE, IVORY), dsole('1D191F', ROSE))},
    {**J_ROLES, 'Red': ROSE, 'Metal': SILVER, 'MetalDark': '5A5D68', 'Pink': ROSE}, ('Curl', '1B181E', '55505C', 'A85A70', 'F0B9C6'))

# ==== J03 하트 인형 ====
SCARLET, SLATE = 'B81C2F', '2E2C36'
def heart_hat(c):  # 실크해트. V: 챙(0~0.36), 띠(~0.52), 몸통(~0.8), 윗면
    t = c.V * 19; a = np.arctan2(c.x - 0.09, -(c.z + 0.06)); X = a * 0.30; Y = (t - 10) * 0.075; b = cloth_(c, SLATE); band = cover(np.abs(t - 8.6) - 1.35, 0.06)
    b = mix(b, band, mix(cloth_(c, SCARLET), checks(c.U * 18, (t - 7.25) * 0.75), IVORY)); b = mix(b, cover(np.abs(np.abs(t - 8.6) - 1.35) - 0.10, 0.05), '15141A'); body = (t > 10.2) & (t < 14.6)
    for n in range(6): g = math.radians(-150 + 60 * n + 22); d = np.angle(np.exp(1j * (a - g))) * 0.30; b = where(body, shape(b, heart_at(d, Y, 0, 0.17, 0.058) if n % 2 else club_at(d, Y, 0, 0.17, 0.052), SCARLET if n % 2 else IVORY, '16151A'), b)
    b = mix(b, cover(np.abs(t - 14.75) - 0.32, 0.06), SCARLET); b = mix(b, cover(np.abs(t - 14.1) - 0.05, 0.04) * (np.sin(c.U * PI2 * 40) > 0), IVORY)
    return mix(b, cover(np.abs(t - 3.3) - 0.75, 0.08), SCARLET)
def heart_torso(c):
    X, Y, f = c.x, c.y, c.z < 0; a = np.abs(X); b = cloth_(c, SLATE, 0.07)
    for x0 in (0.150, 0.262): d = a - x0 - 0.06 * smooth(0.2, 0.7, Y) * x0 / 0.2 - 0.05 * smooth(0.15, -0.1, Y); b = seam(b, d, 0.010, 0.55); b = sewn(b, d - 0.018, Y, '8A8794')
    panel = np.where(f, a - 0.105 - 0.05 * smooth(0.2, 0.9, Y), 9); b = mix(b, cover(panel), '1B1A20'); b = mix(b, cover(np.abs(panel) - 0.011), SCARLET); b = where(f & (Y < 0.80), lacing(b, X, Y, 0.10, 0.72, 0.108, 0.124, SCARLET, 0.014), b)
    for s in (-1, 1): b = shape(b, np.where(f, d_poly(X, Y, [(s * 0.215, 0.18), (s * 0.245, 0.27), (s * 0.275, 0.18), (s * 0.245, 0.09)]), 9), IVORY, '16151A'); b = shape(b, np.where(f, heart_at(X, Y, s * 0.27, 0.62, 0.050), 9), SCARLET, '16151A')
    k = lattice(a * 3.2 + 0.5, Y * 2.1); b = where(~f, mix(b, k * (a < 0.17), SCARLET), b); b = where(~f, mix(b, cover(np.abs(a - 0.17) - 0.010), IVORY), b); return mix(b, cover(np.abs(c.V - 0.075) - 0.018, 0.006), SCARLET)
def heart_arm(c):
    u, y = c.U * 8, c.y; b = cloth_(c, SLATE, 0.07); j = np.floor(y / 0.13); uu = u + 0.5 * (j % 2); X = ((uu % 1) - 0.5) * 0.19; Y = y - (j + 0.5) * 0.13; b = shape(b, heart_at(X, Y, 0, 0, 0.034), SCARLET, '16151A', y > 0.0); b = where(y < -0.03, mix(cloth_(c, SCARLET), lattice(c.U * 6, y * 5.5), SLATE), b); return mix(b, cover(np.abs(y + 0.03) - 0.014), IVORY)
def heart_fore(c):
    y = c.y; k = lattice(c.U * 6, y * 3.6); b = mix(cloth_(c, SCARLET), k, SLATE); b = mix(b, clip(1 - np.abs(k - 0.5) * 7) * 0.5, '120F14'); a = turn_(c) - np.pi / 2; X = a * 0.30; b = shape(b, heart_at(X, y, 0.0, 0.04, 0.070), IVORY, SLATE, np.abs(a) < 1.2); b = shape(b, club_at(X, y, -0.34, -0.13, 0.060), IVORY, SLATE, np.abs(a) < 1.8); return where(y < -0.36, cloth_(c, SLATE), b)
def pumpkin(c):
    a = turn_(c); v = c.V; k = lattice(c.U * 11, v * 5.2); b = mix(cloth_(c, SCARLET), k, SLATE); b = mix(b, clip(1 - np.abs(k - 0.5) * 7) * 0.5, '120F14'); X, Y, f = c.x, c.y, c.z < 0; b = shape(b, np.where(f, heart_at(X, Y, -0.17, -0.27, 0.085), 9), IVORY, SLATE)
    d = np.minimum(np.abs((X - 0.05) + (Y + 0.45) * 1.1), np.abs((X - 0.25) - (Y + 0.40) * 0.9)) - 0.010; b = mix(b, cover(np.where(f & (np.abs(X - 0.12) < 0.30) & (np.abs(Y + 0.44) < 0.20), d, 9)) * 0.9, '17151A'); return where(c.y < -0.685, ribbing(cloth_(c, '1D1B22'), c, 1.0, 60), b)
def petals(c):  # 치마 위의 꽃잎 자락: 검은 겉감, 빨간 안감, 두 줄의 테두리
    out = c.V <= 0.5; t = np.where(out, c.V * 2, 2 - c.V * 2); e = np.minimum(np.minimum(c.U, 1 - c.U) * 0.44, (1 - t) * 0.75); b = where(out, cloth_(c, SLATE, 0.07), cloth_(c, SCARLET)); b = mix(b, cover(e - 0.016), where(out, plain(c, SCARLET), plain(c, SLATE))); b = sewn(b, e - 0.040, c.U * 0.4 + t, '9A96A6', 18); X, Y = (c.U - 0.5) * 0.46, -t * 0.80
    return where(out, crosses(shape(b, gem_at(X, Y, 0, -0.62, 0.042), SCARLET, '16151A'), X, Y, ((0.10, -0.40, 0.1), (-0.09, -0.50, 0.4)), 0.022, '9A96A6'), b)
def tails(c):  # 뒤로 갈라진 긴 자락: 하트 모양으로 오려 낸 무늬와 빨간 안감
    out = c.V <= 0.5; t = np.where(out, c.V * 2, 2 - c.V * 2); X, Y = (c.U - 0.5) * 0.62, -t * 1.85; e = np.minimum(np.minimum(c.U, 1 - c.U) * 0.62, (1 - t) * 1.5); b = where(out, cloth_(c, SLATE, 0.07), cloth_(c, SCARLET)); b = b * (1 - 0.18 * np.exp(-((np.abs(X) - 0.13) / 0.02) ** 2) * (t < 0.75))[..., None]; b = mix(b, cover(e - 0.018), where(out, plain(c, SCARLET), plain(c, SLATE))); b = sewn(b, e - 0.046, Y, '9A96A6', 16)
    k = lattice(X * 6.2 + 0.5, Y * 4.2); band_ = np.abs(Y + 0.70) - 0.115; b = where(out, mix(b, cover(band_), mix(plain(c, SCARLET), k, SLATE)), b); b = where(out, mix(b, cover(np.abs(band_) - 0.010), IVORY), b); b = shape(b, heart_at(X, Y, 0, -1.20, 0.135), IVORY, SCARLET); return b
def tights_harlequin(c):
    X = turn_(c) * 0.27; k = lattice(c.U * 7, c.s * 3.4); b = mix(cloth_(c, SCARLET), k, SLATE); b = mix(b, clip(1 - np.abs(k - 0.5) * 7) * 0.45, '120F14'); b = shape(b, heart_at(X, -c.s, 0.0, -1.02, 0.090), SCARLET, IVORY); return where(c.s < 0.40, cloth_(c, '1D1B22'), b)
def tights_net(c):  # 회색 그물 스타킹에 덧댄 검은 조각
    b = fishnet('5B5966', '26242C', 9)(c); X, Y = turn_(c) * 0.27, -c.s; d = np.minimum(d_poly(X, Y, [(-0.30, -0.50), (0.30, -0.42), (0.34, -0.80), (0.12, -0.98), (-0.02, -0.86), (-0.16, -1.05), (-0.32, -0.84)]), d_poly(X, Y, [(0.10, -1.42), (0.42, -1.36), (0.46, -1.62), (0.20, -1.70)])); b = shadow(b, d - 0.01, 0.3); b = mix(b, cover(d), '1D1B22'); b = sewn(b, d + 0.020, X + Y, SCARLET, 22); b = shape(b, heart_at(X, Y, 0.02, -0.68, 0.072), SCARLET, IVORY); return where(c.s < 0.40, cloth_(c, '1D1B22'), b)
def heart_shoe(main, cap_, lace_):
    def f(c): b = leather(main, 'FFFFFF', 0.35)(c); fr = -c.z; d = fr - 0.44 - 0.06 * np.cos(c.x * 5); b = mix(b, cover(-d, 0.02), cap_); b = seam(b, d, 0.02, 0.6); b = stitch(c, d - 0.035, c.x, 'EDE6DA', b); w = np.abs((c.z + 0.06) + (c.y - 0.2) * 0.9) - 0.085; return mix(b, cover(w) * (np.abs(c.x) > 0.30), cap_)
    return with_laces(f, lace_, 4, 0.24, 0.055, -0.64, 0.09)
jester('J03', dict(Hat=['HeartTopHat'], Neck=['HeartCollar'], Top=['HeartBodice'], Bottom=['PumpkinSkirt', 'HeartTails'], Legs=['HeartTights'], Shoes=['HeartBoots']),
    {'torso': heart_torso, 'collar': ruffled(IVORY, 'C9BFB0', 'F7F2E8', 0.07, 72, True), 'collar2': ruffled(SLATE, '17151A', SCARLET, 0.10), 'edge': ruffled(IVORY, 'C9BFB0', 'F7F2E8', 0.10, 60, True)},
    {'big': heart_hat, 'hornR': ruffled(IVORY, 'C9BFB0', SCARLET, 0.09, 78, True), 'leg': pumpkin, 'waist': fleece('1D1B22'), 'extraskirt': petals, 'under': tails},
    {'darm': heart_arm, 'dfore': heart_fore, 'dcuff': ruffled(IVORY, 'C9BFB0', 'DDD3C3', 0.09), 'dfrill': ruffled(IVORY, 'C9BFB0', SCARLET, 0.08), 'dthigh': pair(tights_harlequin, tights_net), 'dshin': pair(tights_harlequin, tights_net),
     'dshoe': pair(heart_shoe(SLATE, SCARLET, IVORY), heart_shoe(SCARLET, SLATE, IVORY)), 'dshaft': pair(boot_shaft(SLATE, IVORY, SCARLET), boot_shaft(SCARLET, IVORY, SLATE)), 'dsole': dsole('1D1B22', IVORY)},
    {**J_ROLES, 'Red': SCARLET, 'Black': SLATE, 'Metal': 'AEB2BE', 'MetalDark': '4C4E5A', 'Pink': SCARLET}, ('Curl', '1D1C23', '4A4856', '1D1C23', '4A4856'))
