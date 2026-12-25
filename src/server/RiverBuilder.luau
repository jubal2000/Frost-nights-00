-- ServerScriptService -> RiverBuilder (ModuleScript)
-- 로컬 파일: src/server/RiverBuilder.luau
--
-- 강가의 구조물: 얼어붙은 폭포, 댐과 부서진 수력 발전소, 강을 건너는 나무다리
--   물길과 그 높낮이는 LandscapeBuilder 가 만들고(RiverSteps, GetBridges), 여기서는 그 위에 파트를 놓음
--   폭포와 댐의 위치는 frame 기준: 위쪽 얼음의 가운데가 원점, 앞(-Z)이 하류, -X 가 동쪽 강가
--   설정은 GameConfig.Landscape 의 RiverSteps 와 Bridges

local CoastBuilder = require(script.Parent:WaitForChild("CoastBuilder"))
local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local LandscapeBuilder = require(script.Parent:WaitForChild("LandscapeBuilder"))
local PropService = require(script.Parent:WaitForChild("PropService"))
local ShapeKit = require(script.Parent:WaitForChild("ShapeKit"))

local RiverBuilder = {}

local Kit = CoastBuilder.Kit
local V, C = Vector3.new, CFrame.new
local RUST, METAL, CONCRETE, PLANKS, WOOD = Enum.Material.CorrodedMetal, Enum.Material.Metal, Enum.Material.Concrete, Enum.Material.WoodPlanks, Enum.Material.Wood
local ICE, SNOW = Enum.Material.Glacier, Enum.Material.Snow
local CONCRETE_COLOR, DARK, RUST_COLOR = Color3.fromRGB(134, 136, 140), Color3.fromRGB(52, 54, 60), Color3.fromRGB(128, 78, 54)
local OLD_WOOD, DARK_WOOD = Color3.fromRGB(110, 86, 66), Color3.fromRGB(74, 58, 46)
local ICE_COLOR, SNOW_COLOR = Color3.fromRGB(168, 212, 234), Color3.fromRGB(232, 240, 248)

-- 세로로 얼어붙은 물줄기들. x 는 from ~ to, 윗끝 높이 top 에서 length 만큼 내려옴
local function iceCurtain(frame: CFrame, from: number, to: number, top: number, length: number, z: number, parent: Instance)
	local x = from
	while x <= to do
		local width = 2.6 + math.random() * 2.6
		local tall = length * (0.86 + math.random() * 0.16)
		local place = frame * C(x, top - tall / 2, z - math.random() * 1.6)
		Kit.drum(width, tall, place, ShapeKit.Vary(ICE_COLOR, 0.08), ICE, parent)
		if math.random() < 0.6 then -- 앞에 매달린 가는 고드름
			local thin = length * (0.25 + math.random() * 0.4)
			ShapeKit.Blob(V(0.9, thin, 0.9), frame * C(x + math.random() - 0.5, top - thin / 2, z - 2.6 - math.random()), Color3.fromRGB(206, 232, 244), ICE, parent)
		end
		ShapeKit.Blob(V(width + 1.4, 1.4, 4), frame * C(x, top + 0.1, z + 0.8), SNOW_COLOR, SNOW, parent) -- 물이 넘어오던 턱에 쌓인 눈
		x += width * 0.8
	end
end

-- 얼어붙은 폭포 ---------------------------------------------------------------
local function buildFall(step: any, parent: Instance)
	local half = step.Width / 2
	iceCurtain(step.Frame, -half + 1, half - 1, 0.6, step.Drop + 1.5, -5.5, parent)
	Kit.solid(V(step.Width + 2, 6, 7), step.Frame * C(0, -3.2, -2), ICE_COLOR, ICE, parent) -- 강의 얼음과 얼음 기둥 사이의 틈을 메우는 턱
	for _ = 1, 9 do -- 아래에 얼어붙은 물보라 덩어리
		local size = V(5 + math.random() * 6, 3 + math.random() * 3, 4 + math.random() * 4)
		ShapeKit.Blob(size, step.Frame * C((math.random() * 2 - 1) * (half - 3), -step.Drop + size.Y * 0.15, -10 - math.random() * 4), ShapeKit.Vary(ICE_COLOR, 0.06), ICE, parent)
	end
end

-- 댐과 수력 발전소 -------------------------------------------------------------
-- 두 층짜리 건물. 1층은 발전기실, 2층은 사무동. 앞(-Z)에 큰 문, 왼쪽(-X) 벽을 따라 2층으로 오르는 계단
local PLANT_SIZE, PLANT_FLOOR, PLANT_TOP = V(46, 25, 32), 14, 24 -- 바깥 크기(지붕까지), 2층 바닥의 높이, 2층 천장의 높이
local PIPES = { -8, 3, 14 } -- 댐에서 오는 관과 발전기의 x

-- 희미한 천장 등 (안이 아주 캄캄하지 않게)
local function hangLamp(place: CFrame, range: number, parent: Instance)
	local lamp = ShapeKit.Detail(V(6, 0.2, 0.7), place, Color3.fromRGB(190, 200, 206), Enum.Material.Glass, parent)
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(150, 178, 214)
	glow.Range = range
	glow.Brightness = 0.5
	glow.Parent = lamp
end

-- 1층에서 2층 바닥까지의 계단과, 계단 자리를 비운 2층 바닥
local function buildPlantStairs(frame: CFrame, parent: Instance)
	local w, d = PLANT_SIZE.X, PLANT_SIZE.Z
	local RISE, RUN, COUNT, FROM = 0.8, 1.3, 17, -10 -- 한 칸의 높이와 깊이, 칸 수, 계단이 시작하는 z
	local left, right = -w / 2 + 1, -w / 2 + 5 -- 계단의 양옆 x
	local front, back = -4, FROM + RUN * COUNT + 0.05 -- 바닥에 뚫린 구멍의 앞뒤 z
	for i = 1, COUNT do
		Kit.solid(V(4, 0.6, RUN + 0.1), frame * C(left + 2, 0.1 + i * RISE, FROM + (i - 0.5) * RUN), RUST_COLOR, RUST, parent)
	end
	local rise = V(0, RISE * COUNT, RUN * COUNT)
	Kit.beam(frame, V(right - 0.2, 3.4, FROM), V(right - 0.2, 3.4, FROM) + rise * 0.7, 0.25, DARK, METAL, parent) -- 손잡이
	for i = 0, 4 do
		ShapeKit.Detail(V(0.2, 3, 0.2), frame * C(right - 0.2, 1.9, FROM) * C(rise * (0.7 * i / 4)), DARK, METAL, parent)
	end

	-- 2층 바닥
	local function slab(x0: number, x1: number, z0: number, z1: number)
		Kit.solid(V(x1 - x0, 1, z1 - z0), frame * C((x0 + x1) / 2, PLANT_FLOOR - 0.5, (z0 + z1) / 2), CONCRETE_COLOR, CONCRETE, parent)
	end
	slab(right, w / 2, -d / 2, d / 2)
	slab(-w / 2, right, -d / 2, front)
	slab(-w / 2, right, back, d / 2)
	slab(-w / 2, left, front, back) -- 구멍 옆의 벽 속
	-- 구멍 둘레의 난간. 계단을 다 오르면 뒤쪽에서 복도로 나감
	Kit.solid(V(0.4, 3, back - front), frame * C(right + 0.2, PLANT_FLOOR + 1.5, (front + back) / 2), RUST_COLOR, RUST, parent)
	Kit.solid(V(4, 3, 0.4), frame * C(left + 2, PLANT_FLOOR + 1.5, front - 0.2), RUST_COLOR, RUST, parent)
end

-- 1층: 멈춘 발전기 세 대와 계기판
local function furnishTurbineHall(frame: CFrame, parent: Instance)
	local w, half = PLANT_SIZE.X, math.pi / 2
	for i, x in PIPES do
		Kit.drum(8, 2.4, frame * C(x, 1.6, 6), DARK, METAL, parent)
		Kit.drum(6.2, 3, frame * C(x, 4.3, 6), ShapeKit.Vary(Color3.fromRGB(74, 104, 98), 0.05), METAL, parent)
		if i == 2 then -- 하나는 뚜껑이 떨어져 옆에 기대 있음
			Kit.drum(3.6, 0.6, frame * C(x + 5.2, 1.9, 2.6) * CFrame.Angles(0, 0, math.rad(68)), RUST_COLOR, RUST, parent)
		else
			Kit.drum(4, 0.8, frame * C(x, 6.2, 6), RUST_COLOR, RUST, parent)
			ShapeKit.Rod(0.9, 3.4, frame * C(x, 8.2, 6), DARK, METAL, parent)
		end
	end
	-- 발전기를 들어 올리던 천장 크레인
	for _, z in { 2, 10 } do
		ShapeKit.Detail(V(38, 0.8, 0.8), frame * C(3, 12.4, z), ShapeKit.Vary(RUST_COLOR, 0.05), RUST, parent)
	end
	ShapeKit.Detail(V(2, 0.9, 9), frame * C(8.5, 11.6, 6), Color3.fromRGB(176, 138, 52), METAL, parent)
	Kit.beam(frame, V(8.5, 11.2, 6), V(8.5, 8.6, 6), 0.2, DARK, METAL, parent)
	ShapeKit.Blob(V(0.9, 1.1, 0.6), frame * C(8.5, 8.3, 6), DARK, METAL, parent)
	-- 계기판: 바늘 하나만 희미하게 빛남
	Kit.solid(V(1.2, 6, 7), frame * C(w / 2 - 1.7, 3.4, 0), Color3.fromRGB(84, 92, 96), METAL, parent)
	for i = -1, 1 do
		ShapeKit.Rod(1.3, 0.2, frame * C(w / 2 - 2.4, 4.8, i * 2) * CFrame.Angles(0, 0, half), if i == 0 then Color3.fromRGB(240, 190, 96) else Color3.fromRGB(200, 200, 190), if i == 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic, parent)
	end
	for _, x in { -8, 12 } do
		hangLamp(frame * C(x, PLANT_FLOOR - 1.2, -5), 30, parent)
	end

	PropService.AddHome("Chest", frame * C(20.4, 0.4, 12.5) * CFrame.Angles(0, half, 0), "Scrap")
	PropService.AddHome("Cabinet", frame * C(20.6, 0.4, -12.6) * CFrame.Angles(0, half, 0), "Scrap")
	PropService.AddHome("Table", frame * C(-13, 0.4, -12), nil)
	PropService.AddHome("Chair", frame * C(-9.5, 0.4, -12) * CFrame.Angles(0, half, 0), nil)
end

-- 2층 사무동. floor: 2층 바닥의 가운데. 계단 옆 복도에서 앞쪽은 사무실, 뒤쪽은 소장실로 들어가고, 당직실은 사무실에서 들어감
local function furnishOffices(floor: CFrame, paint: Color3, parent: Instance)
	local wall, half = PLANT_TOP - PLANT_FLOOR, math.pi / 2
	Kit.holedWall(floor * C(-11, 0, 0) * CFrame.Angles(0, half, 0), 30, wall, { { -8, 5, 0, 8 }, { 8, 5, 0, 8 } }, paint, parent)
	Kit.holedWall(floor * C(5.75, 0, 0), 32.5, wall, { { 9.25, 5, 0, 8 } }, paint, parent)
	Kit.holedWall(floor * C(8, 0, 7.75) * CFrame.Angles(0, half, 0), 14.5, wall, {}, paint, parent)
	Kit.sign(floor * C(-11.65, 9, -8) * CFrame.Angles(0, half, 0), V(4.6, 1.3, 0.3), "사무실", parent)
	Kit.sign(floor * C(-11.65, 9, 8) * CFrame.Angles(0, half, 0), V(4.6, 1.3, 0.3), "소장실", parent)
	Kit.sign(floor * C(15, 9, -0.65), V(4.6, 1.3, 0.3), "당직실", parent)

	-- 사무실: 창가에 나란한 책상 네 개와 서류함
	for i, x in { -5, 2.5, 10, 17.5 } do
		PropService.AddHome("Table", floor * C(x, 0, -11), nil)
		if i ~= 3 then
			PropService.AddHome("Chair", floor * C(x, 0, -7.8), nil)
		end
	end
	PropService.AddHome("Cabinet", floor * C(-6, 0, -1.9), nil)
	PropService.AddHome("Cabinet", floor * C(-1.6, 0, -1.9), nil)
	PropService.AddHome("Drawers", floor * C(5, 0, -1.8), nil)
	-- 소장실: 큰 책상과 손님 의자, 벽에 걸린 물길 지도
	PropService.AddHome("Table", floor * C(-3.5, 0, 7.5), nil)
	PropService.AddHome("Table", floor * C(0.5, 0, 7.5), nil)
	PropService.AddHome("Chair", floor * C(-1.5, 0, 11), nil)
	PropService.AddHome("Chair", floor * C(-1.5, 0, 3.8) * CFrame.Angles(0, math.pi, 0), nil)
	PropService.AddHome("Cabinet", floor * C(-8, 0, 13.6), nil)
	PropService.AddHome("Drawers", floor * C(6.2, 0, 11) * CFrame.Angles(0, half, 0), nil)
	ShapeKit.Detail(V(0.15, 3.6, 5), floor * C(7.4, 5.6, 5), Color3.fromRGB(206, 198, 172), Enum.Material.SmoothPlastic, parent)
	ShapeKit.Detail(V(0.18, 0.4, 4.6), floor * C(7.38, 5.6, 5) * CFrame.Angles(0.5, 0, 0), Color3.fromRGB(104, 148, 178), Enum.Material.SmoothPlastic, parent)
	-- 당직실: 침대와 짐 상자
	PropService.AddHome("Bed", floor * C(19.8, 0, 10.8), nil)
	PropService.AddHome("Chest", floor * C(10.1, 0, 11) * CFrame.Angles(0, -half, 0), nil)
	PropService.AddHome("Chair", floor * C(15, 0, 11.5), nil)

	for _ = 1, 26 do -- 흩어진 서류
		ShapeKit.Detail(V(0.8, 0.04, 1.1), floor * C(math.random(-95, 210) / 10, 0.03, math.random(-140, 140) / 10) * CFrame.Angles(0, math.random() * math.pi, 0), Color3.fromRGB(214, 208, 192), Enum.Material.SmoothPlastic, parent)
	end
	hangLamp(floor * C(5, wall - 0.2, -7), 26, parent)
	hangLamp(floor * C(-2, wall - 0.2, 7), 20, parent)
	hangLamp(floor * C(15, wall - 0.2, 7), 18, parent)
	hangLamp(floor * C(-15, wall - 0.2, -8), 20, parent)
end

local function buildPowerhouse(frame: CFrame, parent: Instance)
	local w, h, d, half = PLANT_SIZE.X, PLANT_SIZE.Y, PLANT_SIZE.Z, math.pi / 2
	local low, high = PLANT_FLOOR - 1, PLANT_TOP - PLANT_FLOOR -- 층마다의 벽 높이
	local paint, upperPaint = Color3.fromRGB(150, 146, 134), Color3.fromRGB(168, 164, 150)
	local upper = frame * C(0, PLANT_FLOOR, 0)
	Kit.solid(V(w, 0.6, d), frame * C(0, 0.1, 0), CONCRETE_COLOR, CONCRETE, parent)
	Kit.solid(V(w + 1.6, 1, d + 1.6), frame * C(0, h - 0.5, 0), RUST_COLOR, RUST, parent)
	-- 1층 벽. 창문이 있는 구멍과 이미 깨진 구멍이 섞여 있음
	Kit.holedWall(frame * C(0, 0, -d / 2 + 0.5), w, low, { { -14, 4, 4, 8, true }, { 0, 10, 0, 10 }, { 10.5, 4, 4, 8, true }, { 17.5, 4, 4, 8, false } }, paint, parent)
	Kit.holedWall(frame * C(0, 0, d / 2 - 0.5), w, low, {}, paint, parent) -- 관이 들어오는 뒷벽
	Kit.holedWall(frame * C(-w / 2 + 0.5, 0, 0) * CFrame.Angles(0, half, 0), d - 2, low, {}, paint, parent) -- 계단이 있는 쪽
	Kit.holedWall(frame * C(w / 2 - 0.5, 0, 0) * CFrame.Angles(0, half, 0), d - 2, low, { { -8, 4, 4, 8, true }, { 8, 4, 4, 8, false } }, paint, parent)
	-- 2층 벽
	Kit.holedWall(upper * C(0, 0, -d / 2 + 0.5), w, high, { { -15, 4, 3, 7, true }, { -5, 4, 3, 7, true }, { 2.5, 4, 3, 7, false }, { 10, 4, 3, 7, true }, { 17.5, 4, 3, 7, true } }, upperPaint, parent)
	Kit.holedWall(upper * C(0, 0, d / 2 - 0.5), w, high, { { -15, 4, 3, 7, true }, { -3, 4, 3, 7, true }, { 3.5, 4, 3, 7, true }, { 15, 4, 3, 7, false } }, upperPaint, parent)
	Kit.holedWall(upper * C(-w / 2 + 0.5, 0, 0) * CFrame.Angles(0, half, 0), d - 2, high, { { 10, 4, 3, 7, true } }, upperPaint, parent)
	Kit.holedWall(upper * C(w / 2 - 0.5, 0, 0) * CFrame.Angles(0, half, 0), d - 2, high, { { -5, 4, 3, 7, true }, { 8, 4, 3, 7, true } }, upperPaint, parent)
	for _, side in { -1, 1 } do -- 층 사이를 두른 띠
		ShapeKit.Detail(V(w + 0.6, 0.9, 0.3), frame * C(0, PLANT_FLOOR - 0.5, side * (d / 2 + 0.15)), RUST_COLOR, RUST, parent)
		ShapeKit.Detail(V(0.3, 0.9, d), frame * C(side * (w / 2 + 0.15), PLANT_FLOOR - 0.5, 0), RUST_COLOR, RUST, parent)
	end
	Kit.sign(frame * C(0, 11.7, -d / 2 - 0.2), V(15, 2.4, 0.4), "수력 발전소", parent)
	Kit.drift(frame * C(-7, h + 0.2, 4), V(24, 2, 15), parent)
	Kit.drift(frame * C(13, h + 0.1, -7), V(14, 1.4, 11), parent)
	Kit.drift(frame * C(w / 2 + 1, 0, 3), V(6, 4, 18), parent)
	Kit.rubble(frame * C(-12, 0, -d / 2 - 5), 6, 16, paint, CONCRETE, parent)

	buildPlantStairs(frame, parent)
	furnishTurbineHall(frame, parent)
	furnishOffices(upper, upperPaint, parent)
	CoastBuilder.AddRoom(frame * C(0, PLANT_TOP / 2, 0), V(w, PLANT_TOP, d), GameConfig.Coast.OfficeWarmth) -- 두 층 모두
end

local function buildDam(step: any, parent: Instance)
	local frame, crest, drop = step.Frame, LandscapeBuilder.DamCrest, step.Drop
	local length, thick = 116, 8
	-- 몸통: 하류 쪽으로 갈수록 두꺼워짐
	local tall = crest + drop + 6
	Kit.solid(V(length, tall, thick), frame * C(0, crest - tall / 2, -thick / 2), CONCRETE_COLOR, CONCRETE, parent)
	Kit.solid(V(step.Width + 10, drop * 0.6 + 6, 4), frame * C(0, -drop * 0.7 - 3, -thick - 2), ShapeKit.Vary(CONCRETE_COLOR, 0.04), CONCRETE, parent)
	-- 윗길의 난간: 군데군데 부서짐
	for _, z in { -0.4, -thick + 0.4 } do
		for x = -length / 2 + 4, length / 2 - 4, 8 do
			if math.random() > 0.15 then
				Kit.solid(V(8, 2.2, 0.8), frame * C(x, crest + 1.1, z), ShapeKit.Vary(CONCRETE_COLOR, 0.05), CONCRETE, parent)
			else
				Kit.rubble(frame * C(x, crest, z), 2, 4, CONCRETE_COLOR, CONCRETE, parent)
			end
		end
	end
	-- 물이 넘어 나오던 수문 세 곳과 그대로 얼어붙은 물
	for _, x in { -16, 0, 16 } do
		for _, side in { -1, 1 } do
			Kit.solid(V(1.6, crest + 6, 3), frame * C(x + side * 5, crest / 2 + 0.5, -thick - 1.5), CONCRETE_COLOR, CONCRETE, parent)
		end
		Kit.solid(V(11.6, 1.4, 3), frame * C(x, crest + 3.8, -thick - 1.5), RUST_COLOR, RUST, parent)
		ShapeKit.Rod(1.8, 0.4, frame * C(x, crest + 5.4, -thick - 1.5) * CFrame.Angles(math.pi / 2, 0, 0), DARK, METAL, parent) -- 수문을 올리던 바퀴
		iceCurtain(frame, x - 3.4, x + 3.4, 1, drop + 2, -thick - 3.6, parent)
	end
	for _ = 1, 7 do
		local size = V(5 + math.random() * 5, 2.5 + math.random() * 2, 5 + math.random() * 3)
		ShapeKit.Blob(size, frame * C(math.random(-20, 20), -drop + size.Y * 0.15, -16 - math.random() * 3), ShapeKit.Vary(ICE_COLOR, 0.06), ICE, parent)
	end

	-- 댐에서 발전소로 이어지는 굵은 관
	local offset = LandscapeBuilder.PlantOffset
	local plant = frame * C(offset.X, -drop + offset.Y, offset.Z)
	for _, x in PIPES do
		local from, to = V(offset.X + x, -2, -thick + 1), V(offset.X + x, -drop + offset.Y + 5, offset.Z + PLANT_SIZE.Z / 2 + 0.5)
		Kit.drum(4, (to - from).Magnitude, frame * CFrame.lookAt((from + to) / 2, to) * CFrame.Angles(math.pi / 2, 0, 0), ShapeKit.Vary(RUST_COLOR, 0.06), RUST, parent)
	end
	buildPowerhouse(plant, parent)

	-- 동쪽 마을로 가던 전봇대. 마지막 전선은 끊어져 있음
	local last: Vector3? = nil
	for i, away in { 96, 124, 152, 180 } do
		local spot = frame * C(-away, 0, offset.Z + 6)
		local ground = V(spot.X, LandscapeBuilder.GetHeight(spot.X, spot.Z), spot.Z)
		local pole = CFrame.new(ground) * frame.Rotation * CFrame.Angles(0, 0, math.rad(if i == 4 then 14 else math.random(-4, 4)))
		Kit.drum(1, 24, pole * C(0, 11, 0), DARK_WOOD, WOOD, parent)
		ShapeKit.Detail(V(0.5, 0.5, 7), pole * C(0, 21, 0), DARK_WOOD, WOOD, parent)
		for _, side in { -3, 3 } do
			ShapeKit.Rod(0.5, 0.8, pole * C(0, 21.6, side), Color3.fromRGB(206, 214, 214), Enum.Material.SmoothPlastic, parent)
		end
		local top = (pole * C(0, 21.6, 0)).Position
		if last then
			for _, side in { -3, 3 } do
				local shift = frame:VectorToWorldSpace(V(0, 0, side))
				Kit.beam(CFrame.identity, last + shift, top + shift, 0.12, DARK, METAL, parent, if i == 4 then 0.4 else nil)
			end
		end
		last = top
	end
end

-- 다리 ----------------------------------------------------------------------
-- 가운데가 살짝 솟은 낡은 나무다리. 널빤지가 몇 장 빠져 있음 (아래는 얼음이라 떨어져도 걸어 나올 수 있음)
local function buildBridge(from: Vector3, to: Vector3, parent: Instance)
	local ARCH, WIDTH = 6, 8
	local count = math.floor((to - from).Magnitude / 2.5)
	local across = ((to - from) * V(1, 0, 1)).Unit:Cross(Vector3.yAxis) -- 다리의 옆 방향
	local function getPoint(index: number): Vector3
		local t = index / count
		return from:Lerp(to, t) + V(0, 0.2 + ARCH * 4 * t * (1 - t), 0)
	end
	local wasMissing = true -- 첫 널빤지는 항상 있음
	for i = 1, count do
		local a, b = getPoint(i - 1), getPoint(i)
		local place = CFrame.lookAt((a + b) / 2, b)
		local length = (b - a).Magnitude
		local isMissing = not wasMissing and i < count and math.random() < 0.1
		if not isMissing then
			Kit.solid(V(WIDTH, 0.5, length + 0.05), place, ShapeKit.Vary(OLD_WOOD, 0.08), PLANKS, parent)
			if math.random() < 0.3 then
				Kit.drift(place * C(math.random(-2, 2), 0.25, 0), V(3.5, 0.6, 2.6), parent)
			end
		end
		wasMissing = isMissing
		for _, side in { -1, 1 } do
			ShapeKit.Detail(V(0.7, 0.9, length + 0.2), place * C(side * (WIDTH / 2 - 0.8), -0.65, 0), DARK_WOOD, WOOD, parent) -- 널빤지를 받치는 들보
			if math.random() > 0.08 then
				ShapeKit.Detail(V(0.35, 0.35, length + 0.1), place * C(side * WIDTH / 2, 3, 0), DARK_WOOD, WOOD, parent) -- 손잡이
			end
		end
		if i % 4 == 1 or i == count then
			for _, side in { -1, 1 } do
				ShapeKit.Detail(V(0.5, 3.4, 0.5), place * C(side * WIDTH / 2, 1.5, 0), DARK_WOOD, WOOD, parent)
			end
		end
	end
	for _, t in { 0.22, 0.41, 0.59, 0.78 } do -- 얼음까지 내려가는 기둥
		local top = getPoint(count * t)
		for _, side in { -1, 1 } do
			local spot = top + across * side * (WIDTH / 2 - 0.8)
			local bottom = LandscapeBuilder.GetHeight(spot.X, spot.Z) - 3
			local tall = top.Y - 0.4 - bottom
			if tall > 0.5 then
				Kit.solid(V(1, tall, 1), C(spot.X, bottom + tall / 2, spot.Z), DARK_WOOD, WOOD, parent)
			end
		end
	end
end

-- 게임 시작 때 한 번 (PropService.Reset 보다 먼저)
function RiverBuilder.Build(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Rivers"
	for _, step in LandscapeBuilder.RiverSteps do
		if step.Kind == "Dam" then
			buildDam(step, folder)
		else
			buildFall(step, folder)
		end
	end
	for _, bridge in LandscapeBuilder.GetBridges() do
		buildBridge(bridge.From, bridge.To, folder)
	end
	folder.Parent = parent
end

return RiverBuilder
