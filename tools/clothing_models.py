# 옷의 모양. make_gear_models.py 가 불러와 실행함 (그쪽의 loft, tube, shell 같은 도구를 그대로 씀)
#   이름은 "모양_부위_색". 옷마다 어떤 모양을 어떤 색으로 입힐지는 clothing_designs.py 에 있고, 거기서 쓰지 않는 모양은 내보내지 않음
#   이름이 Side 로 시작하는 것은 바깥쪽(+X)에만 있어서, 왼팔과 왼다리에서는 게임이 반대로 돌려 붙임

# ==== 모자 (머리 1.2 x 1.2 x 1.2) ====
def dome(name, r=0.66, low=0.06, top=0.8, sag=0.0, wrinkle=0.0, ribs=0):
    rings = []
    for i in range(15):
        a = i / 14 * pi / 2 * 0.97; ring = []
        for x, y, z in yring(0, r, r, 2.8, seg=48):
            g = cos(a) ** 0.75 if a else 1
            t = math.atan2(z, x); g *= 1 + (0.012 * cos(t * ribs) if ribs else 0)
            y = low - 0.3 * (z / r) * (1 - sin(a)) ** 2.1 + (top - low) * sin(a) + sag * noise.noise(Vector((x * 2, a * 2, z * 2)))
            ring.append((x * g, y, z * g))
        rings.append(ring)
    loft(name, rings, wrinkle=wrinkle)

def around(t, r, y=0.0):  # 머리나 목의 둘레에서 방향 t(도, 0 은 앞, 양수는 +X)의 자리와 그쪽을 보는 회전
    a = math.radians(t); return (r * sin(a), y, -r * cos(a)), (0, -t, 0)
def strip(name, pts, w, thick=0.05):  # 앞뒤로 길게 놓인 띠. pts: (y, z) 목록, 폭은 X 방향
    rings = []
    for i, (y, z) in enumerate(pts):
        a, b = pts[max(0, i - 1)], pts[min(len(pts) - 1, i + 1)]; d = Vector((0, b[0] - a[0], b[1] - a[1])).normalized(); n = Vector((0, -d.z, d.y)) * thick; c = Vector((0, y, z)); s = Vector((w / 2, 0, 0))
        rings.append([c - s, c - s * 0.85 + n, c + s * 0.85 + n, c + s])
    loft(name, rings)
def crown(r, low, top, a0=12, a1=168, count=22):  # 모자 위를 앞에서 뒤로 넘어가는 길
    return [(low + (top - low) * sin(a), -r * math.copysign(abs(cos(a)) ** 0.75, cos(a))) for a in (math.radians(a0 + (a1 - a0) * i / count) for i in range(count + 1))]

dome('Beanie_Head_Main', 0.67, 0.14, 0.86, wrinkle=0.03, ribs=24)
rings = []
for k in range(13):  # 접힌 단
    a = 2 * pi * k / 13
    rings.append([(x * (1 + 0.012 * cos(24 * math.atan2(z, x))), y + 0.14 * sin(a), z * (1 + 0.012 * cos(24 * math.atan2(z, x)))) for x, y, z in yring(0.19, 0.69 + 0.05 * cos(a), 0.69 + 0.05 * cos(a), 2.8, seg=96, tilt=-0.44)])
loft('Beanie_Head_Dark', rings, closed=True)
ball('Beanie_Head_Fur', (0, 0.95, 0.02), 0.19, 0.16, 20)

# 굵은 실로 짠 비니
rings = []
for i in range(27):
    a = i / 26 * pi / 2 * 0.97; ring = []
    for k, (x, y, z) in enumerate(yring(0, 0.67, 0.67, 2.8, seg=96)):
        u = 16 * k / 96; g = (cos(a) ** 0.75 if a else 1) * (1 + 0.022 * abs(sin(pi * u)) + 0.014 * sin(a * 26 + (u % 1 - 0.5) * 5) * cos(a))
        ring.append((x * g, 0.14 - 0.3 * (z / 0.67) * (1 - sin(a)) ** 4 + 0.72 * sin(a), z * g))
    rings.append(ring)
loft('KnitBeanie_Head_Main', rings)
for t, y in ((14, 0.44), (22, 0.43), (30, 0.41)): x, z = se(math.radians(t) - pi / 2, 0.735, 0.735, 2.8); rbox('Stitch_Head_Main', (0.04, 0.19, 0.06), (x, y, z), 0.012, (0, -t * 0.6, 0))  # 해진 곳을 꿰맨 실
rbox('HatPatch_Head_Main', (0.24, 0.17, 0.05), (-0.27, 0.42, -0.725), 0.02, (0, 8, 8))

dome('Cap_Head_Main', 0.69, 0.14, 0.8, wrinkle=0.012)
rings = []
for i in range(17):  # 챙. 뿌리는 모자 안에서 시작하고 양옆은 띠의 기울기를 따라 내려감
    t = sin(pi / 2 * i / 16); z = -0.44 - 0.6 * t; w = 0.6 * (1 - t ** 4) ** 0.5 + 0.02
    rings.append([(x, y - 0.3 * x * x - 0.14 * t * t, z0) for x, y, z0 in zring(z, w, 0.035, 4, cy=0.45, seg=24)])
loft('Cap_Head_Dark', rings)
tube('Cap_Head_Band', oval(0.695, 0.695, 0.15, 2.8, tilt=-0.435), 0.05, 8, True)
ball('Cap_Head_Dark', (0, 0.81, 0), (0.06, 0.035, 0.06))

dome('Ushanka_Head_Main', 0.695, 0.2, 0.9, wrinkle=0.02)
F = 'Ushanka_Head_Fur'
def flap(cx, cy, cz, w, h, d, yaw, lean=0):
    rings = []
    for i in range(9):
        t = -1 + 2 * i / 8; k = (1 - abs(t) ** 3.2) ** 0.4 if abs(t) < 1 else 0.05
        ring = []
        for x, y, z in yring(t * h / 2, w / 2 * (0.35 + 0.65 * k), d / 2 * k, 2.6, seg=26):
            g = 1 + random.uniform(-0.05, 0.05); v = Vector((x * g, y + random.uniform(-0.012, 0.012), z * g))
            ring.append(Matrix.Translation((cx, cy, cz)) @ Matrix.Rotation(math.radians(yaw), 4, 'Y') @ Matrix.Rotation(math.radians(lean), 4, 'X') @ v)
        rings.append(ring)
    loft(F, rings)
flap(0, 0.45, -0.64, 1.16, 0.42, 0.3, 0, 20)
flap(-0.68, 0.04, 0.0, 0.86, 0.9, 0.24, 90); flap(0.68, 0.04, 0.0, 0.86, 0.9, 0.24, 90)
flap(0, 0.04, 0.68, 1.2, 0.8, 0.24, 0)

rings = []  # 윗면이 평평한 작업모
for r, y, k in ((0.69, 0.14, 1), (0.695, 0.3, 0.85), (0.7, 0.48, 0.5), (0.7, 0.64, 0.15), (0.69, 0.74, 0), (0.655, 0.78, 0), (0.5, 0.8, 0), (0.2, 0.81, 0)):
    rings.append([(x, y - 0.435 * z * k, z) for x, _, z in yring(0, r, r, 2.8, seg=48)])
loft('Army_Head_Main', rings, wrinkle=0.015)
# 귀를 덮는 매끈한 모자
def ears(v, t): return v > (0.42 if abs(t) < 0.92 else -0.62 if abs(t) < 2.0 else -0.36)
shell('Earcap_Head_Main', 0.672, 0.72, 0.672, ears, (0, 0.03, 0), n=2.8, thick=0.045, us=48, vs=30, wrinkle=0.012, squash=3, even=True)
strip('CrownStrip_Head_Main', crown(0.71, 0.16, 0.775), 0.2, 0.05)
strip('Seam_Head_Main', crown(0.69, 0.16, 0.76), 0.05, 0.05)
tube('Brow_Head_Main', [(0.72 * sin(a), 0.36 + 0.03 * cos(a), -0.72 * cos(a)) for a in (math.radians(-46 + 92 * i / 16) for i in range(17))], 0.05, 8)
for x in (-1, 1): cyl('EarPad_Head_Main', (x * 0.68, -0.08, 0.02), (x * 0.84, -0.08, 0.02), 0.27, 0.24, 24); cyl('EarPad_Head_Dark', (x * 0.8, -0.08, 0.02), (x * 0.865, -0.08, 0.02), 0.15, 0.14, 20)
def side(v, t): return 0.5 < abs(t) < 1.35 and 0.38 < v < 0.86
shell('CapPanel_Head_Main', 0.69, 0.74, 0.69, side, (0, 0.03, 0), n=2.8, thick=0.05, us=48, vs=30, squash=3, even=True)
# 강철판을 덧댄 모자
shell('HatPlate_Head_Main', 0.71, 0.74, 0.71, lambda v, t: abs(t) < 0.8 and 0.42 < v < 0.84, (0, 0.0, 0), n=2.8, thick=0.06, us=48, vs=30, squash=3, even=True)
for x in (-1, 1): rbox('HatPlate_Head_Main', (0.1, 0.46, 0.44), (x * 0.74, 0.0, 0.02), 0.05)
for x in (-1, 1):
    for y, z in ((0.16, -0.14), (0.16, 0.18), (-0.16, -0.14), (-0.16, 0.18)): ball('HatRivet_Head_Main', (x * 0.795, y, z), 0.03, seg=8)
    ball('HatRivet_Head_Main', around(x * 34, 0.79, 0.4)[0], 0.032, seg=8)
# 가죽 방한모의 매끈한 덮개, 털모자 귀덮개의 겉감과 끈
def smooth_flap(name, cx, cy, cz, w, h, d, yaw, lean=0):
    rbox(name, (w, h, d), (cx, cy, cz), 0.07, (lean, yaw, 0))
smooth_flap('LeatherFlap_Head_Main', 0, 0.44, -0.71, 1.0, 0.36, 0.13, 0, 12)
for x in (-1, 1): smooth_flap('LeatherFlap_Head_Main', x * 0.7, -0.02, 0.0, 0.12, 0.78, 0.74, 0)
smooth_flap('LeatherFlap_Head_Main', 0, 0.02, 0.69, 1.1, 0.66, 0.12, 0)
for x in (-1, 1): smooth_flap('FlapShell_Head_Main', x * 0.79, 0.09, 0.0, 0.08, 0.6, 0.56, 0)
smooth_flap('FlapShell_Head_Main', 0, 0.1, 0.79, 0.86, 0.52, 0.08, 0)
for x in (-1, 1): rbox('EarStrap_Head_Main', (0.04, 0.26, 0.11), (x * 0.72, -0.5, -0.04), 0.015); rbox('EarStrap_Head_Buckle', (0.06, 0.11, 0.15), (x * 0.72, -0.6, -0.04), 0.02)
cyl('HatBadge_Head_Main', (0, 0.48, -0.78), (0, 0.49, -0.87), 0.12, 0.11, 20)
for x in (-1, 1):
    rbox('HatBadge_Head_Main', (0.18, 0.09, 0.05), (x * 0.17, 0.49, -0.8), 0.02, (0, 0, x * 10))
    for z in (-0.12, 0.14): ball('HatBadge_Head_Main', (x * 0.84, 0.24, z), 0.045, seg=10)
# 탐사용 안전모와 등
rings = []
for i in range(17):
    a = i / 16 * pi / 2 * 0.98; g = max(0.02, cos(a)) ** 0.72; rings.append([(x * g, 0.24 + 0.68 * sin(a) - 0.12 * z * (1 - sin(a)) ** 2, z * g) for x, _, z in yring(0, 0.76, 0.78, 2.5, seg=48)])
loft('Helmet_Head_Main', rings)
rings = []
for hx, hz, y in ((0.74, 0.76, 0.2), (0.86, 0.9, 0.2), (0.87, 0.91, 0.235), (0.86, 0.9, 0.27), (0.75, 0.77, 0.32)): rings.append([(x, y - 0.12 * z, z - (0.12 if z < 0 else 0) * (abs(z) / hz)) for x, _, z in yring(0, hx, hz, 2.5, seg=48)])
loft('HelmetTrim_Head_Main', rings)
strip('HelmetTrim_Head_Main', [(0.24 + 0.71 * sin(a), -0.79 * math.copysign(abs(cos(a)) ** 0.72, cos(a))) for a in (math.radians(20 + 140 * i / 20) for i in range(21))], 0.3, 0.045)
cyl('Lamp_Head_Main', (0, 0.52, -0.68), (0, 0.52, -0.94), 0.2, 0.22, 24); cyl('Lamp_Head_Glow', (0, 0.52, -0.9), (0, 0.52, -0.97), 0.165, 0.15, 24)
for x in (-1, 1): rbox('HelmetMark_Head_Main', (0.16, 0.07, 0.06), around(x * 40, 0.76, 0.52)[0], 0.02, (0, -x * 40, 0))

# 후드: 얼굴 테두리에서 시작해 뒤통수까지 이어지는 한 덩어리라 테두리와 벌어지지 않음. bend 는 옆이 뒤로 휘는 정도
def hood_ring(rx, ry, z, bend, cy=0.0, n=2.5, count=48):
    return [(x, y + cy, z + bend * (x / rx) ** 2) for x, y in (se(2 * pi * k / count, rx, ry, n) for k in range(count))]
HOOD = [(0.64, 0.67, -0.15, 0.1), (0.61, 0.67, -0.5, 0.2), (0.6, 0.67, -0.63, 0.23), (0.63, 0.7, -0.67, 0.23), (0.67, 0.74, -0.63, 0.23), (0.71, 0.775, -0.46, 0.2), (0.74, 0.8, -0.22, 0.13), (0.755, 0.81, 0.05, 0.05),
    (0.75, 0.805, 0.3, 0.0), (0.71, 0.765, 0.52, -0.03), (0.62, 0.68, 0.69, -0.05), (0.48, 0.54, 0.8, -0.05), (0.3, 0.35, 0.86, -0.03), (0.1, 0.12, 0.885, 0)]
loft('Hood_Head_Main', [hood_ring(*h) for h in HOOD], wrinkle=0.02)
tube('Hood_Head_Dark', hood_ring(0.635, 0.705, -0.66, 0.23), 0.075, 12, True)
tube('Hood_Head_Fur', [(x, max(y, -0.55), z) for x, y, z in hood_ring(0.64, 0.71, -0.67, 0.23)], 0.14, 12, True, 0.2)

for x in (-1, 1): tube('HoodCord_Head_Main', [(x * 0.2, -0.68, -0.72), (x * 0.21, -0.82, -0.8), (x * 0.2, -1.02, -0.83)], 0.028, 8); cyl('HoodCord_Head_Main', (x * 0.2, -1.0, -0.83), (x * 0.2, -1.1, -0.83), 0.045, 0.04, 10)
loft('HoodCape_UpperTorso_Main', [yring(y, hx, hz, 2.6, cz=0.02, seg=44) for hx, hz, y in ((0.7, 0.66, 1.06), (0.8, 0.74, 0.98), (0.95, 0.8, 0.9), (1.06, 0.84, 0.8), (1.05, 0.83, 0.77), (0.8, 0.7, 0.78))], wrinkle=0.03)
for z0, k in ((-0.32, 1.0), (0.3, 0.985)): tube('HoodStrap_Head_Main', hood_ring(0.755 * k, 0.812 * k, z0, 0.08, count=40), 0.05, 6, True, 0, 1)
strip('HoodStrap_Head_Main', [(0.8 + 0.02 * sin(pi * i / 10) - 0.55 * max(0, i / 10 - 0.65) ** 1.3, -0.5 + 1.2 * i / 10) for i in range(11)], 0.14, 0.04)
rbox('HoodStrap_Head_Main', (0.1, 0.34, 0.26), (0.82, 0.05, -0.26), 0.04); rbox('HoodLight_Head_Main', (0.05, 0.12, 0.13), (0.87, 0.1, -0.26), 0.02)

# ==== 얼굴 ====
EYE = 0.19  # 고글 가운데의 높이. 눈을 위아래로 다 덮음
rings = []
for i in range(11):
    t = -1 + 0.2 * i; k = (1 - abs(t) ** 5) ** 0.3 if abs(t) < 1 else 0.6; x = t * 0.52; z = -0.62 + 0.2 * abs(t) ** 2.4
    rings.append([(x, EYE + 0.24 * k * cos(q), z + 0.1 * sin(q)) for q in (2 * pi * j / 14 for j in range(14))])
loft('Goggles_Head_Main', rings)
tube('GoggleStrap_Head_Main', oval(0.64, 0.64, EYE - 0.17, tilt=-0.265), 0.05, 8, True)  # 끈은 뒤로 갈수록 낮아져 모자의 단 아래로 들어감
rings = []
for i in range(11):
    t = -1 + 0.2 * i; k = (1 - abs(t) ** 5) ** 0.3 if abs(t) < 1 else 0.6; x = t * 0.43; z = -0.675 + 0.14 * abs(t) ** 2.4
    rings.append([(x, EYE + 0.165 * k * cos(q), z + 0.09 * sin(q)) for q in (2 * pi * j / 14 for j in range(14))])
loft('Goggles_Head_Lens', rings)

shell('Mask_Head_Main', 0.638, 0.645, 0.638, lambda v, t: abs(t) < 1.45 and -0.93 < v < -0.08 + 0.1 * cos(t), (0, 0, 0), n=3.1, thick=0.045, wrinkle=0.008, squash=4, even=True, vs=30, us=48)
def tuck(y): return 1 - 0.09 * min(1, max(0, (-0.2 - y) / 0.4))  # 마스크의 아래쪽은 턱에 붙어서, 목도리를 하면 그 안으로 들어감
PARTS['Mask_Head_Main'] = [([Vector((v.x * tuck(v.y), v.y, v.z * tuck(v.y))) for v in vs], fs) for vs, fs in PARTS['Mask_Head_Main']]
for y in (-0.16, -0.3): tube('MaskLine_Head_Main', [p for p in oval(0.664, 0.664, y, 3.1, count=48) if p[2] < -0.2][::1], 0.016, 6)
tube('MaskStrap_Head_Main', oval(0.63, 0.63, -0.12, 3, tilt=-0.1), 0.024, 6, True)
shell('Balaclava_Head_Main', 0.635, 0.645, 0.635, lambda v, t: v > -0.95 and not (abs(t) < 0.85 and -0.16 < v < 0.5), (0, 0, 0), n=3, thick=0.028, wrinkle=0.008, squash=4, even=True, vs=30, us=48)
# 모자와 함께 쓰는 것: 모자 단의 기울기까지만 있어서 모자를 뚫고 나오지 않음
shell('BalaclavaLow_Head_Main', 0.635, 0.645, 0.635, lambda v, t: -0.95 < v < (0.2 + 0.28 * cos(t)) / 0.645 and not (abs(t) < 0.85 and -0.16 < v < 0.5), (0, 0, 0), n=3, thick=0.028, wrinkle=0.008, squash=4, even=True, vs=30, us=48)
for x in (-1, 1): p, q = around(x * 62, 0.7, 0.1); rbox('GoggleClip_Head_Main', (0.13, 0.2, 0.07), p, 0.025, q)
def on_mask(t, y, r=0.67): x, z = se(t - pi / 2, r, r, 3.1); return (x, y, z)
tube('MaskTrim_Head_Main', [on_mask(-1.42 + 2.84 * i / 30, 0.64 * (-0.08 + 0.1 * cos(-1.42 + 2.84 * i / 30))) for i in range(31)], 0.03, 8)
tube('MaskStitch_Head_Main', [on_mask(0, y, 0.68 * tuck(y)) for y in (-0.02 - 0.5 * i / 8 for i in range(9))], 0.018, 6)
for x in (-1, 1):
    for y in (-0.08, -0.36): ball('MaskStud_Head_Main', on_mask(x * 1.28, y, 0.685 * tuck(y)), 0.04, seg=10)
    for i in range(3):
        for j in range(2): ball('MaskVent_Head_Main', on_mask(x * (0.35 + 0.16 * i), -0.1 - 0.09 * j, 0.68), 0.027, seg=8)
    cyl('Cans_Head_Main', on_mask(x * 0.62, -0.34, 0.6), on_mask(x * 0.68, -0.38, 0.9), 0.17, 0.16, 22); cyl('Cans_Head_Dark', on_mask(x * 0.68, -0.38, 0.88), on_mask(x * 0.68, -0.38, 0.93), 0.12, 0.11, 18)
    cyl('Breather_Head_Main', on_mask(x * 0.7, -0.32, 0.64), on_mask(x * 0.7, -0.33, 0.76), 0.12, 0.11, 20); cyl('Breather_Head_Dark', on_mask(x * 0.7, -0.33, 0.74), on_mask(x * 0.7, -0.33, 0.78), 0.075, 0.07, 14)
rbox('Nose_Head_Main', (0.36, 0.36, 0.16), (0, -0.2, -0.67), 0.07)
def eye_path(tw, y0, y1, r):  # 바라클라바의 눈구멍 둘레
    out = []
    for i in range(48):
        c, s = se(2 * pi * i / 48, tw, (y1 - y0) / 2, 4); out.append(on_mask(c, (y0 + y1) / 2 + s, r))
    return out
tube('EyeTrim_Head_Main', eye_path(0.86, -0.12, 0.33, 0.665), 0.045, 8, True)
tube('EyeFur_Head_Main', eye_path(0.9, -0.14, 0.36, 0.67), 0.1, 10, True, 0.2)
tube('EyeTrim_Head_Mouth', [on_mask(0.2 * cos(q), -0.35 + 0.085 * sin(q), 0.665) for q in (2 * pi * i / 20 for i in range(20))], 0.03, 8, True)
rbox('Mouth_Head_Main', (0.24, 0.13, 0.03), (0, -0.35, -0.66), 0.014)
# 강철 안면 보호대
steel = dict(n=3.1, thick=0.035, us=56, vs=34, squash=4, even=True)
shell('FacePlate_Head_Main', 0.638, 0.65, 0.638, lambda v, t: abs(t) < 1.3 and -0.9 < v < (-0.14 if abs(t) < 0.88 else 0.42), **steel)
shell('FacePlate_Head_Main', 0.638, 0.65, 0.638, lambda v, t: abs(t) < 0.95 and 0.42 < v < 0.66, **steel)
loft('Snout_Head_Main', [zring(z, hx, hy, 3.2, cy=cy, seg=20) for z, hx, hy, cy in ((-0.62, 0.3, 0.26, -0.32), (-0.72, 0.27, 0.23, -0.32), (-0.79, 0.2, 0.17, -0.33), (-0.82, 0.12, 0.12, -0.34))][::-1])
for x in (-1, 1):
    for y in (-0.26, -0.34, -0.42): rbox('Snout_Head_Dark', (0.13, 0.035, 0.05), (x * 0.13, y, -0.775), 0.01, (0, -x * 24, 0))
    for t, y in ((1.12, -0.3), (1.12, 0.12), (0.62, -0.46)): ball('FaceRivet_Head_Main', on_mask(x * t, y, 0.68), 0.032, seg=8)
shell('Visor_Head_Main', 0.632, 0.64, 0.632, lambda v, t: abs(t) < 0.92 and -0.18 < v < 0.46, **steel)

# 모자와 후드 아래로 보이는 머리카락. 아바타의 머리카락은 모자를 뚫고 나와서 숨기므로 대신 그림
# 끝은 뾰족한 가닥으로 갈라짐. low 면 모자 단의 기울기까지만 (모자를 뚫고 나오지 않게)
HAIRLINE = [(0, 0.36), (0.55, 0.32), (0.85, 0.12), (1.1, -0.14), (1.5, -0.2), (2.2, -0.36), (pi, -0.42)]  # 앞(0)에서 뒤(pi)까지 끝의 높이
def hair(name, low):
    SEG, ROWS, LOCKS = 144, 14, 24
    def bottom(t):
        a = abs(t)
        for (a0, y0), (a1, y1) in zip(HAIRLINE, HAIRLINE[1:]):
            if a <= a1 + 1e-6: g = (a - a0) / (a1 - a0); return y0 + (y1 - y0) * g * g * (3 - 2 * g)
    def ring(d, thick):  # d: 0 은 위, 1 은 가닥의 끝
        out = []
        for i in range(SEG):
            t = -pi + 2 * pi * i / SEG; lock = (i * LOCKS / SEG + 0.35 * d) % 1; ridge = sin(pi * lock)
            top = 0.22 + 0.28 * cos(t) if low else 0.64
            y = top + (bottom(t) - 0.09 * ridge + 0.03 * sin(5 * t) - top) * d
            k = max(0, 1 - abs(y / 0.65) ** 4) ** 0.25; r = 0.628 + thick * (1 + 0.5 * ridge * d) * (1 - 0.75 * max(0, d - 0.75) * 4 * 0.8)
            x, z = se(t - pi / 2, r, r, 3); out.append((x * k, y, z * k))
        return out
    outer = [ring(j / ROWS, 0.022) for j in range(ROWS + 1)]; inner = [ring(j / ROWS, 0) for j in range(ROWS, -1, -1)]
    loft(name, outer + inner, closed=low)
hair('Hair_Head_Main', False); hair('HairLow_Head_Main', True)

# ==== 목 (윗몸통 2 x 1.6 x 1, 목은 y = 0.8) ====
def wrap(name, turns):
    for hx, hz, y, r, tilt in turns: tube(name, oval(hx, hz, y, 2.2, 40, 0, tilt), lambda t, r=r: r, 14, True, 0.0, 1.0)
wrap('Scarf_UpperTorso_Main', [(0.66, 0.62, 0.86, 0.17, 0.08), (0.62, 0.61, 1.02, 0.14, -0.1)])
ball('Scarf_UpperTorso_Main', (0.22, 0.76, -0.77), (0.17, 0.15, 0.13))
def tail(name, x0, x1, y0, y1, w):
    rings = []
    for i in range(12):
        t = i / 11; y = y0 + (y1 - y0) * t
        rings.append(yring(y, w * (0.8 + 0.25 * t), 0.055, 3.5, x0 + (x1 - x0) * t, -0.8 - 0.03 * sin(t * 7), 18))
    loft(name, rings[::-1])
tail('Scarf_UpperTorso_Main', 0.26, 0.34, 0.72, -0.12, 0.15); tail('Scarf_UpperTorso_Main', 0.14, 0.04, 0.72, 0.12, 0.14)
for x0, y0 in ((0.34, -0.14), (0.04, 0.1)):
    rbox('ScarfBand_UpperTorso_Main', (0.33, 0.07, 0.135), (x0, y0 + 0.12, -0.8), 0.02)
    for k in range(5): cyl('ScarfFringe_UpperTorso_Main', (x0 - 0.13 + 0.065 * k, y0, -0.8), (x0 - 0.13 + 0.065 * k, y0 - 0.13, -0.81), 0.026, 0.018, 6)
rings = []
for i in range(25):
    t = i / 24; rings.append(yring(0.72 + 0.44 * t, 0.72 - 0.05 * t + 0.022 * abs(sin(t * pi * 5)), 0.69 - 0.03 * t + 0.022 * abs(sin(t * pi * 5)), 3, seg=36))
loft('Gaiter_UpperTorso_Main', rings, wrinkle=0.012)

for hx, hz, y in ((0.68, 0.67, 1.15),):  # 윗단. 아랫단은 외투에 파묻혀 조각나 보이므로 없음
    tube('GaiterRim_UpperTorso_Main', oval(hx, hz, y, 3, 40), 0.05, 10, True); tube('GaiterFur_UpperTorso_Main', oval(hx + 0.01, hz + 0.01, y, 3, 40), 0.095, 10, True, 0.18)
# 굵게 짠 목도리와 털 달린 끝
def lumps(turns): return lambda t: 0.155 * (1 + 0.13 * abs(sin(turns * pi * t)) - 0.06)
tube('KnitScarf_UpperTorso_Main', oval(0.67, 0.63, 0.86, 2.2, 110, 0, 0.08), lumps(26), 12, True); tube('KnitScarf_UpperTorso_Main', oval(0.61, 0.58, 1.02, 2.2, 100, 0, -0.1), lumps(24), 12, True)
for x0, x1, y1 in ((0.3, 0.38, -0.2), (0.1, 0.0, 0.05)):
    rings = []
    for i in range(41):
        t = i / 40; g = 0.94 + 0.12 * abs(sin(t * pi * 7)); rings.append(yring(0.9 + (y1 - 0.9) * t, 0.17 * g, 0.08 * g, 3, x0 + (x1 - x0) * t, -0.8, 18))
    loft('KnitScarf_UpperTorso_Main', rings[::-1])
for x0, y0 in ((0.34, -0.14), (0.04, 0.1)): ball('ScarfFur_UpperTorso_Main', (x0, y0 - 0.02, -0.81), (0.21, 0.13, 0.13), 0.14, 16)
# 목에 두른 삼각 천
rings = []
for i in range(15):
    t = i / 14; w = 0.62 * (1 - t) ** 0.75 + 0.02; y = 0.98 - 0.98 * t; ring = []
    for s in (1, -1):
        for j in range(13):
            u = (-1 + 2 * j / 12) * s; x = w * u; ring.append((x, y, -0.75 - 0.1 * t - 0.03 * s + 0.42 * (x / 0.8) ** 2 + 0.02 * sin(6 * u + 5 * t)))
    rings.append(ring)
loft('GaiterBib_UpperTorso_Main', rings)
tube('GaiterBib_UpperTorso_Main', oval(0.66, 0.63, 0.95, 2.3, 40), 0.1, 12, True)
ball('GaiterKnot_UpperTorso_Main', (0, 0.96, 0.78), (0.13, 0.11, 0.1)); 
for x in (-1, 1): tube('GaiterKnot_UpperTorso_Main', [(0, 0.96, 0.8), (x * 0.16, 1.02, 0.88), (x * 0.34, 0.94, 0.9)], lambda t: 0.05 + 0.06 * sin(pi * min(1, t * 0.8 + 0.1)), 8, False, 0, 0.6)
for x, y in ((0, 0.18), (-0.13, 0.38), (0.13, 0.38), (0, 0.56), (-0.28, 0.58), (0.28, 0.58), (-0.14, 0.76), (0.14, 0.76)): ball('GaiterDot_UpperTorso_Main', (x, y, -0.805 - 0.1 * (0.98 - y) + 0.42 * (x / 0.8) ** 2), (0.035, 0.035, 0.02), seg=8)
rbox('GaiterTab_UpperTorso_Main', (0.16, 0.12, 0.05), (0.26, 0.5, -0.81), 0.015, (0, 0, 30))
# 어깨까지 내려오는 단단한 목 보호대
loft('GaiterGuard_UpperTorso_Main', [yring(y, hx, hz, 2.5, seg=44) for hx, hz, y in ((0.64, 0.62, 1.14), (0.69, 0.67, 1.17), (0.72, 0.7, 1.12), (0.73, 0.71, 1.0), (0.76, 0.73, 0.93), (0.9, 0.78, 0.89), (1.03, 0.84, 0.82), (1.02, 0.83, 0.78), (0.8, 0.7, 0.8))])
tube('GaiterBelt_UpperTorso_Main', oval(0.725, 0.705, 1.04, 2.5, 40), 0.05, 8, True); rbox('GaiterBuckle_UpperTorso_Main', (0.22, 0.17, 0.07), (0, 1.04, -0.765), 0.03)
for t in (-75, -48, -20, 20, 48, 75): p, q = around(t, 0.9, 0.905); rbox('GaiterPlate_UpperTorso_Main', (0.32, 0.07, 0.24), (p[0] * 1.02, p[1], p[2] * 0.92), 0.03, (-34, q[1], 0))
rbox('GaiterPlate_UpperTorso_Main', (0.42, 0.18, 0.07), (0, 1.04, -0.735), 0.03)
for t in (-34, 34): p, q = around(t, 0.94, 0.93); rbox('GaiterMark_UpperTorso_Main', (0.12, 0.05, 0.1), (p[0], p[1], p[2] * 0.92), 0.015, (-34, q[1], 0))

# ==== 윗옷. 게임에서는 옷이 덮는 몸통과 팔다리를 숨기므로 몸보다 많이 크지 않아도 됨 ====
TX, TZ = 1.05, 0.58
def pillow(count, t, deep=0.15):  # 패딩의 칸: 봉제선은 좁고 깊게, 사이는 통통하게
    u = (t * count) % 1; return 1 - deep + deep * (1 - abs(2 * u - 1) ** 3.2) ** 0.55, min(u, 1 - u)
def quilt(name, y0, y1, hx, hz, n, count, body=lambda t: (1, 1), per=10, seg=48, deep=0.15, crease=0.028):
    rings = []; steps = count * per
    for i in range(steps + 1):
        t = i / steps; g, near = pillow(count, t, deep); fx, fz = body(t); ring = []
        for k, (x, y, z) in enumerate(yring(y0 + (y1 - y0) * t, hx * fx * g, hz * fz * g, n, seg=seg)):
            a = 2 * pi * k / seg; row = int(t * count - 1e-6)
            c = 1 - crease * max(0, 1 - near * 4) * (0.5 + 0.5 * sin(a * 13 + row * 2.1)) - 0.012 * noise.noise(Vector((x * 3, y * 3, z * 3)))
            ring.append((x * c, y, z * c))
        rings.append(ring)
    loft(name, rings)
def shoulder(t0):  # t0 위에서 어깨가 둥글게 좁아짐
    def f(t):
        q = max(0, (t - t0) / (1 - t0)); k = 1 - math.sqrt(max(0, 1 - q ** 2.6)); return 1 - 0.46 * k, 1 - 0.3 * k
    return f
# 패딩. 칸마다 색을 달리할 수 있게 아래, 가운데, 어깨로 나눔
def puff(y): t = (y + 1.44) / 1.64; return 1 + 0.05 * (1 - t), 1 + 0.2 * (1 - t) ** 2
def quilt_part(name, y0, y1, count): quilt(name, y0, y1, TX + 0.09, TZ + 0.13, 3.6, count, lambda t: puff(y0 + (y1 - y0) * t))
quilt_part('PuffLow_UpperTorso_Main', -1.44, -0.456, 3); quilt_part('PuffMid_UpperTorso_Main', -0.456, 0.2, 2)
quilt('PuffShort_UpperTorso_Main', -1.14, -0.456, TX + 0.09, TZ + 0.13, 3.6, 2, lambda t: (1.0 + 0.02 * t, 1.0 + 0.05 * t))
quilt('PuffYoke_UpperTorso_Main', 0.2, 0.9, TX + 0.09, TZ + 0.13, 3.6, 2, shoulder(0.35))
rings = []
for i in range(23):  # 통통하고 높은 깃
    t = i / 22; g, _ = pillow(2, t, 0.13); k = 1 - 0.1 * t; rings.append(yring(0.68 + 0.42 * t, 0.72 * g * k, 0.68 * g * k, 2.6, seg=40, tilt=0.06))
loft('PuffCollar_UpperTorso_Main', rings)
rings = []
for i in range(21):  # 등 뒤로 젖힌 모자
    q = -1.25 + 2.5 * i / 20; w = cos(q * 0.95) ** 0.6; c = Vector((0.74 * sin(q), 0.72 - 0.1 * w, 0.1 + 0.74 * cos(q)))
    rings.append([c + Vector((sin(q) * 0.2 * w * cos(e), 0.27 * w * sin(e), cos(q) * 0.2 * w * cos(e))) for e in (2 * pi * k / 16 for k in range(16))])
loft('HoodBack_UpperTorso_Main', rings, wrinkle=0.03)
def ribbed(name, y0, y1, hx, hz, n, ribs, seg=96, rib=0.014):  # 골이 진 밑단
    rings = []
    for i in range(9):
        t = i / 8; g = 1 - 0.05 * abs(2 * t - 1) ** 3; depth = rib * (1 - abs(2 * t - 1) ** 5)  # 위아래 끝은 골이 없어야 다른 옷과 닿는 자리가 톱니처럼 보이지 않음
        rings.append([(x * (1 + depth * cos(ribs * 2 * pi * k / seg)), y, z * (1 + depth * cos(ribs * 2 * pi * k / seg))) for k, (x, y, z) in enumerate(yring(y0 + (y1 - y0) * t, hx * g, hz * g, n, seg=seg))])
    loft(name, rings)
ribbed('Hem_UpperTorso_Main', -1.32, -1.02, TX + 0.07, TZ + 0.115, 3.8, 32)  # 조인 밑단

# 파카와 작업복의 몸통. 어깨부터 자락까지 한 조각이라 허리가 갈라지지 않음. 자락은 다리가 움직일 자리만큼 조금 넓어짐
def flare(y): q = min(1, max(0, (-0.55 - y) / 0.9)); return q * q * (3 - 2 * q)
def body(name, y0, add=0.0, y1=0.89, wrinkle=0.022, steps=40):
    f = shoulder(0.78); rings = []
    for i in range(steps + 1):
        y = y0 + (y1 - y0) * i / steps; fx, fz = f(max(0, (y + 0.86) / 1.75))
        rings.append(yring(y, (TX + 0.02 + 0.05 * flare(y)) * fx + add, (TZ + 0.03 + 0.23 * flare(y)) * fz + add, 3.8, seg=48))
    loft(name, rings, wrinkle=wrinkle)
body('Coat_UpperTorso_Main', -1.38)
body('CoatHem_UpperTorso_Main', -1.41, 0.035, -1.2, 0, 5)  # 자락 끝의 띠
# 점퍼. 외투와 달리 짧고, 밑단을 조여서 그 위가 볼록함. fuzz 는 보송한 털의 거칠기
def blouse(name, fuzz=0.0, seg=48, steps=40):
    f = shoulder(0.78); rings = []
    for i in range(steps + 1):
        y = -1.14 + 2.03 * i / steps; fx, fz = f(max(0, (y + 0.86) / 1.75)); puff = math.exp(-((y + 0.82) / 0.24) ** 2); ring = []
        for x, y0, z in yring(y, (TX + 0.02 + 0.06 * puff) * fx, (TZ + 0.03 + 0.1 * puff) * fz, 3.8, seg=seg):
            g = 1 + fuzz * noise.noise(Vector((x * 8, y * 8, z * 8))); ring.append((x * g, y0, z * g))
        rings.append(ring)
    loft(name, rings, wrinkle=0.0 if fuzz else 0.022)
blouse('Blouson_UpperTorso_Main')
# 몸통의 겉면. 이 위에 주머니나 덧천을 얹음 (short: 밑단을 조인 옷, long: 자락이 긴 외투)
SHOULDER = shoulder(0.78)
FZ = -(TZ + 0.035)  # 가슴 앞면의 자리
def surface(y, long):
    if long == 'puff':  # 통통한 패딩
        fx, fz = puff(min(y, 0.2)) if y < 0.2 else shoulder(0.35)((y - 0.2) / 0.7); return (TX + 0.09) * fx, (TZ + 0.13) * fz
    if long == 'short': fx, fz = shoulder(0.35)(max(0, (y - 0.2) / 0.7)); return (TX + 0.09) * fx, (TZ + 0.13) * fz
    fx, fz = SHOULDER(min(1, max(0, (y + 0.86) / 1.75))); q = math.exp(-((y + 0.82) / 0.24) ** 2)
    return ((TX + 0.02 + 0.05 * flare(y)) * fx, (TZ + 0.03 + 0.23 * flare(y)) * fz) if long else ((TX + 0.02 + 0.06 * q) * fx, (TZ + 0.03 + 0.1 * q) * fz)
def patch(name, x0, x1, y0, y1, out=0.05, long=False, back=False, slant=0.0, na=10, ny=10):  # 앞면(또는 등)에 붙는 가장자리가 둥근 조각
    rings = []
    for j in range(ny + 1):
        v = j / ny; e = min(1, 4 * min(v, 1 - v) + 0.35); ring = []
        for k in range(na + 1):
            u = k / na; y = y0 + (y1 - y0) * v; x = x0 + (x1 - x0) * u + slant * (y - (y0 + y1) / 2); hx, hz = surface(y, long)
            z = hz * max(0.0, 1 - abs(min(0.999, abs(x) / hx)) ** 3.8) ** (1 / 3.8); ring.append((x, y, -(z + out * min(1, e, 4 * min(u, 1 - u) + 0.35))))
        ring += [(x, y, z + out + 0.06) for x, y, z in ring[::-1]]; rings.append([(x, y, -z) for x, y, z in ring] if back else ring)
    loft(name, rings)
def band(name, y0, y1, out=0.035, long=False, rows=6, dip=0.0, part=None, seg=64):  # 몸통을 두르는 띠. part: (시작, 끝) 각도만 그림
    def ring(y, add):
        r = []
        for k in range(seg + (1 if part else 0)):
            a = 2 * pi * k / seg if not part else part[0] + (part[1] - part[0]) * k / seg
            yy = y - dip * (1 - abs(cos(a))); hx, hz = surface(yy, long); x, z = se(a, hx + add, hz + add, 3.8); r.append((x, yy, z))
        return r
    ys = [y0 + (y1 - y0) * i / rows for i in range(rows + 1)]
    if part: loft(name, [ring(y, out) + ring(y, -0.05)[::-1] for y in ys])
    else: loft(name, [ring(y, out * (0.5 if i in (0, rows) else 1)) for i, y in enumerate(ys)] + [ring(y1, -0.04), ring(y0, -0.04)], closed=True)
def mirror(f):
    for s in (-1, 1): f(s)
band('Yoke_UpperTorso_Main', 0.36, 0.885, 0.035, rows=12)
for long, n in ((False, 'Zip'), (True, 'CoatZip')):
    patch(n + '_UpperTorso_Main', -0.045, 0.045, -1.3 if long else -1.1, 0.8, 0.045, long, ny=30, na=4)
patch('PuffZip_UpperTorso_Main', -0.05, 0.05, -1.06, 0.84, 0.05, 'short', ny=30, na=4); patch('PuffPlacket_UpperTorso_Main', -0.14, 0.14, -1.38, 0.82, 0.05, 'puff', ny=30, na=4)
rbox('ZipPull_UpperTorso_Main', (0.09, 0.17, 0.05), (0, 0.58, FZ - 0.05), 0.025)
patch('QuarterZip_UpperTorso_Main', -0.05, 0.05, 0.2, 0.86, 0.05, ny=14, na=4)
patch('Placket_UpperTorso_Main', -0.13, 0.13, -1.1, 0.82, 0.035, ny=30, na=4); patch('CoatPlacket_UpperTorso_Main', -0.14, 0.14, -1.34, 0.82, 0.04, True, ny=30, na=4)
for y in (-0.92, -0.52, -0.12, 0.28, 0.6): hx, hz = surface(y, False); cyl('Buttons_UpperTorso_Main', (0, y, -hz - 0.01), (0, y, -hz - 0.075), 0.055, 0.045, 14)
for y in (-0.82, -0.36, 0.08): hx, hz = surface(y, True); cyl('CoatButtons_UpperTorso_Main', (0.12, y, -hz + 0.02), (0.12, y, -hz - 0.075), 0.085, 0.075, 16)
def pockets(s):
    lo, hi = sorted((s * 0.27, s * 0.77)); patch('HipPockets_UpperTorso_Main', lo, hi, -0.92, -0.46, 0.08, True); patch('HipFlaps_UpperTorso_Main', lo - 0.02, hi + 0.02, -0.56, -0.4, 0.125, True, ny=8)
    lo, hi = sorted((s * 0.26, s * 0.68)); patch('ChestPockets_UpperTorso_Main', lo, hi, -0.06, 0.3, 0.065); patch('ChestFlaps_UpperTorso_Main', lo - 0.02, hi + 0.02, 0.2, 0.36, 0.105, ny=8)
    a, b = sorted((s * 0.52, s * 0.62)); patch('HandPockets_UpperTorso_Main', a, b, -0.72, -0.28, 0.06, slant=-s * 0.42, na=4)
    lo, hi = sorted((s * 0.27, s * 0.77)); patch('ShortPockets_UpperTorso_Main', lo, hi, -0.82, -0.42, 0.07); patch('ShortFlaps_UpperTorso_Main', lo - 0.02, hi + 0.02, -0.52, -0.37, 0.11, ny=8)
    patch('PuffPockets_UpperTorso_Main', lo, hi, -1.02, -0.56, 0.08, 'puff'); patch('PuffFlaps_UpperTorso_Main', lo - 0.02, hi + 0.02, -0.68, -0.5, 0.125, 'puff', ny=8)
    patch('PuffSlits_UpperTorso_Main', a, b, -0.78, -0.34, 0.05, 'short', slant=-s * 0.42, na=4)
    for name, x, y, long in (('ChestSnaps', 0.47, 0.28, False), ('HipSnaps', 0.52, -0.48, True)): hz = surface(y, long)[1]; cyl(name + '_UpperTorso_Main', (s * x, y, -hz), (s * x, y, -hz - 0.135), 0.045, 0.04, 12)
mirror(pockets)
patch('ChestZip_UpperTorso_Main', -0.58, -0.5, -0.02, 0.42, 0.06, na=4)
band('ChestBand_UpperTorso_Main', 0.1, 0.34, 0.06); band('NordicLine_UpperTorso_Main', 0.4, 0.46, 0.03, rows=3); band('NordicLine_UpperTorso_Main', 0.0, 0.06, 0.03, rows=3)
def zigzag(name, y, amp, teeth, r=0.035):
    pts = []
    for k in range(teeth * 6):
        a = 2 * pi * k / (teeth * 6); u = (k / 6) % 1; yy = y + amp * (4 * abs(u - 0.5) - 1); hx, hz = surface(yy, False); x, z = se(a, hx + 0.012, hz + 0.012, 3.8); pts.append((x, yy, z))
    tube(name, pts, r, 6, True)
zigzag('NordicZig_UpperTorso_Main', 0.23, 0.09, 18)
for s in (0, pi): band('SidePanels_UpperTorso_Main', -1.05, 0.3, 0.022, rows=22, part=(s - 0.62, s + 0.62), seg=16); band('ShoulderPanels_UpperTorso_Main', 0.36, 0.84, 0.03, rows=12, part=(s - 0.95, s + 0.95), seg=22)
# 깃
rings = []
for i in range(15):  # 세운 깃
    t = i / 14; g = 1 - 0.1 * t; rings.append(yring(0.68 + 0.36 * t, 0.7 * g, 0.62 * g, 2.6, seg=36))
loft('Collar_UpperTorso_Main', rings, wrinkle=0.02)
tube('FurCollar_UpperTorso_Main', oval(0.68, 0.62, 0.9, 2.4, 44, 0, 0.12), 0.2, 14, True, 0.17)
for x in (-1, 1): rbox('ShirtCollar_UpperTorso_Main', (0.42, 0.24, 0.1), (x * 0.24, 0.79, FZ - 0.01), 0.04, (20, 0, x * 24))
loft('ShirtCollar_UpperTorso_Main', [yring(0.7 + 0.26 * i / 6, 0.68 * (1 - 0.05 * i / 6), 0.62 * (1 - 0.05 * i / 6), 2.6, seg=36, tilt=0.1) for i in range(7)])
tube('CrewCollar_UpperTorso_Main', oval(0.63, 0.58, 0.87, 2.4, 40), 0.095, 12, True)
ribbed('Turtle_UpperTorso_Main', 0.68, 1.08, 0.7, 0.64, 2.6, 24)
tube('FurHood_UpperTorso_Main', [(0.84 * sin(q), 0.88 + 0.09 * cos(q), 0.1 + 0.83 * cos(q)) for q in (2 * pi * i / 48 for i in range(48))], 0.2, 14, True, 0.17)
def lapel(name, r, rough, flat):  # 목 뒤에서 가슴으로 모이는 넓은 깃
    pts = [(0.68 * sin(q), 0.95, 0.64 * cos(q)) for q in (-1.9 + 3.8 * i / 24 for i in range(25))]  # 목 뒤의 반 바퀴
    def front(sx):  # 목 옆에서 가슴 가운데로 모이는 앞자락. 몸의 겉면을 따라감
        out = []
        for i in range(1, 15):
            t = i / 14; y = 0.95 - 0.85 * t; k = min(1, t * 3.2); hz = surface(min(y, 0.84), False)[1]; out.append((sx * (0.64 + (0.15 - 0.64) * t), y, (0.64 * cos(1.9)) * (1 - k) - (hz + 0.08) * k))
        return out
    pts = front(-1)[::-1] + pts + front(1)
    tube(name, pts, lambda t: r * (0.62 + 0.38 * sin(pi * min(1, max(0, t)))) , 12, False, rough, flat)
lapel('FurLapel_UpperTorso_Main', 0.24, 0.15, 1.0); lapel('Lapel_UpperTorso_Main', 0.19, 0.0, 1.0)
tube('FurHem_UpperTorso_Main', oval(TX + 0.03, TZ + 0.07, -1.2, 3.6, 64), 0.13, 10, True, 0.16); tube('FurCoatHem_UpperTorso_Main', oval(TX + 0.08, TZ + 0.25, -1.34, 3.6, 64), 0.13, 10, True, 0.16)
rings = []
for i in range(5): t = i / 4; rings.append(yring(-0.98 + 0.17 * t, TX + 0.105, TZ + 0.165, 3.7, seg=52))
loft('Belt_UpperTorso_Main', rings); rings = []
for at, size in (((-0.13, 0), (0.05, 0.24)), ((0.13, 0), (0.05, 0.24)), ((0, 0.1), (0.3, 0.05)), ((0, -0.1), (0.3, 0.05))): rbox('BeltBuckle_UpperTorso_Main', (*size, 0.06), (at[0], at[1] - 0.895, -(TZ + 0.185)), 0.014)
for y in (0.0, -0.5): hx, hz = surface(y, True); rbox('Clasps_UpperTorso_Main', (0.56, 0.13, 0.07), (0, y, -hz - 0.045), 0.03); rbox('ClaspBuckles_UpperTorso_Main', (0.2, 0.19, 0.06), (0, y, -hz - 0.085), 0.025)
for p, s in (((0.5, 0.1), 8), ((-0.62, -0.2), -10), ((0.4, -0.72), 14)): patch('Patches_UpperTorso_Main', p[0] - 0.14, p[0] + 0.14, p[1] - 0.13, p[1] + 0.13, 0.03, True)
patch('Patches_UpperTorso_Main', -0.5, -0.2, 0.0, 0.3, 0.03, True, True)
# 멜빵과 갑옷
def harness(s, name, long, low):
    for sgn in (-1, 1):
        rings = []
        for i in range(23):
            y = low + (0.74 - low) * i / 22; x = s * (0.4 + 0.12 * i / 22); hx, hz = surface(y, long); z = sgn * (hz * (1 - (abs(x) / hx) ** 3.8) ** (1 / 3.8)); d = sgn * 0.055
            rings.append([(x - 0.075, y, z + d), (x + 0.075, y, z + d), (x + 0.075, y, z - d), (x - 0.075, y, z - d)])
        loft(name, rings)
for s in (-1, 1):
    harness(s, 'Harness_UpperTorso_Main', True, -0.86); harness(s, 'Straps_UpperTorso_Main', False, -1.0)
    rbox('HarnessBuckle_UpperTorso_Main', (0.2, 0.15, 0.06), (s * 0.44, -0.12, FZ - 0.075), 0.025)
    z = -surface(-0.62, True)[1]; rbox('HarnessPouch_UpperTorso_Main', (0.32, 0.36, 0.2), (s * 0.43, -0.62, z - 0.09), 0.05); rbox('HarnessMark_UpperTorso_Main', (0.2, 0.09, 0.04), (s * 0.43, -0.56, z - 0.2), 0.012)
for name in ('Harness', 'Straps'): rbox(name + '_UpperTorso_Main', (0.9, 0.13, 0.06), (0, 0.2, FZ - 0.045), 0.025)
rbox('HarnessBuckle_UpperTorso_Main', (0.24, 0.2, 0.07), (0, 0.2, FZ - 0.08), 0.03)
def plate(s):
    lo, hi = sorted((s * 0.05, s * 0.68)); patch('ChestPlate_UpperTorso_Main', lo, hi, 0.16, 0.62, 0.11, slant=0.0)
    for x, y in ((0.13, 0.54), (0.6, 0.54), (0.13, 0.24), (0.6, 0.24)): ball('PlateRivets_UpperTorso_Main', (s * x, y, -surface(y, False)[1] - 0.105), 0.032, seg=8)
mirror(plate); patch('ChestPlate_UpperTorso_Main', -0.6, 0.6, 0.05, 0.6, 0.14, back=True)
cyl('BackRoll_UpperTorso_Main', (-0.72, 0.72, 0.86), (0.72, 0.72, 0.86), 0.2, 0.2, 20)

# 플리스와 뜨개옷
blouse('Pile_UpperTorso_Main', 0.075, 76, 52)
rings = []
for i in range(17):
    t = i / 16; g = (1 - 0.08 * t) * (1 + 0.05 * sin(pi * t)); ring = []
    for x, y, z in yring(0.66 + 0.42 * t, 0.73 * g, 0.67 * g, 2.6, seg=52): q = 1 + 0.07 * noise.noise(Vector((x * 8, y * 8, z * 8))); ring.append((x * q, y, z * q))
    rings.append(ring)
loft('PileCollar_UpperTorso_Main', rings)
def knit(k, seg, y, cables, depth): u = (cables * k / seg) % 1; return 1 + depth * abs(sin(pi * u)) + depth * 0.7 * sin(y * 34 + abs(u - 0.5) * 9)
rings = []
for i in range(41):
    y = -1.14 + 2.03 * i / 40; hx, hz = surface(y, False); rings.append([(x * g, yy, z * g) for x, yy, z, g in ((x, yy, z, knit(k, 112, y, 28, 0.012)) for k, (x, yy, z) in enumerate(yring(y, hx, hz, 3.8, seg=112)))])
loft('Knit_UpperTorso_Main', rings)
# 체크무늬 줄
for y in (-0.92, -0.56, -0.2, 0.16, 0.5): band('Plaid_UpperTorso_Main', y, y + 0.15, 0.022, rows=3)
for x in (-0.78, -0.42, 0.42, 0.78):
    for back in (False, True): patch('Plaid_UpperTorso_Main', x - 0.075, x + 0.075, -1.08, 0.72, 0.03, back=back, ny=26, na=3)

# 팔: 위팔 1 x 1.17 x 1, 아래팔 1 x 1.05 x 1. 이음매가 벌어지지 않게 끝을 둥글게 겹침
A = 0.55
def ends(lo, hi):  # 통의 아래위 끝이 둥글게 닫히는 비율
    def f(t):
        k = 1
        if t < lo: k = math.sqrt(max(0.0005, 1 - (1 - t / lo) ** 2))
        if t > 1 - hi: k = math.sqrt(max(0.0005, 1 - (1 - (1 - t) / hi) ** 2))
        return k, k
    return f
quilt('PuffShoulder_UpperArm_Main', 0.12, 0.72, A + 0.07, A + 0.07, 2.7, 1, ends(0.01, 0.75), 16, 32, 0.12)
loft('PuffArm_UpperArm_Main', [yring(y, (A + 0.07) * 0.955, (A + 0.07) * 0.955, 2.7, seg=32) for y in (-0.1, 0.12, 0.34)])  # 칸 사이의 골이 너무 깊어 뚫린 것처럼 보이지 않게 속을 채움
quilt('PuffArm_UpperArm_Main', -0.74, 0.12, A + 0.07, A + 0.07, 2.7, 2, ends(0.25, 0.01), 12, 32, 0.12)
quilt('PuffArm_LowerArm_Main', -0.46, 0.72, A + 0.06, A + 0.06, 2.7, 3, ends(0.05, 0.25), 11, 32, 0.12)
def sleeve(name, y0, y1, h, lo, hi):  # 끝이 둥글게 닫히는 민무늬 소매
    f = ends(lo, hi); rings = []
    for i in range(37):
        t = 0.5 - 0.5 * cos(pi * i / 36); k, _ = f(t); rings.append(yring(y0 + (y1 - y0) * t, h * k, h * k, 2.7, seg=36))
    loft(name, rings, wrinkle=0.028)
sleeve('PlainArm_UpperArm_Main', -0.72, 0.72, A + 0.02, 0.24, 0.42)
sleeve('PlainArm_LowerArm_Main', -0.5, 0.72, A, 0.06, 0.26)
def pile_sleeve(name, y0, y1, h, lo, hi):  # 플리스의 보송한 소매
    f = ends(lo, hi); rings = []
    for i in range(33):
        t = 0.5 - 0.5 * cos(pi * i / 32); k, _ = f(t); ring = []
        for x, y, z in yring(y0 + (y1 - y0) * t, h * k, h * k, 2.7, seg=44): g = 1 + 0.075 * noise.noise(Vector((x * 8, y * 8 + 5, z * 8))); ring.append((x * g, y, z * g))
        rings.append(ring)
    loft(name, rings)
pile_sleeve('PileArm_UpperArm_Main', -0.72, 0.72, A + 0.05, 0.24, 0.42)
pile_sleeve('PileArm_LowerArm_Main', -0.5, 0.72, A + 0.03, 0.06, 0.26)
def sleeve_stripe(name, y0, y1, h, lo, hi, a, b):  # 집업 소매의 바깥쪽 줄. 소매의 둥근 끝을 따라 휨 (a ~ b: 줄의 아래위 끝)
    f = ends(lo, hi)
    for z in (-0.13, 0.13):
        rings = []
        for i in range(17):
            y = a + (b - a) * i / 16; x = h * f((y - y0) / (y1 - y0))[0]
            rings.append([(x + 0.03, y, z - 0.045), (x + 0.03, y, z + 0.045), (x - 0.06, y, z + 0.045), (x - 0.06, y, z - 0.045)])
        loft(name, rings)
sleeve_stripe('SideSleeve_UpperArm_Main', -0.72, 0.72, A + 0.02, 0.24, 0.42, -0.58, 0.6)
sleeve_stripe('SideSleeve_LowerArm_Main', -0.5, 0.72, A, 0.06, 0.26, -0.42, 0.56)
ribbed('Cuff_LowerArm_Main', -0.6, -0.36, A + 0.105, A + 0.105, 2.7, 20, 80, 0.018)
tube('FurCuff_LowerArm_Main', oval(A - 0.02, A - 0.02, -0.46, 2.6, 40), 0.13, 12, True, 0.17)
UP, LOW = (-0.72, 0.72, A + 0.02, 0.24, 0.42), (-0.5, 0.72, A, 0.06, 0.26)
def arm_band(name, arm, y0, y1, out=0.03, rows=5, seg=40):  # 소매를 두르는 띠
    f = ends(arm[3], arm[4]); r = lambda y, add: yring(y, *(2 * [arm[2] * f((y - arm[0]) / (arm[1] - arm[0]))[0] + add]), 2.7, seg=seg)
    ys = [y0 + (y1 - y0) * i / rows for i in range(rows + 1)]
    loft(name, [r(y, out * (0.5 if i in (0, rows) else 1)) for i, y in enumerate(ys)] + [r(y1, -0.04), r(y0, -0.04)], closed=True)
def knit_arm(name, arm):
    f = ends(arm[3], arm[4]); rings = []
    for i in range(33):
        t = 0.5 - 0.5 * cos(pi * i / 32); y = arm[0] + (arm[1] - arm[0]) * t; h = arm[2] * f(t)[0]; rings.append([(x * g, y, z * g) for x, _, z, g in ((x, 0, z, knit(k, 64, y, 16, 0.016)) for k, (x, _, z) in enumerate(yring(y, h, h, 2.7, seg=64)))])
    loft(name, rings)
knit_arm('KnitArm_UpperArm_Main', UP); knit_arm('KnitArm_LowerArm_Main', LOW)
arm_band('ArmBand_UpperArm_Main', UP, -0.12, 0.1); arm_band('ArmTip_LowerArm_Main', LOW, -0.42, -0.02, 0.025)
arm_band('ArmLine_UpperArm_Main', UP, 0.06, 0.12, rows=2); arm_band('ArmLine_UpperArm_Main', UP, -0.3, -0.24, rows=2)
pts = []
for k in range(72): u = (k / 6) % 1; y = -0.09 + 0.08 * (4 * abs(u - 0.5) - 1); x, z = se(2 * pi * k / 72, A + 0.03, A + 0.03, 2.7); pts.append((x, y, z))
tube('ArmLine_UpperArm_Main', pts, 0.032, 6, True)
arm_band('ArmStrap_UpperArm_Main', UP, -0.42, -0.28, 0.035); arm_band('ArmStrap_LowerArm_Main', LOW, -0.32, -0.2, 0.035)
for y in (-0.4, -0.05, 0.3): arm_band('PlaidArm_UpperArm_Main', UP, y, y + 0.13, 0.03, 2)
for y in (-0.3, 0.05): arm_band('PlaidArm_LowerArm_Main', LOW, y, y + 0.13, 0.03, 2)
sleeve('ShortArm_UpperArm_Main', -0.4, 0.72, A + 0.05, 0.04, 0.5); ribbed('RolledCuff_UpperArm_Main', -0.44, -0.2, A + 0.1, A + 0.1, 2.7, 20, 80, 0.004)
# 바깥쪽에만 있는 것: 어깨와 팔의 보호대, 소매 주머니
shell('SidePad_UpperArm_Main', 0.64, 0.62, 0.64, lambda v, t: 0.45 < t < pi - 0.45 and v > -0.2, (0.03, 0.16, 0), n=2.8, thick=0.05, us=48, vs=26, squash=2.6, even=True)
for z in (-0.3, 0.3): ball('SidePadRivet_UpperArm_Main', (0.7, 0.12, z), 0.035, seg=8)
rbox('SidePadMark_UpperArm_Main', (0.05, 0.07, 0.3), (0.72, 0.2, 0), 0.015)
rbox('SideArmPlate_LowerArm_Main', (0.1, 0.5, 0.56), (A + 0.02, 0.0, 0), 0.05)
rbox('SideArmPocket_UpperArm_Main', (0.1, 0.36, 0.42), (A + 0.02, -0.12, 0), 0.04); rbox('SideArmFlap_UpperArm_Main', (0.12, 0.12, 0.46), (A + 0.035, 0.05, 0), 0.04)
rbox('SideArmTag_UpperArm_Main', (0.07, 0.2, 0.26), (A + 0.02, 0.05, 0), 0.03)

# ==== 바지: 허벅지 1 x 1.2 x 1, 종아리 1 x 1.2 x 1 ====
B = 0.525
quilt('PuffLeg_UpperLeg_Main', -0.66, 0.62, B + 0.03, B + 0.03, 3, 3, ends(0.36, 0.12), 12, 32, 0.1)
quilt('PuffLeg_LowerLeg_Main', -0.5, 0.74, B + 0.025, B + 0.025, 3, 3, ends(0.04, 0.38), 12, 32, 0.1)
sleeve('PlainLeg_UpperLeg_Main', -0.66, 0.62, B + 0.005, 0.38, 0.12)
sleeve('PlainLeg_LowerLeg_Main', -0.52, 0.74, B, 0.05, 0.4)
ribbed('LegHem_LowerLeg_Main', -0.6, -0.42, B + 0.06, B + 0.06, 3, 20, 80, 0.014)
# 옆줄과 주머니는 바깥쪽(+X)에만. 왼다리는 게임에서 반대로 돌려 붙임
rbox('SideStripe_UpperLeg_Main', (0.06, 0.8, 0.2), (B + 0.005, 0.1, 0), 0.02)
rbox('SideStripe_LowerLeg_Main', (0.06, 0.72, 0.2), (B, -0.12, 0), 0.02)
rings = [yring(-0.34 + 0.6 * i / 12, 1.03 * (0.94 if i in (0, 12) else 1), 0.55 * (0.94 if i in (0, 12) else 1), 4, seg=44) for i in range(13)]
loft('Waist_LowerTorso_Main', rings, wrinkle=0.02)
rings = []
for i in range(9):  # 무릎 바로 아래에 덧댄 천. 허벅지 천과 겹치지 않는 높이
    t = -1 + i / 4; k = (1 - abs(t) ** 4) ** 0.35 if abs(t) < 1 else 0.3
    rings.append([(0.34 * k * cos(q), 0.06 + 0.24 * t, -B + 0.03 + 0.12 * k * sin(q)) for q in (-2 * pi * j / 18 for j in range(18))])
loft('Knee_LowerLeg_Main', rings)
rbox('SidePocket_UpperLeg_Main', (0.09, 0.46, 0.5), (B, 0.0, 0), 0.04); rbox('SideFlap_UpperLeg_Main', (0.13, 0.14, 0.54), (B + 0.01, 0.2, 0), 0.04)
def diamond_leg(name, y0, y1, h, lo, hi):  # 마름모로 누빈 바지
    f = ends(lo, hi); rings = []
    for i in range(41):
        t = 0.5 - 0.5 * cos(pi * i / 40); y = y0 + (y1 - y0) * t; k0 = f(t)[0]; ring = []
        for k, (x, _, z) in enumerate(yring(y, h * k0, h * k0, 2.8, seg=60)):
            u, v = 10 * k / 60 + y * 2.6, 10 * k / 60 - y * 2.6; d = min(abs((u % 1) - 0.5), abs((v % 1) - 0.5)); g = 1.0 + 0.07 * min(1, d / 0.3) ** 0.6; ring.append((x * g, y, z * g))
        rings.append(ring)
    loft(name, rings)
diamond_leg('DiamondLeg_UpperLeg_Main', -0.66, 0.62, B, 0.38, 0.12); diamond_leg('DiamondLeg_LowerLeg_Main', -0.52, 0.74, B - 0.005, 0.05, 0.4)
rbox('KneePad_LowerLeg_Main', (0.62, 0.5, 0.17), (0, 0.06, -B - 0.01), 0.08); arm_band('KneeStrap_LowerLeg_Main', (-0.52, 0.74, B, 0.05, 0.4), -0.02, 0.1, 0.055)
for x in (-0.22, 0.22):
    for y in (-0.1, 0.22): ball('KneeRivet_LowerLeg_Main', (x, y, -B - 0.09), 0.034, seg=8)
arm_band('LegPanel_LowerLeg_Main', (-0.52, 0.74, B, 0.05, 0.4), -0.1, 0.24, 0.025)
tube('FurLegHem_LowerLeg_Main', oval(B - 0.01, B - 0.01, -0.48, 2.8, 40), 0.13, 12, True, 0.17)
rbox('SideMark_UpperLeg_Main', (0.06, 0.08, 0.2), (B + 0.065, 0.02, 0), 0.015)
tube('SideLoop_UpperLeg_Main', [(B * 0.5 + 0.32 * sin(pi * i / 12), 0.42 - 0.5 * sin(pi * i / 12), -0.45 + 0.9 * i / 12) for i in range(13)], 0.035, 8)
rbox('ThighZip_UpperLeg_Main', (0.07, 0.34, 0.05), (0.2, 0.12, -B - 0.005), 0.02, (0, 0, 14))
tube('WaistCord_LowerTorso_Main', [(-0.1, 0.12, -0.58), (-0.12, -0.05, -0.6), (-0.1, -0.24, -0.6)], 0.03, 8); tube('WaistCord_LowerTorso_Main', [(0.1, 0.12, -0.58), (0.12, -0.05, -0.6), (0.1, -0.24, -0.6)], 0.03, 8)
loft('WaistBelt_LowerTorso_Main', [yring(y, 1.07, 0.59, 4, seg=44) for y in (0.04, 0.1, 0.17, 0.22)]); rbox('WaistBuckle_LowerTorso_Main', (0.26, 0.2, 0.07), (0, 0.13, -0.61), 0.03)
