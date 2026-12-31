# 아이템의 3D 모델을 PNG 그림으로 바꿔 게임에 적용함
#   실행: python3 tools/make_item_icons.py      (make_gear_models.py 와 make_item_models.py 의 마지막에 저절로 실행됨)
#     1. Blender 로 아이템·장비·옷을 하나씩 그림          → assets/icons/이름.png (256픽셀, 확인용. git 에는 안 올림)
#     2. 한 장에 64개씩 모음                              → assets/icon_sheets/sheet1.png ... (1024픽셀. 게임은 이것을 씀)
#     3. Roblox 에 올리고 받은 번호를 적음 (바뀐 장만)    → src/client/IconSheets.luau
#     4. 올린 그림을 게임(UNIVERSE)에서 쓸 수 있게 권한을 줌 (안 주면 게임에서 불러오지 못함. 한 번 준 권한은 취소할 수 없음)
#   모델, 색, 아이템 목록이 그대로면 다시 그리지 않음. 다시 그려도 그림이 같으면 전에 받은 번호를 그대로 씀
# 저절로 올리려면 tools/.roblox_upload.json 을 만듦 (비밀이라 git 에 안 올림. 그룹 게임이면 user_id 대신 group_id)
#     { "api_key": "...", "user_id": "..." }
#   키에 필요한 권한: Assets 읽기·쓰기, asset-permissions 쓰기
#   이 파일이 없으면 올리지 않음. 직접 올렸다면 이미지 번호를 알려 줌: python3 tools/make_item_icons.py --ids 1=번호 2=번호
# 그 밖의 옵션: --force (그대로여도 다시 그림), --no-upload (그리기만 함)
# 새 종류의 옷이나 장비를 더하면 아래의 get_icons 와 ItemIcon 의 getPieces 를 함께 확인할 것
import glob, hashlib, json, math, os, re, struct, subprocess, sys, time, urllib.error, urllib.request, zlib
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BLENDER = '/Applications/Blender.app/Contents/MacOS/Blender'
SINGLES, SHEETS = ROOT + '/assets/icons', ROOT + '/assets/icon_sheets'
STATE = SHEETS + '/state.json'  # 그린 때의 입력, 장마다의 그림(해시), 그림마다 받은 번호
OUT = ROOT + '/src/client/IconSheets.luau'
KEY = ROOT + '/tools/.roblox_upload.json'
SHEET, CELL = 1024, 128  # 한 장과 한 칸의 크기 (Roblox 는 1024 보다 큰 이미지를 줄이므로 더 키우지 말 것)
ROW = SHEET // CELL
UNIVERSE = 10794393869  # 그림을 쓸 게임의 번호 (Universe ID). 플레이스 번호와 다름

def read(path): return open(ROOT + '/src/' + path + '.luau', encoding='utf-8').read()

# ==== 무엇을 어떤 모양과 색으로 그릴지. ItemIcon 의 getPieces 와 같은 규칙 ====
def get_icons():
    """{ 이름: (각도, [(모델, 배율, 색, 재질, 자리, 뒤집어 돌림)]) } 두 묶음: 아이템과 장비, 옷"""
    looks = read('replicated/ItemLooks')
    def table(start, end):
        part = looks[looks.index(start):looks.index(end)]
        return {m[1]: (tuple(int(v) for v in m.group(2, 3, 4)), 'SmoothPlastic' if m[5] == 'P' else m[5][2:])
            for m in re.finditer(r'(\w+) = look\((\d+), (\d+), (\d+), ([\w.]+)\)', part)}
    colors = table('local COLORS', 'local GRANITE')
    granite = table('local GRANITE', '-- 손에 드는 장비의 색')
    const = {m[1]: tuple(int(v) for v in m.group(2, 3, 4)) for m in re.finditer(r'^local (\w+) = Color3.fromRGB\((\d+), (\d+), (\d+)\)', looks, re.M)}
    roles = table('local ROLES', '-- 등급 색을 섞음')
    for m in re.finditer(r'(\w+) = \{ Color = (\w+), Material = (?:M\.)?(\w+) \}', looks[looks.index('local ROLES'):looks.index('-- 등급 색을 섞음')]):
        roles[m[1]] = (const[m[2]], 'SmoothPlastic' if m[3] == 'P' else m[3])
    inventory = read('replicated/Inventory'); inventory = inventory[inventory.index('Inventory.TierColors = {'):]
    tiers = [tuple(int(v) for v in m) for m in re.findall(r'fromRGB\((\d+), (\d+), (\d+)\)', inventory)[:5]]
    models = re.findall(r'^\t(\w+) = \{ V\(', read('replicated/ItemMeshData') + read('replicated/GearMeshData'), re.M)
    bounds = read('client/IconBounds')
    views = {m[1]: [int(v) for v in m[2].split(',')] for m in re.finditer(r'(\w+) = \{ (-?\d+, -?\d+, -?\d+) \}', bounds[:bounds.index('Kinds = ')])}
    kinds = dict(re.findall(r'(\w+) = "(\w+)"', bounds[bounds.index('Kinds = '):bounds.index('Zooms =')]))
    zooms = {m[1]: tuple(float(v) for v in m[2].split(',')) for m in re.finditer(r'(\w+) = \{ (-?[\d.]+, -?[\d.]+, -?[\d.]+) \}', bounds[bounds.index('Zooms = '):bounds.index('Bounds =')])}
    names = lambda shape: sorted(n for n in models if n.startswith(shape + '_') and n.count('_') == 1)
    view = lambda shape: (*views[kinds.get(shape, 'Item')], *zooms.get(shape, ()))  # 뒤의 셋은 확대해서 보여 줄 범위
    hexed = lambda text: tuple(int(text[i:i + 2], 16) for i in (0, 2, 4))
    ONE, ZERO = (1, 1, 1), (0, 0, 0)

    items = {}
    def add(key, shape, tint=None, paint={}):
        pieces = []
        for n in names(shape):
            role = n.split('_')[1]; color, material = paint.get(role) or (granite if shape.startswith('Granite') else colors)[role]
            pieces.append((n, ONE, tint if tint and role in ('Main', 'Blanket') else color, material, ZERO, False))
        if pieces: items[key] = (view(shape), pieces)
        else: print('[그림] 모델이 없어 건너뜀:', key)
    same = dict(re.findall(r'(\w+) = "(\w+)"', re.search(r'local SAME.*?= \{(.*?)\}', looks, re.S)[1]))
    # 다른 모델을 색만 바꿔 쓰는 아이템. 앞의 그림들이 밀리지 않게 맨 뒤에 그림
    recolored = {}
    for m in re.finditer(r'^\t(\w+) = \{ Shape = "(\w+)", Colors = \{ (.*) \} \},$', looks, re.M):
        recolored[m[1]] = (m[2], {c[1]: (tuple(int(v) for v in c.group(2, 3, 4)), c[5]) for c in re.finditer(r'(\w+) = look\((\d+), (\d+), (\d+), M\.(\w+)\)', m[3])})
    catalog = read('replicated/ItemCatalog')
    for line in re.findall(r'^\t\{ Id = .*$', catalog, re.M):
        key = re.match(r'\t\{ Id = "(\w+)"', line)[1]; bed = re.search(r'BedTier = (\d)', line)
        if bed: add(key, 'Bed', tiers[int(bed[1]) - 1])
        elif key not in same and key not in recolored: add(key, key)
    for key in ('BulletBox', 'Backpack', 'PouchBelt', 'Sled', 'RecipeBook', 'RecipeBottle'): add(key, key)  # 총알 여러 발, 장비 창의 빈칸, 제작 목록, 조리법
    tinted = (const['STEEL'], const['EDGE'], const['BRASS'])
    for kind in re.findall(r'\{ Kind = "(\w+)"', read('replicated/GearCatalog')):
        for tier in range(1, 6):
            shape = 'FineRifle' if kind == 'Rifle' and tier >= 4 else kind; pieces = []
            for n in names(shape):
                color, material = roles[n.split('_')[1]]
                if tier > 1 and color in tinted: color = tuple(a + (b - a) * 0.55 for a, b in zip(color, tiers[tier - 1]))
                pieces.append((n, ONE, color, material, ZERO, False))
            items[kind if tier == 1 else kind + str(tier)] = (view(shape), pieces)
    for key, (shape, paint) in recolored.items(): add(key, shape, None, paint)

    # 옷: 표준 몸에 입힌 모습으로 조립. 두께의 배율은 ClothingShapes 의 GetModels, 자리는 ItemIcon 의 REGIONS
    clothes, icon, worn = {}, read('client/ItemIcon'), read('client/ClothingLooks')
    regions = {m[1]: tuple(float(v) for v in m[2].split(',')) for m in re.finditer(r'(\w+) = Vector3\.new\(([-\d., ]+)\)', icon[icon.index('local REGIONS'):icon.index('local ARM_SCALE')])}
    regions['UpperTorso'] = ZERO
    def grow(kind, tier):
        return {'Coat': 1.07 + 0.015 * tier, 'Shirt': 0.98, 'Pants': 0.98, 'OuterPants': 1.04 + 0.008 * (tier - 1), 'Neck': 1.06}.get(kind, 1)
    for m in re.finditer(r'^\t(([A-Za-z]+)(\d)(\d)) = \{ (\{ ".*\}) \},$', worn, re.M):
        pieces = []
        for name, color, material in re.findall(r'\{ "(\w+)", "(\w+)"(?:, "(\w+)")? \}', m[5]):
            region = name.split('_')[1]
            if region not in regions: continue
            size = grow(m[2], 3 if m[3] in '69' else int(m[3])) - (0.03 if m[2] == 'Coat' and 'Arm_' in name else 0); arm = 0.85 if 'Arm' in region else 1
            spot = regions[region]
            for side in (1,) if spot[0] == 0 else (1, -1):
                pieces.append((name, (size * arm, 1, size * arm), hexed(color), material or 'SmoothPlastic', (spot[0] * side, *spot[1:]), side == -1 and name.startswith('Side')))
        clothes[m[1]] = ((8, 0, 200), pieces)
    paint = worn[worn.index('ClothingLooks.Paint'):worn.index('ClothingLooks.Blocks')]
    for kind in ('Gloves', 'Socks', 'Shoes'):  # 몸에는 색만 칠하는 옷
        found = re.findall(r'"([0-9A-Fa-f]{6})"', re.search(kind + r' = \{(.*)', paint)[1])[:15]
        assert len(found) == 15, kind
        for i, color in enumerate(found):
            key = '%s%d%d' % (kind, i // 3 + 1, i % 3 + 1); add(key, kind, hexed(color)); clothes[key] = items.pop(key)
    for kind, color in re.findall(r'(\w+) = "([0-9A-Fa-f]{6})"', worn[worn.index('ClothingLooks.Handmade'):]):  # 수제 가죽 옷
        add(kind + '90', kind, hexed(color)); clothes[kind + '90'] = items.pop(kind + '90')
    legends = worn[worn.index('ClothingLooks.Legend'):worn.index('ClothingLooks.Handmade')]
    for i, line in enumerate(re.findall(r'^\t\w+ = \{ (Main .*) \},$', legends, re.M), 1):  # 특수 가죽 옷
        for kind, color in re.findall(r'(\w+) = "([0-9A-Fa-f]{6})"', line):
            if kind in ('Gloves', 'Shoes', 'Socks'): key = '%s6%d' % (kind, i); add(key, kind, hexed(color)); clothes[key] = items.pop(key)
    return items, clothes

def get_inputs():
    code = hashlib.sha256()
    for path in ['tools/make_item_icons.py', 'assets/FrostGear.glb', 'assets/FrostItems.glb'] + ['src/%s.luau' % p for p in (
        'replicated/ItemLooks', 'replicated/ItemCatalog', 'replicated/GearCatalog', 'replicated/Inventory', 'replicated/ItemMeshData', 'replicated/GearMeshData',
        'client/ClothingShapes', 'client/ClothingLooks', 'client/IconBounds')]:
        code.update(open(ROOT + '/' + path, 'rb').read())
    return code.hexdigest()

# ==== Blender 안에서: 그리기 ====
def render():
    import bpy, numpy as np
    from mathutils import Matrix, Vector
    items, clothes = get_icons()
    data = {m[1]: [float(v) for v in m[2].split(',')] for m in re.finditer(r'^\t(\w+) = \{ V\(.*?\), V\((.*?)\) \}', read('replicated/GearMeshData') + read('replicated/ItemMeshData'), re.M)}
    source = {}  # 모델 이름 → 기준점에서의 꼭짓점, 면, 법선 (Roblox 좌표)
    for name in ('FrostGear', 'FrostItems'):
        raw = open(ROOT + '/assets/%s.glb' % name, 'rb').read(); n = struct.unpack('<I', raw[12:16])[0]; info, blob = json.loads(raw[20:20 + n]), raw[28 + n:]
        def get(index, kind, width):
            a = info['accessors'][index]; b = info['bufferViews'][a['bufferView']]
            assert b.get('byteStride', 12) == 12 or width == 1
            return np.frombuffer(blob, kind, a['count'] * width, b.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(-1, width)
        for node in info['nodes']:
            if node['name'] not in data: continue
            points, faces, normals, start = [], [], [], 0
            for part in info['meshes'][node['mesh']]['primitives']:
                p = get(part['attributes']['POSITION'], '<f4', 3); kind = {5121: 'u1', 5123: '<u2', 5125: '<u4'}[info['accessors'][part['indices']]['componentType']]
                points.append(p); normals.append(get(part['attributes']['NORMAL'], '<f4', 3)); faces.append(get(part['indices'], kind, 1).reshape(-1, 3).astype(int) + start); start += len(p)
            source[node['name']] = (np.concatenate(points) + data[node['name']], np.concatenate(faces), np.concatenate(normals))

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    materials = {}
    def material(color, kind):
        if (color, kind) not in materials:
            m = bpy.data.materials.new('m'); m.use_nodes = True; b = next(x for x in m.node_tree.nodes if x.type == 'BSDF_PRINCIPLED')
            rgb = (*[((v / 255 + 0.055) / 1.055) ** 2.4 if v > 10 else v / 255 / 12.92 for v in color], 1)
            b.inputs['Base Color'].default_value = rgb
            b.inputs['Roughness'].default_value = {'Metal': 0.4, 'Foil': 0.35, 'Glass': 0.15, 'SmoothPlastic': 0.65}.get(kind, 0.85)
            b.inputs['Metallic'].default_value = {'Metal': 0.35, 'Foil': 0.4}.get(kind, 0)
            if kind == 'Neon': b.inputs['Emission Color'].default_value = rgb; b.inputs['Emission Strength'].default_value = 0.8
            materials[color, kind] = m
        return materials[color, kind]
    # 빛: 왼쪽 위 앞에서 비추고, 어두운 칸에서도 윤곽이 보이게 뒤에서 푸른빛을 조금
    for power, color, aim in ((2.5, (1, 0.97, 0.92), (0.5, 0.8, -1)), (1.6, (0.7, 0.86, 1), (-0.7, -1, -0.5))):
        sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN')); sun.data.energy = power; sun.data.color = color; sun.data.angle = 0.3
        sun.rotation_euler = Vector(aim).to_track_quat('-Z', 'Y').to_euler(); scene.collection.objects.link(sun)
    scene.world = bpy.data.worlds.new('w'); scene.world.use_nodes = True; sky = next(x for x in scene.world.node_tree.nodes if x.type == 'BACKGROUND')
    sky.inputs[0].default_value = (0.86, 0.91, 1, 1); sky.inputs[1].default_value = 0.75
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); cam.data.type = 'ORTHO'; cam.data.clip_end = 1000; cam.rotation_euler = (math.pi / 2, 0, 0); scene.collection.objects.link(cam); scene.camera = cam
    scene.render.engine = 'CYCLES'; scene.cycles.device = 'CPU'; scene.cycles.samples = 48; scene.cycles.seed = 1; scene.cycles.use_denoising = False; scene.cycles.use_adaptive_sampling = False
    scene.render.film_transparent = True; scene.view_settings.view_transform = 'Standard'; scene.render.use_persistent_data = False
    scene.render.resolution_x = scene.render.resolution_y = CELL * 2; scene.render.image_settings.file_format = 'PNG'; scene.render.image_settings.color_mode = 'RGBA'
    os.makedirs(SINGLES, exist_ok=True); os.makedirs(SHEETS, exist_ok=True)
    for old in glob.glob(SINGLES + '/*.png'): os.remove(old)

    def draw(key, view, pieces):  # 돌려주는 값: 칸 크기로 줄인 그림 (위에서부터, 0~1)
        ax, az, ay = (math.radians(a) for a in view[:3]); made = []; low, high = np.full(3, 1e9), np.full(3, -1e9)
        turn = np.array(Matrix.Rotation(ax, 3, 'X') @ Matrix.Rotation(az, 3, 'Z') @ Matrix.Rotation(ay, 3, 'Y'))
        for name, scale, color, kind, spot, is_turned in pieces:
            points, faces, normals = source[name]; points, normals = points * scale, normals / scale
            if is_turned: points, normals = points * (-1, 1, -1), normals * (-1, 1, -1)
            points = (points + spot) @ turn.T; normals = normals @ turn.T; normals = normals / np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-9)
            low, high = np.minimum(low, points.min(0)), np.maximum(high, points.max(0))
            to_blender = lambda v: np.stack([v[:, 0], -v[:, 2], v[:, 1]], 1)
            mesh = bpy.data.meshes.new(key); mesh.from_pydata(to_blender(points).tolist(), [], faces.tolist()); mesh.polygons.foreach_set('use_smooth', [True] * len(mesh.polygons))
            mesh.normals_split_custom_set_from_vertices(to_blender(normals).tolist()); mesh.materials.append(material(color, kind))
            made.append(bpy.data.objects.new(key, mesh)); scene.collection.objects.link(made[-1])
        cam.data.ortho_scale = max(high[0] - low[0], high[1] - low[1]) * 1.06
        cam.location = ((low[0] + high[0]) / 2, -high[2] - 20, (low[1] + high[1]) / 2)
        if len(view) > 3: cam.data.ortho_scale = view[5] * 2; cam.location = (view[3], -high[2] - 20, view[4])  # 손잡이 쪽만 크게
        scene.render.filepath = '%s/%s.png' % (SINGLES, key); bpy.ops.render.render(write_still=True)
        for o in made: m = o.data; bpy.data.objects.remove(o); bpy.data.meshes.remove(m)
        image = bpy.data.images.load(scene.render.filepath); image.colorspace_settings.name = 'Non-Color'; image.alpha_mode = 'CHANNEL_PACKED'
        p = np.empty(CELL * CELL * 16, 'f4'); image.pixels.foreach_get(p); bpy.data.images.remove(image)
        p = p.reshape(CELL * 2, CELL * 2, 4)[::-1].copy(); p[:, :, :3] *= p[:, :, 3:]
        p = p.reshape(CELL, 2, CELL, 2, 4).mean((1, 3)); alpha = p[:, :, 3:]
        assert alpha.max() > 0.5, key + ' 가 빈 그림임'
        rgb = np.where(alpha > 0, p[:, :, :3] / np.maximum(alpha, 1e-6), 0); known = alpha[:, :, 0] > 0
        for _ in range(8):  # 투명한 곳에도 가까운 색을 채워, 줄여서 보여 줄 때 가장자리에 검은 테두리가 생기지 않게
            total, count = np.zeros_like(rgb), np.zeros((CELL, CELL, 1))
            for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                near = np.roll(known, (dy, dx), (0, 1)); total += np.roll(rgb, (dy, dx), (0, 1)) * near[:, :, None]; count += near[:, :, None]
            new = ~known & (count[:, :, 0] > 0); rgb[new] = (total / np.maximum(count, 1))[new]; known |= new
        return np.concatenate([rgb, alpha], 2)

    places, pages = {}, []
    for group in (items, clothes):  # 옷은 새 장부터. 아이템을 더해도 옷 그림을 다시 올리지 않게
        for i, (key, (view, pieces)) in enumerate(group.items()):
            if i % (ROW * ROW) == 0: pages.append(np.zeros((SHEET, SHEET, 4)))
            x, y = i % ROW * CELL, i // ROW % ROW * CELL
            pages[-1][y:y + CELL, x:x + CELL] = draw(key, view, pieces); places[key] = [len(pages), x, y]
    for old in glob.glob(SHEETS + '/sheet*.png'): os.remove(old)
    for i, page in enumerate(pages):
        rows = np.clip(page * 255 + 0.5, 0, 255).astype('u1'); chunk = lambda kind, body: struct.pack('>I', len(body)) + kind + body + struct.pack('>I', zlib.crc32(kind + body))
        with open('%s/sheet%d.png' % (SHEETS, i + 1), 'wb') as f:
            f.write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', SHEET, SHEET, 8, 6, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(b''.join(b'\0' + r.tobytes() for r in rows), 9)) + chunk(b'IEND', b''))
    state = load_state(); state.update(Input=get_inputs(), Places=places); save_state(state)

# ==== 번호 적기와 올리기 ====
def load_state(): return json.load(open(STATE, encoding='utf-8')) if os.path.exists(STATE) else {'Input': '', 'Places': {}, 'Ids': {}}
def save_state(state):
    with open(STATE + '.new', 'w', encoding='utf-8') as f: json.dump(state, f, ensure_ascii=False, separators=(',', ':'))
    os.replace(STATE + '.new', STATE)
def get_sheets():  # [(파일, 그림의 해시)]
    count = len(glob.glob(SHEETS + '/sheet*.png')); paths = ['%s/sheet%d.png' % (SHEETS, i + 1) for i in range(count)]
    return [(p, hashlib.sha256(open(p, 'rb').read()).hexdigest()[:20]) for p in paths]

def write_luau(state):
    ids = [state['Ids'].get(code, 0) for _, code in get_sheets()]
    text = '''-- StarterPlayerScripts -> IconSheets (ModuleScript)
-- 로컬 파일: src/client/IconSheets.luau
--
-- tools/make_item_icons.py 가 만듦. 직접 고치지 않음
-- 모델을 그린 PNG 를 모은 장. Sheets: 장마다의 이미지 번호 (0 이면 아직 올리지 않아서 3D 모델로 보여 줌)
-- Icons: 아이템마다 { 몇 번째 장, 왼쪽에서, 위에서 } (픽셀), Cell: 한 칸의 크기

return {
\tCell = %d,
\tSheets = { %s } :: { number },
\tIcons = {
%s\t} :: { [string]: { number } },
}
''' % (CELL, ', '.join(map(str, ids)), ''.join('\t\t%s = { %d, %d, %d },\n' % (k, *v) for k, v in state['Places'].items()))
    with open(OUT, 'w', encoding='utf-8') as f: f.write(text)

def call(request, hint403='키에 Assets 읽기·쓰기 권한이 없거나 user_id/group_id 가 다름'):
    try:
        with urllib.request.urlopen(request, timeout=60) as r: return json.load(r)
    except urllib.error.HTTPError as e:
        hint = {401: ' (API 키가 틀렸거나 만료됨)', 403: ' (%s)' % hint403}.get(e.code, '')
        sys.exit('[그림] Roblox 가 거절함 %d%s: %s' % (e.code, hint, e.read().decode('utf-8', 'replace')[:300]))
    except urllib.error.URLError as e: sys.exit('[그림] Roblox 에 연결하지 못함: %s' % e.reason)

def upload(path, number, config):  # 돌려주는 값: 이미지 번호
    creator = {'groupId': str(config['group_id'])} if config.get('group_id') else {'userId': str(config['user_id'])}
    info = json.dumps({'assetType': 'Image', 'displayName': 'Item icons %d' % number, 'description': 'Item icon sheet', 'creationContext': {'creator': creator}})
    mark = 'icons' + hashlib.sha256(info.encode()).hexdigest()
    body = ('--%s\r\nContent-Disposition: form-data; name="request"\r\nContent-Type: application/json\r\n\r\n%s\r\n--%s\r\nContent-Disposition: form-data; name="fileContent"; filename="sheet.png"\r\nContent-Type: image/png\r\n\r\n' % (mark, info, mark)).encode() \
        + open(path, 'rb').read() + ('\r\n--%s--\r\n' % mark).encode()
    base, key = 'https://apis.roblox.com/assets/v1/', {'x-api-key': config['api_key']}
    result = call(urllib.request.Request(base + 'assets', body, {**key, 'Content-Type': 'multipart/form-data; boundary=' + mark}))
    for _ in range(40):
        if result.get('done'): break
        time.sleep(2); result = call(urllib.request.Request(base + result['path'], headers=key))
    if 'assetId' not in result.get('response', {}): sys.exit('[그림] 올리지 못함: %s' % json.dumps(result, ensure_ascii=False)[:300])
    print('[그림] %d번째 장을 올림 → %s (검수: %s)' % (number, result['response']['assetId'], result['response'].get('moderationResult', {}).get('moderationState', '?')))
    return int(result['response']['assetId'])

def grant(ids, config):  # 그림을 게임에서 쓸 수 있게 함. 돌려주는 값: 권한을 준 번호들
    body = json.dumps({'subjectType': 'Universe', 'subjectId': str(UNIVERSE), 'action': 'Use', 'requests': [{'assetId': i} for i in ids]}).encode()
    result = call(urllib.request.Request('https://apis.roblox.com/asset-permissions-api/v1/assets/permissions', body,
        {'x-api-key': config['api_key'], 'Content-Type': 'application/json'}, method='PATCH'), '키에 asset-permissions 쓰기 권한이 없음')
    for error in result.get('errors') or []: print('[그림] 권한을 주지 못함: %s (%s)' % (error.get('assetId'), error.get('code')))
    return [i for i in result.get('successAssetIds') or [] if i in ids]

def main(args):
    if not (os.path.exists(STATE) and get_sheets()) or load_state()['Input'] != get_inputs() or '--force' in args:
        print('[그림] 모델을 PNG 로 그리는 중... (1분쯤 걸림)', flush=True)
        done = subprocess.run([BLENDER, '-b', '--factory-startup', '--python-exit-code', '1', '-P', os.path.abspath(__file__), '--', 'render'], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors='replace')
        if done.returncode: sys.exit('[그림] 그리지 못함\n' + done.stdout[-3000:])
        print('\n'.join(l for l in done.stdout.split('\n') if l.startswith('[그림]')))
    state, sheets = load_state(), get_sheets()
    if '--ids' in args:
        for pair in args[args.index('--ids') + 1:]:
            m = re.fullmatch(r'(\d+)=(\d+)', pair)
            if not m or not 1 <= int(m[1]) <= len(sheets): sys.exit('[그림] 1=번호 2=번호 처럼 적어 주세요 (장은 1~%d): %s' % (len(sheets), pair))
            state['Ids'][sheets[int(m[1]) - 1][1]] = int(m[2])
        save_state(state)
    write_luau(state)
    waiting = [(i + 1, path, code) for i, (path, code) in enumerate(sheets) if not state['Ids'].get(code)]
    if waiting and '--no-upload' not in args and '--ids' not in args and os.path.exists(KEY):
        config = json.load(open(KEY, encoding='utf-8'))
        for number, path, code in waiting:
            state['Ids'][code] = upload(path, number, config); save_state(state); write_luau(state)
        waiting = []
    ids = [state['Ids'][code] for _, code in sheets if state['Ids'].get(code)]
    granted = state.setdefault('Granted', {}).setdefault(str(UNIVERSE), [])  # 게임마다 권한을 준 번호
    missing = [i for i in ids if i not in granted]
    if missing and '--no-upload' not in args and os.path.exists(KEY):
        done = grant(missing, json.load(open(KEY, encoding='utf-8')))
        granted += done; save_state(state)
        print('[그림] 게임 %d 에서 쓸 수 있게 권한을 줌: %d장' % (UNIVERSE, len(done)))
        missing = [i for i in missing if i not in done]
    if missing: print('[그림] 게임 권한이 없는 그림: %s (다시 실행하거나 Creator Dashboard 에서 직접 줌)' % ', '.join(map(str, missing)))
    print('[그림] 아이템 %d개, %d장.' % (len(state['Places']), len(sheets)), '모두 적용됨' if not waiting else '아직 올리지 않은 장: %s (그동안은 3D 모델로 보임)' % ', '.join(str(w[0]) for w in waiting))

if __name__ == '__main__':
    if sys.argv[-1] == 'render': render()
    else: main(sys.argv[1:])
