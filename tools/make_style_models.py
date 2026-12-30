# 꾸미기 옷(유료)의 3D 모델과 텍스처를 Blender 로 만듦
#   실행: /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/make_style_models.py
#   결과: assets/FrostStyle.glb (Studio 의 3D Importer 로 가져올 파일), src/replicated/StyleMeshData.luau (모델의 크기와 자리, 옷마다 쓰는 모양)
#         assets/style_icons/세트.png (게임패스를 만들 때 올릴 512픽셀 그림), assets/style_preview.png (모두 모은 미리보기)
#   옵션(-- 뒤에): preview 만 (glb 와 데이터는 그대로 두고 그림만), S01 P03 ... (그 세트만 미리보기)
# 모양은 style_shapes.py, 색과 무늬는 style_designs.py. 바꾸면 아래 MARK 와 GearMeshes 의 Style 의 Version 을 함께 올리고 glb 를 다시 가져와야 함
# 텍스처는 세트마다 두 장(Top: 윗옷, Low: 나머지). glb 안에서는 작은 네모(Sheet_세트_Top)가 한 장씩 들고 있고, 게임이 옷의 모델에 옮겨 붙임
import os, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
base = open(ROOT + '/tools/make_gear_models.py', encoding='utf-8').read(); base = base[:base.index('# ==== 옷: 모양은')].replace('__file__', repr(ROOT + '/tools/make_gear_models.py')); exec(compile(base, 'make_gear_models.py', 'exec'))  # loft, tube 같은 도구
MARK = 'StyleMark_V1'
exec(compile(open(ROOT + '/tools/style_shapes.py', encoding='utf-8').read(), 'style_shapes.py', 'exec'))
exec(compile(open(ROOT + '/tools/style_designs.py', encoding='utf-8').read(), 'style_designs.py', 'exec'))
import re, tempfile, types
ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []; ONLY = [a for a in ARGS if a in SETS]; ONLY_PREVIEW = 'preview' in ARGS or bool(ONLY)
used = {g for s in SETS.values() for gs in s['slots'].values() for g in gs}
if used - set(GEO): sys.exit('만들지 않은 모양: %s' % (used - set(GEO)))
print('쓰지 않아서 뺀 모양', set(GEO) - used)
PADDING = 4  # 자리의 가장자리를 이만큼 번지게 해서 이음매가 보이지 않게 함

def evaluate(part, fn, U, V): x, y, z = fn(U, V); return np.stack(np.broadcast_arrays(x, y, z), -1).astype(float)
def direction(P, axis):  # 면의 방향: 바깥을 보면 1
    du = np.gradient(P, axis=1); dv = np.gradient(P, axis=0); n = np.cross(dv, du); a = np.stack(np.broadcast_arrays(*axis((P[..., 0], P[..., 1], P[..., 2]))), -1) if axis else np.stack([P[..., 0].mean(1, keepdims=True) * np.ones_like(P[..., 0]), P[..., 1], P[..., 2].mean(1, keepdims=True) * np.ones_like(P[..., 0])], -1)
    return n, (1 if (n * (P - a)).sum() > 0 else -1)
def blur(a, k):  # 상자 흐림 (가로는 이어짐)
    for axis, mode in ((1, 'wrap'), (0, 'edge')):
        p = np.pad(a, [(k, k) if i == axis else (0, 0) for i in range(a.ndim)], mode); c = np.cumsum(p, axis=axis); z = np.zeros_like(np.take(c, [0], axis)); c = np.concatenate([z, c], axis); n = a.shape[axis]; a = (np.take(c, range(2 * k + 1, 2 * k + 1 + n), axis) - np.take(c, range(0, n), axis)) / (2 * k + 1)
    return a

# ==== 텍스처 굽기 ====
CACHE = {}
def texel(geo_, region, part, fn, axis):  # 자리의 픽셀마다의 위치, 법선, 음영
    key = (geo_, region, part)
    if key in CACHE: return CACHE[key]
    _, x0, y0, x1, y1 = RECT[part]; w, h = x1 - x0 - 2 * PADDING, y1 - y0 - 2 * PADDING
    U, V = np.meshgrid((np.arange(w) + 0.5) / w, 1 - (np.arange(h) + 0.5) / h); limb = getattr(fn, 'limb', None) if part in SPAN else None; s = None; inside = None
    if limb:
        r, ya, yb, lip = limb; lo, hi = SPAN[part]; s = lo + (hi - lo) * (1 - V); y = limb_s(0, r) - s; t = (y - ya) / (yb - ya); V = lip + (1 - lip) * clip(t, 0.0, 1.0); inside = s
    P = evaluate(part, fn, U, V); n, sign = direction(P, axis); n = n * sign; n = n / (np.linalg.norm(n, axis=-1, keepdims=True) + 1e-9)
    flat = P.copy(); rough = blur(P, 7); cav = ((rough - P) * n).sum(-1); wide = ((blur(P, 26) - P) * n).sum(-1)  # 오목한 곳은 양수
    cav = cav - np.median(cav); wide = wide - np.median(wide); L = np.array([0.32, 0.80, -0.50]); L /= np.linalg.norm(L); lam = (n * L).sum(-1); soft = (blur(n, 30) * L).sum(-1); fold = lam - soft
    sh = 0.93 + 0.10 * soft + 0.34 * np.tanh(fold * 2.0) - clip(cav * 16, -0.12, 0.34) - clip(wide * 2.2, -0.08, 0.16); sh = sh + 0.09 * (smooth(-0.05, 0.05, fold) - 0.5) - 0.13 * smooth(0.10, 0.18, -fold)  # 만화처럼 또렷한 그늘
    c = types.SimpleNamespace(x=P[..., 0], y=P[..., 1], z=P[..., 2], U=U, V=V, n=n, limb=bool(limb), s=limb_s(P[..., 1], region) if limb or region in ('LowerArm', 'UpperArm', 'UpperLeg', 'LowerLeg') else None, shade=clip(sh, 0.42, 1.28), region=region, w=w, h=h)
    CACHE[key] = c; return c
KNEE = {'leg': 0.822, 'sock': 0.822, 'arm': 0.728}
def bake(id, sheet):
    d = SETS[id]; img = np.ones((S, S, 3)) * 0.13; done = set()
    for geos in d['slots'].values():
        for g in geos:
            for region, pieces in GEO[g].items():
                for kind, part, *rest in pieces:
                    if kind != 'surf' or RECT[part][0] != sheet: continue
                    fn, nu, nv, axis = rest; limb = part in SPAN and hasattr(fn, 'limb'); key = (part, region if limb else '')
                    if key in done: continue
                    done.add(key); painter = d[sheet].get(part)
                    if painter is None: sys.exit('%s: %s 의 무늬가 없음 (%s)' % (id, part, g))
                    c = texel(g, region, part, fn, axis); color = painter(c); sh = c.shade[..., None]; out = color * sh + 0.10 * clip(sh - 0.96) * (1 - color); out = clip(out)
                    _, x0, y0, x1, y1 = RECT[part]; out = np.pad(out, ((PADDING, PADDING), (PADDING, PADDING), (0, 0)), 'edge')
                    if limb:  # 윗부분과 아랫부분을 관절에서 이음
                        lo, hi = SPAN[part]; cut = int((KNEE[part] - lo) / (hi - lo) * (y1 - y0))
                        if region.startswith('Upper'): img[y0:y0 + cut, x0:x1] = out[:cut]
                        else: img[y0 + cut:y1, x0:x1] = out[cut:]
                    else: img[y0:y1, x0:x1] = out
    for i, role in enumerate(ROLES):  # 작은 부품의 색 칸: 위가 조금 밝음
        g = np.linspace(1.12, 0.80, 64)[:, None, None]; img[960:1024, i * 64:i * 64 + 64] = clip(rgb(d[sheet + 'Roles'][role]) * g)
    return img

# ==== 모델 ====
def swatch_uv(role, h): i = ROLES.index(role); return ((i * 64 + 32) / S, 1 - (960 + 8 + 48 * (1 - h)) / S)
def build(g, region, side):  # 돌려주는 값: 꼭짓점, 면, 면의 꼭짓점마다의 UV
    verts, faces, uvs, sheet = [], [], [], set()
    for kind, part, *rest in GEO[g][region]:
        start = len(verts)
        if kind == 'surf':
            fn, nu, nv, axis = rest; name, x0, y0, x1, y1 = RECT[part]; sheet.add(name); U, V = np.meshgrid(np.linspace(0, 1, nu + 1), np.linspace(0, 1, nv + 1)); limb = getattr(fn, 'limb', None)
            if limb and limb[3]: V = np.concatenate([np.array([0.0, limb[3]]), np.linspace(limb[3], 1, nv)[1:]])[:, None] * np.ones((1, nu + 1))
            P = evaluate(part, fn, U, V); fine = np.meshgrid(np.linspace(0, 1, 97), np.linspace(0, 1, 65)); _, sign = direction(evaluate(part, fn, *fine), axis)
            a, b = (x0 + PADDING) / S, (x1 - PADDING) / S; top, low_ = 1 - (y0 + PADDING) / S, 1 - (y1 - PADDING) / S; tu = a + (b - a) * U; tv = low_ + (top - low_) * V
            if part in SPAN and limb: lo, hi = SPAN[part]; tv = top - (top - low_) * clip((limb_s(P[..., 1], region) - lo) / (hi - lo))
            verts += [Vector(p) for p in P.reshape(-1, 3)]; T = np.stack([tu, tv], -1)
            for j in range(P.shape[0] - 1):
                for i in range(nu):
                    q = [(j, i), (j + 1, i), (j + 1, i + 1), (j, i + 1)]
                    if sign < 0: q = q[::-1]
                    for tri in ((0, 1, 2), (0, 2, 3)):
                        k = [q[m] for m in tri]; p3 = [P[m] for m in k]
                        if np.linalg.norm(np.cross(p3[1] - p3[0], p3[2] - p3[0])) < 1e-9: continue
                        faces.append(tuple(start + jj * (nu + 1) + ii for jj, ii in k)); uvs.append([tuple(T[m]) for m in k])
        else:
            vs, fs = rest; sheet.add('Top' if g in TOPS else 'Low'); bm = bmesh.new(); made = [bm.verts.new(v) for v in vs]; bm.verts.index_update()
            for f in fs:
                try: bm.faces.new([made[i] for i in f])
                except ValueError: pass
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:]); bmesh.ops.triangulate(bm, faces=bm.faces[:]); lo, hi = vs[:, 1].min(), vs[:, 1].max(); verts += [v.co.copy() for v in bm.verts]
            for f in bm.faces: faces.append(tuple(start + v.index for v in f.verts)); uvs.append([swatch_uv(part, (v.co.y - lo) / (hi - lo + 1e-6)) for v in f.verts])
            bm.free()
    if side == 'Left': verts = [Vector((-v.x, v.y, v.z)) for v in verts]; faces = [f[::-1] for f in faces]; uvs = [u[::-1] for u in uvs]
    assert len(sheet) == 1, (g, region, sheet); return verts, faces, uvs, sheet.pop()
TOPS = {g for s in SETS.values() for g in s['slots']['Top']}
def toB(v): return Vector((v.x, -v.z, v.y))
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
OBJECTS, DATA, SHEET = {}, {}, {}
want = {g for i in (ONLY or SETS) for gs in SETS[i]['slots'].values() for g in gs}
for g in sorted(want):
    for region in GEO[g]:
        for side in (('Left', 'Right') if region[:5] in ('Upper', 'Lower') and 'Torso' not in region or region == 'Foot' else ('',)):
            verts, faces, uvs, sheet = build(g, region, side); name = 'St%s_%s_%s' % (g, side + region, sheet)
            lo = Vector([min(v[k] for v in verts) for k in range(3)]); hi = Vector([max(v[k] for v in verts) for k in range(3)]); center = (lo + hi) / 2; DATA[name] = (hi - lo, center)
            me = bpy.data.meshes.new(name); me.from_pydata([toB(v - center) for v in verts], [], faces); layer = me.uv_layers.new(name='UVMap'); flat = [q for u in uvs for p in u for q in p]; assert len(flat) == len(me.loops) * 2; layer.data.foreach_set('uv', flat)
            bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4); bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=bm.edges[:]); bmesh.ops.triangulate(bm, faces=bm.faces[:]); bm.to_mesh(me); bm.free()
            me.polygons.foreach_set('use_smooth', [True] * len(me.polygons)); me.set_sharp_from_angle(angle=math.radians(50)); ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob); OBJECTS[name] = ob
for i in (ONLY or SETS): print(i, sum(len(o.data.polygons) for gs in SETS[i]['slots'].values() for g in gs for n, o in OBJECTS.items() if n.startswith('St%s_' % g)), end='  ')
print('\n모델', len(DATA), '삼각형', sum(len(o.data.polygons) for o in OBJECTS.values()), '최대', max((len(o.data.polygons), n) for n, o in OBJECTS.items()))

FOLDER = tempfile.mkdtemp(); MATERIAL = {}
for id in (ONLY or SETS):
    for sheet in ('Top', 'Low'):
        img = bake(id, sheet); name = '%s_%s' % (id, sheet); image = bpy.data.images.new(name, S, S, alpha=False); image.colorspace_settings.name = 'sRGB'
        px = np.ones((S, S, 4), 'f4'); px[..., :3] = np.round(img[::-1] * 255) / 255; image.pixels.foreach_set(px.ravel()); image.filepath_raw = '%s/%s.png' % (FOLDER, name); image.file_format = 'PNG'; image.save(); image = bpy.data.images.load(image.filepath_raw); image.name = name + '_Texture'
        m = bpy.data.materials.new(name); m.use_nodes = True; b = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'); t = m.node_tree.nodes.new('ShaderNodeTexImage'); t.image = image; m.node_tree.links.new(t.outputs['Color'], b.inputs['Base Color']); b.inputs['Roughness'].default_value = 0.85; MATERIAL[name] = m
    print('칠함', id, flush=True)

if not ONLY_PREVIEW:
    sheets = []
    for i, (name, m) in enumerate(MATERIAL.items()):  # 텍스처를 들고 있는 네모
        me = bpy.data.meshes.new('Sheet_' + name); bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1, calc_uvs=True); bm.to_mesh(me); bm.free(); me.materials.append(m); ob = bpy.data.objects.new('Sheet_' + name, me); ob.location = toB(Vector((i % 12 * 2, 0, -12 - i // 12 * 2))); bpy.context.scene.collection.objects.link(ob); sheets.append(ob)
    marks = []
    for name, at in ((MARK, (0, 0, 0)), ('StyleMark_X', (6, 0, 0)), ('StyleMark_Y', (0, 6, 0)), ('StyleMark_Z', (0, 0, 6))):
        me = bpy.data.meshes.new(name); bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1); bm.to_mesh(me); bm.free(); ob = bpy.data.objects.new(name, me); ob.location = toB(Vector(at) + Vector((0, 0, -30))); bpy.context.scene.collection.objects.link(ob); marks.append(ob)
    for i, name in enumerate(sorted(DATA)): OBJECTS[name].location = toB(Vector(((i % 12) * 5, 0, (i // 12) * 5)))
    gray = bpy.data.materials.new('Plain')
    for o in list(OBJECTS.values()) + marks: o.data.materials.append(gray)
    bpy.ops.export_scene.gltf(filepath=ROOT + '/assets/FrostStyle.glb', export_format='GLB', export_yup=True, export_animations=False, export_cameras=False, export_lights=False)
    for o in sheets + marks: bpy.data.objects.remove(o)
    with open(ROOT + '/src/replicated/StyleMeshData.luau', 'w', encoding='utf-8') as f:
        f.write('-- ReplicatedStorage -> StyleMeshData (ModuleScript)\n-- 로컬 파일: src/replicated/StyleMeshData.luau\n--\n-- tools/make_style_models.py 가 만듦. 직접 고치지 않음\n-- Meshes: assets/FrostStyle.glb 에 든 모델마다의 { 크기, 몸 부위의 가운데에서 모델 가운데까지 }\n-- Sheets: 텍스처를 들고 있는 네모의 이름 (Sheet_세트_장)\n-- Looks: 세트와 칸마다 입힐 모델들\n\nlocal V = Vector3.new\nreturn {\n\tMeshes = {\n')
        for n in sorted(DATA): s, c = DATA[n]; f.write('\t\t%s = { V(%.4f, %.4f, %.4f), V(%.4f, %.4f, %.4f) },\n' % (n, *s, *c))
        f.write('\t} :: { [string]: { Vector3 } },\n\tSheets = { %s },\n\tLooks = {\n' % ', '.join('"Sheet_%s"' % n for n in MATERIAL))
        for id, d in SETS.items():
            f.write('\t\t%s = {\n' % id)
            for slot, geos in d['slots'].items(): f.write('\t\t\t%s = { %s },\n' % (slot, ', '.join('"%s"' % n for g in geos for n in sorted(DATA) if n.startswith('St%s_' % g))))
            f.write('\t\t},\n')
        f.write('\t} :: { [string]: { [string]: { string } } },\n}\n')

# ==== 미리보기: 게임(ClothingView)과 같은 방법으로 표준 몸에 입힘 ====
JOINT = {'LowerTorso': (None, (0, 0, 0), (0, 0.2, 0)), 'UpperTorso': ('LowerTorso', (0, 0.2, 0), (0, -0.8, 0)), 'Head': ('UpperTorso', (0, 0.8, 0), (0, -0.6, 0))}; SIZE = {'Head': (1.2, 1.2, 1.2), 'UpperTorso': (2, 1.6, 1), 'LowerTorso': (2, 0.4, 1)}
for s, x in (('Left', -1), ('Right', 1)):
    JOINT[s + 'UpperArm'] = ('UpperTorso', (x, 0.563, 0), (-x * 0.5, 0.394, 0)); JOINT[s + 'LowerArm'] = (s + 'UpperArm', (0, -0.334, 0), (0, 0.259, 0)); JOINT[s + 'Hand'] = (s + 'LowerArm', (0, -0.501, 0), (0, 0.125, 0)); JOINT[s + 'UpperLeg'] = ('LowerTorso', (x * 0.5, -0.2, 0), (0, 0.421, 0)); JOINT[s + 'LowerLeg'] = (s + 'UpperLeg', (0, -0.401, 0), (0, 0.379, 0)); JOINT[s + 'Foot'] = (s + 'LowerLeg', (0, -0.547, 0), (0, 0.102, 0))
    for q, h in (('UpperArm', 1.17), ('LowerArm', 1.05), ('Hand', 0.3), ('UpperLeg', 1.2), ('LowerLeg', 1.2), ('Foot', 0.3)): SIZE[s + q] = (1, h, 1)
THICK = {k: (float(a), float(b)) for k, a, b in re.findall(r'(\w+) = \{ ([\d.]+), ([\d.]+) \}', re.search(r'MaxThickness = \{(.*?)\n\t\},', open(ROOT + '/src/server/GameConfig.luau', encoding='utf-8').read(), re.S)[1])}
THIN = {}
for r in SIZE: a, b = THICK.get(r.replace('Left', '').replace('Right', ''), (9, 9)); THIN[r] = (min(1, a / SIZE[r][0]), 1, min(1, b / SIZE[r][2]))
for r, (up, a, b) in list(JOINT.items()): JOINT[r] = (up, tuple(p * q for p, q in zip(a, THIN[up])) if up else a, tuple(p * q for p, q in zip(b, THIN[r])))
AX = Matrix([toB(Vector(v)) for v in ((1, 0, 0), (0, 1, 0), (0, 0, 1))]).transposed().to_4x4()
for o in OBJECTS.values(): o.hide_render = True
def color_material(c):
    m = bpy.data.materials.new('p'); m.use_nodes = True; next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED').inputs['Base Color'].default_value = (*[v ** 2.2 for v in rgb(c)], 1); return m
SKIN, EYE, HAIR = color_material('F2D3BC'), color_material('1D1D21'), color_material('3A2A26'); extra = []
def person(id, dx, yaw, pose):
    def world(r): up, a, b = JOINT[r]; m = world(up) if up else Matrix.Translation((dx, 0, 0)) @ Matrix.Rotation(math.radians(yaw), 4, 'Y'); return m @ Matrix.Translation(a) @ Matrix.Rotation(math.radians(pose.get(r, 0)), 4, 'X') @ Matrix.Translation([-q for q in b])
    def cube(r, size, at, mat, bevel): bpy.ops.mesh.primitive_cube_add(size=1); o = bpy.context.object; o.data.transform(Matrix.Diagonal((size[0], size[2], size[1], 1))); b = o.modifiers.new('b', 'BEVEL'); b.width = bevel; b.segments = 5; o.data.materials.append(mat); o.matrix_world = AX @ (world(r) @ Matrix.Translation(at)) @ AX.inverted(); extra.append(o)
    slots = SETS[id]['slots']; names = [n for gs in slots.values() for g in gs for n in DATA if n.startswith('St%s_' % g)]; skirt_ = any(g in ('Pleated', 'DenimSkirt', 'Ruffle') for g in slots['Bottom']); short = any(g in ('Tee', 'TeeCrop', 'Shirt') for g in slots['Top'])
    for r in SIZE:
        show = r == 'Head' or 'Hand' in r or (short and 'LowerArm' in r) or (skirt_ and 'UpperLeg' in r and 'Tights' not in slots.get('Legs', []))
        if show: s = SIZE[r]; cube(r, [s[i] * THIN[r][i] * 0.96 for i in range(3)], (0, 0, 0), SKIN, 0.3 if r == 'Head' else 0.12)
    for x in (-0.2, 0.2): cube('Head', (0.09, 0.2, 0.04), (x, 0.07, -0.585), EYE, 0.01)
    long_ = not skirt_; boots = tuple('St%s_' % g for q in ('Shoes', 'Legs') for g in slots.get(q, []))
    for n in names:
        if long_ and 'LowerLeg' in n and n.startswith(boots): continue  # 긴 바지 안에 들어간 부츠
        _, r, sheet = n.split('_'); o = OBJECTS[n].copy(); o.data = o.data.copy(); o.hide_render = False; o.data.materials.clear(); o.data.materials.append(MATERIAL['%s_%s' % (id, sheet)]); c = DATA[n][1]; t = THIN[r]; f, pivot = (0.94, 0.72) if 'UpperArm' in r else (0.86, -0.5) if 'LowerArm' in r else (1, 0)
        if n.split('_')[0] in ('StPleated', 'StDenimSkirt', 'StRuffle'): f, pivot = (0.8, 0.2) if r == 'LowerTorso' else (0.65, 0.62)  # StyleCatalog 의 SkirtLength, ShortsLength
        w = AX @ (world(r) @ Matrix.Translation((0, pivot * (1 - f), 0)) @ Matrix.Diagonal((t[0], f, t[2], 1)) @ Matrix.Translation(c)) @ AX.inverted(); o.matrix_world = w; bpy.context.scene.collection.objects.link(o); extra.append(o)
sc = bpy.context.scene
for power, angle in ((2.1, (48, 0, 150)), (0.8, (60, 0, -60))): l = bpy.data.lights.new('s', 'SUN'); l.energy = power; l.angle = 0.2; o = bpy.data.objects.new('s', l); o.rotation_euler = [math.radians(a) for a in angle]; sc.collection.objects.link(o)
w = bpy.data.worlds.new('w'); w.use_nodes = True; bg = next(n for n in w.node_tree.nodes if n.type == 'BACKGROUND'); bg.inputs[0].default_value = (0.93, 0.95, 1, 1); bg.inputs[1].default_value = 0.62; sc.world = w
cam = bpy.data.objects.new('c', bpy.data.cameras.new('c')); sc.collection.objects.link(cam); sc.camera = cam; cam.data.type = 'ORTHO'; sc.render.engine = 'CYCLES'; sc.cycles.samples = 24; sc.cycles.use_denoising = True; sc.view_settings.view_transform = 'Standard'
def shot(path, target, dist, scale, wide, high, clear=False): cam.location = target + dist; cam.rotation_euler = (-dist).to_track_quat('-Z', 'Y').to_euler(); cam.data.ortho_scale = scale; sc.render.film_transparent = clear; sc.render.resolution_x, sc.render.resolution_y = wide, high; sc.render.filepath = path; bpy.ops.render.render(write_still=True)
def reset():
    for o in extra: bpy.data.objects.remove(o)
    extra.clear()
FRONT, BACK = Vector((0, 20, 3)), Vector((0, -20, 3)); POSE = {'LeftUpperArm': 4, 'RightUpperArm': -4}
CLOSE = 'close' in ARGS
ids = ONLY or list(SETS); OUT = ROOT + '/assets/' if not ONLY else os.environ.get('STYLE_OUT', FOLDER) + '/'
for row in range(0, len(ids), 6):
    part = ids[row:row + 6]
    for back in (False, True):
        for i, id in enumerate(part): person(id, (len(part) - 1 - i if not back else i) * 3.7, 16, POSE)
        shot('%sstyle_preview_%d%s.png' % (OUT, row // 6 + 1, '_back' if back else ''), Vector(((len(part) - 1) * 1.85, 0, 0.0)), BACK if back else FRONT, max(3.75 * len(part), 6.4), 330 * max(len(part), 2), 560); reset()
if not ONLY:
    os.makedirs(ROOT + '/assets/style_icons', exist_ok=True)
    for id in ids: person(id, 0, 18, POSE); shot('%s/assets/style_icons/%s.png' % (ROOT, id), Vector((0, 0, -0.32)), FRONT, 6.4, 512, 512, True); reset()
print('미리보기', OUT)
