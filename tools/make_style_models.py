# 꾸미기 옷(유료)의 3D 모델과 텍스처를 Blender 로 만듦
#   실행: /Applications/Blender.app/Contents/MacOS/Blender -b -P tools/make_style_models.py
#   결과: assets/FrostStyle.glb (Studio 의 3D Importer 로 가져올 파일), src/replicated/StyleMeshData.luau (모델의 크기와 자리, 옷마다 쓰는 모양)
#         assets/style_icons/세트.png (게임패스를 만들 때 올릴 512픽셀 그림), assets/style_preview.png (모두 모은 미리보기)
#   옵션(-- 뒤에): preview 만 (glb 와 데이터는 그대로 두고 그림만), S01 P03 ... (그 세트만 미리보기)
# 모양은 style_shapes.py, 색과 무늬는 style_designs.py. 바꾸면 아래 MARK 와 GearMeshes 의 Style 의 Version 을 함께 올리고 glb 를 다시 가져와야 함
# 텍스처는 세트마다 두 장(Top: 윗옷, Low: 나머지. 어릿광대 세트는 팔다리의 Duo 까지 세 장). glb 안에서는 작은 네모(Sheet_세트_Top)가 한 장씩 들고 있고, 게임이 옷의 모델에 옮겨 붙임
import os, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
base = open(ROOT + '/tools/make_gear_models.py', encoding='utf-8').read(); base = base[:base.index('# ==== 옷: 모양은')].replace('__file__', repr(ROOT + '/tools/make_gear_models.py')); exec(compile(base, 'make_gear_models.py', 'exec'))  # loft, tube 같은 도구
MARK = 'StyleMark_V22'
sys.path.insert(0, ROOT + '/tools'); sys.dont_write_bytecode = True; import body_shape
exec(compile(open(ROOT + '/tools/style_shapes.py', encoding='utf-8').read(), 'style_shapes.py', 'exec'))
exec(compile(open(ROOT + '/tools/style_designs.py', encoding='utf-8').read(), 'style_designs.py', 'exec'))
import re, subprocess, tempfile, types
exec(compile(open(ROOT + '/tools/face_shapes.py', encoding='utf-8').read(), 'face_shapes.py', 'exec'))  # 얼굴과 헤어
own = dict(globals())  # 이름이 겹치지 않게 따로 실행함. GEO, SETS, RECT 는 함께 씀
for name in ('jester_shapes.py', 'jester_designs.py', 'jester_boy_shapes.py', 'jester_boy_designs.py'): exec(compile(open(ROOT + '/tools/' + name, encoding='utf-8').read(), name, 'exec'), own)  # 어릿광대 여섯 벌 (뒤의 둘은 남자용 J04~J06). 팔다리의 왼쪽과 오른쪽을 따로 칠함(Duo 장)
exec(compile(open(ROOT + '/tools/wing_shapes.py', encoding='utf-8').read(), 'wing_shapes.py', 'exec'))  # 날개
REAL = [i for i in SETS if i != 'Face' and i not in WINGS]  # 파는 옷. 'Face' 는 모두가 쓰는 얼굴
ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []; ONLY = [a for a in ARGS if a in REAL or a in WINGS]; ONLY_PREVIEW = 'preview' in ARGS or bool(ONLY)
used = {g for s in SETS.values() for gs in s['slots'].values() for g in gs}
if used - set(GEO): sys.exit('만들지 않은 모양: %s' % (used - set(GEO)))
print('쓰지 않아서 뺀 모양', set(GEO) - used)
RES = 2  # 텍스처의 배율. 자리(RECT)는 1024 기준이고 실제 그림은 S * RES = 2048 픽셀 (무늬와 글자가 뭉개지지 않게. Roblox 는 4096 까지)
PADDING = 4  # 자리의 가장자리를 이만큼 번지게 해서 이음매가 보이지 않게 함

def evaluate(part, fn, U, V): x, y, z = fn(U, V); return np.stack(np.broadcast_arrays(x, y, z), -1).astype(float)
def direction(P, axis, mid=None):  # 면의 방향: 바깥을 보면 1. mid: 가운데 자리를 따로 정한 조각 (얇은 천, 휜 뿔)
    du = np.gradient(P, axis=1); dv = np.gradient(P, axis=0); n = np.cross(dv, du); a = mid if mid is not None else np.stack(np.broadcast_arrays(*axis((P[..., 0], P[..., 1], P[..., 2]))), -1) if axis else np.stack([P[..., 0].mean(1, keepdims=True) * np.ones_like(P[..., 0]), P[..., 1], P[..., 2].mean(1, keepdims=True) * np.ones_like(P[..., 0])], -1)
    return n, (1 if (n * (P - a)).sum() > 0 else -1)
def blur(a, k):  # 상자 흐림 (가로는 이어짐)
    for axis, mode in ((1, 'wrap'), (0, 'edge')):
        p = np.pad(a, [(k, k) if i == axis else (0, 0) for i in range(a.ndim)], mode); c = np.cumsum(p, axis=axis); z = np.zeros_like(np.take(c, [0], axis)); c = np.concatenate([z, c], axis); n = a.shape[axis]; a = (np.take(c, range(2 * k + 1, 2 * k + 1 + n), axis) - np.take(c, range(0, n), axis)) / (2 * k + 1)
    return a

# ==== 텍스처 굽기 ====
CACHE = {}
def middle(fn, U, V): return np.stack(np.broadcast_arrays(*fn.mid(U, V)), -1).astype(float) if getattr(fn, 'mid', None) else None
def place(part, side): return RECT.get(part + side[:1], RECT[part])  # 왼쪽과 오른쪽을 따로 칠하는 조각은 자리도 둘
def texel(geo_, region, part, fn, axis):  # 자리의 픽셀마다의 위치, 법선, 음영
    key = (geo_, region, part)
    if key in CACHE: return CACHE[key]
    _, x0, y0, x1, y1 = RECT[part]; w, h = (x1 - x0 - 2 * PADDING) * RES, (y1 - y0 - 2 * PADDING) * RES
    U, V = np.meshgrid((np.arange(w) + 0.5) / w, 1 - (np.arange(h) + 0.5) / h); limb = getattr(fn, 'limb', None) if part in SPAN else None; s = None; inside = None
    if limb:
        r, ya, yb, lip = limb; lo, hi = SPAN[part]; s = lo + (hi - lo) * (1 - V); y = limb_s(0, r) - s; t = (y - ya) / (yb - ya); V = lip + (1 - lip) * clip(t, 0.0, 1.0); inside = s
    P = evaluate(part, fn, U, V); n, sign = direction(P, axis, middle(fn, U, V)); n = n * sign; n = n / (np.linalg.norm(n, axis=-1, keepdims=True) + 1e-9)
    flat = P.copy(); rough = blur(P, 7 * RES); cav = ((rough - P) * n).sum(-1); wide = ((blur(P, 26 * RES) - P) * n).sum(-1)  # 오목한 곳은 양수
    cav = cav - np.median(cav); wide = wide - np.median(wide); L = np.array([0.32, 0.80, -0.50]); L /= np.linalg.norm(L); lam = (n * L).sum(-1); soft = (blur(n, 30 * RES) * L).sum(-1); fold = lam - soft
    sh = 0.93 + 0.10 * soft + 0.34 * np.tanh(fold * 2.0) - clip(cav * 16, -0.12, 0.34) - clip(wide * 2.2, -0.08, 0.16); sh = sh + 0.09 * (smooth(-0.05, 0.05, fold) - 0.5) - 0.13 * smooth(0.10, 0.18, -fold)  # 만화처럼 또렷한 그늘
    c = types.SimpleNamespace(x=P[..., 0], y=P[..., 1], z=P[..., 2], U=fn.umap(U) if hasattr(fn, 'umap') else U, V=V, n=n, limb=bool(limb), s=limb_s(P[..., 1], region) if limb or region in ('LowerArm', 'UpperArm', 'UpperLeg', 'LowerLeg') else None, shade=clip(sh, 0.42, 1.28), region=region, w=w, h=h)
    CACHE[key] = c; return c
def tone(color, c): sh = c.shade[..., None]; return clip(color * sh + 0.10 * clip(sh - 0.96) * (1 - color))
KNEE = {'leg': 0.822, 'sock': 0.822, 'arm': 0.728}
SIDES = {part[:-1] for part, at in RECT.items() if at[0] == 'Duo' and part[-1] == 'R'}
def bake(id, sheet, face='Star01'):
    d = SETS[id]; img = np.ones((S * RES, S * RES, 3)) * 0.13; done = set()
    for geos in d['slots'].values():
        for g in geos:
            for region, pieces in GEO[g].items():
                for kind, part, *rest in pieces:
                    if kind != 'surf' or RECT[part][0] != sheet: continue  # 'uv' 조각은 아래에서 따로 그림
                    fn, nu, nv, axis = rest; limb = part in SPAN and hasattr(fn, 'limb'); key = (part, region if limb else '')
                    if key in done: continue
                    done.add(key); painter = d[sheet].get(part)
                    if painter is None: sys.exit('%s: %s 의 무늬가 없음 (%s)' % (id, part, g))
                    c = texel(g, region, part, fn, axis)
                    if part in SIDES:
                        for c.side in 'RL': x0, y0, x1, y1 = (v * RES for v in RECT[part + c.side][1:]); img[y0:y1, x0:x1] = np.pad(tone(painter(c), c), ((PADDING * RES,) * 2, (PADDING * RES,) * 2, (0, 0)), 'edge')
                        continue
                    out = tone(painter(c), c)
                    x0, y0, x1, y1 = (v * RES for v in RECT[part][1:]); out = np.pad(out, ((PADDING * RES,) * 2, (PADDING * RES,) * 2, (0, 0)), 'edge')
                    if limb:  # 윗부분과 아랫부분을 관절에서 이음
                        lo, hi = SPAN[part]; cut = int((KNEE[part] - lo) / (hi - lo) * (y1 - y0))
                        if region.startswith('Upper'): img[y0:y0 + cut, x0:x1] = out[:cut]
                        else: img[y0 + cut:y1, x0:x1] = out[cut:]
                    else: img[y0:y1, x0:x1] = out
    for part in ('hair',) if sheet == 'Hair' else ('eyeF',) if id == 'Face' else ():
        x0, y0, x1, y1 = (v * RES for v in RECT[part][1:]); img[y0:y1, x0:x1] = paint_hair(*d['Hair']['hair'][:2], x1 - x0, y1 - y0, *d['Hair']['hair'][2:]) if part == 'hair' else paint_eye(face, x1 - x0, y1 - y0)
    for part in ('feather', 'web') if id in WINGS else (): x0, y0, x1, y1 = (v * RES for v in RECT[part][1:]); img[y0:y1, x0:x1] = paint_wing(id, part, x1 - x0, y1 - y0)
    for i, role in enumerate(ROLES):  # 작은 부품의 색 칸: 위가 조금 밝음
        g = np.linspace(1.12, 0.80, 32 * RES)[:, None, None]; img[960 * RES:992 * RES, i * 64 * RES:(i + 1) * 64 * RES] = clip(rgb(d[sheet + 'Roles'][role]) * g)
    return img

# ==== 모델 ====
def swatch_uv(role, h): i = ROLES.index(role); return ((i * 64 + 32) / S, 1 - (960 + 4 + 24 * (1 - h)) / S)
LINING = 0.02  # 안쪽 면까지의 두께
LINED = ('hat', 'bag', 'belt', 'choker', 'hood', 'shaft', 'sock', 'warmer', 'charm', 'extra')  # 안쪽이 보일 수 있는 것. 윗옷·소매·치마는 끝이 안으로 접혀 있어서 필요 없고, 바지는 close_hem 이 막음
def close_ends(P, T, sign, start, nu, verts, faces, uvs):  # 거의 닫힌 끝에 남은 작은 구멍을 막음 (모자 꼭대기, 가방의 위아래)
    if np.abs(P[:, 0] - P[:, -1]).max() > 1e-3: return
    for j in (0, P.shape[0] - 1):
        c = P[j].mean(0)
        if not 0.002 < np.linalg.norm(P[j] - c, axis=1).max() < 0.15: continue
        verts.append(Vector(c)); mid = len(verts) - 1; at = tuple(T[j].mean(0)); a = start + j * (nu + 1)
        for i in range(nu):
            if np.linalg.norm(P[j, i] - P[j, i + 1]) < 1e-5: continue
            f = [(a + i, tuple(T[j, i])), (mid, at), (a + i + 1, tuple(T[j, i + 1]))]; f = f if (j > 0) == (sign > 0) else f[::-1]; faces.append(tuple(k for k, _ in f)); uvs.append([t for _, t in f])
def add_lining(P, T, sign, start, nu, verts, faces, uvs):  # 모자나 허리띠처럼 끝이 열린 면의 안쪽을 채움. 게임은 면의 바깥쪽만 그리므로, 없으면 안에서 볼 때 뚫려 보임
    size = [np.linalg.norm(ring - ring.mean(0), axis=1).max() for ring in (P[0], P[-1])]; opened = [k > 0.15 for k in size]
    if not any(opened) or np.abs(P[0] - P[-1]).max() < 0.08: return  # 끝이 모두 닫혔거나, 접혀서 스스로 안쪽 면이 있는 것
    round_ = np.abs(P[:, 0] - P[:, -1]).max() < 1e-3; n = np.cross(np.gradient(P, axis=0), np.gradient(P, axis=1)) * sign
    if round_: n[:, 0] = n[:, -1] = n[:, 0] + n[:, -1]
    n /= np.linalg.norm(n, axis=-1, keepdims=True) + 1e-9; Q = P - n * LINING
    for j, near in ((0, 1), (-1, -2)):
        if not opened[j]: Q[j] = (Q[near].mean(0) + P[j].mean(0)) / 2  # 닫힌 끝은 한 점으로 모음
    base = len(verts); verts += [Vector(p) for p in Q.reshape(-1, 3)]; w = nu + 1; rows = P.shape[0]
    def quad(ids, flip):  # ids: (j, i, 안쪽인지)
        for tri in ((0, 1, 2), (0, 2, 3)):
            k = [ids[m] for m in (tri[::-1] if flip else tri)]; pts = [(Q if inner else P)[j, i] for j, i, inner in k]
            if np.linalg.norm(np.cross(pts[1] - pts[0], pts[2] - pts[0])) > 1e-9: faces.append(tuple((base if inner else start) + j * w + i for j, i, inner in k)); uvs.append([tuple(T[j, i]) for j, i, _ in k])
    for j in range(rows - 1):
        for i in range(nu): quad([(j, i, True), (j + 1, i, True), (j + 1, i + 1, True), (j, i + 1, True)], sign > 0)
        if not round_:
            for i, flip in ((0, sign > 0), (nu, sign < 0)): quad([(j, i, False), (j, i, True), (j + 1, i, True), (j + 1, i, False)], flip)
    for j, flip in ((0, sign < 0), (rows - 1, sign > 0)):  # 바깥 면과 안쪽 면 사이의 가장자리
        if opened[j > 0]:
            for i in range(nu): quad([(j, i, False), (j, i, True), (j, i + 1, True), (j, i + 1, False)], flip)
def close_hem(P, T, sign, start, nu, verts, faces, uvs):  # 바지 밑단의 안쪽: 접힌 끝에서 위로 올라가는 안쪽 벽과 막힌 천장. 없으면 아래에서 볼 때 바지통이 뚫려 보임
    ring = P[0]; c = ring[:-1].mean(0); at = T[0].copy(); at[:, 1] = T[1, :, 1]; first = len(verts); rows = ((0.0, 1.0), (0.14, 0.97), (0.26, 0.88))
    for up, k in rows: verts += [Vector((c[0] + (q[0] - c[0]) * k, q[1] + up, c[2] + (q[2] - c[2]) * k)) for q in ring]
    verts.append(Vector((c[0], c[1] + 0.28, c[2]))); mid = len(verts) - 1; w = nu + 1
    def add(k, uv):  # 안쪽(가운데와 아래)을 보게 방향을 맞춤
        a, b, d = (np.array(verts[i]) for i in k); n = np.cross(b - a, d - a)
        if np.linalg.norm(n) < 1e-9: return
        if np.dot(n, np.array([c[0], c[1] - 0.6, c[2]]) - a) < 0: k, uv = k[::-1], uv[::-1]
        faces.append(tuple(k)); uvs.append([tuple(q) for q in uv])
    for i in range(nu):
        for j in range(len(rows) - 1):
            a, b = first + j * w + i, first + (j + 1) * w + i; add([a, b, b + 1], [at[i], at[i], at[i + 1]]); add([a, b + 1, a + 1], [at[i], at[i + 1], at[i + 1]])
        a = first + (len(rows) - 1) * w + i; add([a, mid, a + 1], [at[i], at[i], at[i + 1]])
def build(g, region, side, gender='F'):  # 돌려주는 값: 꼭짓점, 면, 면의 꼭짓점마다의 UV
    verts, faces, uvs, sheet = [], [], [], set(); real = []; own = next((RECT[q[1]][0] for q in GEO[g][region] if q[0] == 'surf'), 'Top' if g in TOPS else 'Low'); hue = lambda role: role.split('|')[side == 'Left'] if '|' in role else role  # 'Red|Black': 오른쪽은 Red, 왼쪽은 Black
    for kind, part, *rest in GEO[g][region]:
        start = len(verts)
        if kind == 'surf':
            fn, nu, nv, axis = rest; name, x0, y0, x1, y1 = place(part, side); sheet.add(name); U, V = np.meshgrid(np.linspace(0, 1, nu + 1), np.linspace(0, 1, nv + 1)); limb = getattr(fn, 'limb', None)
            if limb and limb[3]: V = np.concatenate([np.array([0.0, limb[3]]), np.linspace(limb[3], 1, nv)[1:]])[:, None] * np.ones((1, nu + 1))
            if hasattr(fn, 'umap'): even = np.linspace(0, 1, 2001); U = np.interp(U, fn.umap(even), even)  # 주름은 둘레에 고르게
            P = evaluate(part, fn, U, V); fine = np.meshgrid(np.linspace(0, 1, 97), np.linspace(0, 1, 65)); _, sign = direction(evaluate(part, fn, *fine), axis, middle(fn, *fine))
            a, b = (x0 + PADDING) / S, (x1 - PADDING) / S; top, low_ = 1 - (y0 + PADDING) / S, 1 - (y1 - PADDING) / S; tu = a + (b - a) * U; tv = low_ + (top - low_) * V
            if part in SPAN and limb: lo, hi = SPAN[part]; tv = top - (top - low_) * clip((limb_s(P[..., 1], region) - lo) / (hi - lo))
            verts += [Vector(p) for p in P.reshape(-1, 3)]; T = np.stack([tu, tv], -1)
            close_ends(P, T, sign, start, nu, verts, faces, uvs)
            if part == 'leg' and limb and limb[3]: close_hem(P, T, sign, start, nu, verts, faces, uvs)
            if part in LINED and not getattr(fn, 'real', False): add_lining(P, T, sign, start, nu, verts, faces, uvs)
            if getattr(fn, 'real', False): real.append((start, g, np.array([tuple(v) for v in verts[start:]])))
            for j in range(P.shape[0] - 1):
                for i in range(nu):
                    q = [(j, i), (j + 1, i), (j + 1, i + 1), (j, i + 1)]
                    if sign < 0: q = q[::-1]
                    for tri in ((0, 1, 2), (0, 2, 3)):
                        k = [q[m] for m in tri]; p3 = [P[m] for m in k]
                        if np.linalg.norm(np.cross(p3[1] - p3[0], p3[2] - p3[0])) < 1e-9: continue
                        faces.append(tuple(start + jj * (nu + 1) + ii for jj, ii in k)); uvs.append([tuple(T[m]) for m in k])
        elif kind in ('hang', 'fix'): continue  # 사슬과 키링, 날개는 아래에서
        elif kind == 'uv':  # 꼭짓점마다 텍스처의 자리를 정해 둔 조각 (얼굴, 머리카락)
            vs, fs, at = rest; sheet.add('Hair' if g[:4] == 'Hair' else own if part[:5] == 'role:' else 'Low'); verts += [Vector(p) for p in vs]
            if part[:5] == 'role:': spot = [swatch_uv(part[5:], 0.5)] * len(vs)
            else: _, x0, y0, x1, y1 = RECT[part]; spot = [((x0 + (x1 - x0) * u) / S, 1 - (y0 + (y1 - y0) * v) / S) for u, v in at]
            for f in fs:
                for k in range(1, len(f) - 1): tri = (f[0], f[k], f[k + 1]); faces.append(tuple(start + i for i in tri)); uvs.append([spot[i] for i in tri])
        else:
            vs, fs = rest; sheet.add('Hair' if g[:4] == 'Hair' else own); bm = bmesh.new(); made = [bm.verts.new(v) for v in vs]; bm.verts.index_update()
            for f in fs:
                try: bm.faces.new([made[i] for i in f])
                except ValueError: pass
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:]); bmesh.ops.triangulate(bm, faces=bm.faces[:]); lo, hi = vs[:, 1].min(), vs[:, 1].max(); verts += [v.co.copy() for v in bm.verts]
            for f in bm.faces: faces.append(tuple(start + v.index for v in f.verts)); uvs.append([swatch_uv(hue(part), (v.co.y - lo) / (hi - lo + 1e-6)) for v in f.verts])
            bm.free()
    verts = [Vector(p) for p in body_shape.warp(region, verts, False, gender)]  # 게임의 체형에 맞는 실루엣으로
    for start, owner, P in real:  # 실제 크기로 만든 조각: 게임이 입힐 때 곱하는 배율로 미리 나눔
        Q = (P - (0, PLACE_Y.get(region, 0.0), 0)) / np.array(body_shape.FITS['F'][region][:3])
        if owner in SKIRTS and region == 'LowerTorso': Q[:, 1] = 0.2 - (0.2 - Q[:, 1]) / SKIRT_CUT  # 게임이 줄이는 치마 길이만큼 미리 늘림
        verts[start:start + len(Q)] = [Vector(q) for q in Q]
    for role, vs, fs in (q for kind, _, *rest in GEO[g][region] if kind == 'hang' for q in rest[0](gender)):  # 이미 체형에 맞춰 얹은 사슬과 키링
        sheet.add(own); start = len(verts); verts += [Vector(v) for v in vs]; lo, hi = vs[:, 1].min(), vs[:, 1].max()
        if sum(np.dot(vs[f[0]] - vs[0], np.cross(vs[f[k]] - vs[0], vs[f[k + 1]] - vs[0])) for f in fs for k in range(1, len(f) - 1)) < 0: fs = [f[::-1] for f in fs]  # 면이 항상 바깥을 보게
        for f in fs:
            for k in range(1, len(f) - 1): tri = (f[0], f[k], f[k + 1]); faces.append(tuple(start + i for i in tri)); uvs.append([swatch_uv(hue(role), (vs[i][1] - lo) / (hi - lo + 1e-6)) for i in tri])
    for part, vs, fs, at in (q[1:] for q in GEO[g][region] if q[0] == 'fix'):  # 날개: 스터드 크기 그대로
        sheet.add(own if part[:5] == 'role:' else 'Low'); start = len(verts); verts += [Vector(v) for v in vs]; _, x0, y0, x1, y1 = RECT.get(part, (0,) * 5); spot = [swatch_uv(part[5:], 0.5) if part[:5] == 'role:' else ((x0 + (x1 - x0) * u) / S, 1 - (y0 + (y1 - y0) * v) / S) for u, v in at]
        for f in fs:
            for k in range(1, len(f) - 1): tri = (f[0], f[k], f[k + 1]); faces.append(tuple(start + i for i in tri)); uvs.append([spot[i] for i in tri])
    if side == 'Left': verts = [Vector((-v.x, v.y, v.z)) for v in verts]; faces = [f[::-1] for f in faces]; uvs = [u[::-1] for u in uvs]
    assert len(sheet) == 1, (g, region, sheet); return verts, faces, uvs, sheet.pop()
SKIRTS = ('Pleated', 'DenimSkirt', 'Ruffle', 'PeakSkirt', 'PumpkinSkirt')  # 다리가 보이는 치마. StyleCatalog 의 Skirts 와 같게
TOPS = {g for s in SETS.values() for g in s['slots'].get('Top', [])}
def toB(v): return Vector((v.x, -v.z, v.y))
for o in list(bpy.data.objects): bpy.data.objects.remove(o)
OBJECTS, DATA, SHEET = {}, {}, {}
def soften(me, center):  # 머리카락의 음영: 면의 방향을 머리 전체의 둥근 방향과 섞음. 가닥마다 통처럼 번들거리지 않고 한 덩어리의 머리로 보임
    ns = []
    for v in me.vertices:
        p = v.co + toB(center); q = Vector((p.x, p.y, max(p.z, 0) * 1.1)); n = v.normal.copy(); far = math.hypot(p.x, p.y)
        if far < 0.84 and q.length > 0.05 and n.dot(q) > 0: n = (n * 0.45 + q.normalized() * 0.55).normalized()  # 묶은 머리는 그대로
        ns.append(n)
    for e in me.edges: e.use_edge_sharp = False
    me.normals_split_custom_set_from_vertices(ns)
want = {g for i in ((ONLY + ['Face']) if ONLY else SETS) for gs in SETS[i]['slots'].values() for g in gs}
for g in sorted(want):
    for region in GEO[g]:
        for side in (('Left', 'Right') if region[:5] in ('Upper', 'Lower') and 'Torso' not in region or region == 'Foot' or g[:4] == 'Wing' else ('', 'M') if body_shape.male(region) else ('',)):  # M: 남자용
            verts, faces, uvs, sheet = build(g, region, side.rstrip('M'), 'M' if side == 'M' else 'F'); name = 'St%s_%s_%s' % (g, region + 'M' if side == 'M' else side + region, sheet)
            lo = Vector([min(v[k] for v in verts) for k in range(3)]); hi = Vector([max(v[k] for v in verts) for k in range(3)]); center = (lo + hi) / 2; DATA[name] = (hi - lo, center)
            me = bpy.data.meshes.new(name); me.from_pydata([toB(v - center) for v in verts], [], faces); layer = me.uv_layers.new(name='UVMap'); flat = [q for u in uvs for p in u for q in p]; assert len(flat) == len(me.loops) * 2; layer.data.foreach_set('uv', flat)
            bm = bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4); bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=bm.edges[:]); bmesh.ops.triangulate(bm, faces=bm.faces[:]); bm.to_mesh(me); bm.free()
            me.polygons.foreach_set('use_smooth', [True] * len(me.polygons)); me.set_sharp_from_angle(angle=math.radians(50)); soften(me, center) if g[:4] == 'Hair' else None; ob = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(ob); OBJECTS[name] = ob
for i in (ONLY or SETS): print(i, sum(len(o.data.polygons) for gs in SETS[i]['slots'].values() for g in gs for n, o in OBJECTS.items() if n.startswith('St%s_' % g)), end='  ')
if 'count' in ARGS: print('\n' + '\n'.join('%6d %s' % q for q in sorted(((len(o.data.polygons), n) for n, o in OBJECTS.items()), reverse=True)[:70]))  # 모델마다의 삼각형 수
print('\n모델', len(DATA), '삼각형', sum(len(o.data.polygons) for o in OBJECTS.values()), '최대', max((len(o.data.polygons), n) for n, o in OBJECTS.items()))

def shrink_png(path):  # 눈에 안 보이는 만큼만 색을 고르게 해 파일을 줄임. glb 가 너무 커지지 않게 (PIL 이 없으면 그대로)
    code = "import sys; from PIL import Image; p = sys.argv[1]; Image.open(p).convert('RGB').point(lambda v: min(255, round(v / 2) * 2)).save(p, optimize=True)"
    if subprocess.run(['/usr/bin/env', 'python3', '-c', code, path], capture_output=True).returncode: print('PNG 를 줄이지 못함', path)
FOLDER = tempfile.mkdtemp(); MATERIAL = {}
EYES_ONLY = ['Face' + f for f in FACES[1:] if not ONLY or f == os.environ.get('STYLE_FACE')]  # 고를 수 있는 눈마다 텍스처 한 장. 눈은 작게 보이므로 절반 크기(1024). 날개도 같음
for id in ((ONLY if ONLY else REAL + list(WINGS)) + ['Face'] + EYES_ONLY):
    for sheet in (('Top', 'Low', 'Hair', 'Duo') if 'Duo' in SETS[id] else ('Top', 'Low', 'Hair')) if id in REAL else ('Low',):
        img = bake(id, sheet) if id in REAL or id in WINGS else bake('Face', 'Low', id[4:] or FACES[0]); img = img if id in REAL and sheet != 'Hair' else (img[::2, ::2] + img[1::2, ::2] + img[::2, 1::2] + img[1::2, 1::2]) / 4; size = img.shape[0]; name = '%s_%s' % (id, sheet); image = bpy.data.images.new(name, size, size, alpha=False); image.colorspace_settings.name = 'sRGB'
        px = np.ones((size, size, 4), 'f4'); px[..., :3] = np.round(img[::-1] * 255) / 255; image.pixels.foreach_set(px.ravel()); image.filepath_raw = '%s/%s.png' % (FOLDER, name); image.file_format = 'PNG'; image.save(); shrink_png(image.filepath_raw); image = bpy.data.images.load(image.filepath_raw); image.name = name + '_Texture'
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
        f.write('-- ReplicatedStorage -> StyleMeshData (ModuleScript)\n-- 로컬 파일: src/replicated/StyleMeshData.luau\n--\n-- tools/make_style_models.py 가 만듦. 직접 고치지 않음\n-- Meshes: assets/FrostStyle.glb 에 든 모델마다의 { 크기, 몸 부위의 가운데에서 모델 가운데까지 }\n-- Sheets: 텍스처를 들고 있는 네모의 이름 (Sheet_세트_장)\n-- Looks: 세트와 칸마다 입힐 모델들. Face 는 파는 세트가 아니라 모두의 얼굴 (M 남, F 여, Mouth... 고를 수 있는 입, Skin 머리, Blush 볼). W 로 시작하는 것은 날개(스터드 크기 그대로)\n-- Hair: 세트마다의 헤어 색\n\nlocal V = Vector3.new\nreturn {\n\tMeshes = {\n')
        for n in sorted(DATA): s, c = DATA[n]; f.write('\t\t%s = { V(%.4f, %.4f, %.4f), V(%.4f, %.4f, %.4f) },\n' % (n, *s, *c))
        f.write('\t} :: { [string]: { Vector3 } },\n\tSheets = { %s },\n\tLooks = {\n' % ', '.join('"Sheet_%s"' % n for n in MATERIAL))
        for id, d in SETS.items():
            f.write('\t\t%s = {\n' % id)
            for slot, geos in d['slots'].items(): f.write('\t\t\t%s = { %s },\n' % (slot, ', '.join('"%s"' % n for g in geos for n in sorted(DATA) if n.startswith('St%s_' % g) and 'TorsoM_' not in n)))
            f.write('\t\t},\n')
        f.write('\t} :: { [string]: { [string]: { string } } },\n\tHair = { %s } :: { [string]: string },\n}\n' % ', '.join('%s = "%s"' % (i, SETS[i]['Hair']['hair'][1]) for i in REAL))

# ==== 미리보기: 게임(ClothingView)과 같은 방법으로 표준 몸에 입힘 ====
short = lambda r: r.replace('Left', '').replace('Right', ''); JOINTS = {g: body_shape.joints(g) for g in 'FM'}; SIZE = JOINTS['F']; THINS = {g: {r: body_shape.FITS[g][short(r)] for r in SIZE} for g in 'FM'}; BODY = body_shape.body()
AX = Matrix([toB(Vector(v)) for v in ((1, 0, 0), (0, 1, 0), (0, 0, 1))]).transposed().to_4x4()
for o in OBJECTS.values(): o.hide_render = True
def color_material(c):
    m = bpy.data.materials.new('p'); m.use_nodes = True; next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED').inputs['Base Color'].default_value = (*[v ** 2.2 for v in rgb(c)], 1); return m
SKIN, BLUSH = color_material('F2D3BC'), color_material('F08C94'); extra = []
next(n for n in BLUSH.node_tree.nodes if n.type == 'BSDF_PRINCIPLED').inputs['Alpha'].default_value = 0.05
def person(id, dx, yaw, pose):
    wing, id = (id, ('P04' if id in ('W01', 'W04') else 'S04') if not ONLY else next((i for i in ONLY if i in REAL), None)) if id in WINGS else (None, id)  # 날개는 옷을 입은 몸에 달아서 보여 줌
    if id is None: sys.exit('날개만 볼 때는 입힐 세트도 적을 것: -- preview W01 P04')
    gender = 'M' if id[0] == 'S' or id in ('J04', 'J05', 'J06') or 'male' in ARGS else 'F'; JOINT, THIN = JOINTS[gender], THINS[gender]
    def world(r): up, a, b = JOINT[r]; m = world(up) if up else Matrix.Translation((dx, 0, 0)) @ Matrix.Rotation(math.radians(yaw), 4, 'Y'); return m @ Matrix.Translation(a) @ Matrix.Rotation(body_shape.tilt(r), 4, 'Z') @ Matrix.Rotation(math.radians(pose.get(r, 0)), 4, 'X') @ Matrix.Translation([-q for q in b])
    def cube(r, size, at, mat, bevel): bpy.ops.mesh.primitive_cube_add(size=1); o = bpy.context.object; o.data.transform(Matrix.Diagonal((size[0], size[2], size[1], 1))); b = o.modifiers.new('b', 'BEVEL'); b.width = bevel; b.segments = 5; o.data.materials.append(mat); o.matrix_world = AX @ (world(r) @ Matrix.Translation(at)) @ AX.inverted(); extra.append(o)
    slots = SETS[id]['slots']; names = [n for gs in slots.values() for g in gs for n in DATA if n.startswith('St%s_' % g)]; names = [n for n in names if ('TorsoM_' in n) == (gender == 'M' and 'Torso' in n)]; skirt_ = any(g in SKIRTS for g in slots['Bottom']); short = any(g in ('Tee', 'TeeCrop', 'Shirt') for g in slots['Top'])
    hat = slots.get('Hat', ['CatEars'])[0] not in ('CatEars', 'PartyHat', 'HeartTopHat', 'BowlerHat', 'GentTopHat') and 'nohat' not in ARGS; names = [n for n in names if not n.startswith('StHair') or ('Low_Head_' in n) == hat and not (hat and 'JesterHood' in slots['Hat'])]; names = [n for n in names if not ('nohat' in ARGS and any(n.startswith('St%s_' % g) for g in slots.get('Hat', [])))]  # 헤어는 둘 중 하나만
    for g, mat in (('Head', SKIN), ('Blush', BLUSH), (os.environ.get('STYLE_MOUTH', 'MouthSmile'), MATERIAL['Face_Low']), ('Face' + gender, MATERIAL['Face%s_Low' % os.environ.get('STYLE_FACE', '')])):  # STYLE_FACE=Flat02 이면 그 눈으로 미리보기
        n = 'St%s_Head_Low' % g; o = OBJECTS[n].copy(); o.data = o.data.copy(); o.hide_render = False; o.data.materials.clear(); o.data.materials.append(mat); t = THIN['Head']; o.matrix_world = AX @ (world('Head') @ Matrix.Diagonal((t[0], t[1], t[2], 1)) @ Matrix.Translation(DATA[n][1])) @ AX.inverted(); sc.collection.objects.link(o); extra.append(o)
    for n in (n for n in DATA if wing and n.startswith('St%s_' % WINGS[wing][0])): o = OBJECTS[n].copy(); o.data = o.data.copy(); o.hide_render = False; o.data.materials.clear(); o.data.materials.append(MATERIAL[wing + '_Low']); o.matrix_world = AX @ (world('UpperTorso') @ Matrix.Translation(Vector((0, 0.12, 0.26)) + DATA[n][1])) @ AX.inverted(); sc.collection.objects.link(o); extra.append(o)
    for n, (vs, fs) in BODY.items():  # 드러나는 맨몸
        k, region, _ = n.split('_')
        if 'Torso' in region and (region[-1] == 'M') != (gender == 'M'): continue
        region = region.replace('TorsoM', 'Torso')
        if not (k == 'BodyNeck' or region == 'Hand' or (short and region == 'LowerArm') or (skirt_ and region == 'UpperLeg' and not any('Tights' in g for g in slots.get('Legs', []))) or (k == 'Body' and region == 'LowerLeg' and skirt_ and not slots.get('Legs'))): continue
        for side in ('',) if region in SIZE else ('Left', 'Right'):
            r = side + region; t = THIN[r]; me = bpy.data.meshes.new(n); me.from_pydata([toB(Vector(v)) for v in vs], [], fs); me.polygons.foreach_set('use_smooth', [True] * len(fs)); me.set_sharp_from_angle(angle=0.8); o = bpy.data.objects.new(n, me); me.materials.append(SKIN); sc.collection.objects.link(o); extra.append(o)
            o.matrix_world = AX @ (world(r) @ Matrix.Translation((0, t[3], 0)) @ Matrix.Rotation(math.pi if side == 'Left' else 0, 4, 'Y') @ Matrix.Diagonal((t[0], t[1], t[2], 1))) @ AX.inverted()
    long_ = not skirt_; boots = tuple('St%s_' % g for q in ('Shoes', 'Legs') for g in slots.get(q, []))
    for n in names:
        if long_ and 'LowerLeg' in n and n.startswith(boots): continue  # 긴 바지 안에 들어간 부츠
        _, r, sheet = n.split('_'); r = r.replace('TorsoM', 'Torso'); o = OBJECTS[n].copy(); o.data = o.data.copy(); o.hide_render = False; o.data.materials.clear(); o.data.materials.append(MATERIAL['%s_%s' % (id, sheet)]); c = DATA[n][1]; t = THIN[r]; f, pivot = (0.94, 0.72) if 'UpperArm' in r else (0.86, -0.5) if 'LowerArm' in r else (1, 0)
        if n.split('_')[0][2:] in SKIRTS: f, pivot = (0.8, 0.2) if r == 'LowerTorso' else (0.65, 0.62)  # StyleCatalog 의 SkirtLength, ShortsLength
        w = AX @ (world(r) @ Matrix.Translation((0, pivot * (1 - f) * t[1] + t[3], 0)) @ Matrix.Diagonal((t[0], f * t[1], t[2], 1)) @ Matrix.Translation(c)) @ AX.inverted(); o.matrix_world = w; bpy.context.scene.collection.objects.link(o); extra.append(o)
sc = bpy.context.scene
for power, angle in ((2.1, (48, 0, 150)), (0.8, (60, 0, -60))): l = bpy.data.lights.new('s', 'SUN'); l.energy = power; l.angle = 0.2; o = bpy.data.objects.new('s', l); o.rotation_euler = [math.radians(a) for a in angle]; sc.collection.objects.link(o)
w = bpy.data.worlds.new('w'); w.use_nodes = True; bg = next(n for n in w.node_tree.nodes if n.type == 'BACKGROUND'); bg.inputs[0].default_value = (0.93, 0.95, 1, 1); bg.inputs[1].default_value = 0.62; sc.world = w
cam = bpy.data.objects.new('c', bpy.data.cameras.new('c')); sc.collection.objects.link(cam); sc.camera = cam; cam.data.type = 'ORTHO'; sc.render.engine = 'CYCLES'; sc.cycles.samples = 24; sc.cycles.transparent_max_bounces = 32; sc.cycles.use_denoising = True; sc.view_settings.view_transform = 'Standard'
def shot(path, target, dist, scale, wide, high, clear=False): cam.location = target + dist; cam.rotation_euler = (-dist).to_track_quat('-Z', 'Y').to_euler(); cam.data.ortho_scale = scale; sc.render.film_transparent = clear; sc.render.resolution_x, sc.render.resolution_y = wide, high; sc.render.filepath = path; bpy.ops.render.render(write_still=True)
def reset():
    for o in extra: bpy.data.objects.remove(o)
    extra.clear()
FRONT, BACK = Vector((0, 20, 3)), Vector((0, -20, 3)); POSE = {'LeftUpperArm': 4, 'RightUpperArm': -4}
CLOSE = 'close' in ARGS; ZOOM = float(os.environ.get('STYLE_ZOOM', 1))  # STYLE_ZOOM=2 이면 미리보기를 두 배 크게
BELOW = 'below' in ARGS  # 아래에서 올려다본 모습: -- preview below S01 P08. 게임처럼 면의 안쪽은 그리지 않아서 뚫려 보이는 곳을 찾을 수 있음
if BELOW:
    for m in list(MATERIAL.values()):
        t = m.node_tree; out = next(n for n in t.nodes if n.type == 'OUTPUT_MATERIAL'); now = out.inputs['Surface'].links[0].from_socket; mix_ = t.nodes.new('ShaderNodeMixShader'); t.links.new(t.nodes.new('ShaderNodeNewGeometry').outputs['Backfacing'], mix_.inputs[0]); t.links.new(now, mix_.inputs[1]); t.links.new(t.nodes.new('ShaderNodeBsdfTransparent').outputs[0], mix_.inputs[2]); t.links.new(mix_.outputs[0], out.inputs['Surface'])
ids = ONLY or REAL + list(WINGS); OUT = ROOT + '/assets/' if not ONLY else os.environ.get('STYLE_OUT', FOLDER) + '/'
for row in range(0, len(ids), 6):
    part = ids[row:row + 6]
    for back in (False, True):
        for i, id in enumerate(part): person(id, (len(part) - 1 - i if not back else i) * 3.7, 74 if 'side' in ARGS else 16, POSE)
        if BELOW:
            for i, id in enumerate(part): shot('%sbelow_%s%s.png' % (OUT, id, '_back' if back else ''), Vector(((len(part) - 1 - i if not back else i) * 3.7, 0, -1.9)), Vector((0, -8 if back else 8, -13)), 2.6, 640, 640)
            reset(); continue
        if CLOSE:  # 얼굴만 크게: -- preview close S01 P04 (side 를 더하면 옆모습. male 을 더하면 남자 체형으로)
            for i, id in enumerate(part): shot('%sface_%s%s.png' % (OUT, id, '_back' if back else ''), Vector(((len(part) - 1 - i if not back else i) * 3.7, 0, 1.55)), BACK if back else FRONT, 2.3, 640, 640)
            reset(); continue
        shot('%sstyle_preview_%d%s.png' % (OUT, row // 6 + 1, '_back' if back else ''), Vector(((len(part) - 1) * 1.85, 0, 0.0)), BACK if back else FRONT, max(3.75 * len(part), 6.4), int(330 * max(len(part), 2) * ZOOM), int(560 * ZOOM)); reset()
if not ONLY or 'icon' in ARGS:  # -- preview icon J01: 그 세트의 그림만 다시
    os.makedirs(ROOT + '/assets/style_icons', exist_ok=True)
    for id in ids: person(id, 0, 18, POSE); shot('%s/assets/style_icons/%s.png' % (ROOT, id), Vector((0, 0, 0.05 if id[0] == 'J' else -0.32)), FRONT, 6.4, 512, 512, True); reset()
print('미리보기', OUT)
