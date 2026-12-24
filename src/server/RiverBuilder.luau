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
	for _ = 1, 9 do -- 아래에 얼어붙은 물보라 덩어리
		local size = V(5 + math.random() * 6, 3 + math.random() * 3, 4 + math.random() * 4)
		ShapeKit.Blob(size, step.Frame * C((math.random() * 2 - 1) * (half - 3), -step.Drop + size.Y * 0.15, -10 - math.random() * 4), ShapeKit.Vary(ICE_COLOR, 0.06), ICE, parent)
	end
end

-- 댐과 수력 발전소 -------------------------------------------------------------
local function buildPowerhouse(frame: CFrame, parent: Instance)
	local w, h, d, half = 30, 14, 22, math.pi / 2
	local wall, paint = h - 1, Color3.fromRGB(150, 146, 134)
	Kit.solid(V(w, 0.6, d), frame * C(0, 0.1, 0), CONCRETE_COLOR, CONCRETE, parent)
	Kit.solid(V(w + 1.6, 1, d + 1.6), frame * C(0, h - 0.5, 0), RUST_COLOR, RUST, parent)
	Kit.holedWall(frame * C(0, 0, -d / 2 + 0.5), w, wall, { { -9.5, 4, 4, 8, true }, { 0, 8, 0, 9 }, { 9.5, 4, 4, 8, true } }, paint, parent)
	Kit.holedWall(frame * C(0, 0, d / 2 - 0.5), w, wall, {}, paint, parent) -- 관이 들어오는 뒷벽
	for _, side in { -1, 1 } do
		Kit.holedWall(frame * C(side * (w / 2 - 0.5), 0, 0) * CFrame.Angles(0, half, 0), d - 2, wall, { { -5, 4, 4, 8, true }, { 5, 4, 4, 8, side < 0 } }, paint, parent)
	end
	Kit.sign(frame * C(0, 11, -d / 2 - 0.2), V(13, 2.2, 0.4), "수력 발전소", parent)
	Kit.drift(frame * C(-5, h + 0.2, 3), V(16, 1.8, 11), parent)
	Kit.drift(frame * C(w / 2 + 1, 0, 3), V(6, 4, 14), parent)
	Kit.rubble(frame * C(-8, 0, -d / 2 - 5), 5, 12, paint, CONCRETE, parent)

	-- 멈춘 발전기 두 대. 하나는 뚜껑이 떨어져 옆에 기대 있음
	for i, x in { -6, 5 } do
		Kit.drum(7, 2.4, frame * C(x, 1.6, 4), DARK, METAL, parent)
		Kit.drum(5.4, 2.6, frame * C(x, 4.1, 4), ShapeKit.Vary(Color3.fromRGB(74, 104, 98), 0.05), METAL, parent)
		if i == 1 then
			Kit.drum(3.4, 0.8, frame * C(x, 5.8, 4), RUST_COLOR, RUST, parent)
			ShapeKit.Rod(0.8, 3, frame * C(x, 7.6, 4), DARK, METAL, parent)
		else
			Kit.drum(3.4, 0.6, frame * C(x + 4.6, 1.8, 1.4) * CFrame.Angles(0, 0, math.rad(68)), RUST_COLOR, RUST, parent)
		end
	end
	-- 계기판: 바늘 하나만 희미하게 빛남
	Kit.solid(V(1.2, 6, 7), frame * C(-w / 2 + 1.7, 3.4, 0), Color3.fromRGB(84, 92, 96), METAL, parent)
	for i = -1, 1 do
		ShapeKit.Rod(1.3, 0.2, frame * C(-w / 2 + 2.4, 4.8, i * 2) * CFrame.Angles(0, 0, half), if i == 0 then Color3.fromRGB(240, 190, 96) else Color3.fromRGB(200, 200, 190), if i == 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic, parent)
	end
	local lamp = ShapeKit.Detail(V(6, 0.2, 0.7), frame * C(0, wall - 0.3, 0), Color3.fromRGB(190, 200, 206), Enum.Material.Glass, parent)
	local glow = Instance.new("PointLight") -- 안이 아주 캄캄하지 않게
	glow.Color = Color3.fromRGB(150, 178, 214)
	glow.Range = 26
	glow.Brightness = 0.5
	glow.Parent = lamp

	PropService.AddHome("Chest", frame * C(12, 0.4, 7.5) * CFrame.Angles(0, half, 0), "Scrap")
	PropService.AddHome("Cabinet", frame * C(12.4, 0.4, -7.5) * CFrame.Angles(0, half, 0), "Scrap")
	PropService.AddHome("Table", frame * C(-9.5, 0.4, -6), nil)
	PropService.AddHome("Chair", frame * C(-6.2, 0.4, -6) * CFrame.Angles(0, half, 0), nil)
	CoastBuilder.AddRoom(frame * C(0, wall / 2, 0), V(w, wall, d), GameConfig.Coast.OfficeWarmth)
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
	for _, x in { -6, 5 } do
		local from, to = V(offset.X + x, -2, -thick + 1), V(offset.X + x, -drop + offset.Y + 5, offset.Z + 11.5)
		Kit.drum(4, (to - from).Magnitude, frame * CFrame.lookAt((from + to) / 2, to) * CFrame.Angles(math.pi / 2, 0, 0), ShapeKit.Vary(RUST_COLOR, 0.06), RUST, parent)
	end
	buildPowerhouse(plant, parent)

	-- 동쪽 마을로 가던 전봇대. 마지막 전선은 끊어져 있음
	local last: Vector3? = nil
	for i, away in { 78, 108, 138, 168 } do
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
