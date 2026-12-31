-- ReplicatedStorage -> AnimalShapes (ModuleScript)
-- 로컬 파일: src/replicated/AnimalShapes.luau
--
-- 동물 6종과 전설의 동물 4종의 복셀(네모난 칸) 모양. 서버는 Height(발밑에서 몸통 가운데까지)만 쓰고, 그리는 것은 클라이언트의 AnimalView
--   좌표는 칸 단위: x 는 몸 가운데가 0, y 는 발밑이 0, z 는 앞쪽이 -. 칸 하나의 크기는 begin 의 첫 번째 값
--   Swing 이 있는 파트는 Top 만큼 위를 축으로 앞뒤로 흔들리는 다리 (1 과 -1 은 서로 반대로 움직임)
--   첫 번째 파트는 몸통이어야 함 (AnimalView 가 몸을 드는 축을 여기서 구함)
--   Sit 이 있는 파트는 물에 앉을 때(State 가 Bathe) 앞으로 뻗는 다리. 그때 몸은 Sink 만큼 내려감
--   Hue 가 있는 파트는 무지개색으로 천천히 바뀜. Material, Light: 재질과 빛 { Color, Range, Brightness } (생략하면 보통 재질이고 빛이 없음)
--   Hop: 걸을 때 통통 튀는 높이, WarnPitch: 위협할 때 몸을 드는 각도 (음수면 앞으로 숙임)

local BLACK = Color3.fromRGB(30, 28, 30)
local WHITE = Color3.fromRGB(244, 242, 238)
local PINK = Color3.fromRGB(222, 150, 148)

local shapes = {}
local parts: { any } = {} -- 지금 만들고 있는 동물의 파트
local unit, height = 1, 1
local random = Random.new(1)

local function begin(name: string, voxelSize: number, bodyHeight: number, hop: number, warnPitch: number)
	parts, unit, height = {}, voxelSize, bodyHeight
	random = Random.new(#name) -- 같은 동물은 항상 같은 무늬
	shapes[name] = { Height = bodyHeight, Hop = hop, WarnPitch = warnPitch, Parts = parts }
end

-- 두 모서리 사이를 채운 상자
local function box(x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: Color3): any
	local info = {
		Size = Vector3.new(x1 - x0, y1 - y0, z1 - z0) * unit,
		Offset = Vector3.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2) * unit - Vector3.new(0, height, 0),
		Color = color,
	}
	table.insert(parts, info)
	return info
end

-- 왼쪽과 오른쪽에 하나씩
local function pair(x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: Color3)
	box(-x1, -x0, y0, y1, z0, z1, color)
	box(x0, x1, y0, y1, z0, z1, color)
end

-- 다리: top 은 흔들리는 축의 높이(칸), swing 은 왼쪽 다리가 움직이는 방향
local function leg(x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: Color3, top: number, swing: number, isSitting: boolean?)
	for _, side in { -1, 1 } do
		local info = if side < 0 then box(-x1, -x0, y0, y1, z0, z1, color) else box(x0, x1, y0, y1, z0, z1, color)
		info.Swing = -side * swing
		info.Sit = isSitting
		info.Top = (top - (y0 + y1) / 2) * unit
	end
end

-- 털 무늬: 옆면과 윗면에 색이 조금 다른 칸을 섞음
local function fur(x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: Color3)
	local info = box(x0, x1, y0, y1, z0, z1, color)
	for i = 1, 11 do
		local shade = if i % 2 == 0 then color:Lerp(WHITE, 0.13) else color:Lerp(BLACK, 0.16)
		local z = random:NextInteger(z0, z1 - 1)
		if i <= 8 then
			local y = random:NextInteger(y0, y1 - 1)
			local x = if i <= 4 then x0 else x1
			box(x - 0.04, x + 0.04, y, y + 1, z, z + 1, shade)
		else
			local x = random:NextInteger(x0, x1 - 1)
			box(x, x + 1, y1 - 0.04, y1 + 0.04, z, z + 1, shade)
		end
	end
	return info
end

-- 꿩
local PHEASANT, BREAST = Color3.fromRGB(168, 92, 44), Color3.fromRGB(140, 58, 36)
local GREEN, WING = Color3.fromRGB(28, 98, 82), Color3.fromRGB(112, 68, 42)
local GOLD, RED = Color3.fromRGB(226, 184, 84), Color3.fromRGB(200, 40, 40)
begin("Pheasant", 0.1375, 1.1, 0.15, 0)
fur(-3, 3, 5, 11, -5, 5, PHEASANT)
box(-2, 2, 6, 10, -6, -5, BREAST)
box(-2, 2, 11, 12, -3, 4, WING)
box(-2, 2, 10, 15, -6, -3, GREEN)
box(-2.1, 2.1, 12, 13, -6.1, -2.9, WHITE) -- 흰 목띠
box(-2, 2, 15, 19, -7, -3, GREEN)
box(-1, 1, 16, 17, -9, -7, GOLD) -- 부리
pair(1.5, 2.1, 16, 18, -6, -4, RED)
pair(1.6, 2.2, 17, 18, -6, -5, BLACK)
pair(1, 2, 19, 20, -4, -3, GREEN)
pair(3, 4, 6, 10, -3, 4, WING)
pair(3.5, 4.1, 7, 8, -2, 0, GOLD)
pair(3.5, 4.1, 8, 9, 1, 3, GOLD)
box(-2, 2, 9, 11, 5, 8, WING)
box(-1, 1, 10, 11, 8, 20, PHEASANT) -- 긴 꼬리
box(-1.1, 1.1, 9.9, 11.1, 10, 11, WING)
box(-1.1, 1.1, 9.9, 11.1, 13, 14, WING)
box(-1.1, 1.1, 9.9, 11.1, 16, 17, WING)
leg(1, 2, 1, 5, 0, 1, GOLD, 5, 1)
leg(1, 2, 0, 1, -2, 1, GOLD, 5, 1)

-- 토끼
local RABBIT, RABBIT_LIGHT = Color3.fromRGB(186, 174, 162), Color3.fromRGB(236, 230, 222)
begin("Rabbit", 0.15, 0.9, 0.7, 0)
fur(-3, 3, 2, 9, -4, 6, RABBIT)
box(-2, 2, 9, 10, -2, 5, RABBIT)
box(-2, 2, 3, 8, -5, -4, RABBIT_LIGHT)
fur(-3, 3, 7, 12, -9, -4, RABBIT)
box(-2, 2, 7, 9, -10, -9, RABBIT_LIGHT)
box(-0.5, 0.5, 8.2, 9.1, -10.1, -9.5, PINK)
pair(2, 3.1, 9, 11, -8, -6, BLACK)
pair(2.5, 3.2, 10, 11, -8.1, -7, WHITE)
pair(1, 3, 12, 19, -6, -5, RABBIT) -- 귀
pair(1.5, 2.5, 12.5, 18, -6.1, -5.5, PINK)
pair(3, 4, 1, 6, 1, 6, RABBIT) -- 뒷다리 근육
box(-2, 2, 5, 8, 6, 8, WHITE)
leg(1, 3, 0, 2, -4, -2, RABBIT_LIGHT, 3, 1)
leg(2, 4, 0, 1, 0, 5, RABBIT_LIGHT, 3, -1)

-- 사슴과 순록은 크기, 색, 뿔이 다름. horn 은 뿔의 길이(칸)
local HORN = Color3.fromRGB(216, 200, 172)
local function makeDeer(color: Color3, neck: Color3, horn: number, isReindeer: boolean)
	local dark, light = color:Lerp(BLACK, 0.35), color:Lerp(WHITE, 0.55)
	fur(-3, 3, 8, 14, -7, 7, color)
	box(-2, 2, 14, 15, -6, 6, dark)
	box(-2, 2, 7, 8, -5, 5, light)
	box(-2, 2, 9, 14, 7, 8, WHITE) -- 엉덩이의 흰 털
	box(-1, 1, 11, 14, 8, 9, dark)
	box(-2, 2, 10, 17, -9, -6, neck)
	box(-2, 2, 16, 19, -10, -7, neck)
	box(-2, 2, 19, 22, -12, -7, color)
	box(-1, 1, 19, 21, -15, -12, light)
	box(-1.1, 1.1, 20, 21.1, -15.1, -14, BLACK)
	pair(1.5, 2.1, 20, 21, -11, -10, BLACK)
	pair(2, 4, 21, 22, -8, -7, color) -- 귀
	pair(1, 2, 22, 24, -9, -8, HORN)
	pair(2, 3, 24, 24 + horn, -9, -8, HORN)
	pair(3, 4, 24 + horn, 26 + horn, -9, -8, HORN)
	pair(2, 3, 25, 26, -11, -9, HORN)
	leg(1, 3, 5, 9, -6, -3, color, 9, 1)
	leg(2, 3, 1, 5, -5, -4, dark, 9, 1)
	leg(2, 3, 0, 1, -5, -4, BLACK, 9, 1)
	leg(1, 3, 5, 9, 3, 6, color, 9, -1)
	leg(2, 3, 1, 5, 4, 5, dark, 9, -1)
	leg(2, 3, 0, 1, 4, 5, BLACK, 9, -1)
	if isReindeer then
		box(-2, 2, 8, 14, -10, -9, neck) -- 가슴의 긴 털
		pair(3, 5, 28, 29, -9, -8, HORN)
		pair(5, 6, 29, 31, -9, -8, HORN)
		pair(2, 3, 29, 30, -12, -9, HORN)
	else
		pair(2.5, 3.1, 11, 12, -3, -2, light) -- 등의 흰 점
		pair(2.5, 3.1, 12, 13, 0, 1, light)
		pair(2.5, 3.1, 11, 12, 3, 4, light)
		pair(2.5, 3.1, 12, 13, 5, 6, light)
	end
end
local DEER = Color3.fromRGB(150, 104, 66)
local REINDEER, REINDEER_NECK = Color3.fromRGB(112, 98, 88), Color3.fromRGB(222, 216, 206)
begin("Deer", 0.3, 3.15, 0.12, 0)
makeDeer(DEER, DEER, 3, false)
begin("Reindeer", 0.36, 3.78, 0.12, 0)
makeDeer(REINDEER, REINDEER_NECK, 7, true)

-- 루돌프: 큰 순록에 빛나는 빨간 코
begin("RedNose", 0.42, 4.41, 0.12, 0)
makeDeer(Color3.fromRGB(146, 92, 58), Color3.fromRGB(240, 226, 200), 8, true)
do
	local nose = box(-1.7, 1.7, 19.4, 22, -16.6, -14, Color3.fromRGB(255, 48, 40))
	nose.Material = Enum.Material.Neon
	nose.Light = { Color = Color3.fromRGB(255, 70, 60), Range = 22, Brightness = 2 }
end

-- 늑대
local WOLF, WOLF_DARK, WOLF_LIGHT = Color3.fromRGB(128, 134, 144), Color3.fromRGB(78, 82, 92), Color3.fromRGB(204, 208, 212)
local AMBER = Color3.fromRGB(246, 196, 60)
local function makeWolf()
	fur(-3, 3, 6, 11, -7, 7, WOLF)
	box(-2, 2, 11, 12, -7, 6, WOLF_DARK)
	box(-2, 2, 5, 6, -5, 5, WOLF_LIGHT)
	fur(-4, 4, 7, 13, -8, -4, WOLF_DARK) -- 어깨의 갈기
	box(-2, 2, 6, 11, -9, -8, WOLF_LIGHT)
	fur(-3, 3, 11, 16, -13, -8, WOLF)
	pair(3, 4, 11, 14, -11, -9, WOLF_LIGHT)
	box(-2, 2, 11, 13, -16, -13, WOLF_LIGHT)
	box(-1, 1, 13, 14, -16, -13, WOLF_DARK)
	box(-1, 1, 12, 14, -17, -16, BLACK)
	pair(1, 2, 10, 11, -16, -15, WHITE) -- 송곳니
	pair(2, 3.1, 14, 15, -13.1, -12, AMBER)
	pair(2.5, 3.2, 14, 15, -13.2, -12.5, BLACK)
	pair(1, 3, 16, 18, -10, -9, WOLF_DARK)
	pair(2, 3, 18, 19, -10, -9, WOLF_DARK)
	pair(1.5, 2.5, 16, 17.5, -10.1, -9.5, PINK)
	box(-1, 1, 9, 11, 7, 9, WOLF_DARK)
	box(-2, 2, 7, 11, 9, 13, WOLF_DARK)
	box(-1, 1, 7, 9, 13, 15, WOLF_LIGHT)
	leg(1, 3, 3, 7, -6, -3, WOLF, 7, 1)
	leg(1, 3, 1, 3, -5, -3, WOLF_LIGHT, 7, 1)
	leg(1, 3, 0, 1, -6, -3, WOLF_DARK, 7, 1)
	leg(1, 3, 3, 7, 3, 6, WOLF, 7, -1)
	leg(1, 3, 1, 3, 4, 6, WOLF_LIGHT, 7, -1)
	leg(1, 3, 0, 1, 3, 6, WOLF_DARK, 7, -1)
end
begin("Wolf", 0.25, 2.25, 0.12, -9)
makeWolf()
-- 무지개 늑대: 큰 늑대의 털을 머리에서 꼬리까지 무지개색으로. 눈, 코, 송곳니는 그대로
begin("RainbowWolf", 0.42, 3.78, 0.12, -9)
makeWolf()
for _, info in parts do
	if info.Color ~= BLACK and info.Color ~= WHITE and info.Color ~= PINK and info.Color ~= AMBER then
		local _, _, value = info.Color:ToHSV()
		info.Hue = info.Offset.Z / unit / 32 -- 몸길이(32칸)에 무지개 한 벌
		info.Value = 0.6 + 0.4 * value
		info.Color = Color3.fromHSV(info.Hue % 1, 0.6, info.Value)
	end
end

-- 곰
local function makeBear(BEAR: Color3, BEAR_DARK: Color3, BEAR_LIGHT: Color3)
	fur(-4, 4, 4, 12, -7, 7, BEAR)
	box(-3, 3, 12, 14, -6, -1, BEAR) -- 솟은 어깨
	box(-3, 3, 12, 13, 1, 6, BEAR)
	box(-3, 3, 3, 4, -5, 5, BEAR_DARK)
	pair(4, 5, 5, 11, -6, -1, BEAR)
	pair(4, 5, 5, 11, 2, 6, BEAR)
	box(-3, 3, 7, 13, -9, -7, BEAR)
	fur(-3, 3, 8, 14, -13, -9, BEAR)
	pair(3, 4, 8, 11, -12, -9, BEAR)
	box(-2, 2, 8, 11, -16, -13, BEAR_LIGHT)
	box(-1, 1, 10, 11.1, -16.2, -15, BLACK)
	box(-1.5, 1.5, 8.5, 9, -16.1, -15, BEAR_DARK) -- 입
	pair(1, 2, 11.5, 12.5, -13.1, -12.5, BLACK)
	pair(1, 1.5, 12, 12.5, -13.2, -12.5, WHITE)
	pair(2, 4, 14, 16, -11, -10, BEAR)
	pair(2.5, 3.5, 14, 15.5, -11.1, -10.5, BEAR_LIGHT)
	box(-1, 1, 9, 11, 7, 8, BEAR_DARK)
	leg(1, 4, 2, 6, -6, -3, BEAR, 6, 1)
	leg(1, 4, 0, 2, -7, -3, BEAR_DARK, 6, 1)
	leg(1.2, 1.7, 0, 0.6, -7.6, -7, WHITE, 6, 1) -- 발톱
	leg(2.3, 2.8, 0, 0.6, -7.6, -7, WHITE, 6, 1)
	leg(3.4, 3.9, 0, 0.6, -7.6, -7, WHITE, 6, 1)
	leg(1, 4, 2, 6, 3, 6, BEAR, 6, -1)
	leg(1, 4, 0, 2, 2, 6, BEAR_DARK, 6, -1)
end
begin("Bear", 0.4, 3.2, 0.15, 38)
makeBear(Color3.fromRGB(98, 68, 48), Color3.fromRGB(62, 43, 33), Color3.fromRGB(170, 132, 96))
begin("PolarBear", 0.75, 6, 0.2, 38) -- 거대 백곰
makeBear(Color3.fromRGB(240, 238, 228), Color3.fromRGB(198, 196, 190), Color3.fromRGB(222, 212, 192))

-- 거대 예티: 두 발로 걷고 팔이 긺. 온천에서는 다리를 뻗고 앉음
local YETI, YETI_SHADE, YETI_SKIN = Color3.fromRGB(226, 236, 246), Color3.fromRGB(176, 200, 224), Color3.fromRGB(96, 122, 156)
begin("Yeti", 0.8, 8, 0.25, -12)
shapes.Yeti.Sink = 4
fur(-5, 5, 6, 14, -3, 3, YETI)
box(-4, 4, 5, 7, -2.6, 2.6, YETI_SHADE)
box(-3, 3, 7, 12, -3.4, -3, YETI_SHADE) -- 배의 털
pair(4, 7, 11, 15, -2.6, 2.6, YETI) -- 어깨
fur(-3, 3, 14, 19, -4, 2, YETI)
box(-2, 2, 19, 20, -3, 1, YETI) -- 솟은 정수리
box(-2.2, 2.2, 14.6, 18, -4.4, -4, YETI_SKIN) -- 얼굴
box(-2.6, 2.6, 17.4, 18.3, -4.9, -4, YETI_SHADE) -- 눈썹뼈
pair(0.6, 1.6, 16.4, 17.3, -4.6, -4.3, Color3.fromRGB(120, 230, 255))
pair(0.9, 1.3, 16.5, 17.1, -4.7, -4.5, BLACK)
box(-0.7, 0.7, 15.7, 16.4, -4.8, -4.3, BLACK) -- 코
box(-1.5, 1.5, 14.9, 15.4, -4.6, -4.3, BLACK) -- 입
pair(0.8, 1.3, 15.2, 15.7, -4.7, -4.4, WHITE) -- 아래에서 솟은 이
leg(5, 8, 5, 12, -2, 2, YETI, 13, 0.6) -- 팔
leg(4.8, 8.2, 4, 6, -2.2, 2.2, YETI_SHADE, 13, 0.6)
leg(5.1, 7.9, 2, 4, -2, 2, YETI_SKIN, 13, 0.6) -- 손
leg(1, 4.5, 1.5, 7, -2, 2, YETI, 7, -1, true)
leg(0.8, 4.7, 0, 1.5, -3.4, 2.2, YETI_SKIN, 7, -1, true) -- 발

return shapes
