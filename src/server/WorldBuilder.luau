-- ServerScriptService -> WorldBuilder (ModuleScript)
-- 로컬 파일: src/server/WorldBuilder.luau
--
-- 설원과 추락한 비행기, 매일 생기는 자원을 코드로 만듭니다. (Workspace.FrostWorld)
--   비행기는 z 축을 따라 두 동강 나 있고, 그 사이 원점에 모닥불. 동체는 부서져서 피난처가 아님

local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ServerScriptService:WaitForChild("GameConfig"))
local Inventory = require(game:GetService("ReplicatedStorage"):WaitForChild("Inventory"))
local BuildService = require(ServerScriptService:WaitForChild("BuildService"))
local ContainerBuilder = require(ServerScriptService:WaitForChild("ContainerBuilder"))
local MapLayout = require(ServerScriptService:WaitForChild("MapLayout"))
local LandscapeBuilder = require(ServerScriptService:WaitForChild("LandscapeBuilder"))
local ShapeKit = require(ServerScriptService:WaitForChild("ShapeKit"))

local WorldBuilder = {}

WorldBuilder.SpawnPosition = Vector3.new(16, 0, 4)

local world: Folder
local resources: Folder
local spawn: SpawnLocation -- 시작 지점
local branches: Folder -- 나무 아래의 나뭇가지. 아침에도 치우지 않음
local drops: Folder -- 베어 낸 장작처럼 새 판까지 남아 있는 것
local stones: Folder -- 섬 전체에 놓인 돌. 주울 때까지 남아 있음

-- 숲마다의 비행기까지 거리, 나무 자리, 골짜기 숲인지. 베리와 버섯은 가까운 숲과 골짜기 숲에서만 남
type Forest = { Distance: number, Spots: { Vector3 }, IsValley: boolean }
local forests: { Forest } = {}

-- 나무마다의 상태. Hits: 도끼에 맞은 횟수, Stump: 베인 뒤 남은 그루터기 (있으면 이미 베인 나무),
--   Id: 맵 에디터에서 쓰는 번호, Forest: 속한 숲 (숲 밖이면 nil), Kind: "Tree"(말라 죽은 나무) 또는 "Conifer"(눈 덮인 침엽수)
type Tree = { Id: string, Kind: string, Forest: Forest?, Part: Part, Home: CFrame, Hits: number, Stump: Part?, Tween: Tween?, IsBranchTaken: boolean? }
local trees: { Tree } = {}

local function makePart(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- 넓은 판: 파트 한 변은 최대 2048 스터드라서, 크면 여러 조각으로 나눠 깖
local MAX_PART_SIZE = 2000
local function makeSlab(name: string, size: Vector3, center: Vector3, color: Color3, material: Enum.Material, parent: Instance)
	local countX = math.ceil(size.X / MAX_PART_SIZE)
	local countZ = math.ceil(size.Z / MAX_PART_SIZE)
	local piece = Vector3.new(size.X / countX, size.Y, size.Z / countZ)
	for x = 1, countX do
		for z = 1, countZ do
			local offset = Vector3.new((x - 0.5) * piece.X - size.X / 2, 0, (z - 0.5) * piece.Z - size.Z / 2)
			makePart(name, piece, CFrame.new(center + offset), color, material, parent)
		end
	end
end

local function makePrompt(action: string, object: string, hold: number, parent: Instance): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Style = Enum.ProximityPromptStyle.Custom -- 안내는 클라이언트의 PromptBar 가 화면 아래에 그림
	prompt.ActionText = action
	prompt.ObjectText = object
	prompt.HoldDuration = hold
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = parent
	return prompt
end

-- 비행기 주변을 피한 설원의 랜덤 지점
local function randomPoint(minDistance: number, maxDistance: number): Vector3
	local angle = math.random() * math.pi * 2
	local distance = minDistance + math.random() * (maxDistance - minDistance)
	return Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
end

-- 동체 반쪽: 판을 둥글게 이어 붙인 속 빈 통. frame 의 -Z 쪽이 부러진 끝, +Z 쪽이 막힌 끝
local HULL_RADIUS = 8
local HULL_PANELS = 12
local HULL_WHITE = Color3.fromRGB(206, 212, 218)
local HULL_RED = Color3.fromRGB(150, 52, 46)
local DARK_METAL = Color3.fromRGB(58, 64, 72)
local BARE_METAL = Color3.fromRGB(148, 156, 164)
local SNOW = Color3.fromRGB(236, 243, 250)
local RUBBER = Color3.fromRGB(34, 36, 40)

local function buildHull(frame: CFrame, length: number, coneLength: number, parent: Instance)
	local width = 2 * HULL_RADIUS * math.tan(math.pi / HULL_PANELS) + 0.15
	for i = 0, HULL_PANELS - 1 do
		if i == 4 then
			continue -- 지붕 한 줄이 뜯겨 나가 하늘이 보임
		end
		local torn = math.random() * 6 -- 부러진 끝이 들쭉날쭉하게
		local panelLength = length - torn
		local turn = frame * CFrame.Angles(0, 0, i / HULL_PANELS * math.pi * 2)
		local color = if i == 0 or i == 6 then HULL_RED else HULL_WHITE -- 옆구리의 붉은 줄
		makePart("HullPanel", Vector3.new(0.5, width, panelLength), turn * CFrame.new(HULL_RADIUS, 0, torn / 2), color, Enum.Material.Metal, parent)
		-- 바깥의 판 이음매와 안쪽의 갈비뼈 같은 골조
		for z = -length / 2 + 7, length / 2 - coneLength / 2, 6 do
			ShapeKit.Detail(Vector3.new(0.06, width, 0.14), turn * CFrame.new(HULL_RADIUS + 0.27, 0, z), DARK_METAL, Enum.Material.Metal, parent)
			ShapeKit.Detail(Vector3.new(0.35, width, 0.4), turn * CFrame.new(HULL_RADIUS - 0.4, 0, z), BARE_METAL, Enum.Material.Metal, parent)
		end
		-- 부러진 끝: 휘어진 철판 조각과 늘어진 전선
		if i % 2 == 0 then
			local edge = turn * CFrame.new(HULL_RADIUS, 0, -length / 2 + torn)
			ShapeKit.Detail(Vector3.new(0.12, width * 0.6, 2.2), edge * CFrame.Angles(0, math.rad(math.random(-40, 40)), 0) * CFrame.new(0, 0, -0.9), BARE_METAL, Enum.Material.Metal, parent)
		elseif i <= 5 then
			local top = (turn * CFrame.new(HULL_RADIUS - 0.6, 0, -length / 2 + torn)).Position
			local hang = 1.5 + math.random() * 2.5
			ShapeKit.Rod(0.12, hang, CFrame.new(top - Vector3.new(0, hang / 2, 0)) * CFrame.Angles(math.rad(math.random(-12, 12)), 0, 0), if i == 3 then HULL_RED else RUBBER, Enum.Material.SmoothPlastic, parent)
		end
		if i == 2 or i == 3 then -- 지붕에 쌓인 눈
			ShapeKit.Blob(Vector3.new(1.2, width * 1.1, panelLength * 0.7), turn * CFrame.new(HULL_RADIUS + 0.2, 0, torn / 2), SNOW, Enum.Material.Snow, parent)
		end
		if i == 1 or i == 5 then -- 창문
			for z = -length / 2 + 9, length / 2 - coneLength / 2 - 2, 4 do
				makePart("HullWindow", Vector3.new(0.7, 1.6, 1.3), turn * CFrame.new(HULL_RADIUS, 0, z), Color3.fromRGB(40, 52, 66), Enum.Material.Glass, parent)
				ShapeKit.Detail(Vector3.new(0.6, 2, 1.7), turn * CFrame.new(HULL_RADIUS, 0, z), BARE_METAL, Enum.Material.Metal, parent) -- 창틀
			end
		end
	end
	makePart("HullFloor", Vector3.new(12, 0.5, length - 3), frame * CFrame.new(0, -5, 1.5), DARK_METAL, Enum.Material.DiamondPlate, parent)

	-- 막힌 끝: 둥근 기수 또는 꼬리와 안쪽 벽
	local cone = makePart("HullCone", Vector3.new(15.6, 15.6, coneLength), frame * CFrame.new(0, 0, length / 2), HULL_WHITE, Enum.Material.Metal, parent)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = cone
	local wall = makePart("HullWall", Vector3.new(0.5, 15.6, 15.6), frame * CFrame.new(0, 0, length / 2 - coneLength / 2) * CFrame.Angles(0, math.pi / 2, 0), DARK_METAL, Enum.Material.Metal, parent)
	wall.Shape = Enum.PartType.Cylinder

	-- 머리 위 짐칸과 통로의 카펫
	for _, side in { -1, 1 } do
		ShapeKit.Detail(Vector3.new(2, 1.3, length - coneLength / 2 - 10), frame * CFrame.new(side * 5, 3.4, 2 - coneLength / 4) * CFrame.Angles(0, 0, side * math.rad(-12)), Color3.fromRGB(186, 190, 194), Enum.Material.SmoothPlastic, parent)
	end
	ShapeKit.Detail(Vector3.new(2.4, 0.06, length - coneLength / 2 - 5), frame * CFrame.new(0, -4.72, 1 - coneLength / 4), Color3.fromRGB(70, 44, 48), Enum.Material.Fabric, parent)

	-- 좌석
	for z = -length / 2 + 10, length / 2 - coneLength / 2 - 4, 5 do
		for _, x in { -3.6, 3.6 } do
			if math.random() < 0.75 then
				local seat = frame * CFrame.new(x, -4, z) * CFrame.Angles(0, math.rad(math.random(-12, 12)), 0)
				makePart("Seat", Vector3.new(2.6, 1.5, 2.2), seat, Color3.fromRGB(54, 74, 104), Enum.Material.Fabric, parent)
				makePart("SeatBack", Vector3.new(2.6, 3, 0.6), seat * CFrame.new(0, 2, 1), Color3.fromRGB(54, 74, 104), Enum.Material.Fabric, parent)
				ShapeKit.Detail(Vector3.new(2, 0.9, 0.7), seat * CFrame.new(0, 3.2, 0.95), Color3.fromRGB(214, 212, 204), Enum.Material.Fabric, parent) -- 머리받이 천
				for _, side in { -1, 1 } do
					ShapeKit.Detail(Vector3.new(0.25, 0.25, 1.9), seat * CFrame.new(side * 1.35, 1.3, 0.1), DARK_METAL, Enum.Material.SmoothPlastic, parent) -- 팔걸이
					ShapeKit.Detail(Vector3.new(0.2, 0.9, 0.2), seat * CFrame.new(side * 1.35, 0.9, -0.6), DARK_METAL, Enum.Material.Metal, parent)
				end
			end
		end
	end
end

-- 추락해 가운데가 부러진 비행기. 앞뒤 동체 사이(원점)에 모닥불이 있음
local function buildPlane(parent: Instance)
	-- 앞쪽 동체: 부러진 끝이 모닥불을 향하고, 살짝 틀어져 있음
	local front = CFrame.new(-2, 5.4, -27) * CFrame.Angles(0, math.pi + math.rad(9), math.rad(4))
	buildHull(front, 30, 12, parent)
	makePart("CockpitGlass", Vector3.new(9, 2.6, 3), front * CFrame.new(0, 3.6, 18) * CFrame.Angles(math.rad(35), 0, 0), Color3.fromRGB(34, 46, 60), Enum.Material.Glass, parent)

	for _, x in { -2.2, 0, 2.2 } do -- 조종석 창살
		ShapeKit.Detail(Vector3.new(0.25, 2.8, 3.1), front * CFrame.new(x, 3.6, 18) * CFrame.Angles(math.rad(35), 0, 0), DARK_METAL, Enum.Material.Metal, parent)
	end
	-- 기수 주변으로 밀려 쌓인 눈
	for _, spot in { { 0, 21, 15, 4, 7 }, { -7, 15, 7, 3, 9 }, { 7, 14, 6, 2.6, 10 } } do
		ShapeKit.Blob(Vector3.new(spot[3], spot[4], spot[5]), CFrame.new((front * CFrame.new(spot[1], 0, spot[2])).Position * Vector3.new(1, 0, 1)), SNOW, Enum.Material.Snow, parent)
	end

	-- 뒤쪽 동체와 꼬리날개
	local rear = CFrame.new(3, 5.4, 29) * CFrame.Angles(0, math.rad(12), math.rad(-5))
	buildHull(rear, 34, 20, parent)
	makePart("TailFin", Vector3.new(0.8, 13, 8), rear * CFrame.new(0, 13, 17) * CFrame.Angles(math.rad(18), 0, 0), HULL_RED, Enum.Material.Metal, parent)
	for _, side in { -1, 1 } do
		makePart("TailWing", Vector3.new(12, 0.6, 5), rear * CFrame.new(side * 11, 3, 19) * CFrame.Angles(0, side * math.rad(-15), 0), HULL_WHITE, Enum.Material.Metal, parent)
	end

	ShapeKit.Detail(Vector3.new(0.9, 11, 1.6), rear * CFrame.new(0, 13, 17) * CFrame.Angles(math.rad(18), 0, 0) * CFrame.new(0, -0.5, 3.4), HULL_WHITE, Enum.Material.Metal, parent) -- 방향타

	-- 주날개: 하나는 앞 동체에 붙어 있고, 하나는 떨어져 나가 눈에 박힘
	for _, wing in {
		{ Name = "Wing", Length = 30, Frame = CFrame.new(-23, 1.8, -20) * CFrame.Angles(0, math.rad(14), math.rad(3)), Tip = -1 },
		{ Name = "BrokenWing", Length = 28, Frame = CFrame.new(33, 1.6, -22) * CFrame.Angles(math.rad(8), math.rad(-28), math.rad(-5)), Tip = 1 },
	} do
		local frame, length = wing.Frame, wing.Length
		makePart(wing.Name, Vector3.new(length, 0.9, 9), frame, HULL_WHITE, Enum.Material.Metal, parent)
		ShapeKit.Rod(0.95, length, frame * CFrame.new(0, 0, -4.5) * CFrame.Angles(0, 0, math.pi / 2), BARE_METAL, Enum.Material.Metal, parent) -- 둥근 앞전
		ShapeKit.Detail(Vector3.new(3, 0.96, 9.05), frame * CFrame.new(wing.Tip * (length / 2 - 2), 0, 0), HULL_RED, Enum.Material.Metal, parent) -- 날개 끝의 붉은 띠
		for i = -1, 1 do -- 뒤쪽의 플랩: 조금씩 다르게 꺾여 있음
			ShapeKit.Detail(Vector3.new(length / 3 - 0.8, 0.35, 2), frame * CFrame.new(i * length / 3, -0.1, 5) * CFrame.Angles(math.rad(math.random(4, 26)), 0, 0), BARE_METAL, Enum.Material.Metal, parent)
			ShapeKit.Detail(Vector3.new(0.12, 0.94, 8.6), frame * CFrame.new(i * length / 3 + 2, 0, 0), DARK_METAL, Enum.Material.Metal, parent) -- 판 이음매
		end
		for i = 1, 3 do -- 부러진 뿌리에서 튀어나온 골조
			ShapeKit.Detail(Vector3.new(1 + math.random() * 2.4, 0.25, 0.4), frame * CFrame.new(-wing.Tip * (length / 2 + 0.7), math.random(-2, 2) / 10, i * 2.4 - 4.8) * CFrame.Angles(0, math.rad(math.random(-20, 20)), math.rad(math.random(-15, 15))), DARK_METAL, Enum.Material.Metal, parent)
		end
		ShapeKit.Blob(Vector3.new(length * 0.55, 1.1, 6), frame * CFrame.new(wing.Tip * 3, 0.45, 0), SNOW, Enum.Material.Snow, parent)
	end

	-- 떨어져 나간 엔진 (연기가 남)
	local engine = makePart("Engine", Vector3.new(8, 5, 5), CFrame.new(26, 1.8, 24) * CFrame.Angles(0, math.rad(35), math.rad(6)), DARK_METAL, Enum.Material.Metal, parent)
	engine.Shape = Enum.PartType.Cylinder
	-- 엔진 앞(-X)의 흡입구와 휘어진 프로펠러, 덮개 띠, 그을린 자국
	local axis = engine.CFrame * CFrame.Angles(0, 0, math.pi / 2) -- 위쪽(Y)이 엔진 앞쪽
	ShapeKit.Rod(5.2, 0.7, axis * CFrame.new(0, 3.7, 0), BARE_METAL, Enum.Material.Metal, parent)
	ShapeKit.Rod(4.2, 0.2, axis * CFrame.new(0, 4.1, 0), RUBBER, Enum.Material.Metal, parent)
	ShapeKit.Blob(Vector3.new(1.6, 2.2, 1.6), axis * CFrame.new(0, 4.4, 0), HULL_RED, Enum.Material.Metal, parent)
	for i = 1, 3 do
		local blade = axis * CFrame.new(0, 4.6, 0) * CFrame.Angles(0, i / 3 * math.pi * 2, 0)
		ShapeKit.Detail(Vector3.new(2.4, 0.16, 0.7), blade * CFrame.new(1.6, 0, 0) * CFrame.Angles(math.rad(24), 0, 0), BARE_METAL, Enum.Material.Metal, parent)
		ShapeKit.Detail(Vector3.new(2, 0.14, 0.65), blade * CFrame.new(2.7, 0, 0) * CFrame.Angles(0, 0, math.rad(i * 18)) * CFrame.new(0.9, 0, 0) * CFrame.Angles(math.rad(24), 0, 0), BARE_METAL, Enum.Material.Metal, parent)
	end
	for _, y in { -2.6, 0.4 } do
		ShapeKit.Rod(5.12, 0.3, axis * CFrame.new(0, y, 0), HULL_RED, Enum.Material.Metal, parent)
	end
	ShapeKit.Rod(2.6, 1, axis * CFrame.new(0, -4.2, 0), Color3.fromRGB(38, 34, 32), Enum.Material.CorrodedMetal, parent)
	ShapeKit.Blob(Vector3.new(13, 0.5, 9), CFrame.new(26, 0.1, 24), Color3.fromRGB(92, 92, 96), Enum.Material.Slate, parent)
	local smoke = Instance.new("Smoke")
	smoke.Color = Color3.fromRGB(70, 70, 76)
	smoke.Opacity = 0.25
	smoke.RiseVelocity = 6
	smoke.Size = 3
	smoke.Parent = engine

	-- 흩어진 잔해
	for _, spot in { Vector3.new(-15, 0.3, 14), Vector3.new(-24, 0.3, 4), Vector3.new(20, 0.3, -9), Vector3.new(-13, 0.3, -7), Vector3.new(-19, 0.3, 27) } do
		makePart("Debris", Vector3.new(math.random(3, 5), 0.4, math.random(2, 4)), CFrame.new(spot) * CFrame.Angles(math.rad(math.random(-12, 12)), math.random() * math.pi, math.rad(math.random(-12, 12))), HULL_WHITE, Enum.Material.Metal, parent)
		-- 큰 조각 둘레의 자잘한 파편
		for _ = 1, 4 do
			local offset = Vector3.new(math.random(-40, 40) / 10, 0, math.random(-40, 40) / 10)
			ShapeKit.Detail(Vector3.new(math.random(4, 14) / 10, 0.12, math.random(3, 9) / 10), CFrame.new(spot + offset) * CFrame.Angles(math.rad(math.random(-25, 25)), math.random() * math.pi, math.rad(math.random(-25, 25))), if math.random() < 0.3 then HULL_RED else BARE_METAL, Enum.Material.Metal, parent)
		end
	end
end

-- 모닥불: 모두가 함께 지키는 열원. 이름이 Ember 인 파트와 Flame 은 MainGameServer 가 연료에 맞춰 켜고 끔
local function buildCampfire(parent: Instance): (Part, ProximityPrompt)
	local ash = makePart("Campfire", Vector3.new(0.5, 7, 7), CFrame.new(0, 0.25, 0) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(52, 48, 46), Enum.Material.Slate, parent)
	ash.Shape = Enum.PartType.Cylinder
	-- 돌이나 장작을 눌러도 메뉴가 나오게 모두 ash 아래에 넣음
	for i = 1, 11 do
		local angle = i / 11 * math.pi * 2
		local size = Vector3.new(math.random(13, 19) / 10, math.random(11, 16) / 10, math.random(13, 18) / 10)
		ShapeKit.Blob(size, CFrame.new(math.cos(angle) * 3.4, 0.5, math.sin(angle) * 3.4) * CFrame.Angles(0, math.random() * math.pi, math.rad(math.random(-15, 15))), ShapeKit.Vary(Color3.fromRGB(104, 106, 112), 0.08), Enum.Material.Slate, ash)
	end
	ShapeKit.Blob(Vector3.new(5, 0.9, 5), CFrame.new(0, 0.45, 0), Color3.fromRGB(78, 74, 72), Enum.Material.Sand, ash) -- 재 더미
	for i = 1, 5 do -- 가운데로 기대어 세운 장작
		local lean = CFrame.new(0, 0.5, 0) * CFrame.Angles(0, i / 5 * math.pi * 2, 0) * CFrame.new(1.05, 0.7, 0) * CFrame.Angles(0, 0, math.rad(48))
		ShapeKit.Log(0.6, 3, lean, ShapeKit.Vary(Color3.fromRGB(74, 52, 38), 0.06), ash)
	end
	for _, piece in ash:GetChildren() do
		if piece:IsA("BasePart") then
			piece.CanQuery = true -- 돌과 장작을 눌러도 메뉴가 나오게 (장식은 원래 마우스에 걸리지 않음)
			piece.CanCollide = piece.Material == Enum.Material.Slate -- 둘레의 돌만 부딪힘
		end
	end
	local ember = makePart("Ember", Vector3.new(1.8, 1, 1.8), CFrame.new(0, 0.9, 0), Color3.fromRGB(255, 130, 45), Enum.Material.Neon, ash)
	for i = 1, 7 do -- 재 속의 잔불. Ember 와 함께 켜지고 꺼짐 (MainGameServer)
		local angle = i / 7 * math.pi * 2
		local bit = ShapeKit.Blob(Vector3.new(0.6, 0.35, 0.5), CFrame.new(math.cos(angle) * 1.5, 0.85, math.sin(angle) * 1.5), ember.Color, Enum.Material.Neon, ember)
		bit.Name = "EmberBit"
	end
	local flame = Instance.new("Fire")
	flame.Name = "Flame"
	flame.Size = 7
	flame.Heat = 10
	flame.Parent = ember
	local glow = Instance.new("PointLight")
	glow.Name = "Glow"
	glow.Color = Color3.fromRGB(255, 160, 80)
	glow.Brightness = 3
	glow.Parent = ember
	local prompt = makePrompt("불 다루기", "모닥불", 0, ash)
	prompt.MaxActivationDistance = 12
	return ash, prompt
end

-- 나무 한 그루 (도끼로 벨 수 있음). 서버에는 기둥만 있고, 가지와 눈 덮인 잎은 클라이언트의 TreeView 가 붙임
--   Part: 기둥 파트의 이름 (TreeView 가 이 이름으로 종류를 앎), Lean: 기우는 최대 각도
local TREE_LOOKS = {
	Tree = { Part = "DeadTree", Height = { 12, 22 }, Lean = 6, Color = Color3.fromRGB(74, 66, 62) },
	Conifer = { Part = "Conifer", Height = { 18, 28 }, Lean = 2, Color = Color3.fromRGB(82, 60, 46) },
}
local treeCount = 0
local function createTree(x: number, z: number, ground: number, kind: string): Tree
	local look = TREE_LOOKS[kind]
	local height = math.random(look.Height[1], look.Height[2])
	local lean = CFrame.Angles(math.rad(math.random(-look.Lean, look.Lean)), 0, math.rad(math.random(-look.Lean, look.Lean))) * CFrame.Angles(0, math.random() * math.pi * 2, 0) -- 살짝 기울고 방향은 무작위
	local part = makePart(look.Part, Vector3.new(1.4, height, 1.4), CFrame.new(x, ground + height / 2 - 1.5, z) * lean, look.Color, Enum.Material.Wood, world)
	treeCount += 1
	local tree: Tree = { Id = "T" .. treeCount, Kind = kind, Part = part, Home = part.CFrame, Hits = 0 }
	table.insert(trees, tree)
	return tree
end

-- 자동 배치로 심음. 세울 수 없는 자리면 false
local function plantTree(x: number, z: number, kind: string): boolean
	if x * x + z * z < 65 * 65 or LandscapeBuilder.IsNearShore(x, z) or LandscapeBuilder.IsInSprings(x, z) then
		return false -- 비행기 주변, 해안 가까운 곳, 온천
	end
	local start = GameConfig.World.TemporarySpawn
	if start and (x - start.X) ^ 2 + (z - start.Z) ^ 2 < 25 * 25 then
		return false -- 임시 시작 지점
	end
	local ground = LandscapeBuilder.GetTreeGround(x, z)
	if not ground then
		return false -- 바다, 얼음 위, 높은 산, 동굴 앞, 마을
	end
	for _, tree in trees do
		local offset = (tree.Home.Position - Vector3.new(x, 0, z)) * Vector3.new(1, 0, 1)
		if offset.Magnitude < GameConfig.World.Forests.Spacing then
			return false
		end
	end
	createTree(x, z, ground, kind)
	return true
end

-- 자동 배치에서 숲이나 따로 선 나무의 종류를 고름
local function pickTreeKind(): string
	return if math.random() < GameConfig.World.Forests.ConiferChance then "Conifer" else "Tree"
end

-- 숲 여러 곳과, 가끔 따로 서 있는 나무
-- (x, z) 를 가운데로 하는 숲 하나를 심음
local function plantForest(x: number, z: number, isValley: boolean)
	local config = GameConfig.World.Forests
	local radius = math.random(config.Radius[1], config.Radius[2])
	local wanted = math.random(config.Trees[1], config.Trees[2])
	local first = #trees + 1
	local kind = pickTreeKind() -- 숲 하나는 한 종류로
	for _ = 1, wanted * 5 do
		local turn = math.random() * math.pi * 2
		local away = math.random() ^ 0.7 * radius -- 가운데가 조금 더 빽빽함
		if plantTree(x + math.cos(turn) * away, z + math.sin(turn) * away, kind) then
			wanted -= 1
			if wanted <= 0 then
				break
			end
		end
	end
	local forest: Forest = { Distance = math.sqrt(x * x + z * z), Spots = {}, IsValley = isValley }
	for i = first, #trees do
		trees[i].Forest = forest
		table.insert(forest.Spots, trees[i].Home.Position)
	end
	if #forest.Spots > 0 then
		table.insert(forests, forest)
	end
end

-- 맵 에디터로 저장한 나무를 그대로 심음
local function loadTrees()
	for index, saved in MapLayout.Forests or {} do
		forests[index] = { Distance = saved[1], IsValley = saved[2] == 1, Spots = {} }
	end
	for x, z, forestIndex, mark in string.gmatch(MapLayout.Trees, "([%-%d%.]+),([%-%d%.]+),(%d+),?(%a*)") do -- 끝에 C 가 있으면 침엽수
		local treeX, treeZ = tonumber(x) :: number, tonumber(z) :: number
		local tree = createTree(treeX, treeZ, LandscapeBuilder.GetHeight(treeX, treeZ), if mark == "C" then "Conifer" else "Tree")
		tree.Forest = forests[tonumber(forestIndex) :: number]
		if tree.Forest then
			table.insert(tree.Forest.Spots, tree.Home.Position)
		end
	end
	for index = #forests, 1, -1 do -- 나무가 하나도 없는 숲은 뺌
		if #forests[index].Spots == 0 then
			table.remove(forests, index)
		end
	end
	print(string.format("[WorldBuilder] 저장된 맵: 숲 %d곳, 나무 %d그루", #forests, #trees))
end

local function plantTrees()
	local config = GameConfig.World.Forests
	local island, islandRadius = GameConfig.World.Center, GameConfig.World.Coast.Distance - GameConfig.World.TreelessShore - 30
	local forestCount, start = 0, math.random() * math.pi * 2
	for index = 1, config.Count do
		for try = 0, 11 do
			-- 가까운 숲부터 점점 멀리. 방향은 숲끼리 겹치지 않게 황금각(137.5도)씩 돌리고, 못 심는 자리면 조금 더 돌림
			local angle = start + index * math.rad(137.5) + try * math.rad(30)
			local x, z
			if index <= config.Near then
				local away = config.MinDistance + (config.NearDistance - config.MinDistance) * ((index - 1) / math.max(1, config.Near - 1)) ^ 1.3
				x, z = math.cos(angle) * away, math.sin(angle) * away
			else -- 나머지는 섬 가운데를 중심으로 고르게 퍼뜨림
				local away = islandRadius * math.sqrt((index - config.Near) / math.max(1, config.Count - config.Near))
				x, z = island.X + math.cos(angle) * away, island.Z + math.sin(angle) * away
			end
			local distance = math.sqrt(x * x + z * z) -- 비행기에서 떨어진 거리
			local isTooNear = index > config.Near and distance < config.NearDistance -- 시작 지점 근처에는 Near 개만
			if isTooNear or not LandscapeBuilder.GetTreeGround(x, z) or LandscapeBuilder.IsNearShore(x, z) or LandscapeBuilder.IsInSprings(x, z) then
				continue
			end
			plantForest(x, z, false)
			forestCount += 1
			break
		end
	end
	-- 아무 데나 골라 보고 조건에 맞으면 숲을 심음. 돌려주는 값: 심은 수
	-- from, to: 섬 가운데에서 떨어진 거리, spacing: 여기서 심은 다른 숲과의 최소 거리, minDepth: 골짜기의 깊이가 이만큼은 되어야 함
	local centers: { Vector3 } = {}
	local function scatterForests(count: number, from: number, to: number, spacing: number, minDepth: number?): number
		local planted = 0
		for _ = 1, 3000 do
			if planted >= count then
				break
			end
			local angle, away = math.random() * math.pi * 2, math.sqrt(from * from + math.random() * (to * to - from * from))
			local spot = Vector3.new(island.X + math.cos(angle) * away, 0, island.Z + math.sin(angle) * away)
			local isClose = spot.Magnitude < config.NearDistance -- 시작 지점 근처는 더 늘리지 않음
			for _, other in centers do
				isClose = isClose or (other - spot).Magnitude < spacing
			end
			if isClose or not LandscapeBuilder.GetTreeGround(spot.X, spot.Z) or LandscapeBuilder.IsInSprings(spot.X, spot.Z)
				or (minDepth and LandscapeBuilder.GetValleyDepth(spot.X, spot.Z) < minDepth) then
				continue
			end
			plantForest(spot.X, spot.Z, minDepth ~= nil)
			table.insert(centers, spot)
			planted += 1
		end
		return planted
	end
	local valleys = scatterForests(config.Valley, 0, islandRadius, config.ValleySpacing, config.ValleyDepth) -- 높은 언덕 사이의 골짜기
	local middles = scatterForests(config.Middle, config.MiddleRange[1], config.MiddleRange[2], config.MiddleSpacing) -- 해변과 분지 사이
	for _ = 1, GameConfig.World.LoneTrees do
		local angle, away = math.random() * math.pi * 2, math.sqrt(math.random()) * islandRadius -- 섬 전체에 고르게
		local point = Vector3.new(island.X + math.cos(angle) * away, 0, island.Z + math.sin(angle) * away)
		local kind = pickTreeKind()
		for i = 1, math.random(1, 2) do
			plantTree(point.X + (i - 1) * 9, point.Z + (i - 1) * 4, kind)
		end
	end
	print(string.format("[WorldBuilder] 숲 %d곳 + 골짜기 숲 %d곳 + 중간지대 숲 %d곳, 나무 %d그루", forestCount, valleys, middles, #trees))
end

-- 비행기를 이루는 파트들
local planeParts: { BasePart } = {}
function WorldBuilder.GetPlaneParts(): { BasePart }
	return planeParts
end

-- 게임 시작 때 한 번. 돌려주는 값: 모닥불 Part, 모닥불 프롬프트
function WorldBuilder.Build(): (Part, ProximityPrompt)
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate then
		baseplate.Parent = ServerStorage -- 게임 중에만 치움
	end

	world = Instance.new("Folder")
	world.Name = "FrostWorld"
	resources = Instance.new("Folder")
	resources.Name = "Resources"
	branches = Instance.new("Folder")
	branches.Name = "Branches"
	branches.Parent = world
	resources.Parent = world
	drops = Instance.new("Folder")
	drops.Name = "Drops"
	drops.Parent = world
	stones = Instance.new("Folder")
	stones.Name = "Stones"
	stones.Parent = world

	local size = GameConfig.World.Size + GameConfig.World.SeaWidth * 2
	-- 지형과 바다 아래에 숨은 안전 바닥 (윗면 y = -11). 물에 비쳐 보이므로 어두운 색
	makeSlab("SnowField", Vector3.new(size, 4, size), Vector3.new(GameConfig.World.Center.X, -13, GameConfig.World.Center.Z), Color3.fromRGB(20, 40, 56), Enum.Material.Slate, world)

	if MapLayout.Trees then
		loadTrees()
	else
		plantTrees()
	end

	local others: { [Instance]: boolean } = {}
	for _, child in world:GetChildren() do
		others[child] = true
	end
	buildPlane(world)
	for _, child in world:GetChildren() do -- 비행기의 파트를 기억해 둠 (맵 에디터가 모양을 그릴 때 씀)
		if not others[child] and child:IsA("BasePart") then
			table.insert(planeParts, child)
		end
	end
	local campfire, prompt = buildCampfire(world)
	world.Parent = workspace

	-- 시작 지점: 맵의 SpawnLocation 을 비행기 옆으로. 없으면 만듦
	spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true) :: SpawnLocation
	if not spawn then
		spawn = Instance.new("SpawnLocation")
		spawn.Anchored = true
		spawn.Parent = world
	end
	spawn.Size = Vector3.new(8, 0.4, 8)
	-- 처음에 등대 쪽을 바라보게 함
	local position = WorldBuilder.SpawnPosition + Vector3.new(0, 0.2, 0)
	spawn.CFrame = CFrame.new(position)
	for _, site in LandscapeBuilder.CoastSites do
		if site.Kind == "Lighthouse" then
			spawn.CFrame = CFrame.lookAt(position, Vector3.new(site.Frame.X, position.Y, site.Frame.Z))
		end
	end
	local saved = MapLayout.Start -- 맵 에디터로 정한 시작 지점
	local temporary = if saved then { X = saved[1], Z = saved[2] } else GameConfig.World.TemporarySpawn
	local start = if temporary then Vector3.new(temporary.X, 0, temporary.Z) else nil
	LandscapeBuilder.Build(world, start) -- 비행기와 시작 지점 근처만 바로 만들고, 먼 산·강·동굴은 뒤에서 이어서 만듦
	if start then -- 임시 시작 지점: 만들어진 땅 위로 옮기고 호수를 바라보게 함
		local lake = GameConfig.Landscape.Lake
		local ground = start + Vector3.new(0, LandscapeBuilder.GetGround(start.X, start.Z) + 0.2, 0)
		spawn.CFrame = if saved then CFrame.new(ground) * CFrame.Angles(0, math.rad(saved[3]), 0) else CFrame.lookAt(ground, Vector3.new(lake.X, ground.Y, lake.Z))
	end
	return campfire, prompt
end

-- 시작 지점. 앞(-Z)이 처음에 바라보는 쪽
function WorldBuilder.GetStart(): CFrame
	return spawn.CFrame
end

function WorldBuilder.SetStart(frame: CFrame)
	spawn.CFrame = frame * CFrame.new(0, 0.2, 0)
end

-- 맵 에디터: 나무 ------------------------------------------------------------
function WorldBuilder.GetTrees(): ({ Tree }, { Forest })
	return trees, forests
end

function WorldBuilder.GetTree(id: string): Tree?
	for _, tree in trees do
		if tree.Id == id then
			return tree
		end
	end
	return nil
end

-- 나무를 숲에서 뺌. 비게 된 숲은 없앰
local function leaveForest(tree: Tree)
	local forest = tree.Forest
	tree.Forest = nil
	local spot = forest and table.find(forest.Spots, tree.Home.Position)
	if forest and spot then
		table.remove(forest.Spots, spot)
		if #forest.Spots == 0 then
			table.remove(forests, table.find(forests, forest) :: number)
		end
	end
end

-- 가까운(40 스터드 안) 숲에 넣음. 없으면 숲 밖의 나무
local function joinForest(tree: Tree)
	local nearest, best = nil, 40
	for _, other in trees do
		local distance = ((other.Home.Position - tree.Home.Position) * Vector3.new(1, 0, 1)).Magnitude
		if other ~= tree and other.Forest and distance < best then
			nearest, best = other.Forest, distance
		end
	end
	tree.Forest = nearest
	if nearest then
		table.insert(nearest.Spots, tree.Home.Position)
	end
end

-- kind: "Tree" 또는 "Conifer"
function WorldBuilder.AddTree(x: number, z: number, kind: string): Tree
	local tree = createTree(x, z, LandscapeBuilder.GetHeight(x, z), kind)
	joinForest(tree)
	return tree
end

-- 맵 에디터: 다각형 안에 나무를 흩어 심음. corners: 가운데 (x, z)에서 잰 꼭짓점들 { x1, z1, x2, z2, ... }
--   canPlant: 그 자리에 심어도 되는지. 돌려주는 값: 새로 심은 나무들
function WorldBuilder.PlantArea(kind: string, x: number, z: number, corners: { number }, canPlant: (number, number) -> boolean): { Tree }
	local config, spacing = GameConfig.MapEditor, GameConfig.World.Forests.Spacing
	local count = #corners // 2 -- 꼭짓점의 수
	local area, width, depth = 0, 0, 0
	for i = 0, count - 1 do
		local j = (i + 1) % count
		local x1, z1, x2, z2 = corners[i * 2 + 1], corners[i * 2 + 2], corners[j * 2 + 1], corners[j * 2 + 2]
		area += (x1 * z2 - x2 * z1) / 2
		width, depth = math.max(width, math.abs(x1)), math.max(depth, math.abs(z1))
	end
	local function isInside(px: number, pz: number): boolean
		local inside = false
		for i = 0, count - 1 do
			local j = (i + 1) % count
			local x1, z1, x2, z2 = corners[i * 2 + 1], corners[i * 2 + 2], corners[j * 2 + 1], corners[j * 2 + 2]
			if (z1 > pz) ~= (z2 > pz) and px < x1 + (pz - z1) / (z2 - z1) * (x2 - x1) then
				inside = not inside
			end
		end
		return inside
	end
	local function isClear(px: number, pz: number): boolean
		for _, tree in trees do
			if (tree.Home.X - px) ^ 2 + (tree.Home.Z - pz) ^ 2 < spacing * spacing then
				return false
			end
		end
		return true
	end

	local wanted = math.max(1, math.round(math.abs(area) / config.AreaPerTree))
	local planted: { Tree } = {}
	local spread = math.max(1, width * depth * 2 / math.max(1, math.abs(area))) -- 감싸는 네모에 비해 좁은 모양은 빗나가는 자리가 많아서 더 여러 번 시도
	for _ = 1, math.ceil(wanted * 20 * spread) do
		if #planted >= wanted then
			break
		end
		local px, pz = (math.random() * 2 - 1) * width, (math.random() * 2 - 1) * depth
		if isInside(px, pz) and isClear(x + px, z + pz) and canPlant(x + px, z + pz) then
			table.insert(planted, createTree(x + px, z + pz, LandscapeBuilder.GetHeight(x + px, z + pz), kind))
		end
	end

	if #planted >= config.ForestTrees then -- 새 숲
		local forest: Forest = {
			Distance = math.sqrt(x * x + z * z),
			Spots = {},
			IsValley = LandscapeBuilder.GetValleyDepth(x, z) >= GameConfig.World.Forests.ValleyDepth,
		}
		for _, tree in planted do
			tree.Forest = forest
			table.insert(forest.Spots, tree.Home.Position)
		end
		table.insert(forests, forest)
	else
		for _, tree in planted do
			joinForest(tree)
		end
	end
	return planted
end

function WorldBuilder.RemoveTree(tree: Tree)
	leaveForest(tree)
	table.remove(trees, table.find(trees, tree) :: number)
	if tree.Tween then
		tree.Tween:Cancel()
	end
	if tree.Stump then
		tree.Stump:Destroy()
	end
	tree.Part:Destroy()
end

function WorldBuilder.MoveTree(tree: Tree, x: number, z: number)
	leaveForest(tree)
	if tree.Tween then
		tree.Tween:Cancel()
		tree.Tween = nil
	end
	if tree.Stump then
		tree.Stump:Destroy()
		tree.Stump = nil
	end
	-- 파트를 새로 만듦: 클라이언트의 TreeView 가 새 자리에서 다시 꾸미게
	local old = tree.Part
	local center = Vector3.new(x, LandscapeBuilder.GetHeight(x, z) + old.Size.Y / 2 - 1.5, z)
	tree.Home = CFrame.new(center) * tree.Home.Rotation
	tree.Part = makePart(old.Name, old.Size, tree.Home, old.Color, old.Material, world)
	tree.Hits = 0
	old:Destroy()
	joinForest(tree)
end

-- 땅 높이가 바뀐 곳: clearRadius 안의 나무는 없애고, radius 안의 나무는 새 땅 위로 옮김. 돌려주는 값: 없앤 나무의 Id
function WorldBuilder.SettleTrees(x: number, z: number, clearRadius: number, radius: number): { string }
	local removed = {}
	for _, tree in table.clone(trees) do
		local position = tree.Home.Position
		local distance = math.sqrt((position.X - x) ^ 2 + (position.Z - z) ^ 2)
		if distance < clearRadius then
			table.insert(removed, tree.Id)
			WorldBuilder.RemoveTree(tree)
		elseif distance < radius then
			WorldBuilder.MoveTree(tree, position.X, position.Z)
		end
	end
	return removed
end

-- 비행기 주변에 흩어진 여행가방. 돌려주는 값: 여행가방들 (수납 가구처럼 열 수 있음)
function WorldBuilder.PlaceSuitcases(onOpen: (Player, Model) -> ()): { Model }
	local suitcases = {}
	local spots = GameConfig.Containers.Suitcases
	if MapLayout.Suitcases then -- 맵 에디터로 저장한 배치
		spots = {}
		for _, saved in MapLayout.Suitcases do
			table.insert(spots, { X = saved[1], Z = saved[2], Turn = saved[3] })
		end
	end
	for _, spot in spots do
		local ground = Vector3.new(spot.X, LandscapeBuilder.GetGround(spot.X, spot.Z), spot.Z)
		local frame = CFrame.new(ground) * CFrame.Angles(0, math.rad(spot.Turn), 0)
		table.insert(suitcases, ContainerBuilder.Create("Suitcase", frame, world, onOpen))
		print(string.format("[WorldBuilder] 여행가방 위치 (%.0f, %.2f, %.0f)", ground.X, ground.Y, ground.Z))
	end
	print(string.format("[WorldBuilder] 여행가방 %d개 배치", #suitcases))
	return suitcases
end

-- 피난처(동굴) 안인지. 부서진 비행기는 바람이 들어와 보온이 되지 않음
function WorldBuilder.IsInShelter(position: Vector3): boolean
	return LandscapeBuilder.IsInCave(position)
end

-- 서 있는 나무 중 range 안에서 가장 가까운 것. 앞쪽에 있는 나무를 먼저 고르고, 옆이나 뒤에 있으면 몸을 돌려서 침
local function findTree(from: CFrame, range: number): Tree?
	local nearest, nearestScore = nil, math.huge
	for _, tree in trees do
		local offset = tree.Home:PointToObjectSpace(from.Position) -- 기둥에서 본 내 위치
		local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
		if not tree.Stump and distance <= range and math.abs(offset.Y) <= tree.Part.Size.Y / 2 + 3 then
			local toTree = (tree.Home.Position - from.Position) * Vector3.new(1, 0, 1)
			local isAhead = distance < 2.5 or from.LookVector:Dot(toTree.Unit) > 0.3
			local score = distance + (if isAhead then 0 else range)
			if score < nearestScore then
				nearest, nearestScore = tree, score
			end
		end
	end
	return nearest
end

local function playTree(tree: Tree, info: TweenInfo, target: CFrame)
	if tree.Tween then
		tree.Tween:Cancel()
	end
	tree.Part.CFrame = tree.Home
	tree.Tween = TweenService:Create(tree.Part, info, { CFrame = target })
	tree.Tween:Play()
end

-- 앞에 있는 나무를 도끼로 한 번 침. hitsNeeded: 쓰러뜨리는 데 필요한 횟수 (스킬에 따라 다름). 돌려주는 값: 나무를 맞힌 자리(없으면 nil), 쓰러졌으면 밑동 위치와 쓰러진 방향
function WorldBuilder.ChopTree(from: CFrame, hitsNeeded: number): (Vector3?, Vector3?, Vector3?)
	local config = GameConfig.Chopping
	local tree = findTree(from, config.Range)
	if not tree then
		return nil, nil, nil
	end
	local part = tree.Part
	local base = tree.Home * CFrame.new(0, -part.Size.Y / 2 + 1.5, 0) -- 눈 표면 높이의 밑동
	local away = (base.Position - from.Position) * Vector3.new(1, 0, 1)
	away = if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis
	local axis = Vector3.yAxis:Cross(away) -- 이 축으로 돌리면 치는 사람 반대쪽으로 기욺
	local function tilt(degrees: number): CFrame
		return CFrame.new(base.Position) * CFrame.fromAxisAngle(axis, math.rad(degrees)) * CFrame.new(-base.Position) * tree.Home
	end

	local hitPoint = base.Position + Vector3.new(0, 2.6, 0) - away * 0.8
	tree.Hits += 1
	if tree.Hits < hitsNeeded then
		playTree(tree, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true), tilt(2)) -- 흔들림
		return hitPoint, nil, nil
	end

	local stump = makePart("Stump", Vector3.new(1.5, 2.4, 1.5), base * CFrame.new(0, -0.2, 0), part.Color, Enum.Material.Wood, world)
	tree.Stump = stump
	stump.Transparency = 1 -- 네모난 파트는 부딪히는 용도로만 쓰고, 보이는 것은 둥근 그루터기
	ShapeKit.Rod(1.6, 2.4, stump.CFrame, part.Color, Enum.Material.Wood, stump)
	ShapeKit.Rod(1.4, 0.06, stump.CFrame * CFrame.new(0, 1.21, 0), Color3.fromRGB(202, 164, 116), Enum.Material.Wood, stump)
	ShapeKit.Rod(0.7, 0.08, stump.CFrame * CFrame.new(0, 1.22, 0), Color3.fromRGB(172, 130, 88), Enum.Material.Wood, stump) -- 나이테
	part.CanCollide = false -- 쓰러지면서 사람을 밀지 않게
	playTree(tree, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.In), tilt(88))
	task.delay(1.6, function()
		if tree.Stump == stump then -- 그사이 새 판이 시작됐으면 그대로 둠
			part.Parent = nil
		end
	end)
	return hitPoint, base.Position, away
end

-- 새 판: 베인 나무를 모두 다시 세움
function WorldBuilder.ResetTrees()
	for _, tree in trees do
		if tree.Tween then
			tree.Tween:Cancel()
			tree.Tween = nil
		end
		if tree.Stump then
			tree.Stump:Destroy()
			tree.Stump = nil
		end
		tree.Hits = 0
		tree.Part.CFrame = tree.Home
		tree.Part.CanCollide = true
		tree.Part.Parent = world
	end
	drops:ClearAllChildren()
	stones:ClearAllChildren()
end

-- 바닥에 놓이는 자원의 모양. IsLying: 넓은 면이 위로 오게 눕혀 놓음. BerryBush 와 Mushroom 은 주울 때 자연지식 스킬에 따라 얻을 수도, 못 얻을 수도 있음
local RESOURCE_LOOKS = {
	Wood = { Name = "땔감", Action = "줍기", Size = Vector3.new(1.4, 1.4, 6), Color = Color3.fromRGB(126, 88, 56), Material = Enum.Material.Wood },
	Branch = { Name = "나뭇가지", Action = "줍기", Size = Vector3.new(1.4, 0.4, 3.8), Color = Color3.fromRGB(112, 84, 60), Material = Enum.Material.Wood },
	Stone = { Name = "돌", Action = "줍기", Size = Vector3.new(2.2, 1.5, 1.9), Color = Color3.fromRGB(128, 132, 140), Material = Enum.Material.Slate },
	Soda = { Name = "탄산음료", Action = "줍기", Size = Vector3.new(2, 1.2, 1.2), Color = Color3.fromRGB(206, 44, 52), Material = Enum.Material.Metal, Shape = Enum.PartType.Cylinder },
	Snack = { Name = "과자", Action = "줍기", Size = Vector3.new(1.9, 2.3, 0.9), Color = Color3.fromRGB(240, 128, 44), Material = Enum.Material.Foil, IsLying = true },
	Cracker = { Name = "크래커", Action = "줍기", Size = Vector3.new(1.6, 2.3, 0.8), Color = Color3.fromRGB(196, 150, 84), Material = Enum.Material.Cardboard },
	EnergyBar = { Name = "에너지바", Action = "줍기", Size = Vector3.new(2.4, 0.7, 1), Color = Color3.fromRGB(58, 150, 84), Material = Enum.Material.Foil },
	Cheese = { Name = "치즈", Action = "줍기", Size = Vector3.new(1.2, 1.3, 2), Color = Color3.fromRGB(250, 204, 70), Material = Enum.Material.SmoothPlastic, Shape = Enum.PartType.Wedge },
	CannedFood = { Name = "통조림", Action = "줍기", Size = Vector3.new(0.9, 0.9, 0.9), Color = Color3.fromRGB(150, 164, 178), Material = Enum.Material.Metal, Shape = Enum.PartType.Cylinder },
	Meat = { Name = "날고기", Action = "줍기", Size = Vector3.new(1.2, 0.8, 1.6), Color = Color3.fromRGB(170, 70, 62), Material = Enum.Material.SmoothPlastic },
	CookedMeat = { Name = "구운 고기", Action = "줍기", Size = Vector3.new(1.2, 0.8, 1.6), Color = Color3.fromRGB(112, 66, 40), Material = Enum.Material.SmoothPlastic },
	Hide = { Name = "가죽", Action = "줍기", Size = Vector3.new(2, 0.3, 2), Color = Color3.fromRGB(120, 84, 56), Material = Enum.Material.Fabric },
	Moss = { Name = "소독이끼", Action = "뜯기", Size = Vector3.new(2.2, 0.7, 2), Color = Color3.fromRGB(104, 160, 92), Material = Enum.Material.Grass },
	Mushroom = { Name = "버섯", Action = "따기", Size = Vector3.new(1.5, 1.5, 1.5), Color = Color3.fromRGB(206, 120, 60), Material = Enum.Material.SmoothPlastic, Shape = Enum.PartType.Ball },
	BerryBush = { Name = "베리 덤불", Action = "베리 찾기", Size = Vector3.new(3, 2.4, 3), Color = Color3.fromRGB(72, 104, 74), Material = Enum.Material.Grass },
}

-- 자원마다의 세밀한 모양. part 는 줍기 판정용 파트이고, 여기서 만든 것은 그 아래에 들어가 함께 사라짐
-- true 를 돌려주면 part 자체는 보이지 않게 함
local WHITE, PALE = Color3.fromRGB(240, 240, 236), Color3.fromRGB(206, 212, 218)
local PLASTIC, METAL, FABRIC = Enum.Material.SmoothPlastic, Enum.Material.Metal, Enum.Material.Fabric
local LYING = CFrame.Angles(0, 0, math.pi / 2) -- 옆으로 누운 캔의 길이 방향

-- 고기: 납작한 살덩이에 기름 테두리와 뼈
local function buildMeat(part: Part, flesh: Color3, fat: Color3)
	local at = part.CFrame
	ShapeKit.Blob(Vector3.new(1.7, 0.7, 2.1), at, fat, PLASTIC, part)
	ShapeKit.Blob(Vector3.new(1.45, 0.78, 1.85), at * CFrame.new(0, 0.02, 0), flesh, PLASTIC, part)
	ShapeKit.Rod(0.28, 1.1, at * CFrame.new(0, 0.05, 1.3) * CFrame.Angles(math.pi / 2, 0, 0), WHITE, PLASTIC, part)
	for _, side in { -1, 1 } do
		ShapeKit.Blob(Vector3.new(0.36, 0.36, 0.36), at * CFrame.new(side * 0.13, 0.05, 1.85), WHITE, PLASTIC, part)
	end
	return true
end

local RESOURCE_DETAILS: { [string]: (Part) -> boolean? } = {
	Wood = function(part) -- 통나무 하나와 잘린 가지 자국
		local along = part.CFrame * CFrame.new(0, -0.05, 0) * CFrame.Angles(math.pi / 2, 0, 0)
		local bark = ShapeKit.Vary(part.Color, 0.07)
		ShapeKit.Log(1.3, 5.4 + math.random() * 0.5, along, bark, part)
		ShapeKit.Log(0.4, 0.8, along * CFrame.new(0, 0.9, 0) * CFrame.Angles(0, math.random() * math.pi * 2, math.rad(-60)) * CFrame.new(0, 0.6, 0), bark, part)
		return true
	end,
	Branch = function(part) -- 살짝 휜 가지와 갈라진 잔가지
		local bark = ShapeKit.Vary(part.Color, 0.08)
		local along = part.CFrame * CFrame.new(0, 0, 0.9) * CFrame.Angles(-math.pi / 2, 0, 0) -- 위쪽(Y)이 가지 끝 방향
		ShapeKit.Rod(0.34, 2, along, bark, Enum.Material.Wood, part)
		local tip = along * CFrame.new(0, 0.95, 0) * CFrame.Angles(0, 0, math.rad(10))
		ShapeKit.Rod(0.25, 1.9, tip * CFrame.new(0, 0.9, 0), bark, Enum.Material.Wood, part)
		for _, twig in { { 0.3, 38, 1.1 }, { 0.9, -42, 1.2 }, { 1.4, 34, 0.7 } } do
			ShapeKit.Rod(0.15, twig[3], tip * CFrame.new(0, twig[1], 0) * CFrame.Angles(0, 0, math.rad(twig[2])) * CFrame.new(0, twig[3] / 2, 0), bark, Enum.Material.Wood, part)
		end
		return true
	end,
	Stone = function(part) -- 크고 작은 돌덩이와 위에 쌓인 눈
		local at = part.CFrame
		for _, rock in { { -0.25, -0.05, 0, 1.7, 1.4 }, { 0.65, -0.3, 0.4, 1.1, 0.9 }, { 0.5, -0.35, -0.55, 0.9, 0.8 } } do
			ShapeKit.Blob(Vector3.new(rock[4], rock[5], rock[4]), at * CFrame.new(rock[1], rock[2], rock[3]) * CFrame.Angles(0, math.random() * 6, 0.2), ShapeKit.Vary(part.Color, 0.08), Enum.Material.Slate, part)
		end
		ShapeKit.Blob(Vector3.new(1.1, 0.3, 1.1), at * CFrame.new(-0.25, 0.55, 0), SNOW, Enum.Material.Snow, part)
		return true
	end,
	Soda = function(part)
		local along = part.CFrame * LYING
		for _, side in { -1, 1 } do
			ShapeKit.Rod(1.05, 0.12, along * CFrame.new(0, side * 1.03, 0), PALE, METAL, part)
		end
		ShapeKit.Rod(1.22, 0.3, along * CFrame.new(0, 0.3, 0), WHITE, METAL, part)
		ShapeKit.Rod(1.22, 0.12, along * CFrame.new(0, -0.1, 0), WHITE, METAL, part)
		return false
	end,
	CannedFood = function(part)
		local along = part.CFrame * LYING
		for _, side in { -1, 1 } do
			ShapeKit.Rod(0.95, 0.06, along * CFrame.new(0, side * 0.43, 0), PALE, METAL, part)
		end
		ShapeKit.Rod(0.92, 0.6, along, Color3.fromRGB(176, 60, 46), Enum.Material.Cardboard, part) -- 종이 상표
		ShapeKit.Rod(0.935, 0.15, along, Color3.fromRGB(240, 214, 150), Enum.Material.Cardboard, part)
		return false
	end,
	Snack = function(part) -- 네모난 과자봉지: 도톰한 몸통이 위아래로 얇아져 납작하게 눌러 붙인 끝이 됨
		local at, foil = part.CFrame, Enum.Material.Foil
		local darker = part.Color:Lerp(Color3.new(0, 0, 0), 0.2)
		ShapeKit.Detail(Vector3.new(1.7, 1.3, 0.76), at, part.Color, foil, part)
		for _, turn in { CFrame.new(), CFrame.Angles(0, math.pi, 0), CFrame.Angles(0, 0, math.pi), CFrame.Angles(math.pi, 0, 0) } do
			local slope = ShapeKit.Detail(Vector3.new(1.7, 0.3, 0.38), at * turn * CFrame.new(0, 0.8, -0.19), part.Color, foil, part)
			slope.Shape = Enum.PartType.Wedge
		end
		for _, side in { -1, 1 } do
			ShapeKit.Detail(Vector3.new(1.74, 0.2, 0.1), at * CFrame.new(0, side * 1.03, 0), darker, foil, part) -- 눌러 붙인 끝
			ShapeKit.Detail(Vector3.new(1.74, 0.03, 0.13), at * CFrame.new(0, side * 1.03, 0), PALE, foil, part)
		end
		-- 앞뒤 면의 상표와 감자칩 그림
		ShapeKit.Detail(Vector3.new(1.4, 0.42, 0.8), at * CFrame.new(0, 0.36, 0), Color3.fromRGB(252, 232, 150), PLASTIC, part)
		ShapeKit.Detail(Vector3.new(1.1, 0.14, 0.83), at * CFrame.new(0, 0.36, 0), Color3.fromRGB(196, 52, 44), PLASTIC, part)
		for _, chip in { { -0.32, -0.2, 0.8 }, { 0.3, -0.16, 0.82 }, { 0, -0.36, 0.84 } } do
			ShapeKit.Rod(0.5, chip[3], at * CFrame.new(chip[1], chip[2], 0) * CFrame.Angles(math.pi / 2, 0, 0), Color3.fromRGB(246, 204, 92), PLASTIC, part)
		end
		return true
	end,
	Cracker = function(part)
		local at = part.CFrame
		ShapeKit.Detail(Vector3.new(1.62, 0.5, 0.82), at * CFrame.new(0, 0.6, 0), Color3.fromRGB(170, 54, 44), Enum.Material.Cardboard, part)
		ShapeKit.Rod(0.9, 0.84, at * CFrame.new(0, -0.35, 0) * CFrame.Angles(math.pi / 2, 0, 0), Color3.fromRGB(232, 194, 128), Enum.Material.Cardboard, part)
		return false
	end,
	EnergyBar = function(part)
		local at = part.CFrame
		for _, side in { -1, 1 } do
			ShapeKit.Detail(Vector3.new(0.25, 0.1, 1.1), at * CFrame.new(side * 1.3, 0, 0), ShapeKit.Vary(part.Color, 0.1), Enum.Material.Foil, part)
		end
		ShapeKit.Detail(Vector3.new(1.2, 0.74, 1.04), at, Color3.fromRGB(246, 232, 150), Enum.Material.Foil, part)
		return false
	end,
	Cheese = function(part)
		for _, spot in { { -0.61, -0.2, 0.4 }, { -0.61, -0.4, -0.3 }, { 0.61, -0.1, 0.5 }, { 0.61, -0.45, 0 } } do
			ShapeKit.Blob(Vector3.new(0.12, 0.34, 0.34), part.CFrame * CFrame.new(spot[1], spot[2], spot[3]), Color3.fromRGB(214, 160, 44), PLASTIC, part)
		end
		ShapeKit.Detail(Vector3.new(1.24, 1.3, 0.12), part.CFrame * CFrame.new(0, 0, 1), Color3.fromRGB(206, 92, 52), PLASTIC, part) -- 겉껍질
		return false
	end,
	Meat = function(part)
		return buildMeat(part, part.Color, Color3.fromRGB(240, 214, 204))
	end,
	CookedMeat = function(part)
		return buildMeat(part, part.Color, Color3.fromRGB(160, 104, 62))
	end,
	Hide = function(part)
		for i = 1, 5 do -- 다리와 목 쪽으로 늘어난 가장자리
			local out = part.CFrame * CFrame.Angles(0, i / 5 * math.pi * 2, 0)
			ShapeKit.Blob(Vector3.new(0.9, 0.24, 1.7), out * CFrame.new(0, 0, -1), ShapeKit.Vary(part.Color, 0.06), FABRIC, part)
		end
		ShapeKit.Blob(Vector3.new(2.3, 0.4, 2.6), part.CFrame, part.Color, FABRIC, part)
		return true
	end,
	Moss = function(part)
		local at = part.CFrame
		ShapeKit.Blob(Vector3.new(2.3, 1, 2), at * CFrame.new(0, -0.2, 0), Color3.fromRGB(112, 114, 118), Enum.Material.Slate, part) -- 이끼가 붙은 돌
		for i = 1, 7 do
			local angle = i * 2.4
			local away = 0.18 + i * 0.1
			ShapeKit.Blob(Vector3.new(0.9, 0.4, 0.8), at * CFrame.new(math.cos(angle) * away, 0.34 - i * 0.035, math.sin(angle) * away), ShapeKit.Vary(part.Color, 0.12), Enum.Material.Grass, part)
		end
		return true
	end,
	Mushroom = function(part)
		local ground = part.CFrame * CFrame.new(0, -0.75, 0)
		for _, spot in { { 0, 0, 1 }, { 0.65, 0.3, 0.65 }, { -0.5, 0.5, 0.5 } } do
			local size = spot[3]
			local at = ground * CFrame.new(spot[1], 0, spot[2])
			ShapeKit.Rod(0.34 * size, 1.1 * size, at * CFrame.new(0, 0.5 * size, 0), Color3.fromRGB(232, 222, 200), PLASTIC, part)
			ShapeKit.Blob(Vector3.new(1.3, 0.75, 1.3) * size, at * CFrame.new(0, 1.15 * size, 0), part.Color, PLASTIC, part)
			for i = 1, 4 do
				local angle = i / 4 * math.pi * 2 + spot[1]
				ShapeKit.Blob(Vector3.new(0.2, 0.12, 0.2) * size, at * CFrame.new(math.cos(angle) * 0.36 * size, 1.44 * size, math.sin(angle) * 0.36 * size), WHITE, PLASTIC, part)
			end
		end
		return true
	end,
	BerryBush = function(part)
		local ground = part.CFrame * CFrame.new(0, -1.2, 0)
		for i = 1, 5 do -- 밑에서 갈라져 나온 잔가지
			ShapeKit.Rod(0.16, 1.8, ground * CFrame.Angles(0, i / 5 * math.pi * 2, 0) * CFrame.Angles(0, 0, math.rad(28)) * CFrame.new(0, 0.9, 0), Color3.fromRGB(92, 70, 52), Enum.Material.Wood, part)
		end
		for i = 1, 7 do -- 잎 뭉치와 열매
			local angle = i / 6 * math.pi * 2
			local middle = if i == 7 then CFrame.new(0, 1.8, 0) else CFrame.new(math.cos(angle) * 0.95, 1.1 + (i % 2) * 0.35, math.sin(angle) * 0.95)
			ShapeKit.Blob(Vector3.new(1.7, 1.3, 1.7), ground * middle, ShapeKit.Vary(part.Color, 0.08), Enum.Material.Grass, part)
			for _ = 1, 2 do
				local out = CFrame.Angles(0, -angle + (math.random() - 0.5) * 1.6, 0) * CFrame.new(0.82, math.random(-2, 3) / 10, 0)
				ShapeKit.Blob(Vector3.new(0.34, 0.34, 0.34), ground * middle * out, Color3.fromRGB(196, 44, 66), PLASTIC, part)
			end
		end
		ShapeKit.Blob(Vector3.new(1.8, 0.5, 1.7), ground * CFrame.new(0.2, 2.35, 0), SNOW, Enum.Material.Snow, part)
		return true
	end,
}

-- 그 밖에 버린 아이템: 끈으로 묶은 자루
local function buildSack(part: Part): boolean
	local at = part.CFrame
	ShapeKit.Blob(Vector3.new(1.8, 1.4, 1.6), at * CFrame.new(0, 0.1, 0), part.Color, FABRIC, part)
	ShapeKit.Rod(0.45, 0.2, at * CFrame.new(0, 0.8, 0), Color3.fromRGB(96, 66, 42), FABRIC, part)
	ShapeKit.Blob(Vector3.new(0.8, 0.5, 0.8), at * CFrame.new(0, 1.05, 0), ShapeKit.Vary(part.Color, 0.06), FABRIC, part)
	return true
end

local function decorate(part: Part, kind: string)
	if (RESOURCE_DETAILS[kind] or buildSack)(part) then
		part.Transparency = 1
	end
end

-- ground 바닥 위에 놓인 자리. turn: 도는 방향
local function getRestFrame(ground: Vector3, turn: CFrame, look: any): CFrame
	if look.IsLying then
		return CFrame.new(ground + Vector3.new(0, look.Size.Z / 2, 0)) * turn * CFrame.Angles(-math.pi / 2, 0, 0)
	end
	return CFrame.new(ground + Vector3.new(0, look.Size.Y / 2, 0)) * turn
end

-- 줍는 데 걸리는 시간 (초). 무거울수록 오래 걸림
local function getPickupSeconds(id: string, count: number): number
	local config = GameConfig.Pickup
	local item = Inventory.Items[id]
	local weight = (item and item.Weight or config.DefaultWeight) * count
	return math.min(config.MaxSeconds, config.Seconds + weight * config.SecondsPerWeight)
end

-- 주울 수 있는 자원 하나를 놓음
local function placeResource(kind: string, x: number, z: number, parent: Instance, onGather: (Player, string) -> boolean, floorY: number?)
	-- floorY: 동굴처럼 위에 산이 덮여 있어 땅을 찾을 수 없는 곳의 바닥 높이
	local point = Vector3.new(x, floorY or math.max(LandscapeBuilder.GetGround(x, z), BuildService.GetFloorTop(x, z)), z) -- 지은 바닥이 있으면 그 위에
	local turn = CFrame.Angles(0, math.random() * math.pi * 2, 0)
	local look = RESOURCE_LOOKS[kind]
	local part = makePart(kind, look.Size, getRestFrame(point, turn, look), look.Color, look.Material, parent)
	if look.Shape then
		part.Shape = look.Shape
	end
	decorate(part, kind)
	part:SetAttribute("Pickup", kind) -- 누르고 있으면 같은 종류를 이어서 줍게 (클라이언트의 PromptFacing)
	local prompt = makePrompt(look.Action, look.Name, getPickupSeconds(kind, 1), part)
	prompt.Triggered:Connect(function(player)
		if part.Parent and onGather(player, kind) then
			part:Destroy()
		end
	end)
end

-- position 주위에 흩뿌림. 주울 때까지 남아 있고, 새 판이 시작되면 치워짐
function WorldBuilder.DropItem(kind: string, position: Vector3, count: number, onGather: (Player, string) -> boolean)
	local start = math.random() * math.pi * 2
	for index = 1, count do
		local angle = start + index / count * math.pi * 2 -- 서로 겹치지 않게 둘러 가며
		local distance = 3 + math.random() * 4
		placeResource(kind, position.X + math.cos(angle) * distance, position.Z + math.sin(angle) * distance, drops, onGather)
	end
end

-- 정해진 자리의 바닥(position) 위에 하나를 놓음. 주울 때까지 남아 있고, 새 판이 시작되면 치워짐
function WorldBuilder.PlaceItem(kind: string, position: Vector3, onGather: (Player, string) -> boolean)
	placeResource(kind, position.X, position.Z, drops, onGather, position.Y)
end

-- 플레이어가 버린 아이템 묶음을 position 근처 바닥에 놓음. 새 판이 시작되면 치워짐
-- onPickup(player): 주운 뒤 가방에 못 넣고 남은 개수를 돌려줌 (0 이면 사라짐)
function WorldBuilder.DropBundle(kind: string, name: string, count: number, position: Vector3, onPickup: (Player) -> number)
	local ignored: { Instance } = { drops }
	for _, player in game:GetService("Players"):GetPlayers() do
		if player.Character then
			table.insert(ignored, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	-- 집 안이나 동굴에서도 맞는 높이에 놓이게 바로 아래의 바닥을 찾음
	local hit = workspace:Raycast(position, Vector3.new(0, -30, 0), params)
	local ground = if hit then hit.Position else position - Vector3.new(0, 3, 0)
	local look = RESOURCE_LOOKS[kind] or { Size = Vector3.new(1.8, 1, 1.4), Color = Color3.fromRGB(150, 112, 74), Material = Enum.Material.Fabric }
	local part = makePart(kind, look.Size, getRestFrame(ground, CFrame.Angles(0, math.random() * math.pi * 2, 0), look), look.Color, look.Material, drops)
	if look.Shape then
		part.Shape = look.Shape
	end
	decorate(part, kind)
	part.CanCollide = false -- 발밑에 놓여도 몸이 튕기지 않게
	local function getLabel(): string
		return if count > 1 then name .. " x" .. count else name
	end
	part:SetAttribute("Pickup", kind)
	local prompt = makePrompt("줍기", getLabel(), getPickupSeconds(kind, count), part)
	prompt.Triggered:Connect(function(player)
		if not part.Parent then
			return
		end
		count = onPickup(player)
		if count <= 0 then
			part:Destroy()
		else
			prompt.ObjectText = getLabel()
			prompt.HoldDuration = getPickupSeconds(kind, count)
		end
	end)
end

-- 나무 아래에 나뭇가지 하나를 놓음. 누가 주워 가면 표시해 두었다가 센 바람 뒤에 다시 놓음
local function placeBranch(tree: Tree, onGather: (Player, string) -> boolean)
	for _ = 1, 6 do -- 얼음 위처럼 놓을 수 없는 자리면 다른 쪽을 찾음
		local angle, distance = math.random() * math.pi * 2, 2.5 + math.random() * 2
		local x, z = tree.Home.Position.X + math.cos(angle) * distance, tree.Home.Position.Z + math.sin(angle) * distance
		if LandscapeBuilder.GetTreeGround(x, z) then
			tree.IsBranchTaken = false
			placeResource("Branch", x, z, branches, function(player, kind)
				local isTaken = onGather(player, kind)
				if isTaken then
					tree.IsBranchTaken = true
				end
				return isTaken
			end)
			return
		end
	end
end

-- 새 판: 나무마다 나뭇가지를 0~1개 놓음
function WorldBuilder.ScatterBranches(onGather: (Player, string) -> boolean)
	branches:ClearAllChildren()
	for _, tree in trees do
		tree.IsBranchTaken = false
		if math.random() < GameConfig.Branches.Chance then
			placeBranch(tree, onGather)
		end
	end
	print(string.format("[WorldBuilder] 나무 아래 나뭇가지 %d개", #branches:GetChildren()))
end

-- 센 바람이 지나간 뒤: 나뭇가지를 주워 간 나무 아래에 다시 하나 놓음 (베인 나무는 제외). 돌려주는 값: 새로 놓은 개수
function WorldBuilder.RefillBranches(onGather: (Player, string) -> boolean): number
	local count = 0
	for _, tree in trees do
		if tree.IsBranchTaken and not tree.Stump then
			placeBranch(tree, onGather)
			count += 1
		end
	end
	return count
end

-- 섬 전체의 돌이 total 개가 되도록 모자란 만큼 놓음. 벼랑 아래와 바위 땅에 많음 (GameConfig.Stones.Island)
-- 지형이 다 만들어진 뒤 여러 프레임에 나눠서 놓음
local stoneFill = 0 -- 새로 채우기 시작하면 바뀜. 앞서 채우던 것은 멈춤
local function fillStones(total: number, onGather: (Player, string) -> boolean)
	stoneFill += 1
	local fill = stoneFill
	local config, island = GameConfig.Stones.Island, GameConfig.World
	task.spawn(function()
		while not LandscapeBuilder.GetRockSpots() do
			task.wait(1)
			if fill ~= stoneFill then
				return
			end
		end
		local spots = LandscapeBuilder.GetRockSpots() :: any
		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { workspace.Terrain }

		-- list 의 자리 가운데 하나(없으면 섬 아무 데나)에 놓아 봄. 돌려주는 값: 놓았는지
		local function tryPlace(list: { Vector2 }?): boolean
			local x, z
			if list then
				local spot = list[math.random(#list)]
				x, z = spot.X + (math.random() - 0.5) * 10, spot.Y + (math.random() - 0.5) * 10
			else
				local angle, distance = math.random() * math.pi * 2, math.sqrt(math.random()) * island.Coast.Distance -- 섬 전체에 고르게
				x, z = island.Center.X + math.cos(angle) * distance, island.Center.Z + math.sin(angle) * distance
			end
			if x * x + z * z < GameConfig.Resources.MinDistance ^ 2 or not LandscapeBuilder.IsStoneGround(x, z) then
				return false
			end
			local ground = Vector3.new(x, LandscapeBuilder.GetGround(x, z), z)
			if #workspace:GetPartBoundsInBox(CFrame.new(ground + Vector3.new(0, 2.5, 0)), Vector3.new(6, 4, 6), params) > 0 then
				return false -- 나무, 건물, 다른 돌과 겹침
			end
			placeResource("Stone", x, z, stones, onGather)
			return true
		end

		for index = 1, total - #stones:GetChildren() do
			local roll = math.random()
			local list: { Vector2 }? = if roll < config.Foot then spots.Foot elseif roll < config.Foot + config.Rock then spots.Rock else nil
			if list and #list == 0 then
				list = nil
			end
			for _ = 1, 20 do
				if tryPlace(list) then
					break
				end
			end
			if index % 10 == 0 then -- 게임이 멈추지 않게 나눠서
				task.wait()
				if fill ~= stoneFill then
					return
				end
			end
		end
		print(string.format("[WorldBuilder] 섬 전체의 돌 %d개", #stones:GetChildren()))
	end)
end

-- 아침마다: 남은 자원을 치우고 새로 뿌림. onGather(player, kind) 가 true 를 돌려주면 주운 것으로 처리. pickFood(): 음식 종류를 고름
function WorldBuilder.ScatterResources(playerCount: number, onGather: (Player, string) -> boolean, pickFood: () -> string)
	resources:ClearAllChildren()
	local config = GameConfig.Resources

	local function scatter(kind: string, count: number)
		for _ = 1, count do
			for _ = 1, 20 do -- 바다나 해변 시설 자리면 다른 곳을 찾음
				local point = randomPoint(config.MinDistance, config.MaxDistance)
				if LandscapeBuilder.GetTreeGround(point.X, point.Z) then
					placeResource(kind, point.X, point.Z, resources, onGather)
					break
				end
			end
		end
	end
	-- 숲속 나무 밑동 옆에 놓음. 나무마다 하나씩만
	local used: { [Vector3]: boolean } = {}
	local near: { Forest }, valleys: { Forest } = {}, {}
	for _, forest in forests do
		if forest.IsValley then
			table.insert(valleys, forest)
		elseif forest.Distance <= config.ForestMaxDistance or #near == 0 then -- 가까운 숲부터 들어 있음
			table.insert(near, forest)
		end
	end
	-- from: 이 숲들 가운데 아무 데나 골라 놓음
	local function scatterInForest(kind: string, count: number, from: { Forest })
		if #from == 0 then
			return
		end
		for _ = 1, count do
			for _ = 1, 20 do -- 얼음 위나 이미 쓴 나무면 다른 자리를 찾음
				local spots = from[math.random(#from)].Spots
				local spot = spots[math.random(#spots)]
				local angle = math.random() * math.pi * 2
				local x, z = spot.X + math.cos(angle) * 3.2, spot.Z + math.sin(angle) * 3.2
				if not used[spot] and LandscapeBuilder.GetTreeGround(x, z) then
					used[spot] = true
					placeResource(kind, x, z, resources, onGather)
					break
				end
			end
		end
	end
	local extra = math.max(0, playerCount - 1)
	scatter("Wood", config.WoodBase + config.WoodPerPlayer * extra)
	scatterInForest("BerryBush", GameConfig.Berries.Base + GameConfig.Berries.PerPlayer * extra, near)
	scatter("Stone", GameConfig.Stones.Base + GameConfig.Stones.PerPlayer * extra)
	fillStones(GameConfig.Stones.Island.Base + GameConfig.Stones.Island.PerPlayer * extra, onGather)
	local firstCave = math.random(1, 100) -- 나머지가 매일 다른 동굴에 돌아가게
	for index = 1, GameConfig.Moss.Base + GameConfig.Moss.PerPlayer * extra do -- 소독이끼는 동굴에서만 자람
		local spot = LandscapeBuilder.GetCaveSpot(firstCave + index)
		if spot then
			placeResource("Moss", spot.X, spot.Z, resources, onGather, spot.Y)
		end
	end
	scatterInForest("Mushroom", GameConfig.Mushroom.Base + GameConfig.Mushroom.PerPlayer * extra, near)
	for _, forest in valleys do -- 골짜기 숲은 한 곳마다 정해진 수만큼
		scatterInForest("BerryBush", GameConfig.Berries.PerValley, { forest })
		scatterInForest("Mushroom", GameConfig.Mushroom.PerValley, { forest })
	end
	for _ = 1, config.FoodBase + config.FoodPerPlayer * extra do
		scatter(pickFood(), 1)
	end
end

return WorldBuilder
