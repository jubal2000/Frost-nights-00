-- ServerScriptService -> CrystalShape (ModuleScript)
-- 로컬 파일: src/server/CrystalShape.luau
--
-- 동굴의 조명이 되는 수정 광석: 바윗덩이에서 여러 방향으로 돋은 육각기둥 수정. 맵 에디터로 놓음 (FacilityService 의 CaveCrystal)
--   끝이 비스듬히 깎인 육각기둥 하나를 GeometryService 로 한 번만 만들고, 크기를 바꿔 복제해서 씀. 만들지 못하면 네모난 기둥을 씀
--   수정 하나는 두 겹: 바깥의 비치는 유리와 안쪽의 빛나는 심. 밝기와 빛이 닿는 거리는 GameConfig.CaveCrystal

local GeometryService = game:GetService("GeometryService")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ServerScriptService:WaitForChild("GameConfig"))
local ShapeKit = require(ServerScriptService:WaitForChild("ShapeKit"))

local CrystalShape = {}

local Config = GameConfig.CaveCrystal
local ROCK, DARK_ROCK = Color3.fromRGB(84, 90, 104), Color3.fromRGB(60, 66, 80)

-- 원형의 크기: 가운데에서 모서리까지 1, 높이 4, 그 가운데 뾰족한 끝이 1.2
local HEIGHT, TIP = 4, 1.2
local FLAT = math.sqrt(3) / 2 -- 가운데에서 옆면까지
local template: BasePart? = nil
local isTried = false

local function makeBlock(size: Vector3, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	return part
end

-- 육각기둥은 60도씩 돌린 네모 셋을 합친 것이고, 끝은 여섯 면을 비스듬히 잘라 냄
local function makeTemplate()
	local options = { CollisionFidelity = Enum.CollisionFidelity.Box, SplitApart = false }
	local blocks, cutters = {}, {}
	for i = 0, 2 do
		table.insert(blocks, makeBlock(Vector3.new(1, HEIGHT, FLAT * 2), CFrame.Angles(0, i * math.pi / 3, 0) * CFrame.new(0, HEIGHT / 2, 0)))
	end
	for i = 0, 5 do
		local face = CFrame.Angles(0, i * math.pi / 3, 0) * CFrame.new(0, HEIGHT, 0) * CFrame.Angles(math.atan2(TIP, FLAT), 0, 0)
		table.insert(cutters, makeBlock(Vector3.new(6, 6, 6), face * CFrame.new(0, 3, 0)))
	end
	local pillar = GeometryService:UnionAsync(blocks[1], { blocks[2], blocks[3] }, options)[1]
	local crystal = GeometryService:SubtractAsync(pillar, cutters, options)[1]
	crystal.Name = "Crystal"
	crystal.Anchored = true
	crystal.CanCollide, crystal.CanQuery, crystal.CanTouch = false, false, false
	crystal.CastShadow = false -- 빛나는 것이라 그림자가 없는 쪽이 자연스러움
	crystal.UsePartColor = true
	template = crystal
end

-- 기둥 하나. frame: 밑동의 가운데이고 위쪽(Y)이 길이 방향
local function addPillar(width: number, height: number, frame: CFrame, color: Color3, material: Enum.Material, transparency: number, parent: Instance): BasePart
	local size, center = Vector3.new(width, height, width * FLAT), frame * CFrame.new(0, height / 2, 0)
	local part: BasePart
	if template then
		part = template:Clone()
		part.Size, part.CFrame, part.Color, part.Material = size, center, color, material
		part.Parent = parent
	else
		part = ShapeKit.Detail(size, center, color, material, parent)
	end
	part.Transparency = transparency
	return part
end

local function prepare()
	if not isTried then
		isTried = true
		local isMade, problem = pcall(makeTemplate)
		if not isMade then
			warn("[CrystalShape] 수정 모양을 만들지 못해서 네모난 기둥을 씀: " .. tostring(problem))
		end
	end
end

-- 기둥 하나를 두 겹(비치는 유리와 빛나는 심)으로 만듦. 벽 조명(BuildService)도 함께 씀
function CrystalShape.AddPillar(width: number, height: number, frame: CFrame, color: Color3, parent: Instance)
	prepare()
	addPillar(width, height, frame, color, Enum.Material.Glass, 0.35, parent)
	addPillar(width * 0.55, height * 0.86, frame, color:Lerp(Color3.new(1, 1, 1), 0.15), Enum.Material.Neon, 0, parent)
end

-- 수정 광석 하나를 model 에 채움. frame: 바닥의 가운데
function CrystalShape.Build(frame: CFrame, model: Model)
	local random = Random.new(math.floor(frame.X * 7 + frame.Z * 131)) -- 자리마다 모양이 다르고, 다시 시작해도 같은 자리는 같은 모양

	local body = makeBlock(Vector3.new(3.6, 4.6, 3.6), frame * CFrame.new(0, 1.8, 0)) -- 부딪히는 용도로만 쓰는 보이지 않는 상자
	body.Name = "Body"
	body.Transparency = 1
	body.Parent = model

	-- 수정이 박힌 바윗덩이
	ShapeKit.Blob(Vector3.new(4.8, 2.4, 4.4), frame * CFrame.new(0, 0.1, 0) * CFrame.Angles(0, random:NextNumber(0, 6), 0), ROCK, Enum.Material.Slate, model)
	for i = 1, 5 do
		local size = random:NextNumber(1.3, 2.2)
		local around = CFrame.Angles(0, i * math.pi * 0.4 + random:NextNumber(-0.4, 0.4), 0)
		ShapeKit.Detail(Vector3.new(size, size * 0.8, size * 0.9), frame * around * CFrame.new(0, 0.1, random:NextNumber(1.7, 2.2)) * CFrame.Angles(random:NextNumber(-0.5, 0.5), random:NextNumber(0, 3), random:NextNumber(-0.5, 0.5)),
			if i % 2 == 0 then ROCK else DARK_ROCK, Enum.Material.Slate, model)
	end

	-- 가운데의 큰 기둥 하나, 그 둘레에 바깥으로 기운 기둥들, 바깥쪽의 작은 조각들. { 개수, 너비, 높이, 가운데에서 떨어진 거리, 기운 각도 }
	local shift = random:NextNumber(0, 6)
	for _, ring in { { 1, 1.8, 6.4, 0, 5 }, { 4, 1.25, 4.4, 0.8, 24 }, { 6, 0.7, 2.6, 1.5, 46 } } do
		for i = 1, ring[1] do
			local scale = random:NextNumber(0.8, 1.15)
			local width, height = ring[2] * scale, ring[3] * random:NextNumber(0.75, 1.15)
			local at = frame * CFrame.Angles(0, shift + (i + random:NextNumber(-0.25, 0.25)) * math.pi * 2 / ring[1], 0)
				* CFrame.new(0, 0.3, ring[4]) * CFrame.Angles(math.rad(ring[5] + random:NextNumber(-7, 7)), random:NextNumber(0, 1), 0)
			local color = Config.Color:Lerp(Config.DeepColor, random:NextNumber())
			CrystalShape.AddPillar(width, height, at, color, model)
		end
	end

	local source = ShapeKit.Detail(Vector3.one * 0.2, frame * CFrame.new(0, 5, 0), Config.Color, Enum.Material.Neon, model) -- 빛이 나오는 곳. 바닥과 벽에 고르게 닿게 조금 위
	source.Transparency = 1
	local light = Instance.new("PointLight")
	light.Color = Config.Color
	light.Range, light.Brightness = Config.Range, Config.Brightness
	light.Parent = source
	light:AddTag("CaveLight") -- 클라이언트의 FireGlow 가 찾아서 곁을 바로 밝힘
end

return CrystalShape
