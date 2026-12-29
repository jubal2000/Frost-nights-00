# 재료·치료 도구·음식·물고기·요리의 모양. make_item_models.py 가 읽어서 함께 실행함 (모양을 만드는 도구도 거기에 있음)
# 바닥 가운데가 (0, 0, 0), 위 +Y. 길쭉한 것은 Z 방향으로 누움. 이름은 "아이템 Id_색" (색은 ItemLooks 의 COLORS)

def slab(name, pts, y0, y1):  # (x, z) 점들을 두른 납작한 판
    loft(name, [[(x, y, z) for x, z in pts] for y in (y0, y1)])
def lay(shape):  # 세워서 만든 모양을 뒤로 눕힘
    for n in PARTS:
        if n.startswith(shape + '_'): PARTS[n] = [([Vector((v.x, v.z, -v.y)) for v in vs], f) for vs, f in PARTS[n]]
    low = min(v.y for n in PARTS if n.startswith(shape + '_') for vs, _ in PARTS[n] for v in vs)
    far = [v.z for n in PARTS if n.startswith(shape + '_') for vs, _ in PARTS[n] for v in vs]; mid = (min(far) + max(far)) / 2
    for n in PARTS:
        if n.startswith(shape + '_'):
            for vs, _ in PARTS[n]:
                for v in vs: v.y -= low; v.z -= mid
def blob(name, at, r, wobble=0.12, seed=0, seg=14):  # 울퉁불퉁한 덩이
    rings = []
    for i in range(1, 9):
        a = -pi / 2 + pi * i / 9; ring = []
        for k in range(seg):
            t = 2 * pi * k / seg; d = Vector((cos(a) * cos(t), sin(a), cos(a) * sin(t))); g = 1 + wobble * noise.noise(d * 1.7 + Vector((seed * 3.7, seed, 0)))  * 2
            ring.append((at[0] + r[0] * d.x * g, at[1] + r[1] * d.y * g, at[2] + r[2] * d.z * g))
        rings.append(ring)
    loft(name, rings)
def leaf(name, a, b, w, y=0.02, bow=0.1, th=0.03):  # a 에서 b 로 뻗은 잎
    a, b = Vector(a), Vector(b); d = b - a; side = Vector((0, 1, 0)).cross(d).normalized(); rings = []
    for i in range(9):
        t = i / 8; p = a + d * t + Vector((0, bow * sin(pi * t), 0)); h = w / 2 * max(0.06, sin(pi * t ** 0.8)); u = Vector((0, th / 2, 0))
        rings.append([p - side * h, p + u, p + side * h, p - u])
    loft(name, rings)

def ball(name, at, r, rough=0.0, seg=16):  # make_gear_models 의 것보다 면이 적은 공 (작은 알갱이가 많아서)
    r = (r, r, r) if not isinstance(r, tuple) else r; n = max(4, seg // 2)
    loft(name, [[(at[0] + r[0] * cos(a) * cos(2 * pi * k / seg), at[1] + r[1] * sin(a), at[2] + r[2] * cos(a) * sin(2 * pi * k / seg)) for k in range(seg)] for a in [-pi / 2 + pi * i / n for i in range(1, n)]])

# ==== 재료 ====
loft('Wood_Bark', [[(x * (1 + 0.05 * noise.noise(Vector((x * 3, y * 3, z * 0.6)))), y + 0.62, z) for x, y, z in zring(z, 0.62 * k, 0.62 * k, 2, seg=22)] for z, k in [(-2.72, .96), (-2.7, 1), (-1.5, .99), (0, 1.03), (1.4, .98), (2.7, 1.02), (2.72, .97)]])
for s in (-1, 1):
    cyl('Wood_Cut', (0, 0.62, s * 2.6), (0, 0.62, s * 2.76), 0.55, 0.55, 22)
    for r in (0.38, 0.2): tube('Wood_Ring', [(cos(a) * r, 0.62 + sin(a) * r, s * 2.76) for a in [2 * pi * i / 18 for i in range(18)]], 0.018, 5, closed=True)
cyl('Wood_Bark', (0.35, 0.8, 0.8), (0.85, 1.25, 1.1), 0.2, 0.16, 12); cyl('Wood_Cut', (0.8, 1.2, 1.07), (0.87, 1.27, 1.115), 0.13, 0.13, 12)
tube('Branch_Bark', [(0, 0.18, 1.9), (0.08, 0.2, 1.0), (-0.05, 0.22, 0.2), (0.05, 0.24, -0.6), (0.25, 0.26, -1.4), (0.3, 0.24, -1.95)], lambda t: 0.17 - 0.11 * t, 9)
for a, b, c in (((-0.03, 0.2, 0.3), (-0.4, 0.28, -0.15), (-0.62, 0.3, -0.8)), ((0.06, 0.22, -0.5), (0.45, 0.3, -0.8), (0.62, 0.42, -1.4)), ((0.22, 0.25, -1.2), (-0.05, 0.3, -1.5), (-0.15, 0.36, -1.9))): tube('Branch_Bark', [a, b, c], lambda t: 0.075 - 0.045 * t, 7)
cyl('Branch_Cut', (0, 0.18, 1.86), (0, 0.18, 1.93), 0.13, 0.13, 10)
rock('Stone_Slate', (0, 0.62, 0), (1.9, 1.45, 1.7), 31, 16, 'Stone_Snow')
def pelt(k): return [(x * k, z * k) for x, z in ((0, -1.15), (.22, -.95), (.4, -.72), (.95, -.98), (1.1, -.75), (.72, -.4), (.66, 0), (.76, .4), (1.12, .74), (.94, .98), (.45, .76), (.16, .84), (.07, 1.3), (-.07, 1.3), (-.16, .84), (-.45, .76), (-.94, .98), (-1.12, .74), (-.76, .4), (-.66, 0), (-.72, -.4), (-1.1, -.75), (-.95, -.98), (-.4, -.72), (-.22, -.95))]
loft('Hide_Fur', [[(x, y, z) for x, z in pelt(k)] for y, k in ((0, 1), (0.1, 1.03), (0.17, 0.96))]); loft('Hide_FurLight', [[(x * 0.8, y, z * 0.8) for x, z in pelt(k)] for y, k in ((0.12, 1), (0.21, 0.94))])
for dx, dz, s, r in ((0, 0, 1, 'White'),):
    leaf('Feather_' + r, (dx, 0.07, dz + 0.55), (dx + s * 0.1, 0.09, dz - 0.95), 0.4, bow=0.08); tube('Feather_Cream', [(dx - s * 0.06, 0.05, dz + 1.0), (dx, 0.09, dz + 0.5), (dx + s * 0.04, 0.17, dz - 0.2), (dx + s * 0.1, 0.1, dz - 0.9)], lambda t: 0.028 - 0.018 * t, 6)
for i, (w, r) in enumerate(((1.7, 'Linen'), (1.62, 'LinenDark'), (1.66, 'Linen'), (1.5, 'LinenDark'))): rbox('Cloth_' + r, (w, 0.2, w * 0.76), (0.03 * (i % 2), 0.1 + i * 0.18, 0), 0.09, (0, i * 2 - 3, 0))
# 힘줄: 물결치듯 놓인 하얀 끈 네 가닥. 건조한 힘줄끈: 둥글게 감아 가운데를 묶은 누런 끈
for i in range(4): tube('Sinew_White', [((i - 1.5) * 0.2 + sin(t * 9 + i * 0.35) * 0.4, 0.1 + 0.04 * (i % 2), -1.6 + t * (3.0 + 0.2 * (i % 3))) for t in [k / 28 for k in range(29)]], 0.075, 8)
for i in range(5): tube('DriedSinew_Root', [(cos(a) * (0.82 - 0.05 * (i % 2)), 0.12 + i * 0.13 + 0.03 * sin(a * 2 + i), sin(a) * (1.0 - 0.06 * (i % 2))) for a in [2 * pi * k / 28 for k in range(28)]], 0.09, 8, closed=True)
for i in range(4): tube('DriedSinew_Tan', [(0.82 + cos(a) * 0.24, 0.38 + sin(a) * 0.44, -0.16 + i * 0.11) for a in [2 * pi * k / 18 for k in range(18)]], 0.06, 7, closed=True)
tube('DriedSinew_Root', [(0.9, 0.5, 0.3), (1.2, 0.3, 0.6), (1.15, 0.1, 1.0), (1.4, 0.09, 1.35)], 0.08, 8)
# 말린 가죽: 털이 없는 갈색 가죽 한 장. 가죽 가방: 덮개를 끈으로 여미는 등에 메는 가방
loft('DriedHide_Roast', [[(x, y, z) for x, z in pelt(k)] for y, k in ((0, 1), (0.08, 1.03), (0.14, 0.97))]); loft('DriedHide_Butter', [[(x * 0.82, y, z * 0.82) for x, z in pelt(k)] for y, k in ((0.1, 1), (0.18, 0.95))])
for z in (-0.45, 0, 0.45): tube('DriedHide_Roast', [(-0.36, 0.17, z), (-0.1, 0.19, z + 0.05), (0.36, 0.17, z - 0.03)], 0.02, 6)
rbox('LeatherPack_Butter', (1.6, 1.75, 0.85), (0, 0.92, 0), 0.26); rbox('LeatherPack_Roast', (1.7, 0.85, 1.0), (0, 1.55, 0.03), 0.24); rbox('LeatherPack_Roast', (1.05, 0.62, 0.34), (0, 0.5, 0.5), 0.13)
for x in (-0.45, 0.45): rbox('LeatherPack_Cream', (0.15, 0.8, 0.07), (x, 1.2, 0.56), 0.03); rbox('LeatherPack_Yellow', (0.22, 0.18, 0.09), (x, 0.98, 0.58), 0.03)
tube('LeatherPack_Roast', [(-0.25, 1.9, 0), (-0.2, 2.15, 0), (0, 2.22, 0), (0.2, 2.15, 0), (0.25, 1.9, 0)], 0.07, 8)
def cog(name, x, y, z, r, h, n=9):
    pts = []
    for i in range(n * 4): a = 2 * pi * i / (n * 4) + 0.3; k = r if i % 4 < 2 else r * 0.78; pts.append((x + cos(a) * k, z + sin(a) * k))
    slab(name, pts, y, y + h)
cog('Scrap_Metal', 0, 0.04, 0, 0.85, 0.24); cyl('Scrap_Dark', (0, 0.02, 0), (0, 0.32, 0), 0.24, 0.24, 16)
for i in range(4): a = i * pi / 2 + 0.4; ball('Scrap_Rust', (cos(a) * 0.46, 0.28, sin(a) * 0.46), (0.11, 0.035, 0.11), seg=10)
rbox('Match_Red', (0.8, 0.3, 1.2), (0, 0.16, 0.12), 0.02); rbox('Match_Cream', (0.55, 0.03, 0.7), (0, 0.31, 0.12), 0.01); [rbox('Match_Brown', (0.03, 0.22, 1.1), (s * 0.4, 0.16, 0.12), 0.01) for s in (-1, 1)]
rbox('Match_Cream', (0.72, 0.05, 0.6), (0, 0.06, -0.7), 0.015); [rbox('Match_Cream', (0.05, 0.22, 0.6), (s * 0.35, 0.15, -0.7), 0.015) for s in (-1, 1)]; rbox('Match_Cream', (0.72, 0.22, 0.05), (0, 0.15, -1.0), 0.015)
for i in range(6): x = -0.26 + i * 0.105; rbox('Match_Tan', (0.05, 0.05, 0.5), (x, 0.16 + 0.02 * (i % 2), -0.62), 0.01); ball('Match_Red', (x, 0.16 + 0.02 * (i % 2), -0.89), (0.045, 0.045, 0.065), seg=8)
for i, (x, y) in enumerate(((0, 0.2),)):
    cyl('Arrow_Wood', (x, y, 1.45), (x * 1.2, y, -1.3), 0.04, 0.04, 8); loft('Arrow_Metal', [zring(z, a, b, 2, x * 1.2, y, 8) for z, a, b in ((-1.25, .05, .05), (-1.3, .11, .08), (-1.42, .12, .085), (-1.53, .09, .065), (-1.58, .05, .04), (-1.595, .015, .012))])
    for k in range(3):
        a = 2 * pi * k / 3 + pi / 2; d = Vector((cos(a), sin(a), 0)); p = Vector((x, y, 0)); q = Vector((-sin(a), cos(a), 0)) * 0.012
        loft('Arrow_' + ('Red' if k == 0 else 'White'), [[p + d * r + q * s + Vector((0, 0, z)) for r, s in ((0.03, -1), (h, -1), (h, 1), (0.03, 1))] for z, h in ((0.75, 0.05), (0.95, 0.17), (1.3, 0.17), (1.38, 0.12))])
# 부러진 화살: 가운데가 꺾여 두 토막 난 화살. 부러진 끝은 뭉툭하고 밝은 나무색
cyl('BrokenArrow_Wood', (-0.22, 0.2, 1.45), (-0.1, 0.12, 0.2), 0.05, 0.05, 8); ball('BrokenArrow_Cut', (-0.095, 0.12, 0.14), (0.055, 0.05, 0.09), seg=8)
cyl('BrokenArrow_Wood', (0.02, 0.07, 0.02), (0.62, 0.1, -0.95), 0.05, 0.05, 8); ball('BrokenArrow_Cut', (-0.01, 0.07, 0.07), (0.055, 0.05, 0.08), seg=8)
way = Vector((0.6, 0, -0.97)).normalized(); turn = Matrix.Rotation(math.atan2(-way.x, -way.z), 3, 'Y'); tip = Vector((0.62, 0.1, -0.95))
loft('BrokenArrow_Metal', [[turn @ Vector(p) + tip for p in zring(z, a, b, 2, 0, 0, 8)] for z, a, b in ((0.05, .05, .05), (0, .11, .08), (-.12, .12, .085), (-.23, .09, .065), (-.28, .05, .04), (-.295, .015, .012))])
for k in range(3):
    a = 2 * pi * k / 3 + pi / 2; d = Vector((cos(a), sin(a), 0)); q = Vector((-sin(a), cos(a), 0)) * 0.012
    loft('BrokenArrow_' + ('Red' if k == 0 else 'White'), [[Vector((-0.22 + (1.45 - z) * 0.096, 0.2 - (1.45 - z) * 0.064, z)) + d * r + q * s for r, s in ((0.03, -1), (h, -1), (h, 1), (0.03, 1))] for z, h in ((0.75, 0.05), (0.95, 0.17), (1.3, 0.17), (1.38, 0.12))])
# 바느질도구: 붉은 실을 감은 실패에 끝이 뭉툭한 바늘이 기대어 있음
lathe('SewingKit_Wood', [(0, 0.02), (0, 0.6), (0.05, 0.66), (0.17, 0.66), (0.24, 0.58), (0.3, 0.34), (1.2, 0.34), (1.26, 0.58), (1.33, 0.66), (1.45, 0.66), (1.5, 0.6), (1.5, 0.16), (1.42, 0.12), (1.42, 0.02)])
lathe('SewingKit_Red', [(0.27, 0.36)] + [(0.27 + 0.96 * i / 40, 0.53 + 0.025 * abs(sin(i * pi / 4))) for i in range(41)] + [(1.23, 0.36)])
tube('SewingKit_Metal', [(0.85, 0.08, 0.72), (0.6, 0.6, 0.76), (0.34, 1.14, 0.8), (0.2, 1.42, 0.82)], 0.075, 10)
ball('SewingKit_Metal', (0.85, 0.08, 0.72), 0.075, seg=10)
tube('SewingKit_Metal', [(0.1 + cos(a) * 0.1 - sin(a) * 0.1, 1.63 + sin(a) * 0.21 + cos(a) * 0.05, 0.84) for a in [2 * pi * i / 18 for i in range(18)]], 0.05, 8, closed=True)
tube('SewingKit_Red', [(-0.35, 1.1, 0.42), (-0.3, 1.3, 0.62), (-0.12, 1.55, 0.74), (0.1, 1.63, 0.84), (0.2, 1.55, 0.98), (0.1, 1.25, 1.04), (-0.12, 0.85, 1.0), (-0.22, 0.45, 0.98), (-0.12, 0.08, 1.04), (0.15, 0.05, 1.16), (0.42, 0.05, 1.1)], 0.035, 8)
# 총알: 하나면 누워 있는 한 발, 여러 발이면 뚜껑을 연 상자 (ItemLooks 의 GetShape 가 고름)
loft('Bullet_Brass', [zring(z, r, r, 2, cy=0.18, seg=18) for z, r in ((0.55, .13), (0.54, .175), (0.47, .175), (0.46, .145), (0.42, .145), (0.4, .17), (-0.12, .165), (-0.2, .12), (-0.24, .12))][::-1])
loft('Bullet_Copper', [zring(z, r, r, 2, cy=0.18, seg=18) for z, r in ((-0.2, .115), (-0.3, .115), (-0.42, .1), (-0.5, .08), (-0.55, .05), (-0.565, .015))][::-1]); cyl('Bullet_Copper', (0, 0.18, 0.53), (0, 0.18, 0.565), 0.06, 0.06, 12)
for x in (-1, 1): rbox('BulletBox_Tan', (0.05, 0.55, 0.95), (x * 0.7, 0.28, 0), 0.015)
for z in (-1, 1): rbox('BulletBox_Tan', (1.45, 0.55, 0.05), (0, 0.28, z * 0.46), 0.015); rbox('BulletBox_Red', (1.46, 0.2, 0.06), (0, 0.28, z * 0.462), 0.01)
rbox('BulletBox_Tan', (1.4, 0.05, 0.9), (0, 0.03, 0), 0.01); rbox('BulletBox_Tan', (1.45, 0.05, 0.9), (0, 0.95, -0.69), 0.015, (62, 0, 0)); rbox('BulletBox_Dark', (1.36, 0.05, 0.88), (0, 0.4, 0), 0.01)
rbox('BulletBox_Cream', (0.5, 0.3, 0.03), (0, 0.28, 0.5), 0.01)
for i in range(5):
    for j in range(3): x, z = -0.52 + i * 0.26, -0.28 + j * 0.28; lathe('BulletBox_Brass', [(0.38, 0.1), (0.6, 0.1), (0.64, 0.075)], (x, 0, z), 12); lathe('BulletBox_Copper', [(0.63, 0.075), (0.73, 0.066), (0.79, 0.04), (0.805, 0.012)], (x, 0, z), 12)
# 고기 미끼: 새우처럼 둥글게 구부린 얇은 고기 한 조각과 하얀 기름결. 가장자리는 조금 울퉁불퉁하고 끝은 둥글게
def cutlet(name, path, width, th, y):  # 바닥에 눕힌 얇은 조각. path: (x, z) 들, width: 자리(0~1)마다의 반너비, th: 두께의 절반
    m = len(path) - 1; rings = []
    for i, (x, z) in enumerate(path):
        (ax, az), (bx, bz) = path[max(0, i - 1)], path[min(m, i + 1)]; d = math.hypot(bx - ax, bz - az); w = width(i / m)
        rings.append([(x - (bz - az) / d * w * u, y + v * th, z + (bx - ax) / d * w * u) for u, v in (se(2 * pi * k / 16, 1, 1, 3) for k in range(16))])
    loft(name, rings)
def bait_line(t, off=0.0):  # 구부러진 조각의 가운데 선. t: 0~1, off: 바깥쪽으로 벗어난 거리
    a = pi * (-0.4 + 1.25 * t); return cos(a) * (0.6 + off), sin(a) * (0.6 + off)
def round_ends(w, power): return lambda t: w * max(0.06, 1 - abs(2 * t - 1) ** power) ** 0.5
cutlet('Bait_Meat', [bait_line(i / 60) for i in range(61)], lambda t: round_ends(0.25 - 0.07 * t, 9)(t) * (1 + 0.06 * sin(t * 19) + 0.04 * sin(t * 37 + 1)), 0.06, 0.07)
for name, w, lines in (('Bait_Butter', 0.024, ((0.1, 0.08, 0.5), (-0.04, 0.3, 0.88), (-0.13, 0.1, 0.36), (0.08, 0.62, 0.92))), ('Bait_Char', 0.017, ((0.02, 0.1, 0.28), (0.12, 0.54, 0.7), (-0.11, 0.5, 0.74)))):
    for off, t0, t1 in lines: cutlet(name, [bait_line(t0 + (t1 - t0) * i / 24, off * (1.1 - 0.4 * t0) + 0.018 * sin(i * 0.5 + off * 40)) for i in range(25)], round_ends(w, 3), 0.014, 0.13)
def shrimp(shape, x, z, k):
    path = [(x + k * 0.32 * cos(a), 0.09 * k + 0.04, z + k * 0.32 * sin(a)) for a in [pi * (-0.35 + 1.35 * i / 14) for i in range(15)]]
    tube(shape + '_Shrimp', path, lambda t: k * (0.12 - 0.07 * t) * (1 + 0.1 * abs(sin(t * 16))), 10); p = Vector(path[-1]); leaf(shape + '_Orange', p, p + Vector((0.02, 0.02, -0.24)) * k, 0.2 * k)
    h = Vector(path[0]); ball(shape + '_Black', (h.x + 0.05 * k, h.y + 0.1 * k, h.z), 0.025 * k, seg=6)
    for s in (0, 1): tube(shape + '_Orange', [h, h + Vector((-0.25, 0.1 + 0.1 * s, -0.1)) * k, h + Vector((-0.55, 0.04 + 0.12 * s, 0.05 - 0.15 * s)) * k], 0.012 * k, 5)
shrimp('Shrimp', 0.1, 0.05, 1.6)

# ==== 치료 도구 ====
cyl('Bandage_Cream', (-0.4, 0.42, 0), (0.4, 0.42, 0), 0.42, 0.42, 26); [tube('Bandage_LinenDark', [(s * 0.41, 0.42 + sin(a) * (0.1 + a * 0.017), cos(a) * (0.1 + a * 0.017)) for a in [i * 0.4 for i in range(44)]], 0.016, 5) for s in (-1, 1)]
loft('Bandage_Cream', [[(-0.4, y - 0.02, z), (0.4, y - 0.02, z), (0.4, y + 0.02, z), (-0.4, y + 0.02, z)] for z, y in ((0.05, 0.025), (-0.5, 0.025), (-0.8, 0.06), (-1.05, 0.03))])
for x in (-0.2, 0.2): rbox('Splint_Wood', (0.27, 0.14, 2.5), (x, 0.15, 0), 0.05)
for z in (-0.75, 0, 0.75): rbox('Splint_Cream', (0.8, 0.24, 0.34), (0, 0.15, z), 0.07, (0, z * 6, 0))
block('Disinfectant_Teal', 0.72, 0.48, [(0, .9), (0.04, 1), (0.9, 1), (1.0, .8), (1.05, .5)], 4); block('Disinfectant_White', 0.735, 0.495, [(0.25, .98), (0.255, 1), (0.72, 1), (0.725, .98)], 4)
lathe('Disinfectant_White', [(1.03, 0.15), (1.05, 0.17), (1.22, 0.17), (1.32, 0.09), (1.42, 0.05)]); both(lambda s: dot('Disinfectant_Teal', 0, 0.48, s * 0.245, (0.1, 0.14), 0.03))
lathe('Antibiotic_Orange', [(0, 0.3), (0.03, 0.34), (0.75, 0.34), (0.8, 0.28)]); lathe('Antibiotic_White', [(0.2, 0.342), (0.205, 0.35), (0.6, 0.35), (0.605, 0.342)]); lathe('Antibiotic_White', [(0.78, 0.35), (0.8, 0.38), (1.0, 0.38), (1.03, 0.35)])

# ==== 숲과 동굴에서 나는 것 ====
# 석탄: 각진 검은 덩이 여럿이 모인 무더기. 몇 조각은 결이 드러나 조금 밝음
for i, (x, y, z, w, h, d, kind) in enumerate(((-0.3, 0.42, 0.05, 1.25, 1.0, 1.15, 'Coal'), (0.55, 0.32, 0.25, 0.9, 0.75, 0.85, 'Coal'), (0.3, 0.28, -0.55, 0.8, 0.65, 0.7, 'CoalLight'), (-0.35, 0.24, 0.75, 0.65, 0.55, 0.6, 'CoalLight'), (0.12, 0.86, 0.08, 0.7, 0.6, 0.65, 'Coal'))): rock('Coal_' + kind, (x, y, z), (w, h, d), 90 + i, 13)
# 수정 조각: 비스듬히 누운 육각기둥 셋. 끝은 뭉툭하게. 벽 조명: 나무 받침에서 나온 팔 위에 선 수정
def crystal(name, a, b, r):
    a, b = Vector(a), Vector(b); tube(name, [a.lerp(b, t) for t in (0, 0.06, 0.7, 0.93, 1)], lambda t: r * (0.8 if t == 0 else 1 if t < 0.6 else 0.66 if t < 0.9 else 0.4), 6)
crystal('CrystalShard_Crystal', (-0.35, 0.36, 0.85), (0.25, 0.62, -1.0), 0.36); crystal('CrystalShard_CrystalDeep', (0.3, 0.26, 0.7), (0.85, 0.42, -0.35), 0.25); crystal('CrystalShard_CrystalDeep', (-0.55, 0.22, 0.45), (-0.8, 0.34, -0.45), 0.21)
rbox('WallLamp_Bark', (0.95, 2.1, 0.24), (0, 1.05, -0.6), 0.08); rbox('WallLamp_Wood', (0.28, 0.28, 1.1), (0, 0.55, -0.02), 0.06); rbox('WallLamp_Bark', (0.95, 0.24, 0.95), (0, 0.76, 0.35), 0.08)
crystal('WallLamp_Crystal', (0, 0.82, 0.35), (0, 2.35, 0.35), 0.3); crystal('WallLamp_CrystalDeep', (-0.2, 0.82, 0.42), (-0.5, 1.7, 0.45), 0.19); crystal('WallLamp_CrystalDeep', (0.22, 0.82, 0.28), (0.55, 1.55, 0.3), 0.17)
rock('Moss_SlateDark', (0, 0.42, 0), (2.1, 1.0, 1.8), 71, 18)
for i in range(9): a = i * 2.4; d = 0.12 + i * 0.07; blob('Moss_Moss' if i % 3 else 'Moss_MossLight', (cos(a) * d, 0.86 - i * 0.03, sin(a) * d * 0.9), (0.42, 0.2, 0.38), 0.25, i, 12)
def mushroom(shape, x, z, k, cap, spots, tilt=0.0):
    lathe(shape + '_Cream', [(0, 0.16 * k), (0.1 * k, 0.19 * k), (0.5 * k, 0.13 * k), (0.95 * k, 0.15 * k)], (x, 0, z), 14)
    lathe(shape + '_Cream', [(0.86 * k, 0.12 * k), (0.88 * k, 0.55 * k), (0.95 * k, 0.6 * k)], (x, 0, z), 22)
    lathe(shape + '_' + cap, [(0.9 * k, 0.6 * k), (0.96 * k, 0.65 * k), (1.1 * k, 0.6 * k), (1.28 * k, 0.42 * k), (1.38 * k, 0.2 * k), (1.4 * k, 0.02)], (x, 0, z), 22)
    if spots:
        for i in range(6): a = i * 1.05 + x; r = 0.47 if i % 2 else 0.3; ball(shape + '_White', (x + cos(a) * r * k, (1.245 if i % 2 else 1.345) * k, z + sin(a) * r * k), (0.085 * k, 0.045 * k, 0.085 * k), seg=9)
for shape, cap, spots in (('Mushroom', 'Orange', True), ('EdibleMushroom', 'Cap', False)): [mushroom(shape, x, z, k, cap, spots) for x, z, k in ((0, 0, 1.15),)]
for i in range(6): a = i * 1.05; tube('BerryBush_Bark', [(0, 0, 0), (cos(a) * 0.4, 0.6, sin(a) * 0.4), (cos(a) * 0.95, 1.4, sin(a) * 0.95)], 0.06, 6)
for i in range(8):
    a = i * 2 * pi / 7; c = (0, 1.75, 0) if i == 7 else (cos(a) * 0.95, 0.95 + (i % 2) * 0.45, sin(a) * 0.95); blob('BerryBush_Leaf' if i % 2 else 'BerryBush_LeafDark', c, (0.75, 0.6, 0.75), 0.3, i + 5, 12)
    for k in range(3): b = a + (k - 1) * 0.55; ball('BerryBush_Berry', (c[0] + cos(b) * 0.68, c[1] + 0.22 * (k - 0.7), c[2] + sin(b) * 0.68), 0.16, seg=9)
blob('BerryBush_Snow', (0.05, 2.2, 0), (0.75, 0.22, 0.7), 0.25, 3, 14)
ball('Berry_BlueBerry', (0, 0.4, 0), (0.45, 0.4, 0.45), seg=24); lathe('Berry_Navy', [(0.75, 0.2), (0.83, 0.21), (0.8, 0.14), (0.78, 0.02)], seg=10)
leaf('Berry_Leaf', (0.05, 0.82, 0), (0.75, 0.86, 0.15), 0.36); tube('Berry_Bark', [(0, 0.76, 0), (0.0, 0.95, 0.02), (0.08, 1.1, 0.06)], 0.04, 7)

# ==== 음식 ====
lathe('Soda_Metal', [(0, 0.34), (0.06, 0.42), (0.12, 0.48), (1.42, 0.48), (1.56, 0.4), (1.6, 0.4), (1.6, 0.36), (1.55, 0.34), (1.55, 0.02)]); lathe('Soda_Red', [(0.13, 0.482), (0.135, 0.49), (1.4, 0.49), (1.405, 0.482)])
loft('Soda_White', [[(cos(a) * r, y + 0.16 * sin(2 * a), sin(a) * r) for a in [2 * pi * i / 32 for i in range(32)]] for y, r in ((0.62, 0.486), (0.625, 0.5), (0.88, 0.5), (0.885, 0.486))]); rbox('Soda_Metal', (0.12, 0.03, 0.3), (0, 1.58, -0.1), 0.01)
pouch('Snack_Orange', 1.8, 2.3, 0.85, 'Snack_Red'); rbox('Snack_Red', (1.78, 0.16, 0.06), (0, 0.07, 0), 0.015); rbox('Snack_Yellow', (1.3, 0.36, 0.05), (0, 1.5, -0.27), 0.02, (-8, 0, 0)); rbox('Snack_Yellow', (1.3, 0.36, 0.05), (0, 1.5, 0.27), 0.02, (8, 0, 0))
both(lambda s: [dot('Snack_Chip', x, y, s * 0.41, (0.26, 0.22), 0.06) for x, y in ((-0.3, 0.72), (0.28, 0.8), (0.02, 0.5))]); lay('Snack')
rbox('Cracker_Tan', (1.5, 2.1, 0.72), (0, 1.06, 0), 0.025); rbox('Cracker_Red', (1.52, 0.62, 0.74), (0, 1.62, 0), 0.02); both(lambda s: rbox('Cracker_Cream', (1.0, 0.2, 0.03), (0, 1.62, s * 0.375), 0.01))
def biscuit(s):
    rbox('Cracker_Biscuit', (0.82, 0.82, 0.07), (0, 0.72, s * 0.37), 0.03, (0, 0, 10))
    for i in range(9): dot('Cracker_Brown', (i % 3 - 1) * 0.22, 0.72 + (i // 3 - 1) * 0.22, s * 0.405, (0.035, 0.035), 0.012)
both(biscuit)
def across(name, stations, n=5): loft(name, [[(x, b + 0.2, a) for a, b in (se(2 * pi * k / 24, hz, hy, n) for k in range(24))] for x, hy, hz in stations])
across('EnergyBar_Green', [(-1.1, .02, .42), (-0.92, .03, .42), (-0.8, .16, .38), (-0.7, .2, .4), (0.3, .2, .4), (0.36, .22, .43)]); rbox('EnergyBar_Yellow', (0.6, 0.42, 0.835), (-0.25, 0.2, 0), 0.05); across('EnergyBar_Oat', [(0.2, .16, .34), (0.98, .16, .34), (1.05, .12, .28)])
for i in range(9): blob('EnergyBar_Brown' if i % 2 else 'EnergyBar_Cream', (0.48 + (i % 5) * 0.12, 0.35, -0.24 + (i * 7 % 5) * 0.12), (0.07, 0.04, 0.05), 0.1, i, 8)
def wedge(name, k, y0, y1): slab(name, [(x * k, z) for x, z in ((0, -1.0), (0.62, 0.72), (0.45, 0.82), (0.0, 0.88), (-0.45, 0.82), (-0.62, 0.72))], y0, y1)
wedge('Cheese_Yellow', 1, 0, 0.95); slab('Cheese_Red', [(0.64, 0.7), (0.47, 0.8), (0, 0.86), (-0.47, 0.8), (-0.64, 0.7), (-0.66, 0.76), (-0.48, 0.9), (0, 0.96), (0.48, 0.9), (0.66, 0.76)], 0, 0.97)
for x, z, r in ((0.02, 0.3, 0.17), (-0.2, -0.1, 0.09), (0.25, 0.55, 0.09), (-0.28, 0.55, 0.11)): lathe('Cheese_CheeseDark', [(0.94, r), (0.956, r), (0.957, 0.02)], (x, 0, z), 14)
for s in (-1, 1):
    for t, y, r in ((0.45, 0.6, 0.15), (0.7, 0.3, 0.12), (0.85, 0.7, 0.09)): blob('Cheese_CheeseDark', (s * 0.62 * t, y, -1.0 + 1.72 * t), (0.05, r, r), 0, 1, 12)
can('CannedFood', 0.47, 0.95, 'Red', 'Cream')
steak = lambda k, bump=0.0: [(k * x, k * z) for x, z in [((0.72 + 0.12 * sin(2 * a + 0.6) + 0.07 * sin(3 * a)) * cos(a), (0.95 + 0.1 * sin(3 * a)) * sin(a)) for a in [2 * pi * i / 32 for i in range(32)]]]
def steak_on(name, y0, y1, k, at=(0, 0)): loft(name, [[(x + at[0], y, z + at[1]) for x, z in steak(k * q)] for y, q in ((y0, .93), (y0 + 0.05, 1), (y1 - 0.05, 1), (y1, .94))])
for y, k, r in ((0.13, 1.0, 'Meat'), ): blob('DriedMeat_' + r, (0, 0.2, 0), (0.62 * k, 0.17, 1.3 * k), 0.2, 5, 22)
for x, z in ((-0.22, -0.2), (0.05, 0.1), (0.26, -0.1)): tube('DriedMeat_Fat', [(x, 0.3, z - 0.55), (x + 0.06, 0.375, z - 0.15), (x - 0.04, 0.375, z + 0.2), (x + 0.03, 0.3, z + 0.6)], 0.035, 7)
steak_on('Meat_Fat', 0, 0.38, 1.05); steak_on('Meat_Flesh', 0.02, 0.41, 0.92); cyl('Meat_White', (0.1, 0.1, 0.25), (0.1, 0.44, 0.25), 0.17, 0.17, 14); cyl('Meat_Flesh', (0.1, 0.1, 0.25), (0.1, 0.45, 0.25), 0.08, 0.08, 10)
for p in (((-0.5, 0.415, -0.3), (-0.2, 0.42, -0.5), (0.2, 0.42, -0.45)), ((-0.35, 0.415, 0.5), (-0.1, 0.42, 0.65), (0.25, 0.42, 0.6))): tube('Meat_Fat', p, 0.025, 6)
loft('CookedMeat_Roast', [zring(z, r, r * 0.92, 2.3, cy=0.62, seg=22) for z, r in ((-0.95, .1), (-0.85, .4), (-0.5, .62), (0, .66), (0.4, .5), (0.7, .27), (0.85, .17))]); cyl('CookedMeat_White', (0, 0.62, 0.7), (0, 0.62, 1.45), 0.11, 0.12, 12)
for x in (-0.1, 0.1): ball('CookedMeat_White', (x, 0.62, 1.48), 0.15, seg=12)
for z, r in ((-0.55, .625), (-0.15, .67), (0.22, .6)): tube('CookedMeat_Char', [(cos(a) * r, 0.62 + sin(a) * r * 0.93, z) for a in [2 * pi * i / 24 for i in range(24)]], 0.03, 6, closed=True)

# ==== 밭의 작물 ====
def cob(shape, kernel, husk):
    loft(shape + '_Cream', [zring(z, r, r, 2, cy=0.36, seg=14) for z, r in ((-1.0, .06), (-0.6, .22), (0.8, .26), (1.05, .1))])
    for i in range(14):
        z = -0.88 + i * 0.125; r = 0.31 * min(1, (0.3 + (z + 1.0) * 1.3)) ** 0.7
        for k in range(12): a = 2 * pi * k / 12; ball('%s_%s' % (shape, kernel if (i * 5 + k * 3) % 11 or husk else 'Char'), (cos(a) * r, 0.36 + sin(a) * r, z), (0.085, 0.085, 0.07), seg=5)
    if husk:
        for a in (0.2, 2.94, 4.3, 5.2): leaf(shape + '_Leaf', (cos(a) * 0.1, 0.36 + sin(a) * 0.1, 1.05), (cos(a) * 0.62, max(0.05, 0.36 + sin(a) * 0.4), -0.35), 0.42, bow=0.08)
        cyl(shape + '_Leaf', (0, 0.36, 1.0), (0, 0.36, 1.3), 0.09, 0.07, 10)
    else: cyl(shape + '_Wood', (0, 0.36, 0.9), (0, 0.36, 1.75), 0.045, 0.045, 8)
cob('Corn', 'Yellow', True); cob('RoastedCorn', 'Gold', False)
for i, (x, z, s) in enumerate(((0, 0, 1.2),)): blob('Potato_Potato', (x, 0.36 * s, z), (0.48 * s, 0.38 * s, 0.7 * s), 0.06, i, 22); [ball('Potato_Brown', (x + dx * s, 0.7 * s, z + dz * s), (0.045, 0.02, 0.045), seg=7) for dx, dz in ((0.1, 0.1), (-0.15, -0.15), (0.02, 0.3))]
blob('BakedPotato_Roast', (0, 0.4, 0), (0.66, 0.42, 0.95), 0.08, 4, 22); loft('BakedPotato_Cream', [yring(y, a, b, 2, seg=20) for y, a, b in ((0.6, .38, .72), (0.83, .3, .6), (0.92, .16, .36))]); rbox('BakedPotato_Yellow', (0.3, 0.13, 0.3), (0, 0.96, 0), 0.03, (4, 25, 0))
for k, (x, d) in enumerate(((0, 0),)):
    loft('Carrot_Orange', [zring(z, r, r, 2, x + d * (z - 0.6) * -0.2, 0.23, 14) for z, r in ((0.7, .1), (0.64, .2), (0.4, .22), (-0.2, .16), (-0.8, .08), (-1.15, .015))])
    for j in range(4): leaf('Carrot_Leaf', (x, 0.25, 0.65), (x + (j - 1.5) * 0.22, 0.1 + 0.12 * (j % 2), 1.45 - 0.1 * abs(j - 1.5)), 0.18, bow=0.14)

# ==== 물고기와 해산물: 옆으로 누워 있고 머리가 -Z ====
def fish_on(shape, L, H, T, back, belly, fin, y0=0.0, stripes=None, eye='Black', x0=0.0, deep=0.0):
    prof = [(0, .1), (.05, .42), (.15, .78), (.32, 1), (.52, .93), (.72, .56), (.86, .26), (.93, .2)]; n = lambda r: '%s_%s' % (shape, r); z = lambda t: -L / 2 + t * L * 0.88; cy = y0 + T / 2
    loft(n(belly), [zring(z(t), H / 2 * k, T / 2 * max(k, .16), 2.2, x0, cy, 18) for t, k in prof]); loft(n(back), [zring(z(t) + 0.004, H / 2 * k * 0.72, T / 2 * max(k, .16) * 1.015, 2.2, x0 + H / 2 * k * 0.3, cy, 18) for t, k in prof])
    tail = z(.92); slab(n(fin), [(x0 - 0.06 * H, tail), (x0 - H * 0.42, tail + L * 0.17), (x0 - H * 0.2, tail + L * 0.155), (x0, tail + L * 0.1), (x0 + H * 0.2, tail + L * 0.155), (x0 + H * 0.42, tail + L * 0.17), (x0 + 0.06 * H, tail)], cy - T * 0.05, cy + T * 0.05)
    slab(n(fin), [(x0 + H * 0.38, z(.3)), (x0 + H * 0.72, z(.42)), (x0 + H * 0.5, z(.62)), (x0 + H * 0.3, z(.66))], cy - T * 0.05, cy + T * 0.05); slab(n(fin), [(x0 - H * 0.36, z(.5)), (x0 - H * 0.62, z(.62)), (x0 - H * 0.24, z(.68))], cy - T * 0.05, cy + T * 0.05)
    leaf(n(fin), (x0 - H * 0.05, cy + T * 0.46, z(.27)), (x0 - H * 0.22, cy + T * 0.5, z(.45)), H * 0.2, bow=0.03)
    e = max(0.03, H * 0.075); ball(n('White'), (x0 + H * 0.1, cy + T * 0.37, z(.11)), (e, e * 0.6, e), seg=10); ball(n(eye), (x0 + H * 0.1, cy + T * 0.37 + e * 0.35, z(.11)), (e * 0.6, e * 0.45, e * 0.6), seg=8)
    if stripes:
        role, ts = stripes
        for t, dx in ts:
            k = next(p + (q - p) * (t - a) / (b - a) for (a, p), (b, q) in zip(prof, prof[1:]) if a <= t <= b); u = (dx - 0.15 * k) / (0.36 * k)
            ball(n(role), (x0 + H * dx, cy + T * 0.507 * k * max(0.1, 1 - abs(u) ** 2.2) ** (1 / 2.2), z(t)), (H * 0.05, T * 0.05, H * 0.05), seg=7)
fish_on('DriedFish', 1.9, 0.44, 0.2, 'Roast', 'Butter', 'Toast'); tube('DriedFish_Cream', [(cos(a) * 0.17, 0.12 + sin(a) * 0.17, 0.62) for a in [2 * pi * i / 18 for i in range(18)]], 0.04, 7, closed=True)
fish_on('Smelt', 1.4, 0.32, 0.18, 'FishBlue', 'Silver', 'FishGray')
fish_on('Herring', 1.9, 0.5, 0.26, 'FishBlue', 'Silver', 'FishGray')
fish_on('Trout', 2.4, 0.68, 0.36, 'FishGreen', 'Pink', 'FishGreen', stripes=('Dark', [(.25, .18), (.33, .28), (.4, .1), (.47, .25), (.55, .12), (.62, .2), (.3, 0), (.5, 0)]))
fish_on('Cod', 2.6, 0.78, 0.42, 'FishBrown', 'Cream', 'FishBrown', stripes=('Brown', [(.22, .22), (.3, .1), (.38, .28), (.45, .14), (.53, .24), (.6, .1)]))
fish_on('Crucian', 1.7, 0.85, 0.32, 'FishOlive', 'FishGold', 'FishOlive'); fish_on('Carp', 2.5, 0.95, 0.46, 'FishBrown', 'FishGold', 'Rust')
fish_on('Yellowtail', 2.9, 0.78, 0.46, 'FishBlue', 'Silver', 'Yellow'); fish_on('Tuna', 3.8, 1.25, 0.8, 'Navy', 'Silver', 'Navy'); fish_on('Marlin', 4.2, 1.0, 0.65, 'Navy', 'Silver', 'Blue')
loft('Marlin_Navy', [zring(z, r, r, 2, 0.02, 0.33, 10) for z, r in ((-1.95, .1), (-2.4, .055), (-3.2, .012))]); slab('Marlin_Blue', [(0.4, -1.1), (0.95, -0.95), (0.85, -0.5), (0.65, 0.1), (0.38, 0.5)], 0.29, 0.36)
tube('Eel_FishOlive', [(0.35 * sin(t * 7.5), 0.17, -1.4 + 2.8 * t) for t in [i / 26 for i in range(27)]], lambda t: 0.17 * (0.7 + 0.3 * min(1, t * 8)) * (1 - 0.85 * max(0, t - 0.45) / 0.55), 12)
tube('Eel_Cream', [(0.35 * sin(t * 7.5) - 0.045, 0.13, -1.38 + 2.8 * t) for t in [i / 26 for i in range(27)]], lambda t: 0.15 * (0.7 + 0.3 * min(1, t * 8)) * (1 - 0.85 * max(0, t - 0.45) / 0.55), 10); [ball('Eel_Black', (0.06 + s * 0.08, 0.27, -1.3), 0.03, seg=7) for s in (-1, 1)]
def octopus(shape, role, cup, y=0.0, k=1.0):
    blob('%s_%s' % (shape, role), (0, y + 0.55 * k, 0.1 * k), (0.48 * k, 0.55 * k, 0.55 * k), 0.06, 2, 20)
    for i in range(8):
        a = 2 * pi * i / 8 + 0.2; pts = []
        for j in range(12): t = j / 11; b = a + 0.9 * t ** 2; r = (0.25 + 0.95 * t) * k; pts.append((cos(b) * r, y + (0.1 + 0.16 * (1 - t) ** 2 + 0.12 * max(0, t - .75)) * k, sin(b) * r))
        tube('%s_%s' % (shape, role), pts, lambda t: (0.15 - 0.115 * t) * k, 9); [ball('%s_%s' % (shape, cup), Vector(pts[j]) + Vector((sin(a), 0.02, -cos(a))) * (0.1 - 0.007 * j) * k, 0.04 * k, seg=6) for j in (4, 6, 8)]
    for s in (-1, 1): ball(shape + '_White', (s * 0.2 * k, y + 0.45 * k, -0.4 * k), 0.09 * k, seg=9); ball(shape + '_Black', (s * 0.2 * k, y + 0.45 * k, -0.47 * k), 0.05 * k, seg=7)
octopus('Octopus', 'Octopus', 'Pink')
# 조개: 부챗살 무늬의 껍데기 두 장. 얕은 바다의 조개(Clam)는 물 위로 나온 바위에 붙어 있음
def shell(name, at, k, turn, lift=0.0, deep=False):  # turn: 도는 각도, lift: 뒤쪽 이음매를 축으로 들린 각도, deep: 오목한 쪽이 위
    rings = []
    for q in ([1, 0.99, 0.9, 0.72, 0.5, 0.28, 0.08] if not deep else [1, 1.0, 0.86, 0.6, 0.3, 0.05]):
        ring = []
        for i in range(48):
            a = 2 * pi * i / 48; r = 0.5 * (1 + 0.06 * cos(12 * a) * q) * (1 - 0.12 * max(0, -sin(a)))
            x, z = cos(a) * r * q * 1.12, sin(a) * r * q + 0.5; y = 0.03 + 0.26 * math.sqrt(max(0, 1 - q * q))
            if deep: y = 0.26 - 0.22 * math.sqrt(max(0, 1 - q * q))
            y, z = y * cos(lift) + z * sin(lift), z * cos(lift) - y * sin(lift); x, y, z = x * k, y * k, (z - 0.5) * k
            ring.append((at[0] + x * cos(turn) + z * sin(turn), at[1] + y, at[2] - x * sin(turn) + z * cos(turn)))
        rings.append(ring)
    loft(name, rings)
def clam(shape, role, at, k, turn):
    shell(shape + '_' + role, (at[0], at[1] + 0.24 * k, at[2]), k, turn); shell(shape + '_Brown', at, k * 0.97, turn, 0, True)  # 위 껍데기, 오목한 아래 껍데기
rock('Clam_SlateDark', (0, 0.62, 0), (2.1, 1.35, 1.9), 47, 18)
for x, y, z, k, t, r in ((0.05, 1.12, 0.12, 1.1, 0.5, 'Tan'), (-0.5, 1.0, -0.42, 0.8, 2.2, 'Potato'), (0.52, 1.0, -0.42, 0.75, 4.1, 'Butter')): clam('Clam', r, (x, y, z), k, t)
blob('Clam_LeafDark', (-0.35, 1.12, 0.5), (0.4, 0.1, 0.28), 0.25, 3, 12)
# 조갯살: 껍데기를 벗긴 말랑한 살. 조개구이: 벌어진 껍데기 위의 익은 살
blob('ClamMeat_Root', (0.12, 0.27, 0.1), (0.5, 0.27, 0.42), 0.1, 6, 24)
tube('ClamMeat_Shrimp', [(0.35, 0.34, -0.12), (0.1, 0.47, -0.2), (-0.25, 0.44, -0.16), (-0.6, 0.28, 0.0), (-0.88, 0.14, 0.24)], lambda t: 0.2 * (1 - 0.72 * t ** 1.6), 14)
for k, h in ((1.0, 0.1), (0.9, 0.2)): tube('ClamMeat_Butter', [(0.12 + cos(a) * (0.55 + 0.035 * sin(9 * a)) * k, h + 0.035 * sin(8 * a + k * 9), 0.1 + sin(a) * (0.47 + 0.035 * cos(9 * a)) * k) for a in [2 * pi * i / 60 for i in range(60)]], 0.055, 7, closed=True)
def lobster(shape, role, dark, y=0.0, k=1.0):
    A, B = '%s_%s' % (shape, role), '%s_%s' % (shape, dark); P = lambda x, h, z: (x * k, y + h * k, z * k)
    ball(A, P(0, .24, -.25), (0.27 * k, 0.22 * k, 0.55 * k), seg=16)
    for i in range(6): ball(A if i % 2 else B, P(0, .2 - i * .015, .25 + i * .16), ((0.25 - i * 0.022) * k, (0.19 - i * 0.018) * k, 0.14 * k), seg=14)
    for a in (-0.7, 0, 0.7): leaf(A, P(0, .1, 1.1), P(sin(a) * .42, .06, 1.1 + cos(a) * .42), 0.26 * k, bow=0.02, th=0.06 * k)
    for s in (-1, 1):
        tube(A, [P(s * .2, .18, -.55), P(s * .52, .2, -.8), P(s * .5, .2, -1.05)], 0.07 * k, 8); ball(A, P(s * .5, .2, -1.3), (0.2 * k, 0.12 * k, 0.32 * k), seg=12)
        leaf(B, P(s * .4, .2, -1.45), P(s * .36, .2, -1.9), 0.2 * k, th=0.16 * k, bow=0); leaf(B, P(s * .6, .2, -1.45), P(s * .56, .2, -1.82), 0.13 * k, th=0.13 * k, bow=0)
        for j in range(3): tube(B, [P(s * .2, .18, -.35 + j * .22), P(s * .5, .26, -.35 + j * .28), P(s * .72, .02, -.3 + j * .32)], 0.032 * k, 6)
        tube(B, [P(s * .1, .3, -.75), P(s * .25, .5, -1.2), P(s * .8, .45, -1.4)], 0.014 * k, 5); ball(shape + '_Black', P(s * .12, .36, -.7), 0.045 * k, seg=7)
lobster('Lobster', 'LobsterBlue', 'Navy')
for i in range(6):
    a = i * 1.05; loft('Seaweed_' + ('Leaf' if i % 2 else 'LeafDark'), [[(cos(a) * r - sin(a) * w * s, h + e, sin(a) * r + cos(a) * w * s) for s, e in ((-1, 0), (0, .03), (1, 0), (0, -.02))] for r, w, h in [(0.1 + 0.1 * j, 0.05 + 0.13 * sin(pi * min(1, (j + 1) / 11)), 0.06 + 0.1 * abs(sin(j * 0.9 + i)) + 0.12 * (1 - j / 10)) for j in range(11)]])

# ==== 구이와 스테이크 ====
def plate(shape, r=1.15): lathe(shape + '_Plate', [(0, r * 0.55), (0.03, r * 0.62), (0.13, r), (0.17, r), (0.1, r * 0.7), (0.08, r * 0.6), (0.08, 0.02)], seg=36)
def marks(shape, y, xs, l): [rbox(shape + '_Char', (0.07, 0.03, l), (x, y, 0), 0.01, (0, 25, 0)) for x in xs]
def lemon(shape, x, z, y=0.12): cyl(shape + '_Yellow', (x, y, z), (x, y + 0.07, z), 0.2, 0.2, 16); cyl(shape + '_Cream', (x, y + 0.02, z), (x, y + 0.08, z), 0.15, 0.15, 16)
fish_on('GrilledFish', 1.7, 0.5, 0.28, 'Roast', 'Toast', 'Roast', y0=0.05); cyl('GrilledFish_Wood', (0, 0.19, -1.3), (0, 0.19, 1.3), 0.035, 0.035, 8); [rbox('GrilledFish_Char', (0.32, 0.03, 0.05), (0.02, 0.33, z), 0.01, (0, 20, 0)) for z in (-0.35, -0.15, 0.05)]
plate('GrilledBigFish', 1.35); fish_on('GrilledBigFish', 2.3, 0.75, 0.38, 'Roast', 'Toast', 'Roast', y0=0.1); [rbox('GrilledBigFish_Char', (0.45, 0.03, 0.06), (0.02, 0.475, z), 0.01, (0, 20, 0)) for z in (-0.5, -0.25, 0.0)]; lemon('GrilledBigFish', -0.75, 0.35)
plate('GrilledEel'); [(rbox('GrilledEel_Roast', (0.42, 0.16, 1.35), (x, 0.18, 0), 0.06), [rbox('GrilledEel_Char', (0.36, 0.03, 0.05), (x, 0.265, z), 0.01) for z in (-0.45, -0.15, 0.15, 0.45)]) for x in (-0.48, 0, 0.48)]; [ball('GrilledEel_Cream', (cos(i * 2.4) * i * 0.055, 0.275, sin(i * 2.4) * i * 0.055), 0.025, seg=5) for i in range(1, 12)]
plate('GrilledOctopus'); octopus('GrilledOctopus', 'OctopusCooked', 'Pink', 0.06, 0.8); lemon('GrilledOctopus', 0.78, 0.35)
shell('GrilledClam_Cream', (0, 0.03, 0.1), 1.6, 0, 0, True); shell('GrilledClam_Tan', (0, 0, 0.1), 1.66, 0, 0, True); blob('GrilledClam_Toast', (0, 0.42, 0.13), (0.7, 0.22, 0.58), 0.12, 6, 24)
blob('GrilledClam_Butter', (0.18, 0.56, 0.2), (0.22, 0.1, 0.17), 0.1, 2, 14); [rbox('GrilledClam_Char', (0.5, 0.03, 0.05), (-0.05, 0.6, z), 0.012, (0, 14, 0)) for z in (0.02, 0.22)]; [ball('GrilledClam_Leaf', (x, 0.6, z), 0.035, seg=6) for x, z in ((-0.25, 0.3), (0.3, 0.05), (0.05, 0.42), (-0.2, 0.1))]
plate('GrilledLobster', 1.45); lobster('GrilledLobster', 'Red', 'Orange', 0.08, 0.85); lemon('GrilledLobster', 0.95, 0.35)
for shape, meat, edge_ in (('TunaSteak', 'Flesh', 'Roast'), ('MarlinSteak', 'Toast', 'Roast')):
    plate(shape, 1.25); steak_on(shape + '_' + edge_, 0.08, 0.42, 0.95); steak_on(shape + '_' + meat, 0.1, 0.445, 0.83); marks(shape, 0.45, (-0.35, -0.02, 0.31), 0.95); leaf(shape + '_Leaf', (0.72, 0.18, 0.3), (0.95, 0.2, -0.4), 0.22); lemon(shape, -0.88, 0.3)

# ==== 그릇에 담은 요리 ====
def bowl(shape, fill, role='Bowl', r=0.95, h=0.62):
    lathe(shape + '_' + role, [(0, r * 0.42), (0.05, r * 0.46), (0.07, r * 0.52), (h * 0.55, r * 0.88), (h, r), (h + 0.03, r * 0.98), (h, r * 0.94), (h * 0.7, r * 0.86)], seg=36); lathe(shape + '_' + fill, [(h * 0.6, r * 0.8), (h * 0.84, r * 0.915), (h * 0.88, r * 0.7), (h * 0.9, 0.02)], seg=30)
def top(shape, role, n, size, seed, kind='box', y=0.56, spread=0.62):  # 국물 위에 떠 있는 건더기
    rnd = random.Random(seed)
    for i in range(n):
        a, d = i * 2.4 + seed, spread * math.sqrt((i + 0.6) / n); p = (cos(a) * d, y + rnd.uniform(-0.01, 0.04), sin(a) * d); nm = '%s_%s' % (shape, role)
        if kind == 'box': rbox(nm, tuple(q * rnd.uniform(0.85, 1.15) for q in size), p, 0.03, (rnd.uniform(-15, 15), rnd.uniform(0, 90), rnd.uniform(-15, 15)))
        elif kind == 'disc': c = Vector(p); u = Vector((rnd.uniform(-.25, .25), 1, rnd.uniform(-.25, .25))).normalized() * size[1] / 2; cyl(nm, c - u, c + u, size[0], size[0], 14)
        elif kind == 'leaf': b = rnd.uniform(0, 6); leaf(nm, p, (p[0] + cos(b) * size[0], p[1] + 0.05, p[2] + sin(b) * size[0]), size[1], bow=0.08)
        else: blob(nm, p, size, 0.12, i + seed, 10)
bowl('Salad', 'LeafDark', 'Wood'); top('Salad', 'Leaf', 12, (0.45, 0.32), 1, 'leaf', 0.58); top('Salad', 'Orange', 7, (0.12, 0.05), 2, 'disc', 0.66, 0.5); top('Salad', 'BlueBerry', 7, (0.09, 0.09, 0.09), 3, 'ball', 0.68, 0.55)
bowl('CornPorridge', 'Porridge'); top('CornPorridge', 'Yellow', 16, (0.055, 0.05, 0.055), 4, 'ball', 0.56, 0.6); top('CornPorridge', 'Leaf', 3, (0.2, 0.1), 5, 'leaf', 0.58, 0.2)
bowl('VegetableSoup', 'SoupRed'); top('VegetableSoup', 'Orange', 6, (0.13, 0.06), 1, 'disc'); top('VegetableSoup', 'Potato', 6, (0.2, 0.16, 0.18), 3); top('VegetableSoup', 'Leaf', 4, (0.22, 0.13), 6, 'leaf', 0.6, 0.45)
bowl('MeatStew', 'SoupBrown', 'Dark', 1.05, 0.72); top('MeatStew', 'Roast', 8, (0.27, 0.2, 0.24), 2, 'box', 0.67, 0.7); top('MeatStew', 'Orange', 5, (0.13, 0.07), 4, 'disc', 0.68, 0.7); top('MeatStew', 'Potato', 5, (0.2, 0.16, 0.2), 7, 'box', 0.66, 0.6)
bowl('MushroomStirFry', 'SoupBrown'); top('MushroomStirFry', 'Cap', 9, (0.17, 0.09, 0.17), 1, 'ball', 0.62, 0.65); top('MushroomStirFry', 'Cream', 7, (0.1, 0.09, 0.22), 3, 'box', 0.62, 0.6); top('MushroomStirFry', 'Leaf', 5, (0.2, 0.09), 5, 'leaf', 0.68, 0.5)
bowl('TroutSoup', 'SoupCream'); top('TroutSoup', 'Pink', 6, (0.3, 0.13, 0.22), 2); top('TroutSoup', 'Potato', 4, (0.18, 0.14, 0.17), 5); top('TroutSoup', 'Leaf', 4, (0.2, 0.09), 8, 'leaf', 0.6, 0.4)
bowl('CodStew', 'SoupRed', 'Dark', 1.05, 0.72); top('CodStew', 'White', 6, (0.34, 0.16, 0.26), 3, 'box', 0.67, 0.66); top('CodStew', 'Leaf', 6, (0.24, 0.1), 5, 'leaf', 0.69, 0.6); top('CodStew', 'Red', 4, (0.07, 0.04), 7, 'disc', 0.7, 0.45)
bowl('CarpStew', 'SoupBrown'); top('CarpStew', 'Toast', 5, (0.42, 0.18, 0.28), 1, 'box', 0.58, 0.5); top('CarpStew', 'Orange', 4, (0.12, 0.06), 6, 'disc', 0.6, 0.62); top('CarpStew', 'Leaf', 4, (0.2, 0.07), 3, 'leaf', 0.66, 0.35)
bowl('EelStew', 'SoupBrown', 'Dark', 1.05, 0.72); top('EelStew', 'Roast', 6, (0.36, 0.14, 0.22), 5, 'box', 0.68, 0.62); top('EelStew', 'Leaf', 6, (0.26, 0.09), 2, 'leaf', 0.7, 0.55); top('EelStew', 'Cream', 5, (0.06, 0.04, 0.06), 9, 'ball', 0.69, 0.6)
bowl('SeaweedSoup', 'SoupGreen'); top('SeaweedSoup', 'LeafDark', 11, (0.42, 0.22), 2, 'leaf', 0.56, 0.6); top('SeaweedSoup', 'Cream', 5, (0.06, 0.04, 0.06), 5, 'ball', 0.6, 0.5)
bowl('OctopusSalad', 'LeafDark', 'Bowl'); top('OctopusSalad', 'Leaf', 6, (0.4, 0.2), 4, 'leaf', 0.58)
for i in range(5): a = i * 1.26; tube('OctopusSalad_OctopusCooked', [(cos(a + t * 2.2) * (0.62 - 0.4 * t), 0.64 + 0.12 * sin(pi * t), sin(a + t * 2.2) * (0.62 - 0.4 * t)) for t in [j / 9 for j in range(10)]], lambda t: 0.1 - 0.07 * t, 8)
top('OctopusSalad', 'Red', 5, (0.06, 0.04), 3, 'disc', 0.72, 0.4)
bowl('LobsterStew', 'SoupRed', 'Dark', 1.05, 0.72); lobster('LobsterStew', 'Red', 'Orange', 0.6, 0.42); top('LobsterStew', 'Potato', 5, (0.2, 0.15, 0.18), 3, 'box', 0.67, 0.75); top('LobsterStew', 'Leaf', 5, (0.2, 0.09), 6, 'leaf', 0.69, 0.75)

# ==== 고급요리: 조리 도구에 담겨 있거나 큰 접시에 놓임 ====
def pot(shape, fill, role='Metal', r=1.0, h=0.95):  # 양손 냄비에 담긴 국물
    lathe(shape + '_' + role, [(0, r * 0.86), (0.04, r * 0.93), (0.12, r * 0.97), (h, r), (h + 0.03, r * 1.05), (h + 0.07, r * 1.05), (h + 0.07, r * 0.96), (h * 0.7, r * 0.94)], seg=36)
    for t in (-1, 1): tube(shape + '_Dark', [(t * r * 0.98, h * 0.8, -0.26), (t * r * 1.25, h * 0.82, -0.2), (t * r * 1.25, h * 0.82, 0.2), (t * r * 0.98, h * 0.8, 0.26)], 0.065, 8)
    if fill: lathe(shape + '_' + fill, [(h * 0.7, r * 0.93), (h * 0.88, r * 0.965), (h * 0.9, r * 0.7), (h * 0.91, 0.02)], seg=30)
def pan(shape, fill):  # 후라이팬에 담긴 볶음
    lathe(shape + '_Dark', [(0, 0.85), (0.04, 0.92), (0.26, 1.12), (0.3, 1.12), (0.3, 1.05), (0.12, 0.9), (0.1, 0.02)], seg=36); cyl(shape + '_Wood', (0, 0.24, 1.08), (0, 0.34, 2.1), 0.1, 0.12, 12); lathe(shape + '_' + fill, [(0.1, 0.88), (0.2, 0.98), (0.23, 0.7), (0.24, 0.02)], seg=30)
pot('Pot', None); lathe('Pot_Metal', [(1.0, 1.02), (1.04, 1.02), (1.16, 0.72), (1.23, 0.3), (1.24, 0.02)], seg=36); lathe('Pot_Dark', [(1.2, 0.1), (1.3, 0.09), (1.34, 0.17), (1.42, 0.17), (1.46, 0.08)], seg=18)
pot('HunterStew', 'SoupBrown', 'Dark'); top('HunterStew', 'Roast', 7, (0.3, 0.22, 0.26), 2, 'box', 0.9, 0.7); top('HunterStew', 'Orange', 5, (0.14, 0.07), 4, 'disc', 0.94, 0.7); top('HunterStew', 'Cap', 5, (0.17, 0.09, 0.17), 7, 'ball', 0.93, 0.62); top('HunterStew', 'Leaf', 4, (0.26, 0.11), 9, 'leaf', 0.99, 0.5)
bowl('MushroomCream', 'SoupCream', 'Wood', 1.05, 0.7); mushroom('MushroomCream', 0.1, 0, 0.5, 'Cap', False); top('MushroomCream', 'Cap', 7, (0.17, 0.09, 0.17), 3, 'ball', 0.65, 0.7); top('MushroomCream', 'Leaf', 5, (0.2, 0.09), 5, 'leaf', 0.68, 0.7)
pan('CheesePotato', 'Butter'); top('CheesePotato', 'Potato', 13, (0.28, 0.22, 0.26), 2, 'box', 0.34, 0.72); top('CheesePotato', 'Yellow', 7, (0.24, 0.06, 0.22), 5, 'ball', 0.48, 0.66); top('CheesePotato', 'Leaf', 4, (0.18, 0.08), 3, 'leaf', 0.54, 0.5)
plate('BerrySteak', 1.35); steak_on('BerrySteak_Roast', 0.09, 0.44, 1.0); steak_on('BerrySteak_Jam', 0.4, 0.5, 0.7); top('BerrySteak', 'Berry', 9, (0.12, 0.11, 0.12), 2, 'ball', 0.55, 0.42); [leaf('BerrySteak_Leaf', (0.85, 0.18, 0.3 * i), (1.12, 0.25, 0.3 * i - 0.45), 0.24) for i in (-1, 0, 1)]
pot('GinsengSoup', 'SoupCream', 'Dark'); top('GinsengSoup', 'Toast', 5, (0.34, 0.2, 0.28), 1, 'box', 0.9, 0.72); top('GinsengSoup', 'Orange', 4, (0.14, 0.07), 6, 'disc', 0.94, 0.72)
def ginseng(shape, y, k):  # 사람 모양으로 갈라진 뿌리. 누워 있고 잎이 -Z
    P = lambda x, z, h=0.0: (x * k, y + h * k, z * k)
    tube(shape + '_Root', [P(0, -0.55), P(0.02, -0.3), P(-0.02, 0.1), P(0, 0.4)], lambda t: k * (0.13 + 0.12 * sin(pi * min(1, t * 1.15))), 14)
    for a, b, c in (((0, 0.3), (0.2, 0.75), (0.16, 1.2)), ((-0.02, 0.3), (-0.22, 0.7), (-0.3, 1.1)), ((0.12, -0.12), (0.42, 0.05), (0.52, 0.4)), ((-0.12, -0.1), (-0.42, 0.02), (-0.6, 0.3))): tube(shape + '_Root', [P(*a), P(*b), P(*c)], lambda t: k * (0.13 - 0.1 * t), 9)
    for z in (-0.25, -0.05, 0.15): tube(shape + '_Butter', [P(-0.13, z, 0.19), P(0, z + 0.02, 0.235), P(0.13, z, 0.19)], 0.014 * k, 5)
ginseng('GinsengSoup', 0.97, 0.5)
bowl('CornChowder', 'Porridge', 'Bowl', 1.05, 0.72); top('CornChowder', 'Yellow', 16, (0.075, 0.07, 0.075), 4, 'ball', 0.68, 0.75); top('CornChowder', 'Potato', 5, (0.22, 0.17, 0.2), 3, 'box', 0.68, 0.66); top('CornChowder', 'Silver', 4, (0.36, 0.11, 0.13), 6, 'box', 0.71, 0.5); top('CornChowder', 'Leaf', 4, (0.2, 0.09), 8, 'leaf', 0.73, 0.4)
pot('SeafoodHotpot', 'SoupRed', 'Copper'); lobster('SeafoodHotpot', 'Red', 'Orange', 0.86, 0.45); top('SeafoodHotpot', 'White', 5, (0.3, 0.16, 0.24), 3, 'box', 0.92, 0.78); top('SeafoodHotpot', 'LeafDark', 6, (0.36, 0.18), 5, 'leaf', 0.93, 0.8)
for i in range(4): a = i * 1.57 + 0.6; tube('SeafoodHotpot_OctopusCooked', [(cos(a + t) * (0.85 - 0.3 * t), 0.93 + 0.12 * sin(pi * t), sin(a + t) * (0.85 - 0.3 * t)) for t in [j / 9 for j in range(10)]], lambda t: 0.11 - 0.07 * t, 8)
pan('ShrimpStirFry', 'SoupRed'); top('ShrimpStirFry', 'Yellow', 12, (0.075, 0.07, 0.075), 4, 'ball', 0.28, 0.8); top('ShrimpStirFry', 'Leaf', 5, (0.22, 0.09), 8, 'leaf', 0.3, 0.75)
for i in range(6):
    a = i * 1.2; d = 0.52 if i < 5 else 0
    tube('ShrimpStirFry_Shrimp', [(cos(a) * d + 0.23 * cos(b), 0.34, sin(a) * d + 0.23 * sin(b)) for b in [a + pi * (-0.3 + 1.25 * j / 12) for j in range(13)]], lambda t: 0.1 - 0.05 * t, 10)
pot('TunaStew', 'SoupBrown', 'Metal'); top('TunaStew', 'Flesh', 6, (0.42, 0.22, 0.32), 5, 'box', 0.92, 0.66); top('TunaStew', 'Potato', 5, (0.24, 0.2, 0.22), 2, 'box', 0.92, 0.76); top('TunaStew', 'LeafDark', 5, (0.3, 0.15), 3, 'leaf', 0.99, 0.5)
pan('YellowtailStirFry', 'SoupBrown'); top('YellowtailStirFry', 'Toast', 6, (0.42, 0.18, 0.28), 1, 'box', 0.34, 0.66); top('YellowtailStirFry', 'Cap', 7, (0.17, 0.1, 0.17), 4, 'ball', 0.42, 0.7); top('YellowtailStirFry', 'LeafDark', 6, (0.28, 0.11), 6, 'leaf', 0.48, 0.6)
pan('SpicyEel', 'SoupRed'); [(rbox('SpicyEel_Jam', (0.34, 0.16, 1.25 if x == 0 else 1.0), (x, 0.32, 0), 0.06), [rbox('SpicyEel_Char', (0.28, 0.03, 0.05), (x, 0.405, z), 0.01) for z in (-0.35, -0.05, 0.25)]) for x in (-0.44, 0, 0.44)]; top('SpicyEel', 'Cream', 10, (0.035, 0.02, 0.035), 3, 'ball', 0.41, 0.6); top('SpicyEel', 'Leaf', 5, (0.22, 0.08), 7, 'leaf', 0.44, 0.6)
plate('MarlinFeast', 1.7); steak_on('MarlinFeast_Roast', 0.09, 0.42, 0.95, (-0.5, 0)); steak_on('MarlinFeast_Toast', 0.1, 0.445, 0.83, (-0.5, 0)); [rbox('MarlinFeast_Char', (0.07, 0.03, 0.95), (x - 0.5, 0.45, 0), 0.01, (0, 25, 0)) for x in (-0.3, 0, 0.3)]
lobster('MarlinFeast', 'Red', 'Orange', 0.12, 0.6)
for n in ('MarlinFeast_Red', 'MarlinFeast_Orange', 'MarlinFeast_Black'):
    for vs, _ in PARTS[n]:
        for v in vs: v.x += 0.75
top('MarlinFeast', 'Potato', 4, (0.26, 0.22, 0.24), 2, 'box', 0.25, 0.3); lemon('MarlinFeast', 0.1, 1.15); leaf('MarlinFeast_Leaf', (-0.2, 0.18, -1.0), (0.4, 0.22, -1.2), 0.26)

# ==== 조리법 ====
rbox('RecipeBook_Leather', (1.5, 0.09, 2.0), (0, 0.05, 0), 0.03); rbox('RecipeBook_Cream', (1.4, 0.3, 1.9), (0.02, 0.24, 0), 0.02); rbox('RecipeBook_Leather', (1.5, 0.09, 2.0), (0, 0.43, 0), 0.03); rbox('RecipeBook_Leather', (0.12, 0.46, 2.0), (-0.72, 0.24, 0), 0.04)
rbox('RecipeBook_Cream', (0.95, 0.03, 1.1), (0.08, 0.48, 0.1), 0.01); cyl('RecipeBook_Dark', (0.08, 0.49, 0.12), (0.08, 0.52, 0.12), 0.28, 0.28, 24); [rbox('RecipeBook_Dark', (0.2, 0.025, 0.1), (0.08 + t * 0.36, 0.505, 0.12), 0.01) for t in (-1, 1)]
tube('RecipeBook_Dark', [(0.08 + dx, 0.51, -0.24 + 0.05 * sin(j)) for j, dx in enumerate((-0.3, -0.15, 0, 0.15, 0.3))], 0.022, 6); rbox('RecipeBook_Red', (0.14, 0.03, 0.55), (0.45, 0.4, 1.05), 0.01)
loft('RecipeBottle_Bottle', [zring(z, r, r, 2, cy=0.46, seg=24) for z, r in ((1.0, .3), (0.95, .4), (0.85, .45), (-0.35, .45), (-0.6, .36), (-0.75, .2), (-1.15, .18), (-1.16, .23), (-1.27, .23), (-1.28, .16))][::-1])
cyl('RecipeBottle_Cut', (0, 0.46, -1.22), (0, 0.46, -1.5), 0.15, 0.18, 14); cyl('RecipeBottle_Cream', (0, 0.46, -0.3), (0, 0.46, 0.7), 0.47, 0.47, 24); rbox('RecipeBottle_Red', (0.16, 0.06, 1.02), (0, 0.93, 0.2), 0.02)
[tube('RecipeBottle_Linen', [(cos(a) * 0.2, 0.46 + sin(a) * 0.2, z) for a in [2 * pi * i / 16 for i in range(16)]], 0.035, 6, closed=True) for z in (-0.85, -0.93, -1.01)]

# ==== 약초 ====
for i in range(5):
    a = i * 1.26; q = Vector((cos(a) * 0.34, 1.35 + 0.12 * (i % 2), sin(a) * 0.34)); tube('Yarrow_Green', [(cos(a) * 0.05, 0, sin(a) * 0.05), (cos(a) * 0.12, 0.8, sin(a) * 0.12), q], 0.045, 7)
    for j in range(3): b = a + j * 2.1; leaf('Yarrow_Leaf', (cos(a) * 0.08, 0.15 + j * 0.28, sin(a) * 0.08), (cos(b) * 0.62, 0.3 + j * 0.3, sin(b) * 0.62), 0.17, bow=0.1)
    for j in range(8): d = 0.0 if j == 0 else 0.19; b = j * 0.9; ball('Yarrow_White', (q.x + cos(b) * d, q.y + 0.05 - d * 0.15, q.z + sin(b) * d), (0.11, 0.07, 0.11), seg=9); ball('Yarrow_Yellow', (q.x + cos(b) * d, q.y + 0.12 - d * 0.15, q.z + sin(b) * d), (0.04, 0.03, 0.04), seg=6)
for i, (r, y) in enumerate(((0.85, 0.12), (0.76, 0.27), (0.86, 0.4), (0.74, 0.52))): tube('Vine_' + ('Green' if i % 2 else 'LeafDark'), [(cos(a) * r * (1 + 0.05 * sin(3 * a + i)), y + 0.05 * sin(2 * a + i), sin(a) * r * (1 + 0.05 * cos(2 * a))) for a in [2 * pi * j / 30 for j in range(30)]], 0.085, 8, closed=True)
tube('Vine_Green', [(0.8, 0.45, 0.2), (1.1, 0.4, 0.6), (1.05, 0.15, 1.05), (1.35, 0.1, 1.3)], lambda t: 0.08 - 0.05 * t, 8)
for i in range(9): a = i * 0.72; leaf('Vine_Leaf', (cos(a) * 0.82, 0.55, sin(a) * 0.82), (cos(a + 0.3) * (1.25 if i % 2 else 0.42), 0.68, sin(a + 0.3) * (1.25 if i % 2 else 0.42)), 0.32, bow=0.1)
blob('Resin_Resin', (0, 0.42, 0), (0.62, 0.42, 0.55), 0.14, 5, 20); blob('Resin_Resin', (0.45, 0.26, 0.35), (0.34, 0.26, 0.32), 0.12, 8, 16); blob('Resin_Resin', (-0.5, 0.2, 0.3), (0.24, 0.2, 0.24), 0.1, 2, 14)
rbox('Resin_Bark', (1.5, 0.14, 1.1), (0, 0.06, 0.05), 0.05, (0, 12, 0)); ball('Resin_Cream', (-0.2, 0.74, 0.18), (0.13, 0.05, 0.09), seg=10); ball('Resin_Cream', (0.36, 0.48, 0.45), (0.07, 0.03, 0.05), seg=8)
ginseng('Ginseng', 0.27, 1.1); tube('Ginseng_Green', [(0, 0.27, -0.55), (0.03, 0.36, -0.85), (0, 0.4, -1.1)], 0.05, 8)
for i in range(5): a = (i - 2) * 0.62; leaf('Ginseng_Leaf', (0, 0.4, -1.08), (sin(a) * 0.72, 0.34, -1.08 - cos(a) * 0.62), 0.27, bow=0.1)
for i in range(5): ball('Ginseng_Berry', (cos(i * 1.26) * 0.09, 0.52, -1.08 + sin(i * 1.26) * 0.09), 0.075, seg=9)

# 쑥: 은빛이 도는 연두색 갈래잎이 세 줄기에 달리고 끝에 작은 꽃눈
for i in range(3):
    a = i * 2.1 + 0.4; at = lambda t: Vector((cos(a) * (0.06 + 0.3 * t), 1.5 * t, sin(a) * (0.06 + 0.3 * t)))
    tube('Mugwort_Green', [at(t / 4) for t in range(5)], 0.045, 7)
    for j in range(5):
        p = at(0.12 + j * 0.16); b = a + j * 2.4; w = 0.62 - j * 0.07
        for turn, k in ((0, 1), (0.6, 0.72), (-0.6, 0.72)): leaf('Mugwort_MossLight', p, p + Vector((cos(b + turn) * w * k, 0.2, sin(b + turn) * w * k)), 0.17, bow=0.06)
    for j in range(5): q = at(1) + Vector((cos(j * 1.9) * 0.08, 0.02 + j * 0.055, sin(j * 1.9) * 0.08)); ball('Mugwort_Cream', q, (0.06, 0.07, 0.06), seg=8)
# 어성초: 낮게 퍼진 진한 하트 잎과 흰 꽃잎 네 장, 노란 꽃술
def heart(name, at, angle, r, tilt=0.12):
    pts = []
    for i in range(24): t = 2 * pi * i / 24; pts.append((13 * sin(t) ** 3 * 0.9 + 3 * 0.9 * sin(t) ** 3, 13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t)))
    f = Vector((cos(angle), 0, sin(angle))); s = Vector((-sin(angle), 0, cos(angle)))
    loft(name, [[Vector(at) + s * (x / 17 * r) + f * ((5 - y) / 17 * r) + Vector((0, h - tilt * (5 - y) / 17 + 0.06 * abs(x) / 17, 0)) for x, y in pts] for h in (0, 0.045)])
for i in range(6):
    a = i * 1.05 + 0.2; r = 0.5 if i % 2 else 0.4; y = 0.36 if i % 2 else 0.62
    p = Vector((cos(a) * 0.36, y, sin(a) * 0.36)); tube('Fishwort_Red', [(cos(a) * 0.04, 0, sin(a) * 0.04), (cos(a) * 0.12, y * 0.6, sin(a) * 0.12), p], 0.035, 7); heart('Fishwort_LeafDark', p, a, r)
for x, z, y in ((0.12, 0.2, 1.02), (-0.26, -0.12, 0.88)):
    tube('Fishwort_Green', [(0, 0, 0), (x * 0.5, y * 0.55, z * 0.5), (x, y, z)], 0.035, 7)
    for i in range(4): a = i * pi / 2 + 0.5; leaf('Fishwort_White', (x + cos(a) * 0.03, y, z + sin(a) * 0.03), (x + cos(a) * 0.3, y + 0.02, z + sin(a) * 0.3), 0.2, bow=0.05)
    loft('Fishwort_Yellow', [yring(y + h, r, r, 2, x, z, 12) for h, r in ((0, .07), (0.08, .085), (0.2, .065), (0.26, .03), (0.27, .008))])
# 접골초: 밑동의 길고 넓은 잎과, 휘어진 줄기 끝에 늘어진 보라색 종 모양 꽃
for i in range(6): a = i * 1.05; leaf('Comfrey_Leaf' if i % 2 else 'Comfrey_LeafDark', (cos(a) * 0.05, 0.05, sin(a) * 0.05), (cos(a) * 0.95, 0.28 + 0.12 * (i % 2), sin(a) * 0.95), 0.42, bow=0.3, th=0.05)
for a in (0.7, 0.7 + pi):
    d = Vector((cos(a), 0, sin(a))); up = Vector((0, 1, 0))
    tube('Comfrey_Green', [Vector((0, 0, 0)), d * 0.1 + up * 0.8, d * 0.26 + up * 1.3, d * 0.52 + up * 1.5, d * 0.78 + up * 1.42], 0.05, 8)
    for k, h, s in ((0.28, 1.28, 0.8), (0.46, 1.44, 1), (0.64, 1.46, 1), (0.8, 1.38, 0.85)):
        p = d * k; loft('Comfrey_Purple', [yring(h - y * s, r * s, r * s, 2, p.x, p.z, 14) for y, r in ((0, .02), (0.02, .06), (0.1, .08), (0.22, .1), (0.32, .135), (0.33, .11), (0.3, .02))][::-1])

# 괴혈초: 바닥에 둥글게 퍼진 도톰한 숟가락 모양 잎과, 가운데에 모여 핀 작은 흰 꽃
for i in range(11):
    ring = i % 2; a = i * 0.571; far = 0.8 - 0.26 * ring; y = 0.2 + 0.22 * ring; d = Vector((cos(a), 0, sin(a)))
    tube('ScurvyGrass_Leaf', [d * 0.05 + Vector((0, 0.03, 0)), d * far * 0.5 + Vector((0, y * 0.9, 0)), d * far * 0.8 + Vector((0, y, 0))], 0.04, 7)
    blob('ScurvyGrass_' + ('Leaf' if ring else 'LeafDark'), d * far + Vector((0, y, 0)), (0.24, 0.055, 0.24), 0.04, i, 14)
for i in range(5):
    a = i * 1.257 + 0.3; q = Vector((cos(a) * 0.24, 0.92 + 0.1 * (i % 2), sin(a) * 0.24)); tube('ScurvyGrass_Green', [(0, 0, 0), (q.x * 0.4, 0.5, q.z * 0.4), q], 0.035, 7)
    for j in range(4): b = j * pi / 2 + a; ball('ScurvyGrass_White', (q.x + cos(b) * 0.085, q.y + 0.03, q.z + sin(b) * 0.085), (0.075, 0.04, 0.075), seg=9)
    ball('ScurvyGrass_Yellow', (q.x, q.y + 0.06, q.z), (0.045, 0.035, 0.045), seg=8)
# 비타민캡슐: 바닥에 누운 주황색과 흰색 반반의 큰 알약 (양 끝이 둥긂)
def capsule(name, s): loft(name, [[(s * x, 0.36 + r * cos(t), r * sin(t)) for t in [2 * pi * k / 28 for k in range(28)]] for x, r in [(0, 0.36 if s > 0 else 0.34), (0.42, 0.36 if s > 0 else 0.34)] + [(0.42 + 0.35 * sin(pi / 2 * i / 8), (0.36 if s > 0 else 0.34) * max(0.05, cos(pi / 2 * i / 8))) for i in range(1, 9)]][::s])
capsule('VitaminCapsule_Orange', 1); capsule('VitaminCapsule_Cream', -1)

# ==== 허리에 차는 것 (그림과 바닥에만. 몸에는 보이지 않음) ====
rbox('WaistBag_Olive', (1.9, 1.15, 0.75), (0, 0.65, 0), 0.24); rbox('WaistBag_Green', (1.96, 0.5, 0.82), (0, 1.05, 0.03), 0.16); rbox('WaistBag_Olive', (1.25, 0.6, 0.3), (0, 0.48, 0.46), 0.1)
[(rbox('WaistBag_Leather', (0.15, 0.62, 0.07), (x, 0.95, 0.47), 0.02), rbox('WaistBag_Brass', (0.22, 0.17, 0.09), (x, 0.7, 0.5), 0.02)) for x in (-0.6, 0.6)]
for s in (-1, 1): tube('WaistBag_Leather', [(s * 0.92, 0.95, -0.1), (s * 1.25, 0.9, -0.3), (s * 1.3, 0.75, -0.75), (s * 0.7, 0.68, -1.05), (0, 0.66, -1.12)], 0.085, 8)
def side(name, pts, z0, z1): loft(name, [[(x, y, z) for x, y in pts] for z in (z0, z1)])
side('Holster_Leather', [(-0.62, 1.75), (0.5, 1.75), (0.55, 1.2), (0.3, 1.0), (0.22, 0.2), (0.12, 0.05), (-0.42, 0.05), (-0.55, 0.2)], -0.2, 0.2); side('Holster_Tan', [(-0.66, 1.5), (0.56, 1.5), (0.56, 1.28), (-0.65, 1.28)], -0.23, 0.23)
rbox('Holster_Leather', (0.6, 0.75, 0.12), (-0.1, 2.0, -0.17), 0.05); rbox('Holster_Dark', (0.42, 0.62, 0.24), (0.38, 1.95, 0.02), 0.1, (0, 0, -16)); rbox('Holster_Dark', (0.95, 0.3, 0.24), (-0.1, 1.76, 0.02), 0.06)
rbox('Holster_Tan', (0.2, 0.85, 0.08), (0.02, 1.85, 0.2), 0.03); ball('Holster_Brass', (0.02, 1.5, 0.27), (0.1, 0.1, 0.05), seg=12)

# ==== 가방과 장비 창의 그림에만 쓰는 모양. 앞이 +Z. 색 Main 은 옷 색, Blanket 은 침대 등급 색 (ItemIcon) ====
for x in (-1, 1): rbox('Window_Wood', (0.16, 2.0, 0.2), (x * 0.82, 1.0, 0), 0.03)
for y in (0.08, 1.0, 1.92): rbox('Window_Wood', (1.5, 0.16 if y != 1.0 else 0.09, 0.2), (0, y, 0), 0.03)
rbox('Window_Wood', (0.09, 1.8, 0.16), (0, 1.0, 0), 0.02); rbox('Window_Sky', (1.52, 1.76, 0.05), (0, 1.0, 0), 0.01)
rbox('Table_Wood', (2.6, 0.16, 1.5), (0, 1.3, 0), 0.05); rbox('Table_Bark', (2.3, 0.2, 1.2), (0, 1.14, 0), 0.02)
for x in (-1, 1): [rbox('Table_Bark', (0.18, 1.2, 0.18), (x * 1.1, 0.6, z * 0.58), 0.03) for z in (-1, 1)]
rbox('Chair_Wood', (1.1, 0.14, 1.05), (0, 0.95, 0), 0.05)
for x in (-1, 1): rbox('Chair_Bark', (0.14, 0.95, 0.14), (x * 0.45, 0.47, 0.42), 0.03); rbox('Chair_Bark', (0.14, 2.2, 0.14), (x * 0.45, 1.1, -0.45), 0.03)
for y in (1.4, 1.75, 2.08): rbox('Chair_Wood', (0.85, 0.2, 0.08), (0, y, -0.45), 0.03)
rbox('Bed_Wood', (1.9, 0.3, 3.2), (0, 0.4, 0), 0.05); rbox('Bed_Wood', (1.95, 1.4, 0.16), (0, 0.7, -1.62), 0.06); rbox('Bed_Wood', (1.95, 0.85, 0.16), (0, 0.42, 1.62), 0.06)
rbox('Bed_Cream', (1.75, 0.35, 3.05), (0, 0.68, 0), 0.12); rbox('Bed_White', (1.2, 0.26, 0.62), (0, 0.94, -1.15), 0.12); rbox('Bed_Blanket', (1.88, 0.42, 2.05), (0, 0.72, 0.52), 0.12); rbox('Bed_White', (1.9, 0.43, 0.24), (0, 0.725, -0.5), 0.1)
rbox('Cabinet_Wood', (1.9, 2.8, 1.0), (0, 1.45, 0), 0.05); rbox('Cabinet_Bark', (2.02, 0.14, 1.12), (0, 2.88, 0), 0.03); rbox('Cabinet_Bark', (1.95, 0.16, 1.05), (0, 0.08, 0), 0.03)
for x in (-1, 1): rbox('Cabinet_Tan', (0.82, 2.4, 0.08), (x * 0.45, 1.5, 0.51), 0.03); rbox('Cabinet_Metal', (0.07, 0.4, 0.08), (x * 0.12, 1.5, 0.58), 0.03)
rbox('Drawers_Wood', (2.1, 1.9, 1.0), (0, 1.0, 0), 0.05); rbox('Drawers_Bark', (2.25, 0.14, 1.12), (0, 1.98, 0), 0.03)
for y in (0.42, 1.0, 1.58): rbox('Drawers_Tan', (1.86, 0.48, 0.08), (0, y, 0.51), 0.03); [ball('Drawers_Metal', (x, y, 0.6), 0.075, seg=10) for x in (-0.5, 0.5)]
for x in (-1, 1): [rbox('DryingRack_Bark', (0.17, 2.6, 0.17), (x * 1.3, 1.3, z * 0.5), 0.04) for z in (-1, 1)]; [cyl('DryingRack_Wood', (x * 1.3, y, -0.5), (x * 1.3, y, 0.5), 0.06, 0.06, 10) for y in (0.45, 2.15)]
for z in (-0.5, 0, 0.5): cyl('DryingRack_Wood', (-1.5, 2.45, z), (1.5, 2.45, z), 0.08, 0.08, 12)
for i in range(4): x = (i - 1.5) * 0.55; tube('DryingRack_White', [(x, 2.45, 0.36), (x, 2.56, 0.5), (x, 2.4, 0.62), (x + 0.03, 1.8, 0.62), (x - 0.02, 1.25 - 0.2 * (i % 2), 0.62)], 0.06, 8)
rbox('Chest_Wood', (2.2, 0.95, 1.3), (0, 0.48, 0), 0.04)
def dome(name, x0, x1, r, y): loft(name, [[(x, y + max(0, sin(a)) * r * 0.75 - (0.02 if sin(a) < 0 else 0), cos(a) * r) for a in [2 * pi * k / 28 for k in range(28)]] for x in (x0, x1)])
dome('Chest_Wood', -1.1, 1.1, 0.65, 0.98)
for x in (-0.75, 0.75): dome('Chest_Metal', x - 0.1, x + 0.1, 0.68, 0.98); rbox('Chest_Metal', (0.2, 0.97, 1.36), (x, 0.49, 0), 0.02)
rbox('Chest_Metal', (2.24, 0.1, 1.34), (0, 0.95, 0), 0.02); rbox('Chest_Gold', (0.34, 0.4, 0.1), (0, 0.9, 0.7), 0.04)
for x in (-1, 1):
    tube('Sled_Metal', [(x * 0.6, 0.06, -1.7), (x * 0.6, 0.06, 0.9), (x * 0.6, 0.12, 1.4), (x * 0.6, 0.4, 1.75), (x * 0.6, 0.75, 1.72)], 0.065, 8); [rbox('Sled_Bark', (0.12, 0.45, 0.12), (x * 0.6, 0.28, z), 0.02) for z in (-1.3, -0.2, 0.9)]
for i in range(4): rbox('Sled_Wood', (0.32, 0.1, 3.0), (-0.54 + i * 0.36, 0.55, -0.2), 0.03)
rbox('Sled_Bark', (1.5, 0.1, 0.18), (0, 0.48, 0.9), 0.02); rbox('Sled_Bark', (1.5, 0.1, 0.18), (0, 0.48, -1.3), 0.02); tube('Sled_Linen', [(-0.6, 0.72, 1.7), (-0.4, 0.5, 2.2), (0, 0.45, 2.45), (0.4, 0.5, 2.2), (0.6, 0.72, 1.7)], 0.04, 7)
loft('FancyBait_Red', [zring(z, r * 0.8, r, 2, cy=0.4, seg=20) for z, r in ((-0.75, .06), (-0.6, .24), (-0.25, .33), (0.1, .26))]); loft('FancyBait_Gold', [zring(z, r * 0.8, r, 2, cy=0.4, seg=20) for z, r in ((0.08, .265), (0.4, .16), (0.62, .06))])
for s in (-1, 1): ball('FancyBait_White', (s * 0.2, 0.47, -0.45), 0.09, seg=10); ball('FancyBait_Black', (s * 0.27, 0.47, -0.46), 0.05, seg=8); leaf('FancyBait_Teal', (s * 0.04, 0.4, 0.5), (s * 0.4, 0.5, 1.25), 0.24); leaf('FancyBait_Yellow', (0, 0.4 + s * 0.05, 0.5), (s * 0.1, 0.5 + s * 0.2, 1.4), 0.2)
tube('FancyBait_Metal', [(0, 0.2, 0.0), (0, -0.05, 0.02), (0, -0.2, 0.14), (0, -0.2, 0.32), (0, -0.05, 0.42), (0, 0.06, 0.4)], lambda t: 0.035 * (1 - 0.7 * max(0, t - 0.8) / 0.2), 7); tube('FancyBait_Metal', [(sin(a) * 0.0, 0.4 + cos(a) * 0.1, -0.82 + sin(a) * 0.1) for a in [2 * pi * i / 12 for i in range(12)]], 0.025, 6, closed=True)
# 장갑, 양말, 신발은 몸에는 칠로 입히므로 그림에 쓸 모양이 따로 필요함
for s in (-1, 1):
    x = s * 0.72; rbox('Gloves_Main', (0.92, 0.95, 0.42), (x, 1.0, 0), 0.18)
    for i, h in enumerate((0.62, 0.74, 0.7, 0.54)): rbox('Gloves_Main', (0.22, h, 0.3), (x - s * (0.34 - i * 0.227), 1.42 + h / 2 - 0.1, 0), 0.1)
    rbox('Gloves_Main', (0.26, 0.66, 0.32), (x - s * 0.55, 1.18, 0.02), 0.11, (0, 0, s * 38)); rbox('Gloves_Cream', (0.98, 0.34, 0.5), (x, 0.46, 0), 0.13)
    x = s * 0.5 + 0.05
    loft('Socks_Main', [[(x + u * 0.3 * k, y + v * 0.3 * k * cos(t) , z + v * 0.3 * k * sin(t)) for u, v in (se(2 * pi * j / 18, 1, 1, 2.4) for j in range(18))] for y, z, t, k in ((1.75, -0.35, pi / 2, 1.0), (0.95, -0.35, pi / 2, 0.98), (0.55, -0.3, pi / 2.4, 1.08), (0.36, -0.05, pi / 5, 1.08), (0.3, 0.3, 0, 1.0), (0.29, 0.62, 0, 0.94), (0.28, 0.78, 0, 0.6))])
    lathe('Socks_Cream', [(1.5, 0.31), (1.52, 0.345), (1.9, 0.345), (1.93, 0.3)], (x, 0, -0.35), 20)
    x = s * 0.55; loft('Shoes_Main', [yring(y, 0.4 * a, b, 3, x, z, 22) for y, a, b, z in ((0.14, 1, .82, .18), (0.42, 1, .82, .18), (0.6, .95, .66, .02), (0.78, .86, .46, -.2), (1.0, .82, .42, -.26), (1.45, .86, .44, -.27))])
    loft('Shoes_Dark', [yring(y, 0.45 * k, 0.88 * k, 3, x, 0.18, 24) for y, k in ((0, .97), (0.04, 1), (0.16, 1), (0.18, .96))]); loft('Shoes_Cream', [yring(y, 0.4 * k, 0.49 * k, 3, x, -0.27, 22) for y, k in ((1.38, .94), (1.42, 1), (1.6, 1), (1.64, .92))])
    for i in range(4): tube('Shoes_Cream', [(x - 0.2, 0.68 + i * 0.17, 0.44 - i * 0.12), (x, 0.72 + i * 0.17, 0.5 - i * 0.12), (x + 0.2, 0.68 + i * 0.17, 0.44 - i * 0.12)], 0.03, 6)
rbox('Backpack_Olive', (1.6, 1.9, 0.85), (0, 1.0, 0), 0.25); rbox('Backpack_Olive', (1.7, 0.55, 1.0), (0, 1.75, 0.03), 0.2); rbox('Backpack_Green', (1.1, 0.75, 0.35), (0, 0.6, 0.5), 0.12); cyl('Backpack_Linen', (-0.85, 2.18, 0), (0.85, 2.18, 0), 0.26, 0.26, 18)
for x in (-0.45, 0.45): rbox('Backpack_Leather', (0.14, 0.95, 0.06), (x, 1.5, 0.56), 0.02); rbox('Backpack_Metal', (0.2, 0.16, 0.08), (x, 1.12, 0.57), 0.02); tube('Backpack_Leather', [(x, 2.18 + cos(a) * 0.28, sin(a) * 0.28) for a in [2 * pi * i / 18 for i in range(18)]], 0.05, 6, closed=True)
loft('PouchBelt_Leather', [[(cos(a) * r, y, sin(a) * r * 0.75) for y, r in ((0.3, 1.1), (0.62, 1.1), (0.62, 1.02), (0.3, 1.02))] for a in [2 * pi * i / 40 for i in range(40)]], closed=True)
rbox('PouchBelt_Metal', (0.42, 0.46, 0.1), (-0.15, 0.46, 0.84), 0.04); rbox('PouchBelt_Dark', (0.24, 0.26, 0.11), (-0.15, 0.46, 0.85), 0.03); rbox('PouchBelt_Leather', (0.62, 0.66, 0.36), (0.68, 0.35, 0.72), 0.1, (0, 35, 0)); rbox('PouchBelt_Tan', (0.66, 0.3, 0.4), (0.69, 0.56, 0.73), 0.08, (0, 35, 0))
