# 가방 등의 아이템 그림이 칸에 꽉 차게, 모델마다 화면에서 차지하는 범위를 잼 (쓰는 곳은 ItemIcon)
#   실행: python3 tools/make_icon_bounds.py   (모델을 다시 만들면 마지막에 저절로 실행됨)
#   결과: src/client/IconBounds.luau
# 그림의 각도를 바꾸려면 아래의 VIEW 를 고치고 다시 실행. 옷은 몸에 맞춰 조립하므로 여기에 없음
import json, math, os, struct
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VIEW = {'Item': (40, 0, 35), 'Gear': (8, -40, -75), 'Gun': (8, 20, -75), 'Rod': (8, 0, -75)}  # X, Z, Y 로 돌리는 각도
KIND = {'Axe': 'Gear', 'Hammer': 'Gear', 'Pickaxe': 'Gear', 'Knife': 'Gear', 'Bow': 'Gear', 'Torch': 'Gear', 'Rifle': 'Gun', 'FineRifle': 'Gun', 'Pistol': 'Gun', 'FishingRod': 'Rod'}
# 얇고 길어서 전체를 담으면 잘 안 보이는 모양: 손잡이 쪽만 크게 보여 줌. 돌린 뒤의 { 가운데 X, 가운데 Y, 가운데에서 가장자리까지 }
# 값은 결과 파일의 Bounds 를 보고 정함 (낚싯대는 손잡이 Leather 와 릴 Steel 이 들어오게)
ZOOM = {'FishingRod': (0.32, 0.27, 0.96), 'Rifle': (-0.55, 0.0, 1.55), 'FineRifle': (-0.45, 0.45, 1.87), 'Bow': (-0.2, 0.15, 1.1), 'Arrow': (0.36, -0.14, 0.56), 'BrokenArrow': (0.24, -0.25, 0.52)}

def turn(p, view):
    ax, az, ay = (math.radians(a) for a in VIEW[view]); x, y, z = p
    x, z = x * math.cos(ay) + z * math.sin(ay), -x * math.sin(ay) + z * math.cos(ay)
    x, y = x * math.cos(az) - y * math.sin(az), x * math.sin(az) + y * math.cos(az)
    return x, y * math.cos(ax) - z * math.sin(ax)

def centers(name):  # 기준점에서 모델 가운데까지
    import re
    text = open(ROOT + '/src/replicated/%s.luau' % name, encoding='utf-8').read()
    return {m[1]: [float(v) for v in m[2].split(',')] for m in re.finditer(r'^\t(\w+) = \{ V\(.*?\), V\((.*?)\) \}', text, re.M)}

out = {}
for glb, data in (('FrostGear', 'GearMeshData'), ('FrostItems', 'ItemMeshData')):
    raw = open(ROOT + '/assets/%s.glb' % glb, 'rb').read(); n = struct.unpack('<I', raw[12:16])[0]
    info, blob, center = json.loads(raw[20:20 + n]), raw[28 + n:], centers(data)
    for node in info['nodes']:
        name = node['name']
        if name not in center or name.count('_') != 1: continue  # 표식과 옷
        view = KIND.get(name.split('_')[0], 'Item'); xs, ys = [], []
        for part in info['meshes'][node['mesh']]['primitives']:
            a = info['accessors'][part['attributes']['POSITION']]; b = info['bufferViews'][a['bufferView']]
            at, step = b.get('byteOffset', 0) + a.get('byteOffset', 0), b.get('byteStride', 12)
            for i in range(a['count']):
                p = struct.unpack_from('<3f', blob, at + i * step); x, y = turn([p[k] + center[name][k] for k in range(3)], view); xs.append(x); ys.append(y)
        out[name] = (min(xs), min(ys), max(xs), max(ys))
with open(ROOT + '/src/client/IconBounds.luau', 'w', encoding='utf-8') as f:
    f.write('-- StarterPlayerScripts -> IconBounds (ModuleScript)\n-- 로컬 파일: src/client/IconBounds.luau\n--\n-- tools/make_icon_bounds.py 가 만듦. 직접 고치지 않음\n')
    f.write('-- Views: 아이템 그림을 그릴 때 모델을 X, Z, Y 로 돌리는 각도(도). Kinds: Item 말고 다른 각도를 쓰는 모양\n-- Zooms: 얇고 길어서 손잡이 쪽만 크게 보여 주는 모양 { 가운데 X, 가운데 Y, 가운데에서 가장자리까지 }\n-- Bounds: 그 각도에서 모델이 차지하는 범위 { 왼쪽, 아래, 오른쪽, 위 }\n\nreturn {\n')
    f.write('\tViews = { %s } :: { [string]: { number } },\n' % ', '.join('%s = { %d, %d, %d }' % (k, *v) for k, v in VIEW.items()))
    f.write('\tKinds = { %s } :: { [string]: string },\n' % ', '.join('%s = "%s"' % kv for kv in KIND.items()))
    f.write('\tZooms = { %s } :: { [string]: { number } },\n' % ', '.join('%s = { %.2f, %.2f, %.2f }' % (k, *v) for k, v in ZOOM.items()))
    f.write('\tBounds = {\n' + ''.join('\t\t%s = { %.3f, %.3f, %.3f, %.3f },\n' % (k, *out[k]) for k in sorted(out)) + '\t} :: { [string]: { number } },\n}\n')
print('그림 범위', len(out))
