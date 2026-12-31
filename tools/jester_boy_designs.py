# 어릿광대 꾸미기의 남자용 세 벌(J04~J06)의 무늬와 색. 모양은 jester_boy_shapes.py, 칠하는 도구는 jester_designs.py 와 style_designs.py
def coat(c, right, left, vest, opening, y_button, trim, line='D9D2C6'):  # 앞이 벌어진 재킷: 깃 아래와 단추 아래로 조끼(vest)가 보임
    X, Y, f = c.x, c.y, c.z < 0; a = np.abs(X); b = two_tone(c, right, left); d = np.where(f, a - opening(Y), 9); b = seam(b, d - 0.004, 0.02, 0.6); b = where(d < 0, vest(c), b); b = b * (1 - 0.35 * cover(np.where(d < 0, np.abs(d) - 0.02, 9), 0.05))[..., None]
    low_ = np.where(f & (Y < y_button), d - 0.022, 9); b = mix(b, cover(np.abs(low_) - 0.016), trim); b = sewn(b, np.where(f & (Y < y_button), d - 0.060, 9), Y, line); return seam(b, np.where(f, a - 0.285 + 0.03 * Y, 9), 0.010, 0.5)
def coat_back(c, b, trim, art):  # 등: 가운데 솔기, 양쪽의 곡선 솔기와 그림
    X, Y = c.x, c.y; a = np.abs(X); back = c.z > 0; b = where(back, seam(b, a, 0.012, 0.6), b); s = np.where(back, a - 0.165 - 0.10 * smooth(0.35, 0.95, Y), 9); b = seam(b, s, 0.011, 0.55); b = sewn(b, s - 0.020, Y, trim); return art(b, X, Y, back)
def hem_line(c, b, color, at=0.085, w=0.018): return mix(b, cover(np.abs(c.V - at) - w, 0.006), color)
def lapel(color, edge, art=None):  # 깃: U 는 안쪽(0)에서 바깥쪽(1)으로
    def f(c): t = np.where(c.V <= 0.5, c.V * 2, 2 - c.V * 2); b = cloth_(c, color, 0.03); b = art(c, b, t) if art else b; e = (1 - c.U) * 0.15; b = mix(b, cover(e - 0.014), edge); return b * (1 - 0.25 * cover(np.abs(e - 0.020) - 0.003, 0.006))[..., None]
    return f
def hip_art(right, left): return lambda c: where(c.x > 0, right(c, c.y), left(c, c.y))  # 골반: 바지와 같은 무늬가 이어지게 (cloth_of 와 같은 모양의 함수 둘)
def limb_w(c): return c.y - (0.842 if c.region == 'UpperLeg' else 1.661)  # 바지의 높이 (골반 위쪽 끝이 0)
def tail(main, lining, trim, art=None, wide=0.62, long=1.3):  # 재킷의 자락
    def f(c):
        out = c.V <= 0.5; t = np.where(out, c.V * 2, 2 - c.V * 2); X, Y = (c.U - 0.5) * wide, -t * long; e = np.minimum(np.minimum(c.U, 1 - c.U) * wide, (1 - t) * long * 0.8); b = where(out, main(c, X, Y), lining(c, X, Y)); b = where(out, art(b, X, Y), b) if art else b
        b = mix(b, cover(e - 0.018), trim); return sewn(b, np.where(out, e - 0.044, 9), Y, 'D9D2C6', 16)
    return f
def solid(color): return lambda c, X, Y: cloth_(c, color)
def diamonds(one, two, m=5.2): return lambda c, X, Y: mix(cloth_(c, one), lattice(X * m + 0.5, Y * m * 0.62), two)

# ==== J04 세 뿔 어릿광대 ====
def trio_cap(c):  # 모자: 앞은 두 색, 뒤는 하양, 테두리는 마름모 띠
    a = turn_(c); b = two_tone(c, COAL, RED); back = np.abs(a) > 2.2; b = where(back, cloth_(c, IVORY), b); b = seam(b, np.where(back, 9, c.x), 0.014, 0.6); b = ladder(b, np.where(back, 9, c.x), c.y + c.z, gap=0.085)
    b = seam(b, (np.abs(a) - 2.2) * 0.5, 0.014, 0.5); band = c.V - 0.185; k = lattice(c.U * 24, c.V * 11 + 0.5); b = mix(b, cover(band, 0.008), mix(cloth_(c, IVORY), k, '2B262E')); b = mix(b, cover(np.abs(band) - 0.014, 0.006), GOLD); return mix(b, cover(np.abs(c.V - 0.045) - 0.014, 0.006), GOLD)
def split_mask(c):  # 반쪽 가면: 웃는 눈과 작은 마름모만
    X, Y = c.x, c.y; a = np.abs(X); b = plain(c, 'F3EDE2') * (1 - 0.10 * smooth(0.38, 0.56, a))[..., None]; u = (a - 0.285) / 0.135; y0 = Y + 0.150 - 0.055 * (1 - u ** 2); d = np.where(np.abs(u) < 1, np.abs(y0) - 0.021 * np.sqrt(clip(1 - u ** 2)) - 0.003, 9); b = shadow(b, d - 0.010, 0.3); b = mix(b, cover(d), '151117')
    b = shape(b, gem_at(a, Y, 0.285, -0.335, 0.034, 1.7), RED); b = shape(b, gem_at(a, Y, 0.285, 0.045, 0.024, 1.9), '2A262E'); s = np.where(a < 0.20, np.abs(Y + 0.425 - 0.055 * smooth(0, 0.21, a) ** 1.4) - 0.0065, 9); b = mix(b, cover(s, 0.004), '1A1015'); return mix(b, cover(np.minimum(np.minimum(c.U, (1 - c.V) * 1.4), c.V * 1.4) * 0.6 - 0.012, 0.004), GOLD)
def joker_vest(c): k = lattice(c.x * 6.5 + 0.5, c.y * 4.2); b = mix(cloth_(c, IVORY), k, 'C9BFB0'); b = seam(b, c.x, 0.010, 0.5); return mix(b, clip(1 - np.abs(k - 0.5) * 7) * 0.6, GOLD)
def joker_torso(c):
    b = coat(c, COAL, RED, joker_vest, JOKER_OPEN, 0.36, GOLD); b = coat_back(c, b, 'D9D2C6', lambda b, X, Y, on_: where(on_, shape(b, gem_at(X, Y, 0, 0.60, 0.115, 1.5), IVORY, GOLD), b)); b = crosses(b, c.x, c.y, ((0.34, 0.62, 0.1), (-0.34, 0.66, 0.4), (0.33, 0.20, -0.2), (-0.34, 0.16, 0.2)), 0.030, on_=c.z < 0); return hem_line(c, b, GOLD)
def harlequin(c, w, main, second): u = c.U * (7 if c.region != 'LowerTorso' else 10); k = lattice(u, w * 2.55); return mix(mix(cloth_(c, main), k, second), clip(1 - np.abs(k - 0.5) * 7) * 0.55, GOLD)
def balloon(main, second, sock_):  # 풍선 바지: 마름모 무늬, 발목의 띠, 그 아래는 스타킹
    def f(c):
        w = limb_w(c); b = harlequin(c, w, main, second); b = where(w < -1.835, cloth_(c, COAL if second != COAL else RED), b); b = mix(b, cover(np.abs(np.abs(w + 1.915) - 0.058) - 0.010), GOLD)
        s = np.abs(((w / 0.13) % 1) - 0.5) - 0.25; b = where(w < -1.99, mix(cloth_(c, IVORY), cover(s * 0.13), sock_), b); return b * (1 - 0.30 * np.exp(-((w + 1.835) / 0.03) ** 2) * (w > -1.85))[..., None]
    return f
def curl_shoe(main, trim): return lambda c: mix(leather(main, 'FFFFFF', 0.4)(c), cover(np.abs(c.V - 0.90) - 0.05, 0.01), trim)
jester('J04', dict(Hat=['TrioCap'], Face=['HalfMask'], Neck=['NeatRuff'], Top=['JokerBodice'], Bottom=['BalloonTrousers'], Shoes=['CurlShoes']),
    {'mask': split_mask, 'torso': joker_torso, 'collar': ruffled(IVORY, 'C9BFB0', RED, 0.05, line=COAL), 'collar2': lapel(IVORY, GOLD, lambda c, b, t: mix(b, cover(np.abs(((c.U * 1.0 + t * 7) % 1) - 0.5) * 0.12 - 0.030), COAL))},
    {'big': trio_cap, 'hornR': jester_horn(COAL, RED), 'hornL': jester_horn(RED, COAL), 'leg': jester_horn(IVORY, 'C9BFB0'), 'waist': hip_art(lambda c, w: harlequin(c, w, IVORY, RED), lambda c, w: harlequin(c, w, IVORY, COAL)), 'under': tail(solid(COAL), diamonds(RED, WINE), GOLD, lambda b, X, Y: shape(b, gem_at(X, Y, 0, -0.80, 0.10, 1.6), RED, IVORY)), 'extraskirt': tail(solid(RED), solid(COAL), GOLD, lambda b, X, Y: shape(b, gem_at(X, Y, 0, -0.42, 0.07, 1.6), IVORY, COAL), 0.50, 0.78)},
    {'darm': pair(jester_arm(COAL, IVORY, RED), jester_arm(RED, IVORY, COAL)), 'dfore': pair(jester_fore(COAL, RED), jester_fore(RED, COAL)), 'dcuff': pair(points_up(RED, GOLD), points_up(COAL, GOLD)), 'dfrill': ruffled(IVORY, 'C9BFB0', 'D9CFBE', 0.08),
     'dthigh': pair(balloon(IVORY, RED, RED), balloon(IVORY, COAL, COAL)), 'dshin': pair(balloon(IVORY, RED, RED), balloon(IVORY, COAL, COAL)), 'dshoe': pair(curl_shoe(COAL, GOLD), curl_shoe(RED, GOLD)), 'dshaft': pair(leather(COAL), leather(RED)), 'dsole': dsole('1D191F', GOLD)}, J_ROLES, ('Shag', 'A9A6A8', 'F1EEE9'))

# ==== J05 서커스 소년 ====
def bowler_hat(c): t = c.V * 16; b = cloth_(c, COAL); s = np.abs(((c.U * 16) % 1) - 0.5) - 0.25; band = np.abs(t - 8.9) - 1.0; b = mix(b, cover(band, 0.05), mix(cloth_(c, IVORY), cover(s * 0.12), ROSE)); b = mix(b, cover(np.abs(band) - 0.10, 0.05), '15121A'); return mix(b, cover(np.abs(t - 4.0) - 0.75, 0.06), ROSE)
def two_dots(b, u, v, r): few = lambda i, j: (i + j * 2) % 3 == 0; return dots(dots(b, u, v, r, COAL, keep=lambda i, j: ~few(i, j)), u, v, r, ROSE, keep=few)
def boy_torso(c):  # 세로줄 조끼. 목둘레로 물방울 셔츠가 보임
    X, Y, f = c.x, c.y, c.z < 0; a = np.abs(X); k = np.abs(((X * 9.5) % 1) - 0.5) - 0.25; vest = mix(cloth_(c, ROSE), cover(k / 9.5), WINE); vest = mix(vest, cover(np.abs(k) / 9.5 - 0.0025, 0.004) * 0.7, 'E6B9A8'); b = where(f, vest, mix(cloth_(c, COAL), lattice(X * 4.2 + 0.5, Y * 2.7), '3A333E'))
    d = np.where(f, a - 0.015 - 0.19 * smooth(0.56, 0.98, Y), 9); b = where(d < 0, two_dots(cloth_(c, IVORY), X * 8, Y * 8, 0.15), b); b = mix(b, cover(np.abs(d) - 0.016), IVORY); b = mix(b, cover(np.abs(d) - 0.004) * (np.sin(Y * 90) > 0), COAL); b = seam(b, np.where(f & (Y < 0.56), a - 0.004, 9), 0.012, 0.6)
    p = np.where(f, np.maximum(np.abs(a - 0.225) - 0.085, np.abs(Y - 0.215 - 0.10 * (a - 0.225)) - 0.024), 9); b = shape(b, p, COAL, IVORY)  # 주머니
    return hem_line(c, where((~f) & (Y < 0.70), lacing(b, X, Y, 0.06, 0.62, 0.075, 0.112, ROSE, 0.010), b), IVORY)
def boy_sleeve(c): return where((c.region == 'LowerArm') & (c.y < -0.235), cloth_(c, ROSE), two_dots(cloth_(c, IVORY), c.U * 10, c.y * 8, 0.18))
def boy_stripe(c): s = np.abs(((c.U * 12) % 1) - 0.5) - 0.25; return where((c.region == 'LowerArm') & (c.y < -0.235), cloth_(c, COAL), mix(cloth_(c, IVORY), cover(s * 0.13), ROSE))
def baggy(cloth_of, cuff, one, two, patch):  # 통 넓은 바지: 접어 올린 밑단과 그 아래의 줄무늬 양말
    def f(c):
        w = limb_w(c); a = turn_(c); X = a * 0.36; b = cloth_of(c, w); b = seam(b, np.abs(np.abs(a) - np.pi / 2) * 0.36, 0.012, 0.45)
        d = np.maximum(np.abs(X - 0.02) - 0.115, np.abs(w + 1.33) - 0.105); b = shape(b, d, patch); b = sewn(b, d + 0.020, X + w, 'EDE6DA', 22); b = ladder(b, np.where(np.abs(np.abs(X - 0.02) - 0.115) < 0.04, d, 9), w, 'EDE6DA', 0.05, 0.022)
        b = where(w < -1.845, cloth_(c, cuff), b); b = sewn(sewn(b, w + 1.885, X, 'EDE6DA'), w + 2.000, X, 'EDE6DA'); k = np.abs(((w / 0.115) % 1) - 0.5) - 0.25; return where(w < -2.052, mix(cloth_(c, one), cover(k * 0.115), two), b)
    return f
def big_dots(c, w): few = lambda i, j: (i * 3 + j) % 4 == 0; b = dots(cloth_(c, COAL), c.U * 7, w * 3.6, 0.20, IVORY, keep=lambda i, j: ~few(i, j)); return dots(b, c.U * 7, w * 3.6, 0.20, ROSE, keep=few)
def tent_stripes(c, w): n = 9 if c.region != 'LowerTorso' else 13; s = np.abs(((c.U * n) % 1) - 0.5) - 0.25; return mix(cloth_(c, IVORY), cover(s * 0.25), ROSE)
def clown_shoe(main, trim): return with_laces(lambda c: mix(leather(main, 'FFFFFF', 0.45)(c), cover(np.abs(c.V - 0.90) - 0.05, 0.01), trim), trim, 2, 0.30, 0.06, -0.40, 0.10)
BAGGY = pair(baggy(big_dots, ROSE, IVORY, ROSE, ROSE), baggy(tent_stripes, COAL, COAL, IVORY, COAL))
jester('J05', dict(Hat=['BowlerHat'], Face=['ClownNose'], Neck=['BigBow'], Top=['BoyBodice'], Bottom=['BaggyTrousers'], Shoes=['ClownShoes']),
    {'torso': boy_torso, 'collar': ruffled(IVORY, 'C9BFB0', ROSE, 0.05, line=COAL)},
    {'big': bowler_hat, 'waist': lambda c: where(c.y > 0.075, cloth_(c, WINE), hip_art(big_dots, tent_stripes)(c))},
    {'darm': pair(boy_sleeve, boy_stripe), 'dfore': pair(boy_sleeve, boy_stripe), 'dfrill': ruffled(IVORY, 'C9BFB0', ROSE, 0.09, 60), 'dthigh': BAGGY, 'dshin': BAGGY,
     'dshoe': pair(clown_shoe(COAL, IVORY), clown_shoe(ROSE, IVORY)), 'dshaft': pair(leather(COAL), leather(ROSE)), 'dsole': pair(dsole(WINE, IVORY), dsole('1D191F', IVORY))},
    {**J_ROLES, 'Red': ROSE, 'Pink': ROSE}, ('Tousle', '1B181E', '55505C', 'A85A70', 'F0B9C6'))

# ==== J06 하트 신사 ====
def gent_hat_art(c):  # 실크해트. V 의 나눔은 J03 의 모자와 같음
    t = c.V * 19; b = cloth_(c, SLATE); band = np.abs(t - 8.6) - 1.35; b = mix(b, cover(band, 0.06), cloth_(c, SCARLET)); b = mix(b, cover(np.abs(band) - 0.10, 0.05), IVORY); s = np.abs(((c.U * 26) % 1) - 0.5) - 0.42; b = where((t > 10.2) & (t < 14.6), b * (1 + 0.35 * cover(s * 0.08))[..., None], b); b = mix(b, cover(np.abs(t - 14.75) - 0.32, 0.06), SCARLET); return mix(b, cover(np.abs(t - 3.3) - 0.75, 0.08), SCARLET)
def gent_vest(c): return seam(where(c.y > 0.55, cloth_(c, IVORY), mix(cloth_(c, SCARLET), lattice(c.x * 6.0 + 0.5, c.y * 4.0), IVORY)), c.x, 0.010, 0.6)  # 체크 조끼. 크라바트 뒤는 하얀 셔츠
def gent_torso(c):
    b = coat(c, SLATE, SLATE, gent_vest, GENT_OPEN, 0.28, SCARLET, '9A96A6')
    def art(b, X, Y, on_): b = where(on_, shape(b, heart_at(X, Y, 0, 0.62, 0.150), SCARLET, IVORY), b); return where(on_, shape(b, club_at(X, Y, 0, 0.20, 0.075), IVORY, '16151A'), b)
    b = coat_back(c, b, '9A96A6', art); p = np.where(c.z < 0, np.maximum(np.abs(c.x - 0.285) - 0.055, np.abs(c.y - 0.56) - 0.016), 9); return hem_line(c, shape(b, p, SCARLET), SCARLET)
def gent_arm(c): a = turn_(c); X = (a - np.pi / 2) * 0.20; b = cloth_(c, SLATE, 0.07); b = mix(b, cover(np.abs(np.abs(X) - 0.050) - 0.009), SCARLET); y = ((c.y / 0.19) % 1 - 0.5) * 0.19; return where(np.abs(X) < 0.04, shape(b, gem_at(X, y, 0, 0, 0.020, 1.7), IVORY), b)
def gent_fore(c): b = where(c.y < -0.072, mix(cloth_(c, SCARLET), lattice(c.U * 9, c.y * 7.5), SLATE), gent_arm(c)); return mix(b, cover(np.abs(np.abs(c.y + 0.222) - 0.125) - 0.011), IVORY)
def riding(cloth_of, boot, trim, lace_):  # 승마 바지와 무릎 아래의 긴 부츠
    def f(c):
        w = limb_w(c); a = turn_(c); X = a * 0.27; b = cloth_of(c, w, X); b = seam(b, np.abs(np.abs(a) - np.pi / 2) * 0.3, 0.012, 0.45); q = leather(boot, 'FFFFFF', 0.5)(c); q = where(np.abs(a) < 1.2, lacing(q, X, w, -2.16, -1.56, 0.066, 0.10, lace_, 0.011), q); q = seam(q, np.abs(np.abs(a) - 1.75) * 0.27, 0.014, 0.55); q = mix(q, cover(np.abs(w + 1.375) - 0.042), trim); return where(w < -1.33, sewn(q, w + 1.445, X), b)
    return f
def gent_check(c, w, X): k = lattice(c.U * (6 if c.region != 'LowerTorso' else 9), w * 2.4); b = mix(cloth_(c, SCARLET), k, SLATE); return mix(b, clip(1 - np.abs(k - 0.5) * 7) * 0.5, '120F14')
def gent_pin(c, w, X):  # 가는 세로줄과 하트
    b = cloth_(c, SLATE, 0.07); s = np.abs(((c.U * 22) % 1) - 0.5) * 0.09 - 0.0045; b = mix(b, cover(s) * 0.75, '8A8794')
    for x, y, r, col in ((0.03, -0.78, 0.085, SCARLET), (0.30, -1.02, 0.060, IVORY), (-0.18, -1.10, 0.050, IVORY)): b = shape(b, heart_at(X, w, x, y, r), col, IVORY if col == SCARLET else SCARLET)
    return b
def gent_boot(main, cap_): return lambda c: seam(mix(leather(main, 'FFFFFF', 0.5)(c), cover(0.42 + 0.06 * np.cos(c.x * 5) + c.z, 0.02), cap_), -c.z - 0.42 - 0.06 * np.cos(c.x * 5), 0.02, 0.6)
def gent_tail(b, X, Y): k = lattice(X * 6.2 + 0.5, Y * 4.2); band = np.abs(Y + 0.62) - 0.115; b = mix(b, cover(band), mix(np.ones(b.shape) * rgb(SCARLET), k, SLATE)); b = mix(b, cover(np.abs(band) - 0.010), IVORY); return shape(b, heart_at(X, Y, 0, -1.10, 0.140), IVORY, SCARLET)
BOOT = '211F28'; RIDING = pair(riding(gent_check, BOOT, SCARLET, IVORY), riding(gent_pin, SCARLET, BOOT, IVORY))
jester('J06', dict(Hat=['GentTopHat'], Face=['HeartMonocle'], Neck=['Cravat'], Top=['GentBodice'], Bottom=['RidingTrousers'], Shoes=['GentBoots']),
    {'torso': gent_torso, 'inner': lambda c: cloth_(c, IVORY), 'collar': ruffled(IVORY, 'C9BFB0', 'F7F2E8', 0.09, 24, True), 'collar2': lapel(SCARLET, IVORY, lambda c, b, t: b * (1 - 0.10 * (np.sin((c.U + t * 3) * 60) > 0))[..., None])},
    {'big': gent_hat_art, 'waist': hip_art(lambda c, w: gent_check(c, w, 0), lambda c, w: gent_pin(c, w, 9 + 0 * w)), 'under': tail(solid(SLATE), diamonds(SCARLET, '8E1524'), SCARLET, gent_tail, 0.66, 1.72), 'extraskirt': tail(solid(SLATE), solid(SCARLET), SCARLET, lambda b, X, Y: shape(b, club_at(X, Y, 0, -0.58, 0.085), IVORY, SCARLET), 0.42, 1.05)},
    {'darm': gent_arm, 'dfore': gent_fore, 'dfrill': ruffled(IVORY, 'C9BFB0', 'F7F2E8', 0.08), 'dthigh': RIDING, 'dshin': RIDING, 'dshoe': pair(gent_boot(BOOT, SCARLET), gent_boot(SCARLET, BOOT)), 'dshaft': pair(leather(BOOT), leather(SCARLET)), 'dsole': dsole('1D1B22', IVORY)},
    {**J_ROLES, 'Red': SCARLET, 'Black': SLATE, 'Metal': 'D2AE62', 'MetalDark': '5A4724', 'Pink': SCARLET}, ('Curtain', '1D1C23', '4A4856'))
