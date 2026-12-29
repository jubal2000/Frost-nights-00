# 아이템(재료, 치료 도구, 음식, 물고기, 요리)과 곡괭이, 화강암 덩어리의 3D 모델을 Blender 로 만듦
#   실행: /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/make_item_models.py
#   결과: assets/FrostItems.glb (Studio 의 3D Importer 로 가져올 파일), src/replicated/ItemMeshData.luau (모델마다의 크기와 자리)
#         assets/item_preview.png, item_preview_2~4.png (미리보기)
# 대부분의 아이템 모양은 item_shapes.py 에 있음
# FrostGear.glb(옷과 옛 장비)와 따로 가져오므로, 여기만 바꾸면 이 파일만 다시 가져오면 됨
# 좌표는 Roblox 와 같음: 위 +Y, 앞 -Z. 곡괭이는 손이 (0, 0, 0), 나머지는 바닥 가운데가 (0, 0, 0)
# 모델의 이름은 "모양_색". 색은 게임에서 칠함 (곡괭이는 ItemLooks 의 ROLES, 나머지는 ItemLooks 의 COLORS. 미리보기도 거기의 색을 읽음)
import bpy, bmesh, math, random, os, re
from mathutils import Vector, Matrix, noise

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MARK = 'ItemMark_V17'  # 모델을 바꿔 다시 가져와야 하면 숫자를 올리고 GearMeshes 의 PACKS 에 적은 것도 같이 고침
# 모양을 만드는 도구(loft, tube, handle, grip 등)는 make_gear_models.py 의 것을 그대로 씀
source = open(ROOT + '/tools/make_gear_models.py', encoding='utf-8').read()
exec(source[source.index('PARTS = {}'):source.index('# ==== 옷:')])
exec(source[source.index('def handle('):source.index("handle('Axe_Wood'")])

def lathe(name, profile, at=(0, 0, 0), seg=28):  # 돌려 깎은 모양. profile: (높이, 반지름) 들
    loft(name, [[(x + at[0], y + at[1], z + at[2]) for x, y, z in yring(h, r, r, 2, seg=seg)] for h, r in profile])

# 각진 바윗덩이: 찌그러진 공 위의 점들을 감싼 다면체. snow 가 있으면 위를 보는 면에 그 이름으로 눈을 덮음
def rock(name, at, size, seed, points=20, snow=None):
    rnd = random.Random(seed); bm = bmesh.new()
    for i in range(points):  # 공 위에 고르게 뿌린 뒤 조금씩 흔듦
        y = 1 - 2 * (i + 0.5) / points; t = i * 2.39996 + rnd.uniform(-0.3, 0.3); r = math.sqrt(1 - y * y); k = rnd.uniform(0.86, 1.12)
        bm.verts.new((r * cos(t) * k * size[0] / 2, max(-0.75, min(0.8, y * k)) * size[1] / 1.6, r * sin(t) * k * size[2] / 2))
    hull = bmesh.ops.convex_hull(bm, input=bm.verts[:])
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(14), verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(size) * 0.022, segments=1, affect='EDGES')
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:]); bm.normal_update()
    bm.transform(Matrix.Translation(at) @ Matrix.Rotation(rnd.uniform(0, 6), 4, 'Y')); bm.verts.index_update()
    put(name, [v.co.copy() for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces])
    if snow:
        bm.normal_update()
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.y < 0.62], context='FACES')
        if bm.faces:
            top = bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])
            up = [v for v in top['geom'] if isinstance(v, bmesh.types.BMVert)]
            c = sum((v.co for v in up), Vector()) / len(up)
            for v in up: v.co = Vector((c.x + (v.co.x - c.x) * 0.9, v.co.y + 0.2, c.z + (v.co.z - c.z) * 0.9))
            bm.verts.index_update(); put(snow, [v.co.copy() for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces])
    bm.free()

# ==== 곡괭이 ====
handle('Pickaxe_Wood', -0.95, 2.42, 0.1, 0.14, 0.03, 0.5)
grip('Pickaxe_Leather', -0.72, 0.32, 0.135, 0.175, 11)
def pick_y(z): return 2.13 - 0.17 * abs(z) ** 1.75  # 양 끝으로 갈수록 휘어 내려감
def pick(name, stations):  # (z, 너비의 절반, 높이의 절반)
    loft(name, [zring(z, hx, hy, 5, cy=pick_y(z), seg=24) for z, hx, hy in stations][::-1])
# 날과 끝은 모두 둥글고 뭉툭하게 (제작 규칙)
def arc(n=8): return [(sin(pi / 2 * i / n), max(0.16, cos(pi / 2 * i / n))) for i in range(n + 1)]
pick('Pickaxe_Steel', [(0.24 + 0.96 * t, 0.115 + 0.055 * t, 0.175 - 0.085 * t) for t in [1 - i / 12 for i in range(13)]])  # 뒤쪽: 넓적한 날
pick('Pickaxe_Steel', [(-0.24 - 1.05 * t, 0.115 - 0.01 * t, 0.175 - 0.06 * t) for t in [i / 12 for i in range(13)]])  # 앞쪽: 좁은 날
pick('Pickaxe_Edge', [(-1.28 - 0.17 * s, 0.104 * k, 0.114 * k) for s, k in arc()])
pick('Pickaxe_Edge', [(1.19 + 0.15 * s, 0.169 * (0.55 + 0.45 * k), 0.089 * k) for s, k in arc()][::-1])
loft('Pickaxe_Black', [zring(z, a, b, 5, cy=2.12, seg=28) for z, a, b in ((0.3, 0.14, 0.19), (0.26, 0.185, 0.235), (-0.26, 0.185, 0.235), (-0.3, 0.14, 0.19))][::-1])  # 자루를 끼운 가운데
for x in (-1, 1): rbox('Pickaxe_Black', (0.045, 0.62, 0.13), (x * 0.118, 1.68, 0.0), 0.015); [cyl('Pickaxe_Brass', (x * 0.12, y, 0), (x * 0.165, y, 0), 0.035, 0.03, 10) for y in (1.5, 1.72)]
rbox('Pickaxe_Brass', (0.06, 0.08, 0.2), (0, 2.43, 0), 0.02)

# ==== 화강암 ====
for kind, seed, set_ in (
    ('GraniteLump1', 11, [((0.1, 1.75, 0), (4.1, 4.6, 3.7), 'Stone'), ((-1.65, 0.9, 0.75), (2.5, 2.6, 2.4), 'Light'), ((1.7, 0.8, -0.7), (2.3, 2.3, 2.5), 'Dark'), ((0.9, 0.55, 1.7), (1.9, 1.7, 1.5), 'Stone'), ((-0.8, 0.45, -1.75), (1.7, 1.4, 1.3), 'Dark')]),
    ('GraniteLump2', 47, [((-0.7, 1.55, 0.1), (3.4, 4.2, 3.6), 'Stone'), ((1.15, 1.25, 0.2), (2.7, 3.3, 3.0), 'Light'), ((-1.7, 0.6, 1.4), (1.9, 1.7, 1.7), 'Dark'), ((0.3, 0.55, -1.8), (2.1, 1.6, 1.4), 'Stone'), ((2.0, 0.4, 1.4), (1.3, 1.2, 1.3), 'Dark')]),
):
    for i, (at, size, role) in enumerate(set_): rock('%s_%s' % (kind, role), at, size, seed + i * 7, 22 if i < 2 else 15, kind + '_Snow' if i < 2 else None)
rock('Granite_Stone', (0, 0.62, 0), (1.75, 1.5, 1.6), 5, 16)

# ==== 구급상자: 빨간 가방에 하얀 십자 ====
rbox('FirstAidKit_Red', (1.8, 1.16, 0.72), (0, 0.6, 0), 0.13)
rbox('FirstAidKit_Dark', (1.84, 0.07, 0.76), (0, 0.76, 0), 0.03)
for z in (-1, 1):
    rbox('FirstAidKit_White', (0.62, 0.2, 0.05), (0, 0.44, z * 0.365), 0.02); rbox('FirstAidKit_White', (0.2, 0.62, 0.052), (0, 0.44, z * 0.365), 0.02)
for x in (-0.55, 0.55): rbox('FirstAidKit_Metal', (0.17, 0.26, 0.06), (x, 0.76, -0.385), 0.02)
tube('FirstAidKit_Dark', [(-0.36, 1.13, 0), (-0.34, 1.3, 0), (-0.26, 1.37, 0), (0, 1.39, 0), (0.26, 1.37, 0), (0.34, 1.3, 0), (0.36, 1.13, 0)], 0.055, 10)

# ==== 피로회복제: 갈색 병, 상표, 금색 뚜껑 ====
lathe('Tonic_Glass', [(0, 0.3), (0.03, 0.36), (0.1, 0.38), (0.86, 0.38), (0.98, 0.34), (1.08, 0.22), (1.14, 0.17), (1.28, 0.17)])
lathe('Tonic_White', [(0.2, 0.386), (0.21, 0.392), (0.75, 0.392), (0.76, 0.386)])
lathe('Tonic_Red', [(0.36, 0.394), (0.37, 0.4), (0.58, 0.4), (0.59, 0.394)])
lathe('Tonic_Gold', [(1.24, 0.19), (1.26, 0.215), (1.42, 0.215), (1.46, 0.19)], seg=20)

# ==== 후라이팬: 눕혀 놓은 모습 ====
lathe('FryingPan_Dark', [(0, 0.6), (0.04, 0.68), (0.3, 0.86), (0.34, 0.86), (0.32, 0.82), (0.1, 0.65), (0.07, 0.6), (0.068, 0.02)], (0, 0, 0.55), 40)
tube('FryingPan_Dark', [(0, 0.24, -0.22), (0, 0.32, -0.42), (0, 0.37, -0.66)], 0.075, 10, flat=0.6)
tube('FryingPan_Wood', [(0, 0.35, -0.56), (0, 0.38, -0.62), (0, 0.42, -0.95), (0, 0.45, -1.3), (0, 0.45, -1.4)], lambda t: 0.085 + 0.035 * sin(t * pi), 14)
cyl('FryingPan_Metal', (0, 0.51, -1.28), (0, 0.4, -1.28), 0.045, 0.045, 12)

# ==== 밀봉 보존식. 앞(-Z)과 뒤(+Z)에 그림이 있음 ====
def can(shape, r, h, label, band=None):  # 테두리가 솟은 깡통과 종이 상표
    lathe(shape + '_Metal', [(0, r * 0.88), (0.0, r), (0.05, r * 1.03), (0.09, r * 0.97), (h - 0.09, r * 0.97), (h - 0.05, r * 1.03), (h, r), (h, r * 0.9), (h - 0.04, r * 0.86), (h - 0.04, r * 0.5), (h - 0.025, r * 0.46), (h - 0.025, 0.02)])
    lathe(shape + '_' + label, [(0.12, r * 0.98), (0.125, r), (h - 0.125, r), (h - 0.12, r * 0.98)])
    if band: lathe(shape + '_' + band, [(h * 0.7, r * 0.99), (h * 0.7 + 0.005, r * 1.012), (h * 0.82, r * 1.012), (h * 0.82 + 0.005, r * 0.99)])
    tube(shape + '_Metal', [(cos(a) * r * 0.2, h + 0.005, -r * 0.32 + sin(a) * r * 0.26) for a in [2 * pi * i / 14 for i in range(14)]], 0.025, 6, closed=True)  # 따는 고리
    rbox(shape + '_Metal', (r * 0.2, 0.03, r * 0.5), (0, h, -r * 0.62), 0.01)
def both(draw):  # 앞뒤에 같은 그림
    for s in (-1, 1): draw(s)
def dot(name, x, y, z, r, flat=0.05): ball(name, (x, y, z), (r[0], r[1], flat), seg=14)
def pouch(name, w, h, d, seam, at=(0, 0, 0)):  # 세워 둔 봉지: 아래가 도톰하고 위는 눌러 붙임
    loft(name, [yring(at[1] + h * t, w / 2 * k, max(0.02, d / 2 * q), 4, at[0], at[2], 32) for t, k, q in ((0, .93, .72), (.03, 1, .9), (.2, 1, 1), (.45, .98, .86), (.7, .97, .5), (.86, .985, .16), (.88, 1, .06))], wrinkle=0.03, freq=3)
    rbox(seam, (w, h * 0.13, 0.045), (at[0], at[1] + h * 0.94, at[2]), 0.012)

# 참치캔: 납작한 파란 깡통에 물고기
can('TunaCan', 0.58, 0.5, 'Blue')
def fish(s):
    z = s * 0.585; dot('TunaCan_White', -0.03, 0.25, z, (0.17, 0.085)); loft('TunaCan_White', [[(0.1, 0.25 + a, z + b) for a, b in ((-0.02, -0.03), (0.02, -0.03), (0.02, 0.03), (-0.02, 0.03))], [(0.23, 0.25 + a, z + b) for a, b in ((-0.1, -0.05), (0.1, -0.05), (0.1, 0.02), (-0.1, 0.02))]])
both(fish)
# 콩 통조림: 초록 상표에 콩 세 알
can('BeanCan', 0.46, 1.1, 'Green', 'Cream')
both(lambda s: [dot('BeanCan_Brown', x, y, s * 0.455, (0.115, 0.075)) for x, y in ((-0.12, 0.42), (0.12, 0.47), (0.0, 0.27))])
# 과일 통조림: 노란 상표에 복숭아
can('FruitCan', 0.52, 1.2, 'Yellow', 'White')
both(lambda s: (dot('FruitCan_Orange', 0, 0.45, s * 0.515, (0.2, 0.2), 0.07), ball('FruitCan_Green', (0.1, 0.69, s * 0.515), (0.1, 0.045, 0.04), seg=12)))
# 햄 통조림: 모서리가 둥근 네모 깡통
def block(name, w, d, ys, n=5): loft(name, [yring(y, w / 2 * k, d / 2 * k, n, seg=40) for y, k in ys])
block('HamCan_Metal', 1.36, 0.86, [(0, .94), (0.02, 1), (0.07, 1.015), (0.1, .97), (0.68, .97), (0.71, 1.015), (0.76, 1), (0.78, .95), (0.75, .9), (0.75, .1)])
block('HamCan_Navy', 1.36, 0.86, [(0.13, .975), (0.135, .995), (0.645, .995), (0.65, .975)])
both(lambda s: (dot('HamCan_Pink', 0, 0.39, s * 0.425, (0.33, 0.17), 0.05), dot('HamCan_Cream', 0.13, 0.4, s * 0.455, (0.06, 0.05), 0.035)))
tube('HamCan_Metal', [(-0.35, 0.79, 0), (0.12, 0.79, 0), (0.2, 0.79, 0.07), (0.3, 0.79, 0), (0.2, 0.79, -0.07), (0.12, 0.79, 0)], 0.025, 6)  # 따는 열쇠
# 진공포장 육포: 투명한 듯한 밝은 봉지 위로 고기 조각이 도드라짐
rbox('Jerky_Clear', (1.5, 0.1, 1.9), (0, 0.06, 0), 0.03)
for i, (x, z, w, l, a) in enumerate(((-0.42, 0.12, 0.3, 1.15, 6), (-0.05, 0.16, 0.32, 1.2, -5), (0.36, 0.1, 0.32, 1.1, 4))): rbox('Jerky_Meat', (w, 0.13, l), (x, 0.13, z), 0.05, (0, a, 0))
rbox('Jerky_Red', (1.5, 0.05, 0.42), (0, 0.115, -0.7), 0.015); rbox('Jerky_Cream', (0.8, 0.03, 0.12), (0, 0.14, -0.7), 0.01)
for z in (-0.92, 0.92): rbox('Jerky_Clear', (1.56, 0.05, 0.08), (0, 0.06, z), 0.015)
# 건빵: 뜯은 포장에서 비스킷이 보임
rbox('Hardtack_Tan', (1.2, 0.72, 0.95), (-0.18, 0.38, 0), 0.06); rbox('Hardtack_Olive', (0.36, 0.735, 0.965), (-0.3, 0.38, 0), 0.05)
for i in range(4):
    x = 0.46 + i * 0.13; rbox('Hardtack_Biscuit', (0.11, 0.6, 0.8), (x, 0.36 - i * 0.012, 0), 0.03)
for y in (0.2, 0.36, 0.52):
    for z in (-0.22, 0, 0.22): ball('Hardtack_Brown', (0.908, y - 0.036, z), (0.02, 0.035, 0.035), seg=8)
# 딸기잼 병
lathe('JamJar_Jam', [(0, 0.34), (0.03, 0.41), (0.1, 0.44), (0.72, 0.44), (0.82, 0.4), (0.88, 0.34)])
lathe('JamJar_White', [(0.2, 0.442), (0.205, 0.452), (0.6, 0.452), (0.605, 0.442)])
both(lambda s: (loft('JamJar_Red', [[(0.13 * k * cos(a), 0.28 + 0.2 * t, s * 0.45 + 0.04 * k * sin(a)) for a in [2 * pi * i / 14 for i in range(14)]] for t, k in ((0, .15), (.2, .55), (.5, .9), (.75, 1), (1, .6))]), dot('JamJar_Green', 0, 0.5, s * 0.455, (0.09, 0.03), 0.04)))
lathe('JamJar_Red', [(0.86, 0.38), (0.88, 0.41), (1.0, 0.41), (1.04, 0.38)])
# 땅콩버터 병
lathe('PeanutButter_Butter', [(0, 0.4), (0.03, 0.46), (0.1, 0.49), (0.85, 0.49), (0.95, 0.44)])
lathe('PeanutButter_Yellow', [(0.22, 0.492), (0.225, 0.502), (0.72, 0.502), (0.725, 0.492)])
both(lambda s: [dot('PeanutButter_Brown', 0, y, s * 0.5, (r, r), 0.05) for y, r in ((0.4, 0.105), (0.55, 0.09), (0.475, 0.07))])
lathe('PeanutButter_Blue', [(0.93, 0.44), (0.95, 0.475), (1.12, 0.475), (1.16, 0.44)])
# 레토르트 스튜: 세워 둔 은박 봉지에 그릇 그림
pouch('RetortStew_Orange', 1.3, 1.65, 0.62, 'RetortStew_Silver')
both(lambda s: (dot('RetortStew_Cream', 0, 0.62, s * 0.285, (0.42, 0.34), 0.05), dot('RetortStew_Brown', 0, 0.66, s * 0.315, (0.3, 0.17), 0.04), [dot('RetortStew_Red', x, y, s * 0.345, (0.05, 0.05), 0.03) for x, y in ((-0.12, 0.68), (0.08, 0.63), (0.14, 0.73))]))
# 전투식량: 끈으로 묶은 국방색 상자
rbox('FieldRation_Olive', (1.9, 0.62, 1.35), (0, 0.32, 0), 0.07)
for x in (-0.55, 0.55): rbox('FieldRation_Tan', (0.16, 0.65, 1.38), (x, 0.32, 0), 0.03)
rbox('FieldRation_Cream', (0.72, 0.04, 0.6), (0, 0.63, 0), 0.015); rbox('FieldRation_Dark', (0.5, 0.03, 0.07), (0, 0.648, -0.12), 0.01); rbox('FieldRation_Dark', (0.5, 0.03, 0.07), (0, 0.648, 0.04), 0.01)
for x in (-0.55, 0.55): rbox('FieldRation_Metal', (0.24, 0.05, 0.2), (x, 0.65, -0.35), 0.015)

OLD = set(PARTS)
exec(compile(open(ROOT + '/tools/item_shapes.py', encoding='utf-8').read(), 'item_shapes.py', 'exec'))

# ==== 모델로 만들기 ====
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
def toB(v): return Vector((v.x, -v.z, v.y))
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
    me.polygons.foreach_set('use_smooth', [True] * len(me.polygons)); me.set_sharp_from_angle(angle=math.radians(12 if 'Granite' in name or 'Slate' in name or 'Coal' in name else 42))
    OBJECTS[name] = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(OBJECTS[name])
# 방향을 알아내는 표식
for name, at in ((MARK, (0, 0, 0)), ('ItemMark_X', (6, 0, 0)), ('ItemMark_Y', (0, 6, 0))):
    me = bpy.data.meshes.new(name); bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1); bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me); ob.location = toB(Vector(at) + Vector((0, 0, -12))); bpy.context.scene.collection.objects.link(ob); OBJECTS[name] = ob
for i, name in enumerate(sorted(DATA)):
    OBJECTS[name].location = toB(Vector(((i % 16) * 6, 0, (i // 16) * 7)))
mat = bpy.data.materials.new('Plain')
for o in OBJECTS.values(): o.data.materials.append(mat)
tris = {n: len(OBJECTS[n].data.polygons) for n in DATA}
assert all(re.fullmatch(r'[A-Za-z0-9]+_[A-Za-z]+', n) for n in DATA)
print('모델', len(DATA), '삼각형', sum(tris.values()), '최대', max(tris.items(), key=lambda t: t[1]))
bpy.ops.export_scene.gltf(filepath=ROOT + '/assets/FrostItems.glb', export_format='GLB', export_yup=True, export_animations=False, export_cameras=False, export_lights=False)
with open(ROOT + '/src/replicated/ItemMeshData.luau', 'w') as f:
    f.write('-- ReplicatedStorage -> ItemMeshData (ModuleScript)\n-- 로컬 파일: src/replicated/ItemMeshData.luau\n--\n-- tools/make_item_models.py 가 만듦. 직접 고치지 않음\n-- assets/FrostItems.glb 에 든 모델마다의 { 크기, 기준점(곡괭이는 손, 나머지는 바닥의 가운데)에서 모델 가운데까지 }. 쓰는 곳은 GearMeshes\n\nlocal V = Vector3.new\nreturn {\n')
    for n in sorted(DATA):
        s, c = DATA[n]; f.write('\t%s = { V(%.4f, %.4f, %.4f), V(%.4f, %.4f, %.4f) },\n' % (n, *s, *c))
    f.write('}\n')

# ==== 미리보기 ====
LOOK = {'Wood': (126, 88, 56), 'Leather': (92, 60, 40), 'Steel': (150, 158, 168), 'Edge': (206, 212, 220), 'Black': (44, 47, 52), 'Brass': (190, 154, 88),
    'Stone': (150, 141, 140), 'Light': (172, 160, 156), 'Dark': (118, 112, 114), 'Snow': (236, 243, 250), 'Red': (196, 48, 44), 'White': (240, 240, 236), 'Metal': (176, 182, 190), 'Glass': (122, 66, 26), 'Gold': (214, 172, 74)}
import runpy; runpy.run_path(ROOT + '/tools/make_icon_bounds.py')  # 아이템 그림의 범위
SPOT = {'Pickaxe': (0, 0.95, 0), 'GraniteLump1': (4.6, 0, 0), 'GraniteLump2': (10.4, 0, 0), 'Granite': (14.4, 0, 0), 'FirstAidKit': (16.8, 0, 0), 'Tonic': (18.7, 0, 0), 'FryingPan': (20.6, 0, 0),
    'TunaCan': (0, 0, 7), 'BeanCan': (2, 0, 7), 'FruitCan': (4, 0, 7), 'HamCan': (6.2, 0, 7), 'Jerky': (8.7, 0, 7), 'Hardtack': (11.2, 0, 7), 'JamJar': (13.4, 0, 7), 'PeanutButter': (15.3, 0, 7), 'RetortStew': (17.5, 0, 7), 'FieldRation': (20.2, 0, 7)}
lua = open(ROOT + '/src/replicated/ItemLooks.luau', encoding='utf-8').read(); lua = lua[lua.index('local COLORS'):]
COLOR = {k: (int(r), int(g), int(b)) for k, r, g, b in re.findall(r'(\w+) = look\((\d+), (\d+), (\d+)', lua[:lua.index('local GRANITE')])}
new = []  # item_shapes.py 의 아이템은 파일에 적은 순서대로 늘어놓음
for n in PARTS:
    k = n.split('_')[0]
    if n not in OLD and k not in new: new.append(k)
COLS = 9
for i, k in enumerate(new): SPOT[k] = ((i % COLS) * 3.6, 0, 60 + (i // COLS) * 4.6)
for n, (size, c) in DATA.items():
    shape, role = n.split('_'); o = OBJECTS[n]; dark = COLOR[role] if shape not in ('Pickaxe', 'Granite', 'GraniteLump1', 'GraniteLump2') else LOOK[role]
    m = bpy.data.materials.new(n); m.use_nodes = True; b = next(x for x in m.node_tree.nodes if x.type == 'BSDF_PRINCIPLED')
    b.inputs['Base Color'].default_value = (*[(v / 255) ** 2.2 for v in dark], 1); b.inputs['Roughness'].default_value = 0.35 if role in ('Steel', 'Edge', 'Glass', 'Gold', 'Metal') else 0.8
    b.inputs['Metallic'].default_value = 0.5 if role in ('Steel', 'Edge', 'Brass', 'Gold', 'Metal') else 0
    o.data.materials.clear(); o.data.materials.append(m)
    turn = Matrix.Rotation(math.radians(-68 if shape == 'Pickaxe' else 150 if shape == 'FryingPan' else 35 if shape in new else 18), 4, 'Z')
    o.matrix_world = Matrix.Translation(toB(Vector(SPOT[shape]))) @ turn @ Matrix.Translation(toB(c))
for k in (MARK, 'ItemMark_X', 'ItemMark_Y'): OBJECTS[k].hide_render = True
bpy.ops.mesh.primitive_plane_add(size=400); floor = bpy.context.object
fm = bpy.data.materials.new('floor'); fm.use_nodes = True; next(x for x in fm.node_tree.nodes if x.type == 'BSDF_PRINCIPLED').inputs['Base Color'].default_value = (0.42, 0.5, 0.62, 1); floor.data.materials.append(fm)
sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN')); sun.data.energy = 3.2; sun.rotation_euler = (0.8, 0.25, 0.5); bpy.context.scene.collection.objects.link(sun)
scene = bpy.context.scene; scene.world = scene.world or bpy.data.worlds.new('w'); scene.world.use_nodes = True
next(x for x in scene.world.node_tree.nodes if x.type == 'BACKGROUND').inputs[0].default_value = (0.6, 0.7, 0.85, 1); next(x for x in scene.world.node_tree.nodes if x.type == 'BACKGROUND').inputs[1].default_value = 0.6
cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); cam.data.type = 'ORTHO'; cam.data.ortho_scale = 25; scene.collection.objects.link(cam); scene.camera = cam
look = Vector((10, -3.5, 1.2)); cam.location = look + Vector((0, -30, 13)); cam.rotation_euler = (look - cam.location).to_track_quat('-Z', 'Y').to_euler()
scene.render.resolution_x, scene.render.resolution_y = 2000, 780
scene.render.engine = 'CYCLES'; scene.cycles.samples = 32; scene.view_settings.view_transform = 'Standard'
scene.render.filepath = ROOT + '/assets/item_preview.png'; bpy.ops.render.render(write_still=True)

for page in range(3):  # 세 줄씩 한 장
    rows = [r for r in range(page * 3, page * 3 + 3)]; look = Vector(((COLS - 1) * 1.8, -(60 + (page * 3 + 1) * 4.6), 0.2)); cam.data.ortho_scale = COLS * 3.7
    cam.location = look + Vector((0, -30, 26)); cam.rotation_euler = (look - cam.location).to_track_quat('-Z', 'Y').to_euler()
    scene.render.resolution_x, scene.render.resolution_y = 2000, 640
    scene.render.filepath = ROOT + '/assets/item_preview_%d.png' % (page + 2); bpy.ops.render.render(write_still=True)

import subprocess; subprocess.run(['python3', ROOT + '/tools/make_item_icons.py'])  # 모델을 PNG 로 바꿔 게임에 적용 (실패해도 모델은 만들어져 있음)
