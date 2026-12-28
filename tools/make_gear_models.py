# 옷과 손에 드는 장비의 3D 모델을 Blender 로 만듦
#   실행: /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/make_gear_models.py
#   결과: assets/FrostGear.glb (Studio 의 3D Importer 로 가져올 파일), src/replicated/GearMeshData.luau (모델마다의 크기와 자리)
#         assets/gear_preview_*.png (미리보기. 뒤에 "-- preview" 를 붙이면 만듦)
# 좌표는 Roblox 와 같음: 위 +Y, 앞 -Z, 캐릭터의 왼쪽 -X. 옷은 표준 R15 몸의 부위 가운데가 (0, 0, 0), 장비는 손이 (0, 0, 0)
# 모델의 이름은 "모양_부위_색" (장비는 "모양_색"). 색은 게임에서 등급에 맞춰 칠하므로 여기서는 색마다 모델을 나눔
# 제작 규칙: 무기와 도구의 날과 끝은 뾰족하거나 날카롭지 않게, 두껍고 둥글게 만듦 (CLAUDE.md 의 모델 제작 규칙)
import bpy, bmesh, math, random, os, sys
from mathutils import Vector, Matrix, noise

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
random.seed(7)
MARK = 'Mark_V10'  # 모델을 바꿔 다시 가져와야 하면 숫자를 올리고 GearMeshes 의 VERSION 도 같이 고침 (옛 모델과 섞이지 않게)
PARTS = {}  # 이름 → [(꼭짓점, 면), ...]
pi, sin, cos = math.pi, math.sin, math.cos

def put(name, verts, faces):
    PARTS.setdefault(name, []).append(([Vector(v) for v in verts], faces))

# ---- 기본 도구 ----
def loft(name, rings, cap=True, closed=False, wrinkle=0.0, freq=2.2):
    n = len(rings[0]); verts = [Vector(p) for r in rings for p in r]; faces = []
    m = len(rings)
    for i in range(m if closed else m - 1):
        a, b = i * n, ((i + 1) % m) * n
        for k in range(n):
            faces.append((a + k, a + (k + 1) % n, b + (k + 1) % n, b + k))
    if cap and not closed:
        for r, flip in ((0, False), (m - 1, True)):
            c = sum((verts[r * n + k] for k in range(n)), Vector()) / n
            verts.append(c); ci = len(verts) - 1
            faces += [(ci, r * n + k, r * n + (k + 1) % n) if flip else (ci, r * n + (k + 1) % n, r * n + k) for k in range(n)]
    if wrinkle:
        for v in verts:
            d = Vector((v.x, 0, v.z)); d = d.normalized() if d.length > 1e-4 else Vector((0, 1, 0))
            v += d * noise.noise(Vector((v.x * freq, v.y * freq * 1.7, v.z * freq)) + Vector((len(name) * 3.1, 0, 0))) * wrinkle
    put(name, verts, faces)

def se(t, a, b, n):  # 둥근 네모 테두리의 점
    c, s = cos(t), sin(t)
    r = (abs(c / a) ** n + abs(s / b) ** n) ** (-1 / n)
    return r * c, r * s

def yring(y, hx, hz, n=4, cx=0, cz=0, seg=28, tilt=0):
    out = []
    for k in range(seg):
        x, z = se(2 * pi * k / seg, max(hx, 1e-3), max(hz, 1e-3), n)
        out.append((x + cx, y + tilt * z, z + cz))
    return out

def zring(z, hx, hy, n=4, cx=0, cy=0, seg=20):
    return [(x + cx, y + cy, z) for x, y in (se(-2 * pi * k / seg, max(hx, 1e-3), max(hy, 1e-3), n) for k in range(seg))]

# 위아래가 둥근 통. mod(0~1) 은 높이마다 굵기의 배율
def pod(name, y0, y1, hx, hz, n=4, dome=(0.15, 0.15), mod=None, steps=14, wrinkle=0.0, cz=0, taper=(1, 1), seg=28):
    rings = []
    def r(y, k):
        t = (y - y0) / (y1 - y0); g = (taper[0] + (taper[1] - taper[0]) * min(1, max(0, t))) * (mod(t) if mod else 1) * k
        rings.append(yring(y, hx * g, hz * g, n, cz=cz, seg=seg))
    for i in range(5):
        a = i / 5 * pi / 2; r(y0 + dome[0] * (1 - sin(a)), 1 - (1 - cos(pi / 2 - a)) * 0.55 if dome[0] else 1)
    for i in range(steps + 1):
        r(y0 + dome[0] + (y1 - y0 - dome[0] - dome[1]) * i / steps, 1)
    for i in range(4, -1, -1):
        a = i / 5 * pi / 2; r(y1 - dome[1] * (1 - sin(a)), 1 - (1 - cos(pi / 2 - a)) * 0.55 if dome[1] else 1)
    loft(name, rings, wrinkle=wrinkle)

def rbox(name, size, at=(0, 0, 0), r=0.04, rot=(0, 0, 0)):
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts: v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    r = min(r, min(size) * 0.45)
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=r, segments=2, affect='EDGES', profile=0.5)
    m = Matrix.Translation(at) @ Matrix.Rotation(math.radians(rot[1]), 4, 'Y') @ Matrix.Rotation(math.radians(rot[0]), 4, 'X') @ Matrix.Rotation(math.radians(rot[2]), 4, 'Z')
    bm.transform(m); bm.verts.index_update()
    put(name, [v.co.copy() for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces]); bm.free()

# 길을 따라가는 관. radius 는 숫자나 함수(0~1), rough 는 털처럼 거칠게
def tube(name, path, radius, seg=10, closed=False, rough=0.0, flat=1.0):
    path = [Vector(p) for p in path]; m = len(path); rings = []; up = None
    for i, p in enumerate(path):
        a = path[(i - 1) % m] if closed or i else path[0]; b = path[(i + 1) % m] if closed or i < m - 1 else path[-1]
        d = (b - a).normalized()
        if up is None:
            up = d.orthogonal().normalized() if abs(d.x) > 0.9 else (Vector((1, 0, 0)) - d * d.x).normalized()
        else:
            up = (up - d * up.dot(d)).normalized()
        side = d.cross(up); r = radius(i / (m - 1)) if callable(radius) else radius
        ring = []
        for k in range(seg):
            t = 2 * pi * k / seg; g = r * (1 + random.uniform(-rough, rough))
            ring.append(p + up * cos(t) * g * flat + side * sin(t) * g)
        rings.append(ring)
    loft(name, rings, closed=closed)

def cyl(name, a, b, r0, r1=None, seg=16):
    r1 = r0 if r1 is None else r1
    tube(name, [Vector(a).lerp(Vector(b), t) for t in (0, 0.04, 0.96, 1)], lambda t: (r0 + (r1 - r0) * t) * (0.86 if t in (0, 1) else 1), seg)

def ball(name, at, r, rough=0.0, seg=16):
    r = (r, r, r) if not isinstance(r, tuple) else r; rings = []
    for i in range(1, 10):
        a = -pi / 2 + pi * i / 10; ring = []
        for k in range(seg):
            t = 2 * pi * k / seg; g = 1 + random.uniform(-rough, rough)
            ring.append((at[0] + r[0] * cos(a) * cos(t) * g, at[1] + r[1] * sin(a) * g, at[2] + r[2] * cos(a) * sin(t) * g))
        rings.append(ring)
    loft(name, rings)

def oval(hx, hz, y, n=2.6, count=40, cz=0, tilt=0, cx=0):  # 몸을 두르는 길
    return yring(y, hx, hz, n, cx, cz, count, tilt)

# 머리를 덮는 껍질. keep(높이각, 방향각) 이 거짓인 곳은 뚫림. 방향각 0 은 앞, 양수는 오른쪽
def shell(name, rx, ry, rz, keep, at=(0, 0, 0), n=2.7, thick=0.05, us=40, vs=24, wrinkle=0.0, squash=2.6, even=False):
    # even: 높이를 고르게 나눔 (squash 가 커서 모서리가 각진 껍질). 이때 keep 의 첫 값은 높이각 대신 높이 (-1 ~ 1)
    verts, idx, faces = [], {}, []
    def vert(i, j):
        i %= us
        if (i, j) not in idx:
            t, a = 2 * pi * i / us, -pi / 2 + pi * j / vs
            x, z = se(t - pi / 2, rx, rz, n)
            ca = abs(cos(a)) ** (2 / squash); sa = math.copysign(abs(sin(a)) ** (2 / squash), sin(a))
            if even: sa = sin(a); ca = max(0, 1 - abs(sa) ** squash) ** (1 / squash)
            p = Vector((x * ca, ry * sa, z * ca)); p *= 1 + wrinkle * noise.noise(p * 4)
            idx[(i, j)] = len(verts); verts.append(p + Vector(at))
        return idx[(i, j)]
    for j in range(vs):
        for i in range(us):
            t = (i + 0.5) / us * 2 * pi; t = t - 2 * pi if t > pi else t
            a = -pi / 2 + pi * (j + 0.5) / vs
            if keep(sin(a) if even else a, t): faces.append((vert(i, j), vert(i, j + 1), vert(i + 1, j + 1), vert(i + 1, j)))
    me = bpy.data.meshes.new('tmp'); me.from_pydata(verts, [], faces)
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    for _ in range(3):  # 뚫린 가장자리를 매끄럽게
        edge = [v for v in bm.verts if v.is_boundary]; new = {}
        for v in edge:
            near = [e.other_vert(v).co for e in v.link_edges if e.is_boundary]
            if len(near) == 2: new[v] = v.co * 0.5 + (near[0] + near[1]) * 0.25
        for v, c in new.items(): v.co = c
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new('tmp', me); bpy.context.scene.collection.objects.link(ob)
    s = ob.modifiers.new('s', 'SOLIDIFY'); s.thickness = thick; s.offset = 1; s.use_even_offset = False
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    put(name, [v.co.copy() for v in ev.vertices], [tuple(p.vertices) for p in ev.polygons])
    bpy.data.objects.remove(ob); bpy.data.meshes.remove(me)

# ==== 옷: 모양은 clothing_models.py, 옷마다의 조합과 색은 clothing_designs.py ====
sys.path.insert(0, ROOT + '/tools'); sys.dont_write_bytecode = True
import clothing_designs
exec(compile(open(ROOT + '/tools/clothing_models.py', encoding='utf-8').read(), 'clothing_models.py', 'exec'))
USED = {piece[0] for pieces in clothing_designs.LOOKS.values() for piece in pieces} | {'Hair_Head_Main', 'HairLow_Head_Main', 'BalaclavaLow_Head_Main'}
if USED - set(PARTS): sys.exit('만들지 않은 모양: %s' % sorted(USED - set(PARTS)))
print('쓰지 않아서 뺀 모양', sorted(set(PARTS) - USED))
for name in set(PARTS) - USED: del PARTS[name]
clothing_designs.write(ROOT + '/src/client/ClothingLooks.luau')
random.seed(7)

# ==== 손에 드는 장비. 손이 (0, 0, 0), 위 +Y, 앞 -Z. 자리는 GearBuilder 의 옛 모양과 맞춤 ====
def handle(name, y0, y1, rx, rz, bend=0.05, knob=0.0, steps=26):
    rings = []
    for i in range(steps + 1):
        t = i / steps; y = y0 + (y1 - y0) * t; k = 1 + knob * max(0, 1 - t * 7) ** 1.5 + 0.12 * max(0, 0.5 - t)
        if i == 0: k *= 0.7
        rings.append(yring(y, rx * k, rz * k, 2.5, 0, bend * sin(t * 2 * pi), 16))
    loft(name, rings)
def grip(name, y0, y1, rx, rz, turns, bend=lambda y: 0):
    rings = []
    for i in range(turns * 6 + 1):
        t = i / (turns * 6); y = y0 + (y1 - y0) * t; g = 0.9 + 0.12 * abs(sin(pi * turns * t)) ** 0.7
        rings.append(yring(y, rx * g, rz * g, 2.4, 0, bend(y), 18))
    loft(name, rings)

handle('Axe_Wood', -0.78, 2.12, 0.1, 0.145, 0.06, 0.55)
grip('Axe_Leather', -0.55, 0.3, 0.135, 0.18, 9, lambda y: 0.06 * sin((y + 0.78) / 2.9 * 2 * pi))
# 날과 끝은 모두 둥글고 뭉툭하게 (제작 규칙): arc 는 날의 두께와 너비를 원처럼 둥글게 닫음
def arc(n=8): return [(sin(pi / 2 * i / n), max(0.16, cos(pi / 2 * i / n))) for i in range(n + 1)]  # (나아간 만큼, 남은 굵기)
head = [(0.34, 0.14, 0.17, 0), (0.29, 0.17, 0.21, 0), (0.12, 0.18, 0.23, 0), (-0.12, 0.18, 0.23, 0), (-0.28, 0.15, 0.25, -0.01), (-0.42, 0.13, 0.32, -0.04), (-0.54, 0.115, 0.39, -0.07), (-0.62, 0.11, 0.41, -0.08)]
loft('Axe_Steel', [zring(z, hx, hy, 4, cy=1.85 + c, seg=32) for z, hx, hy, c in head][::-1])
loft('Axe_Edge', [zring(-0.615 - 0.24 * s, 0.109 * k, 0.409 * (0.5 + 0.5 * k), 4, cy=1.77, seg=32) for s, k in arc()][::-1])
rbox('Axe_Brass', (0.07, 0.09, 0.24), (0, 2.13, 0.0), 0.02); cyl('Axe_Brass', (-0.2, 1.85, 0), (0.2, 1.85, 0), 0.05, 0.05, 12)

handle('Hammer_Wood', -0.5, 1.72, 0.1, 0.125, 0.02, 0.45)
grip('Hammer_Leather', -0.42, 0.36, 0.135, 0.16, 8)
loft('Hammer_Black', [zring(z, a, b, n, cy=1.6, seg=28) for z, a, b, n in ((0.3, 0.1, 0.13, 4), (0.26, 0.16, 0.19, 5), (-0.18, 0.18, 0.2, 5), (-0.24, 0.13, 0.14, 3), (-0.34, 0.13, 0.13, 2))][::-1])
loft('Hammer_Steel', [zring(z, a, a, 2, cy=1.6, seg=28) for z, a in ((-0.3, 0.12), (-0.36, 0.2), (-0.4, 0.225), (-0.56, 0.225))][::-1])
loft('Hammer_Edge', [zring(z, a, a, 2, cy=1.6, seg=28) for z, a in ((-0.55, 0.215), (-0.6, 0.21), (-0.635, 0.17))][::-1])
for x in (-1, 1):  # 못뽑이: 끝이 둥근 두 갈래
    claw = [(t, 1) for t in [i / 10 for i in range(10)]] + [(0.9 + 0.12 * s, k) for s, k in arc(6)]
    loft('Hammer_Steel', [zring(0.24 + 0.52 * t, (0.078 - 0.012 * t) * k, (0.15 - 0.085 * t) * k, 3, x * (0.075 + 0.03 * t), 1.64 - 0.26 * t ** 2, 16) for t, k in claw][::-1])

grip('Knife_Leather', -0.34, 0.36, 0.115, 0.155, 8)
ball('Knife_Steel', (0, -0.41, 0), (0.12, 0.1, 0.15))
blade = [(0.4 + 0.86 * i / 8, 1) for i in range(8)] + [(1.26 + 0.24 * s, k) for s, k in arc(10)]  # 버터나이프처럼 끝이 둥근 날
loft('Knife_Steel', [yring(y, 0.07 * (0.4 + 0.6 * k), 0.17 * k, 2.6, 0, 0.04 * (1 - k), 18) for y, k in blade])
loft('Knife_Edge', [yring(y + (0.03 if y < 1 else -0.04 * (1 - k)), 0.05 * (0.4 + 0.6 * k), 0.05 * (0.4 + 0.6 * k), 2, 0, -0.155 * k + 0.04 * (1 - k), 12) for y, k in blade])
tube('Knife_Brass', [(0, 0.36, -0.33), (0, 0.39, -0.2), (0, 0.4, 0), (0, 0.39, 0.2), (0, 0.44, 0.32)], lambda t: 0.055 + 0.02 * abs(2 * t - 1), 12)

def gun_stock(name, sections, n=3.2): loft(name, [zring(z, hx, hy, n, cy=cy, seg=26) for z, cy, hy, hx in sections][::-1])
def guard(name, z0, z1, top, low): tube(name, [(0, top, z0), (0, low + 0.03, z0 + 0.02), (0, low, (z0 + z1) / 2), (0, low + 0.03, z1 - 0.02), (0, top, z1)], 0.028, 8)
def bolt(ste, bla, x, y, z):
    cyl(ste, (0.05, y, z), (x, y - 0.03, z), 0.045, 0.04, 12); ball(bla, (x + 0.05, y - 0.05, z), 0.085)
# 소총: 개머리판부터 총열덮개까지 이어진 나무
gun_stock('Rifle_Wood', [(2.02, 0.02, 0.35, 0.135), (1.9, 0.03, 0.36, 0.15), (1.5, 0.12, 0.3, 0.15), (1.1, 0.22, 0.23, 0.14), (0.7, 0.26, 0.17, 0.125), (0.35, 0.22, 0.19, 0.125), (0.05, 0.3, 0.2, 0.14), (-0.3, 0.41, 0.19, 0.16), (-1.0, 0.43, 0.17, 0.165), (-1.6, 0.45, 0.14, 0.15), (-1.95, 0.47, 0.11, 0.13), (-2.02, 0.48, 0.07, 0.09)])
loft('Rifle_Wood', [yring(-0.36 + 0.62 * t, 0.115, 0.165 + 0.02 * sin(t * pi), 2.6, 0, 0.09 - 0.12 * t, 18) for t in [i / 10 for i in range(11)]])
rbox('Rifle_Black', (0.29, 0.74, 0.09), (0, 0.01, 2.07), 0.04)
cyl('Rifle_Black', (0, 0.62, -0.5), (0, 0.62, -3.5), 0.095, 0.072, 18)
for z in (-1.75, -1.0): tube('Rifle_Black', [(0.17 * cos(a), 0.47 + 0.19 * sin(a), z) for a in (2 * pi * k / 20 for k in range(20))], 0.03, 6, True, 0, 1)
loft('Rifle_Steel', [zring(z, hx, 0.15, 3, cy=0.6, seg=22) for z, hx in ((0.72, 0.07), (0.66, 0.11), (0.2, 0.135), (-0.5, 0.135), (-0.58, 0.1))][::-1])
cyl('Rifle_Steel', (0, 0.62, -3.32), (0, 0.62, -3.56), 0.1, 0.1, 18)
bolt('Rifle_Steel', 'Rifle_Black', 0.36, 0.62, 0.3)
guard('Rifle_Black', -0.55, -0.12, 0.2, -0.04); tube('Rifle_Steel', [(0, 0.2, -0.32), (0, 0.08, -0.3), (0, 0.02, -0.35)], 0.024, 6)
rbox('Rifle_Black', (0.05, 0.17, 0.12), (0, 0.76, -3.2), 0.015); rbox('Rifle_Black', (0.2, 0.09, 0.16), (0, 0.78, -0.45), 0.02); rbox('Rifle_Black', (0.05, 0.08, 0.05), (0, 0.86, -0.45), 0.01)
tube('Rifle_Leather', [(0, 0.28 - 0.62 * sin(pi * t) ** 0.8, -1.7 + 3.3 * t) for t in [i / 24 for i in range(25)]], 0.05, 8, False, 0, 1.0)

# 4등급부터의 소총
gun_stock('FineRifle_Olive', [(2.2, 0.14, 0.35, 0.14), (2.08, 0.15, 0.37, 0.155), (1.6, 0.2, 0.32, 0.155), (1.2, 0.3, 0.22, 0.145), (0.9, 0.36, 0.17, 0.13), (0.5, 0.36, 0.16, 0.13)], 3.8)
gun_stock('FineRifle_Olive', [(-0.5, 0.44, 0.2, 0.17), (-1.0, 0.44, 0.2, 0.175), (-1.9, 0.46, 0.17, 0.16), (-2.2, 0.48, 0.13, 0.13)], 3.8)
for z in (-1.9, -1.6, -1.3, -1.0): rbox('FineRifle_Black', (0.37, 0.07, 0.16), (0, 0.48, z), 0.02)
rbox('FineRifle_Black', (0.3, 0.82, 0.1), (0, 0.14, 2.26), 0.045); rbox('FineRifle_Black', (0.28, 0.12, 0.8), (0, 0.57, 1.6), 0.05)
loft('FineRifle_Black', [yring(-0.38 + 0.7 * t, 0.115, 0.165 + 0.02 * sin(t * pi * 3), 2.8, 0, 0.1 - 0.14 * t, 18) for t in [i / 14 for i in range(15)]])
rbox('FineRifle_Steel', (0.31, 0.42, 1.5), (0, 0.46, 0.1), 0.07)
cyl('FineRifle_Black', (0, 0.6, -0.6), (0, 0.6, -4.1), 0.11, 0.085, 18)
cyl('FineRifle_Steel', (0, 0.6, -3.9), (0, 0.6, -4.4), 0.14, 0.14, 18)
for z in (-4.05, -4.2): rbox('FineRifle_Black', (0.3, 0.07, 0.06), (0, 0.6, z), 0.01)
rbox('FineRifle_Black', (0.22, 0.6, 0.42), (0, 0.04, -0.75), 0.05, (-10, 0, 0))
prof = [(0.82, 0.1), (0.8, 0.165), (0.5, 0.165), (0.38, 0.11), (-0.02, 0.11), (-0.06, 0.15), (-0.34, 0.15), (-0.38, 0.11), (-0.75, 0.11), (-0.95, 0.2), (-1.3, 0.2), (-1.31, 0.17), (-1.24, 0.165)]
loft('FineRifle_Black', [zring(z, r, r, 2, cy=1.0, seg=24) for z, r in prof][::-1])
cyl('FineRifle_Glass', (0, 1, -1.2), (0, 1, -1.285), 0.166, 0.166, 24)
for z in (-0.55, 0.22): rbox('FineRifle_Steel', (0.2, 0.36, 0.14), (0, 0.8, z), 0.03)
cyl('FineRifle_Steel', (0, 1.1, -0.2), (0, 1.27, -0.2), 0.085, 0.085, 14); cyl('FineRifle_Steel', (0.1, 1, -0.2), (0.25, 1, -0.2), 0.08, 0.08, 14)
bolt('FineRifle_Steel', 'FineRifle_Black', 0.38, 0.6, 0.35); guard('FineRifle_Black', -0.52, -0.1, 0.26, -0.04); tube('FineRifle_Steel', [(0, 0.24, -0.32), (0, 0.1, -0.3), (0, 0.02, -0.35)], 0.024, 6)
for x in (-0.13, 0.13): cyl('FineRifle_Black', (x, 0.26, -1.7), (x, 0.24, -2.95), 0.04, 0.035, 10); ball('FineRifle_Black', (x, 0.24, -2.98), 0.055)

loft('Pistol_DarkWood', [yring(-0.36 + 0.64 * t, 0.115 + 0.012 * sin(t * pi), 0.175 - 0.015 * t, 3, 0, 0.12 - 0.13 * t, 20) for t in [i / 10 for i in range(11)]])
loft('Pistol_Steel', [zring(z, hx, hy, 5, cy=0.47, seg=24) for z, hx, hy in ((0.28, 0.09, 0.11), (0.25, 0.12, 0.135), (-0.98, 0.12, 0.135), (-1.01, 0.1, 0.11))][::-1])
rbox('Pistol_Black', (0.2, 0.14, 1.12), (0, 0.29, -0.36), 0.04); cyl('Pistol_Black', (0, 0.47, -0.95), (0, 0.47, -1.08), 0.07, 0.065, 16)
for i in range(6): rbox('Pistol_Black', (0.25, 0.18, 0.025), (0, 0.48, 0.2 - 0.06 * i), 0.006, (10, 0, 0))
rbox('Pistol_Black', (0.05, 0.08, 0.1), (0, 0.63, -0.9), 0.012); rbox('Pistol_Black', (0.15, 0.08, 0.08), (0, 0.63, 0.16), 0.015); rbox('Pistol_Black', (0.07, 0.2, 0.1), (0, 0.52, 0.32), 0.03, (-25, 0, 0))
rbox('Pistol_Black', (0.25, 0.08, 0.4), (0, -0.37, 0.13), 0.03); guard('Pistol_Black', -0.55, -0.14, 0.24, -0.0); tube('Pistol_Steel', [(0, 0.24, -0.34), (0, 0.12, -0.31), (0, 0.06, -0.36)], 0.024, 6)
for x in (-0.12, 0.12): cyl('Pistol_Brass', (x * 0.9, 0.0, 0.05), (x * 1.08, 0.0, 0.05), 0.04, 0.035, 12)

def limb(s):
    pts = [(0, s * (0.4 + 1.62 * t), 0.02 + 0.5 * t ** 1.8 - 0.42 * max(0, t - 0.72) ** 1.35 * 1.7) for t in [i / 22 for i in range(23)]]
    tube('Bow_Wood', pts, lambda t: 0.11 - 0.055 * t, 12, False, 0, 1.25); return pts[-1]
tips = [limb(1), limb(-1)]
grip('Bow_Leather', -0.42, 0.42, 0.12, 0.155, 9)
for s in (-1, 1): tube('Bow_Brass', oval(0.115, 0.14, s * 0.46, 2.4, 18, 0.01), 0.035, 8, True)
for t in tips: ball('Bow_Brass', t, (0.075, 0.09, 0.075))
tube('Bow_String', [Vector(tips[0]).lerp(Vector(tips[1]), i / 6) for i in range(7)], 0.018, 6)
cyl('Bow_Leather', (0, -0.14, tips[0][2]), (0, 0.14, tips[0][2]), 0.032, 0.032, 8)

handle('Torch_Wood', -0.5, 1.62, 0.115, 0.115, 0.03, 0.25)
rings = []
for i in range(31):
    t = i / 30; g = (0.2 + 0.07 * sin(t * pi * 0.75 + 0.3)) * (0.93 + 0.1 * abs(sin(pi * 5 * t)) ** 0.7) * (0.55 if i in (0, 30) else 1)
    ring = [(x, 1.38 + 0.62 * t + 0.09 * x, z) for x, _, z in yring(0, g, g, 2, seg=20)]; rings.append(ring)
loft('Torch_Cloth', rings, wrinkle=0.03, freq=6)
ball('Torch_Black', (0, 1.98, 0), (0.2, 0.15, 0.2), 0.08); 
for y in (1.36, 1.42): tube('Torch_Black', oval(0.17, 0.17, y, 2, 20), 0.03, 8, True)

q = math.radians(-40); rod = lambda d, o=0: Vector((0, d * cos(q) - o * sin(q), d * sin(q) + o * cos(q)))
tube('FishingRod_Wood', [rod(0.5 + 6.0 * i / 30, 0) for i in range(31)], lambda t: 0.085 - 0.063 * t, 12)
rings = []
for i in range(43):
    t = i / 42; d = -0.62 + 1.2 * t; g = 0.115 * (0.92 + 0.1 * abs(sin(pi * 8 * t)) ** 0.7)
    rings.append([rod(d) + Vector((g * cos(a), -g * sin(a) * sin(q), g * sin(a) * cos(q))) for a in (-2 * pi * k / 16 for k in range(16))])
loft('FishingRod_Leather', rings)
ball('FishingRod_DarkWood', rod(-0.68), 0.14)
for d, r in ((2.0, 0.11), (3.5, 0.085), (4.8, 0.065), (5.8, 0.05), (6.48, 0.04)):
    c = rod(d, 0.07 + r); u = rod(1) ; v = rod(0, 1)
    tube('FishingRod_Steel', [c + v * r * cos(a) + Vector((1, 0, 0)) * r * sin(a) for a in (2 * pi * k / 16 for k in range(16))], 0.015, 6, True)
    cyl('FishingRod_DarkWood', rod(d - 0.07), rod(d + 0.07), 0.1 - 0.062 * (d / 6.5), None, 10)
c = rod(0.95, 0.3)
cyl('FishingRod_DarkWood', c + Vector((-0.2, 0, 0)), c + Vector((-0.14, 0, 0)), 0.25, 0.25, 22); cyl('FishingRod_DarkWood', c + Vector((0.14, 0, 0)), c + Vector((0.2, 0, 0)), 0.25, 0.25, 22)
cyl('FishingRod_String', c + Vector((-0.15, 0, 0)), c + Vector((0.15, 0, 0)), 0.19, 0.19, 20)
cyl('FishingRod_Steel', c + Vector((0.18, 0, 0)), c + Vector((0.32, 0, 0)), 0.04, 0.04, 10); cyl('FishingRod_Steel', c + Vector((0.3, -0.16, 0)), c + Vector((0.3, 0.16, 0)), 0.03, 0.03, 10); ball('FishingRod_Black', c + Vector((0.36, 0.16, 0)), 0.065)
rbox('FishingRod_Steel', (0.1, 0.16, 0.2), rod(0.95, 0.09), 0.02, (40, 0, 0))

# ==== 모델로 만들기 ====
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
def toB(v): return Vector((v.x, -v.z, v.y))  # Roblox 좌표 → Blender 좌표 (glb 로 내보내면 다시 Roblox 좌표가 됨)
OBJECTS, DATA = {}, {}
for name in sorted(PARTS):
    verts, faces = [], []
    for vs, fs in PARTS[name]:
        base = len(verts); verts += vs; faces += [tuple(base + i for i in f) for f in fs]
    lo = Vector([min(v[k] for v in verts) for k in range(3)]); hi = Vector([max(v[k] for v in verts) for k in range(3)])
    center = (lo + hi) / 2; DATA[name] = (hi - lo, center)
    me = bpy.data.meshes.new(name); me.from_pydata([toB(v - center) for v in verts], [], faces)
    bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=bm.edges[:]); bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:]); bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(me); bm.free()
    me.polygons.foreach_set('use_smooth', [True] * len(me.polygons)); me.set_sharp_from_angle(angle=math.radians(42))
    ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob); OBJECTS[name] = ob
# 방향을 알아내는 표식: 가져온 뒤 MARK 에서 본 자리로 앞뒤와 위아래를 앎
for name, at in ((MARK, (0, 0, 0)), ('Mark_X', (6, 0, 0)), ('Mark_Y', (0, 6, 0)), ('Mark_Z', (0, 0, 6))):
    me = bpy.data.meshes.new(name); bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1); bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me); ob.location = toB(Vector(at) + Vector((0, 0, -30))); bpy.context.scene.collection.objects.link(ob); OBJECTS[name] = ob
for i, name in enumerate(sorted(DATA)):  # 가져온 화면에서 겹치지 않게 늘어놓음
    OBJECTS[name].location = toB(Vector(((i % 12) * 5, 0, (i // 12) * 7)))
mat = bpy.data.materials.new('Plain')
for o in OBJECTS.values(): o.data.materials.append(mat)
tris = {n: len(OBJECTS[n].data.polygons) for n in DATA}
print('모델', len(DATA), '삼각형', sum(tris.values()), '최대', max(tris.items(), key=lambda t: t[1]))
os.makedirs(ROOT + '/assets', exist_ok=True)
bpy.ops.export_scene.gltf(filepath=ROOT + '/assets/FrostGear.glb', export_format='GLB', export_yup=True, export_animations=False, export_cameras=False, export_lights=False)
with open(ROOT + '/src/replicated/GearMeshData.luau', 'w') as f:
    f.write('-- ReplicatedStorage -> GearMeshData (ModuleScript)\n-- 로컬 파일: src/replicated/GearMeshData.luau\n--\n-- tools/make_gear_models.py 가 만듦. 직접 고치지 않음\n-- assets/FrostGear.glb 에 든 모델마다의 { 크기, 기준점(옷은 몸 부위의 가운데, 장비는 손)에서 모델 가운데까지 }. 쓰는 곳은 GearMeshes\n\nlocal V = Vector3.new\nreturn {\n')
    for n in sorted(DATA):
        s, c = DATA[n]; f.write('\t%s = { V(%.4f, %.4f, %.4f), V(%.4f, %.4f, %.4f) },\n' % (n, *s, *c))
    f.write('}\n')

import runpy; runpy.run_path(ROOT + '/tools/make_icon_bounds.py')  # 아이템 그림의 범위

# ==== 미리보기 ====
if 'preview' in sys.argv:
    # 부위: 부모, 부모에서의 관절, 자기에서의 관절 (표준 R15 의 RigAttachment)
    JOINT = {'LowerTorso': (None, (0, 0, 0), (0, 0.2, 0)), 'UpperTorso': ('LowerTorso', (0, 0.2, 0), (0, -0.8, 0)), 'Head': ('UpperTorso', (0, 0.8, 0), (0, -0.6, 0))}
    SIZE = {'Head': (1.2, 1.2, 1.2), 'UpperTorso': (2, 1.6, 1), 'LowerTorso': (2, 0.4, 1)}
    for s, x in (('Left', -1), ('Right', 1)):
        JOINT[s + 'UpperArm'] = ('UpperTorso', (x, 0.563, 0), (-x * 0.5, 0.394, 0)); JOINT[s + 'LowerArm'] = (s + 'UpperArm', (0, -0.334, 0), (0, 0.259, 0)); JOINT[s + 'Hand'] = (s + 'LowerArm', (0, -0.501, 0), (0, 0.125, 0))
        JOINT[s + 'UpperLeg'] = ('LowerTorso', (x * 0.5, -0.2, 0), (0, 0.421, 0)); JOINT[s + 'LowerLeg'] = (s + 'UpperLeg', (0, -0.401, 0), (0, 0.379, 0)); JOINT[s + 'Foot'] = (s + 'LowerLeg', (0, -0.547, 0), (0, 0.102, 0))
        for q, h in (('UpperArm', 1.17), ('LowerArm', 1.05), ('Hand', 0.3), ('UpperLeg', 1.2), ('LowerLeg', 1.2), ('Foot', 0.3)): SIZE[s + q] = (1, h, 1)
    import re
    THICK = {k: (float(a), float(b)) for k, a, b in re.findall(r'(\w+) = \{ ([\d.]+), ([\d.]+) \}', re.search(r'MaxThickness = \{(.*?)\n\t\},', open(ROOT + '/src/server/GameConfig.luau').read(), re.S)[1])}
    def thin(r): a, b = THICK.get(r.replace('Left', '').replace('Right', ''), (9, 9)); return (min(1, a / SIZE[r][0]), 1, min(1, b / SIZE[r][2]))
    for r, (up, a, b) in list(JOINT.items()): JOINT[r] = (up, tuple(p * q for p, q in zip(a, thin(up))) if up else a, tuple(p * q for p, q in zip(b, thin(r))))
    THIN = {r: thin(r) for r in SIZE}
    for r in SIZE: SIZE[r] = tuple(p * q for p, q in zip(SIZE[r], THIN[r]))
    REG = JOINT
    WALK = {'LeftUpperLeg': 38, 'LeftLowerLeg': -20, 'RightUpperLeg': -28, 'RightLowerLeg': -45, 'LeftUpperArm': -35, 'LeftLowerArm': 20, 'RightUpperArm': 35, 'RightLowerArm': 85}
    AX = Matrix([toB(Vector(v)) for v in ((1, 0, 0), (0, 1, 0), (0, 0, 1))]).transposed().to_4x4()
    for o in OBJECTS.values(): o.hide_render = True
    mats = {}
    def material(c, metal=0.0, rough=0.85):
        k = (c, metal, rough)
        if k not in mats:
            m = bpy.data.materials.new('p'); m.use_nodes = True; b = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
            b.inputs['Base Color'].default_value = (*[(v / 255) ** 2.2 for v in c], 1); b.inputs['Metallic'].default_value = metal; b.inputs['Roughness'].default_value = rough; mats[k] = m
        return mats[k]
    def show(name, at, m, scale=(1, 1, 1), rot=None):
        o = OBJECTS[name].copy(); o.data = o.data.copy(); o.hide_render = False; o.data.materials.clear(); o.data.materials.append(m)
        c = DATA[name][1]; p = Vector((c.x * scale[0], c.y * scale[1], c.z * scale[2]))
        w = Matrix.Translation(toB(Vector(at))) @ (rot or Matrix()) @ Matrix.Translation(toB(p)) @ Matrix.Diagonal((scale[0], scale[2], scale[1], 1))
        o.matrix_world = w; bpy.context.scene.collection.objects.link(o)
    INK = (40, 42, 62)
    def fit_show(name, k, r, m, thin, world, B4):  # 게임(ClothingView)과 같은 굵기(Grow)와 소매 길이(SLEEVES)
        arm, leg = 'Arm' in r, 'Leg' in r; g = 1 if r == 'Head' else 1.055 if arm else 1.04 if leg else 1.085
        f, pivot = {'UpperArm': (0.94, 0.72), 'LowerArm': (0.86, -0.5)}[r] if arm and 'Cuff' not in k else (1, 0)
        show(name, (0, 0, 0), m, scale=(thin[0] * g, f, thin[2] * g), rot=B4(world @ Matrix.Translation((0, pivot * (1 - f), 0))))
    def person(dx, pieces, yaw, hand, foot, pose={}, round_head=False):
        def world(r):  # Roblox 좌표에서 부위의 자리
            up, a, b = JOINT[r]; m = world(up) if up else Matrix.Translation((dx, 0, 0)) @ Matrix.Rotation(math.radians(yaw), 4, 'Y')
            return m @ Matrix.Translation(a) @ Matrix.Rotation(math.radians(pose.get(r, 0)), 4, 'X') @ Matrix.Translation([-q for q in b])
        def B4(m): return AX @ m @ AX.inverted()
        for r in REG:
            if not (r == 'Head' or 'Hand' in r or 'Foot' in r): continue
            bpy.ops.mesh.primitive_cube_add(size=1); o = bpy.context.object; s = SIZE[r]
            if r == 'Head' and round_head:  # 옛날부터 쓰인 둥근 통 모양의 머리
                bpy.data.objects.remove(o); bpy.ops.mesh.primitive_cylinder_add(radius=0.6, depth=1.2, vertices=48); o = bpy.context.object
                b = o.modifiers.new('b', 'BEVEL'); b.width = 0.22; b.segments = 5; o.data.materials.append(material((240, 240, 245), 0, 0.6)); o.matrix_world = B4(world(r)); continue
            b = o.modifiers.new('b', 'BEVEL'); b.width = 0.35 if r == 'Head' else 0.14; b.segments = 4; o.data.transform(Matrix.Diagonal((s[0] * 0.94, s[2], s[1], 1)))
            o.data.materials.append(material((240, 240, 245) if r == 'Head' else hand if 'Hand' in r else foot, 0, 0.6)); o.matrix_world = B4(world(r))
        for x in (-0.2, 0.2):
            bpy.ops.mesh.primitive_cube_add(size=1); o = bpy.context.object; o.data.transform(Matrix.Diagonal((0.09, 0.05, 0.2, 1))); o.data.materials.append(material((20, 20, 20)))
            o.matrix_world = B4(world('Head') @ Matrix.Translation((x, 0.07, -0.6)))
        for name, color, mat in pieces:
            k, r, _ = name.split('_')
            if (k in ('Turtle', 'Collar') or k.endswith('Collar') and k != 'ShirtCollar') and any(q[0].startswith(('Scarf', 'Gaiter', 'KnitScarf')) for q in pieces): continue  # 목도리를 하면 목 깃은 숨김 (셔츠 깃은 그대로)
            m = material(rgb(color), 0.55 if mat == 'Metal' else 0, 0.2 if mat == 'Glass' else 0.45 if mat == 'Metal' else 0.75)
            for t in ([r] if r in REG else ['Left' + r, 'Right' + r]): fit_show(name, k, r, m, THIN[t], world(t) @ Matrix.Rotation(pi if t[:4] == 'Left' and k[:4] == 'Side' else 0, 4, 'Y'), B4)
    import re
    D = clothing_designs; rgb = lambda h: tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))
    # 한 벌: 종류의 목록과 등급, 종
    def outfit(kinds, tier, v): return [p for k in kinds for p in D.LOOKS['%s%d%d' % (k, tier, v)]], rgb(D.PAINT['Gloves'][tier - 1][v - 1]), rgb(D.PAINT['Shoes'][tier - 1][v - 1])
    sc = bpy.context.scene; before = set(bpy.data.objects)
    def light():
        l = bpy.data.lights.new('s', 'SUN'); l.energy = 3.2; l.angle = 0.15; o = bpy.data.objects.new('s', l); o.rotation_euler = (math.radians(48), 0, math.radians(-32)); sc.collection.objects.link(o)
        w = bpy.data.worlds.new('w'); w.use_nodes = True; bg = next(n for n in w.node_tree.nodes if n.type == 'BACKGROUND'); bg.inputs[0].default_value = (0.55, 0.68, 0.85, 1); bg.inputs[1].default_value = 0.75; sc.world = w
    light(); cam = bpy.data.objects.new('c', bpy.data.cameras.new('c')); sc.collection.objects.link(cam); sc.camera = cam; cam.data.type = 'ORTHO'
    sc.render.engine = 'CYCLES'; sc.cycles.samples = 24; sc.cycles.use_denoising = True; sc.view_settings.view_transform = 'Standard'
    def shot(file, target, dist, scale, w, h):
        cam.location = target + dist; cam.rotation_euler = (-dist).to_track_quat('-Z', 'Y').to_euler(); cam.data.ortho_scale = scale; sc.render.resolution_x, sc.render.resolution_y = w, h
        sc.render.filepath = ROOT + '/assets/' + file; bpy.ops.render.render(write_still=True)
    base = set(bpy.data.objects)
    HAIR = ('5C3A28', '2C2428', '96603A')
    def dressed(i, tier, v, kinds, yaw=22, pose={}, step=4.4, round_head=False):
        p, hand, foot = outfit(kinds, tier, v); names = {q[0] for q in p}
        if 'Hat' in kinds and 'Balaclava_Head_Main' not in names: p = p + [('Hair_Head_Main' if 'Hood_Head_Main' in names else 'HairLow_Head_Main', HAIR[v - 1], '')]
        if 'Hat' in kinds and 'Hood_Head_Main' not in names: p = [('BalaclavaLow_Head_Main', *q[1:]) if q[0] == 'Balaclava_Head_Main' else q for q in p]
        person(i * step, [q for q in p if not (q[0][:5] == 'Waist' and {'Coat', 'Jumper', 'Shirt'} & set(kinds))], yaw, hand, foot, pose, round_head)
    def clear():
        for o in set(bpy.data.objects) - base: bpy.data.objects.remove(o)
    only = [int(a) for a in sys.argv if a in '12345']
    for tier in only or range(1, 6):  # 등급마다: 외투까지 다 입은 셋, 점퍼 셋 (앞과 뒤)
        for n in range(6): dressed(5 - n, tier, n % 3 + 1, ('Hat', 'Face', 'Neck', 'Coat', 'OuterPants') if n < 3 else ('Hat', 'Jumper', 'OuterPants'), 20 if n < 3 else -20)
        shot('gear_preview_tier%d_front.png' % tier, Vector((11, 0, 0.1)), Vector((0, 20, 5)), 26, 2000, 590)
        shot('gear_preview_tier%d_back.png' % tier, Vector((11, 0, 0.1)), Vector((0, -20, 5)), 26, 2000, 590)
        clear()
        for n in range(6): dressed(5 - n, tier, n % 3 + 1, ('Hat', 'Face') if n < 3 else ('Face', 'Neck', 'Shirt', 'Pants'), 25, {}, 2.4 if n < 9 else 0)
        shot('gear_preview_tier%d_parts.png' % tier, Vector((6, 0, 0.5)), Vector((0, 20, 4)), 15, 2000, 760)
        clear()
    if not only:
        for tier in range(1, 6):
            for v in (1, 2, 3): dressed((tier - 1) * 3 + v - 1, tier, v, ('Hat', 'Face', 'Coat', 'OuterPants'), 90, {'RightUpperArm': 15, 'RightLowerArm': 70, 'LeftUpperLeg': 25, 'LeftLowerLeg': -30}, 3.2)
        shot('gear_preview_side.png', Vector((22.4, 0, 0.1)), Vector((0, 20, 3)), 48, 2400, 330)
        clear()
    g = open(ROOT + '/src/replicated/ItemLooks.luau').read()
    gc = {k: tuple(map(int, v)) for k, *v in re.findall(r'(\w+) = Color3\.fromRGB\((\d+), (\d+), (\d+)\)', g)}
    ROLE = {'Wood': ('WOOD', 0, .7), 'DarkWood': ('DARK_WOOD', 0, .7), 'Steel': ('STEEL', .5, .4), 'Black': ('BLACK', .2, .5), 'Edge': ('EDGE', .5, .25), 'Brass': ('BRASS', .5, .35), 'Leather': ('LEATHER', 0, .9), 'Olive': ('OLIVE', 0, .7)}
    def tool_look(k, role):
        if role in ROLE: n, me_, ro = ROLE[role]; return gc[n], me_, ro
        return {'Glass': (110, 170, 220), 'String': (235, 235, 225), 'Cloth': (100, 78, 56)}[role], 0, .7
    spots = {'Axe': (0, 0, 0), 'Hammer': (2, 0, 0), 'Knife': (3.6, 0, 0), 'Bow': (5.6, 0.6, 0), 'Torch': (7.6, 0, 0), 'FishingRod': (13.5, -1, 0), 'Rifle': (2.5, -3, 0), 'FineRifle': (10, -3.4, 0), 'Pistol': (5.5, -3, 0)}
    side = Matrix.Rotation(math.radians(-90), 4, 'Z') @ Matrix.Rotation(math.radians(0), 4, 'X')
    for n in DATA:
        k = n.split('_')[0]
        if k in spots: c, me_, ro = tool_look(k, n.split('_')[1]); show(n, spots[k], material(c, me_, ro), rot=side)
    shot('gear_preview_tools.png', Vector((6.5, 0, -0.6)), Vector((1, 20, 5)), 18, 1500, 760)

import subprocess; subprocess.run(['python3', ROOT + '/tools/make_item_icons.py'])  # 모델을 PNG 로 바꿔 게임에 적용 (실패해도 모델은 만들어져 있음)
