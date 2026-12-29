-- ReplicatedStorage -> BuildCatalog (ModuleScript)
-- 로컬 파일: src/replicated/BuildCatalog.luau
--
-- 건축 부품 목록과 놓는 규칙 (서버는 판정에, 클라이언트는 미리보기에 같은 규칙을 사용)
--   땅을 12 스터드 칸으로 나눔. 칸 번호 (X, Z), 층 Level(1 또는 2)
--   Place: Floor(칸의 바닥) / Edge(칸과 칸 사이의 벽) / Top(칸의 천장: 지붕이나 2층 바닥) / Inside(칸 안: 계단, 벽난로) / Storage(칸의 한쪽: 공용상자) / Chimney(칸의 한쪽: 굴뚝)
--     Lamp(칸을 둘러싼 벽의 안쪽 면: 벽 조명. 벽 바깥 면은 바깥 칸의 것으로 침)
--   Turn: Edge 는 0 = X 쪽 경계선, 1 = Z 쪽 경계선 / Inside 는 0~3 방향 (계단은 올라가는 쪽, 벽난로와 공용상자와 벽 조명은 붙는 쪽)
--   Cost: 1레벨 기준 재료, Seconds: 1레벨 기준 짓는 시간
--   재료의 Window 는 부서진 집에서 떼어 와 공용상자에 넣어 둔 창문
--   IsLamp: 벽 조명. 미리 제작한 아이템 하나를 그대로 달고, 철거하면 그대로 돌려받음
--   IsStone: 돌이나 화강암으로 지은 부품, IsGranite: 그 가운데 화강암
--   UpgradeFrom: 이 부품들이 서 있는 자리에는 UpgradeCost 만 내고 바꿔 지을 수 있음

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))

local BuildCatalog = {}

local CELL = 12 -- 한 칸의 너비
local WALL_HEIGHT = 12.2 -- 바꾸면 벽·문·창문·계단·지붕의 모양이 모두 따라감
local LEVEL_HEIGHT = WALL_HEIGHT + 1 -- 벽 + 천장 1
BuildCatalog.Cell = CELL
BuildCatalog.WallHeight = WALL_HEIGHT
BuildCatalog.LevelHeight = LEVEL_HEIGHT
BuildCatalog.ChestReach = 40 -- 공용상자에서 이 거리 안이면 상자의 재료로 지을 수 있음
BuildCatalog.Reach = 26 -- 이보다 먼 곳에는 지을 수 없음
local PLANE_DISTANCE = 50 -- 비행기에서 이만큼은 떨어져야 함
local MAX_SLOPE = 5 -- 첫 바닥을 놓을 수 있는 땅의 높이 차이
local MAX_DEPTH = 10 -- 바닥이 땅에서 떨어질 수 있는 높이
local FLOOR_GAP = 0.4 -- 첫 바닥은 땅보다 이만큼 위에 놓임
local SINK = 0.2 -- 이어 놓는 바닥보다 땅이 이만큼까지는 높아도 됨

BuildCatalog.List = {
	{ Id = "Floor", Name = "바닥", Icon = "🟫", Place = "Floor", Cost = { { "Wood", 3 } }, Seconds = 4 },
	{ Id = "Wall", Name = "벽", Icon = "🪵", Place = "Edge", Cost = { { "Wood", 3 } }, Seconds = 4 },
	{ Id = "DoorWall", Name = "문 달린 벽", Icon = "🚪", Place = "Edge", Cost = { { "Wood", 4 } }, Seconds = 5 },
	{ Id = "WindowWall", Name = "창문 달린 벽", Icon = "🪟", Place = "Edge", Cost = { { "Wood", 4 }, { "Window", 1 } }, Seconds = 5 },
	{ Id = "Roof", Name = "지붕", Icon = "🏠", Place = "Top", Cost = { { "Wood", 3 } }, Seconds = 4 },
	{ Id = "Stairs", Name = "2층 계단", Icon = "🪜", Place = "Inside", Cost = { { "Wood", 5 } }, Seconds = 6 },
	{ Id = "UpperFloor", Name = "2층 바닥", Icon = "🟧", Place = "Top", Cost = { { "Wood", 4 } }, Seconds = 5 },
	{ Id = "SharedChest", Name = "공용상자", Icon = "📦", Place = "Storage", Cost = { { "Wood", 6 } }, Seconds = 5 },
	{ Id = "Fireplace", Name = "벽난로", Icon = "🔥", Place = "Inside", IsStone = true, Cost = { { "Stone", 6 } }, Seconds = 7 },
	{ Id = "Chimney", Name = "굴뚝", Icon = "🏭", Place = "Chimney", IsStone = true, Cost = { { "Stone", 3 } }, Seconds = 4 },
	{ Id = "StoneWall", Name = "돌 벽", Icon = "🧱", Place = "Edge", IsStone = true, Cost = { { "Stone", 5 } }, Seconds = 7, UpgradeFrom = { "Wall" }, UpgradeCost = { { "Stone", 3 } } },
	{ Id = "StoneDoor", Name = "돌벽 문", Icon = "🚪", Place = "Edge", IsStone = true, Cost = { { "Stone", 5 }, { "Wood", 1 } }, Seconds = 8, UpgradeFrom = { "DoorWall" }, UpgradeCost = { { "Stone", 3 } } },
	{ Id = "StoneWindow", Name = "돌벽 창문", Icon = "🪟", Place = "Edge", IsStone = true, Cost = { { "Stone", 5 }, { "Wood", 1 }, { "Window", 1 } }, Seconds = 8, UpgradeFrom = { "WindowWall" }, UpgradeCost = { { "Stone", 3 } } },
	{ Id = "GraniteWall", Name = "화강암 벽", Icon = "🧱", Place = "Edge", IsStone = true, IsGranite = true, Cost = { { "Granite", 4 } }, Seconds = 8, UpgradeFrom = { "Wall", "StoneWall" }, UpgradeCost = { { "Granite", 3 } } },
	{ Id = "GraniteDoor", Name = "화강암 문", Icon = "🚪", Place = "Edge", IsStone = true, IsGranite = true, Cost = { { "Granite", 4 }, { "Wood", 1 } }, Seconds = 9, UpgradeFrom = { "DoorWall", "StoneDoor" }, UpgradeCost = { { "Granite", 3 } } },
	{ Id = "GraniteWindow", Name = "화강암 창문", Icon = "🪟", Place = "Edge", IsStone = true, IsGranite = true, Cost = { { "Granite", 4 }, { "Wood", 1 }, { "Window", 1 } }, Seconds = 9, UpgradeFrom = { "WindowWall", "StoneWindow" }, UpgradeCost = { { "Granite", 3 } } },
	{ Id = "WallLamp", Name = "벽 조명", Icon = "💡", Place = "Lamp", IsLamp = true, Cost = { { "WallLamp", 1 } }, Seconds = 2 },
} :: { any }
BuildCatalog.ById = {} :: { [string]: any }
for _, info in BuildCatalog.List do
	BuildCatalog.ById[info.Id] = info
end

-- 무엇으로 짓는 부품인지: "Wood", "Stone", "Granite" (건축 메뉴의 쪽). 벽 조명은 "Lamp" 이고 메뉴의 첫 쪽에 나옴
function BuildCatalog.GetMaterial(info: any): string
	return if info.IsLamp then "Lamp" elseif info.IsGranite then "Granite" elseif info.IsStone then "Stone" else "Wood"
end

-- 놓여 있는 부품. 서버는 표로 갖고 있고, 클라이언트는 모델의 속성을 읽어서 같은 모양으로 만듦
export type Piece = { Kind: string, X: number, Z: number, Level: number, Turn: number, Base: number }
export type Pieces = { [string]: any }

-- 공용상자 ------------------------------------------------------------------
-- 건축 재료로 쓰이는 아이템인지 (나무토막, 돌, 화강암, 창문). 공용상자에는 이것과 떼어 온 가구만 들어감
local materials: { [string]: boolean } = {}
for _, info in BuildCatalog.List do
	for _, entry in info.Cost do
		materials[entry[1]] = true
	end
end
function BuildCatalog.IsMaterial(id: string): boolean
	return materials[id] == true
end

-- 재료를 꺼내 쓸 곳: 가방이 먼저, 그다음 가까운 공용상자부터
function BuildCatalog.GetSources(player: Player, position: Vector3): { Instance }
	local chests = {}
	for _, chest in CollectionService:GetTagged("SharedChest") do
		if chest:IsDescendantOf(workspace) then
			local distance = (chest:GetPivot().Position - position).Magnitude
			if distance <= BuildCatalog.ChestReach then
				table.insert(chests, { Chest = chest, Distance = distance })
			end
		end
	end
	table.sort(chests, function(a, b)
		return a.Distance < b.Distance
	end)
	local sources: { Instance } = { player }
	for _, entry in chests do
		table.insert(sources, entry.Chest)
	end
	return sources
end

function BuildCatalog.CountIn(sources: { Instance }, id: string): number
	local total = 0
	for _, source in sources do
		total += Inventory.Count(source, id)
	end
	return total
end

-- 짓거나 철거하려면 손에 들고 있어야 하는 도구
BuildCatalog.Tool = "Hammer"
function BuildCatalog.IsHoldingTool(player: Player): boolean
	local id, durability = Inventory.GetEquipped(player, player:GetAttribute("HeldSlot") or "")
	return Inventory.GetKind(id) == BuildCatalog.Tool and durability > 0
end

-- 손에 든 망치의 효율 (등급이 높을수록 빨리 지음)
function BuildCatalog.GetToolWork(player: Player): number
	local item = Inventory.Items[(Inventory.GetEquipped(player, player:GetAttribute("HeldSlot") or ""))]
	return if item and item.Kind == BuildCatalog.Tool then item.Work else 1
end

-- 재료와 시간 (레벨이 오르면 줄어듦. 재료는 최소 1개) -------------------------
function BuildCatalog.GetCost(info: any, level: number, isUpgrade: boolean): { any }
	local cost = {}
	for _, entry in if isUpgrade then info.UpgradeCost else info.Cost do
		table.insert(cost, { entry[1], math.max(1, math.round(entry[2] * SkillCatalog.GetBuildCostScale(level))) })
	end
	return cost
end

function BuildCatalog.GetSeconds(info: any, level: number): number
	return info.Seconds * SkillCatalog.GetBuildTimeScale(level)
end

-- 칸 계산 -----------------------------------------------------------------
local PREFIX = { Floor = "F", Top = "T", Inside = "I", Storage = "C", Chimney = "H" }

function BuildCatalog.GetKey(place: string, x: number, z: number, level: number, turn: number): string
	local prefix = if place == "Edge" then (if turn == 0 then "X" else "Z") elseif place == "Lamp" then "L" .. turn else PREFIX[place] -- 벽 조명은 한 칸의 네 벽에 하나씩
	return string.format("%s|%d|%d|%d", prefix, x, z, level)
end
local getKey = BuildCatalog.GetKey

-- 1층 바닥에서 height 만큼 위에 발을 디딘 사람이 있는 층
function BuildCatalog.GetLevelAt(height: number): number
	return if height > LEVEL_HEIGHT - 3 then 2 else 1
end

-- 칸의 네 방향. Turn 0~3 순서로, 이웃 칸까지의 차이와 그 사이 벽의 위치
local SIDES = {
	{ X = 0, Z = -1, EdgeX = 0, EdgeZ = 0, EdgeTurn = 1 },
	{ X = -1, Z = 0, EdgeX = 0, EdgeZ = 0, EdgeTurn = 0 },
	{ X = 0, Z = 1, EdgeX = 0, EdgeZ = 1, EdgeTurn = 1 },
	{ X = 1, Z = 0, EdgeX = 1, EdgeZ = 0, EdgeTurn = 0 },
}
BuildCatalog.Sides = SIDES

function BuildCatalog.GetWall(pieces: Pieces, x: number, z: number, level: number, side: any): any
	return pieces[getKey("Edge", x + side.EdgeX, z + side.EdgeZ, level, side.EdgeTurn)]
end

function BuildCatalog.GetCellAt(position: Vector3): (number, number)
	return math.floor(position.X / CELL), math.floor(position.Z / CELL)
end

-- 그 층에 설 바닥이 있는지. 2층은 2층 바닥이나 계단이 올라온 칸
local function hasFloor(pieces: Pieces, x: number, z: number, level: number): boolean
	if level == 1 then
		return pieces[getKey("Floor", x, z, 1, 0)] ~= nil
	end
	local top, inside = pieces[getKey("Top", x, z, 1, 0)], pieces[getKey("Inside", x, z, 1, 0)]
	return (top ~= nil and top.Kind == "UpperFloor") or (inside ~= nil and inside.Kind == "Stairs")
end
BuildCatalog.HasFloor = hasFloor

-- 부품이 놓이는 자리. base: 그 건물 1층 바닥의 높이
function BuildCatalog.GetFrame(info: any, x: number, z: number, level: number, turn: number, base: number): CFrame
	local y = base + (level - 1) * LEVEL_HEIGHT
	if info.Place == "Edge" then
		if turn == 0 then
			return CFrame.new(x * CELL, y, (z + 0.5) * CELL) * CFrame.Angles(0, math.pi / 2, 0)
		end
		return CFrame.new((x + 0.5) * CELL, y, z * CELL)
	end
	return CFrame.new((x + 0.5) * CELL, y, (z + 0.5) * CELL) * CFrame.Angles(0, turn * math.pi / 2, 0)
end

-- 부딪히는 상자들 { 크기, 위치, 역할 }. 벽은 X 방향으로 길고, 계단과 벽난로는 -Z 쪽을 향함
local RAMP = math.sqrt(CELL ^ 2 + LEVEL_HEIGHT ^ 2)
local RAMP_ANGLE = math.atan2(LEVEL_HEIGHT, CELL)
BuildCatalog.RampAngle = RAMP_ANGLE
BuildCatalog.RampLength = RAMP
local DOOR_TOP = 8 -- 문의 높이. 벽이 높아져도 그대로이고 위의 벽이 길어짐
local WINDOW_LOW = (WALL_HEIGHT - 4) / 2 - 0.5 -- 창문(4 x 4) 아래의 벽 높이. 앉거나 서서 내다보기 좋게 가운데보다 조금 낮음
local WINDOW_HIGH = WALL_HEIGHT - 4 - WINDOW_LOW -- 창문 위의 벽 높이
local WALL = { { Vector3.new(CELL, WALL_HEIGHT, 0.9), CFrame.new(0, WALL_HEIGHT / 2, 0), "Wall" } }
local DOOR = {
	{ Vector3.new(3.5, WALL_HEIGHT, 0.9), CFrame.new(-4.25, WALL_HEIGHT / 2, 0), "Wall" },
	{ Vector3.new(3.5, WALL_HEIGHT, 0.9), CFrame.new(4.25, WALL_HEIGHT / 2, 0), "Wall" },
	{ Vector3.new(5, WALL_HEIGHT - DOOR_TOP, 0.9), CFrame.new(0, (WALL_HEIGHT + DOOR_TOP) / 2, 0), "Wall" },
	{ Vector3.new(5, DOOR_TOP, 0.4), CFrame.new(0, DOOR_TOP / 2, 0), "Door" },
}
local WINDOW = {
	{ Vector3.new(CELL, WINDOW_LOW, 0.9), CFrame.new(0, WINDOW_LOW / 2, 0), "Wall" },
	{ Vector3.new(CELL, WINDOW_HIGH, 0.9), CFrame.new(0, WALL_HEIGHT - WINDOW_HIGH / 2, 0), "Wall" },
	{ Vector3.new(4, 4, 0.9), CFrame.new(-4, WINDOW_LOW + 2, 0), "Wall" },
	{ Vector3.new(4, 4, 0.9), CFrame.new(4, WINDOW_LOW + 2, 0), "Wall" },
	{ Vector3.new(4, 4, 0.2), CFrame.new(0, WINDOW_LOW + 2, 0), "Glass" },
}
local LAMP = CFrame.new(0, 9.4, -(CELL / 2 - 0.45)) -- 벽 조명의 자리. 문과 창문보다 위라서 어느 벽에나 달림
BuildCatalog.LampFrame = LAMP
local SLAB = { { Vector3.new(CELL, 1, CELL), CFrame.new(0, WALL_HEIGHT + 0.5, 0), "Slab" } }
BuildCatalog.ChestFrame = CFrame.new(0, 0, -4) * CFrame.Angles(0, math.pi, 0) -- 칸 안의 공용상자 자리. 앞면이 칸 가운데를 향함
BuildCatalog.Boxes = {
	SharedChest = { { Vector3.new(4.7, 2.4, 3), CFrame.new(0, 1.2, -4), "Chest" } },
	WallLamp = { { Vector3.new(1.3, 2.4, 1.5), LAMP * CFrame.new(0, 0, 0.75), "Lamp" } },
	Floor = { { Vector3.new(CELL, 1, CELL), CFrame.new(0, -0.5, 0), "Slab" } },
	Wall = WALL, StoneWall = WALL, GraniteWall = WALL,
	DoorWall = DOOR, StoneDoor = DOOR, GraniteDoor = DOOR,
	WindowWall = WINDOW, StoneWindow = WINDOW, GraniteWindow = WINDOW,
	UpperFloor = SLAB, -- 지붕과 굴뚝은 주변에 따라 달라져서 아래의 GetBoxes 가 계산
	Stairs = { { Vector3.new(5, 0.8, RAMP), CFrame.new(0, LEVEL_HEIGHT / 2, 0) * CFrame.Angles(RAMP_ANGLE, 0, 0) * CFrame.new(0, -0.4, 0), "Ramp" } },
	Fireplace = {
		{ Vector3.new(6, 5, 3), CFrame.new(0, 2.5, -4), "Hearth" },
	},
} :: { [string]: { any } }

-- 지붕 모양 ----------------------------------------------------------------
-- 옆에 지붕이 없는 쪽으로 내려가는 경사. 두 쪽이 비면 모서리가 되어 양쪽으로 기울고, 사방이 지붕이면 평평함
-- 높이 = 가장 가까운 지붕 끝까지의 거리라서, 이웃한 칸끼리 항상 빈틈없이 이어짐
local ROOF_RISE = 6 -- 한 칸 안쪽에서 높아지는 양
local EAVE = 1 -- 처마가 벽 밖으로 나오는 길이
local ROOF_NEIGHBORS = { { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 }, { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }

-- 이웃 8칸에 이어지는 천장이 있는지. 2층 바닥과 계단도 이어진 것으로 봐서, 지붕이 2층 벽에서 바깥으로 기움
local function getRoofMask(pieces: Pieces, x: number, z: number, level: number): { boolean }
	local mask = {}
	for index, offset in ROOF_NEIGHBORS do
		local nx, nz = x + offset[1], z + offset[2]
		mask[index] = pieces[getKey("Top", nx, nz, level, 0)] ~= nil or (level == 1 and hasFloor(pieces, nx, nz, 2))
	end
	return mask
end

-- 칸 안의 위치(u, v: 0~1)에서 지붕의 높이
local function getRoofHeight(mask: { boolean }, u: number, v: number): number
	local height = 1
	height = if mask[1] then height else math.min(height, u)
	height = if mask[2] then height else math.min(height, 1 - u)
	height = if mask[3] then height else math.min(height, v)
	height = if mask[4] then height else math.min(height, 1 - v)
	height = if mask[5] then height else math.min(height, math.max(u, v))
	height = if mask[6] then height else math.min(height, math.max(1 - u, v))
	height = if mask[7] then height else math.min(height, math.max(u, 1 - v))
	height = if mask[8] then height else math.min(height, math.max(1 - u, 1 - v))
	return height * ROOF_RISE
end

-- 삼각형 판을 직각 쐐기 두 개로 만듦
local function addTriangle(boxes: { any }, a: Vector3, b: Vector3, c: Vector3, thickness: number)
	local ab, ac, bc = b - a, c - a, c - b
	if ab.Magnitude > ac.Magnitude and ab.Magnitude > bc.Magnitude then -- 가장 긴 변을 bc 로
		a, c = c, a
	elseif ac.Magnitude > bc.Magnitude then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local height = math.abs(ab:Dot(up))
	table.insert(boxes, { Vector3.new(thickness, height, math.abs(ab:Dot(back))), CFrame.fromMatrix((a + b) / 2, right, up, back), "Wedge" })
	table.insert(boxes, { Vector3.new(thickness, height, math.abs(ac:Dot(back))), CFrame.fromMatrix((a + c) / 2, -right, up, -back), "Wedge" })
end
BuildCatalog.AddTriangle = addTriangle -- 부서진 집의 지붕(HouseBuilder)에도 사용

-- 지붕 판들. lift: 벽 위에서 판의 가운데까지의 높이
local function getRoofBoxes(mask: { boolean }, lift: number, thickness: number): { any }
	local function point(u: number, v: number): Vector3
		local edge = EAVE / CELL
		local pu = if u == 0 and not mask[1] then -edge elseif u == 1 and not mask[2] then 1 + edge else u
		local pv = if v == 0 and not mask[3] then -edge elseif v == 1 and not mask[4] then 1 + edge else v
		return Vector3.new((pu - 0.5) * CELL, WALL_HEIGHT + lift + getRoofHeight(mask, pu, pv), (pv - 0.5) * CELL)
	end
	local function isMiddle(u: number, v: number, sum: number): boolean
		return math.abs(getRoofHeight(mask, u, v) - sum / 2) < 0.001
	end
	local a, b, c, d = getRoofHeight(mask, 0, 0), getRoofHeight(mask, 1, 0), getRoofHeight(mask, 0, 1), getRoofHeight(mask, 1, 1)
	local isSimple = isMiddle(0.5, 0, a + b) and isMiddle(1, 0.5, b + d) and isMiddle(0.5, 1, c + d) and isMiddle(0, 0.5, a + c)
	local p00, p10, p01, p11 = point(0, 0), point(1, 0), point(0, 1), point(1, 1)
	local boxes = {}
	if isSimple and math.abs(a + d - b - c) < 0.001 and isMiddle(0.5, 0.5, a + d) then -- 평평하거나 한쪽으로만 기욺: 판 하나
		local right, back = p10 - p00, p01 - p00
		table.insert(boxes, { Vector3.new(right.Magnitude, thickness, back.Magnitude), CFrame.fromMatrix((p00 + p11) / 2, right.Unit, back:Cross(right).Unit, back.Unit), "Slab" })
	elseif isSimple and isMiddle(0.5, 0.5, a + d) then -- 대각선으로 접힘 (모서리)
		addTriangle(boxes, p00, p10, p11, thickness)
		addTriangle(boxes, p00, p01, p11, thickness)
	elseif isSimple and isMiddle(0.5, 0.5, b + c) then
		addTriangle(boxes, p10, p00, p01, thickness)
		addTriangle(boxes, p10, p11, p01, thickness)
	else -- 폭이 한 칸이거나 복잡하게 만나는 곳: 여덟 조각
		local center = point(0.5, 0.5)
		for u = 0, 1 do
			for v = 0, 1 do
				addTriangle(boxes, point(u, v), point(0.5, v), center, thickness)
				addTriangle(boxes, point(u, v), point(u, 0.5), center, thickness)
			end
		end
	end
	return boxes
end

-- 굴뚝 ---------------------------------------------------------------------
-- 벽난로의 연기가 밖으로 나가는 굴뚝. 2층 바닥에 막히면 2층 굴뚝까지 이어야 함. 이어지지 않았으면 nil
function BuildCatalog.GetVent(pieces: Pieces, fireplace: any): any
	for level = fireplace.Level, 2 do
		local chimney = pieces[getKey("Chimney", fireplace.X, fireplace.Z, level, 0)]
		if not chimney or chimney.Turn ~= fireplace.Turn then
			return nil
		end
		local top = pieces[getKey("Top", fireplace.X, fireplace.Z, level, 0)]
		if not top or top.Kind == "Roof" then
			return chimney
		end
	end
	return nil
end

local function getChimneyBoxes(pieces: Pieces, x: number, z: number, level: number, turn: number): { any }
	local inside = pieces[getKey("Inside", x, z, level, 0)]
	local below = if level == 2 then pieces[getKey("Chimney", x, z, 1, 0)] else nil
	local bottom = if inside and inside.Kind == "Fireplace" and not below then 5 else 0 -- 벽난로 위에서 시작
	local top = pieces[getKey("Top", x, z, level, 0)]
	local height = LEVEL_HEIGHT
	if not top then
		height = LEVEL_HEIGHT + 2
	elseif top.Kind == "Roof" then -- 지붕 위로 솟게
		local spot = CFrame.Angles(0, turn * math.pi / 2, 0) * Vector3.new(0, 0, -3.2)
		height = WALL_HEIGHT + 3.5 + getRoofHeight(getRoofMask(pieces, x, z, level), spot.X / CELL + 0.5, spot.Z / CELL + 0.5)
	end
	local boxes = { { Vector3.new(3.4, height - bottom, 2.4), CFrame.new(0, (height + bottom) / 2, -4.3), "Chimney" } }
	if not top or top.Kind == "Roof" then
		table.insert(boxes, { Vector3.new(4, 0.6, 3), CFrame.new(0, height, -4.3), "Cap" })
	end
	return boxes
end

-- 부품을 이루는 상자들과, 모양이 같은지 비교하는 이름. 지붕과 굴뚝은 주변 부품에 맞춰 달라짐
-- isSnow: 지붕의 나무 판 대신 그 위에 쌓인 눈
function BuildCatalog.GetBoxes(pieces: Pieces, info: any, x: number, z: number, level: number, turn: number, isSnow: boolean?): ({ any }, string)
	if info.Id == "Roof" then
		local mask = getRoofMask(pieces, x, z, level)
		local name = "Roof"
		for _, isJoined in mask do
			name ..= if isJoined then "1" else "0"
		end
		return if isSnow then getRoofBoxes(mask, 0.68, 0.36) else getRoofBoxes(mask, 0.25, 0.5), name
	elseif info.Id == "Chimney" then
		local boxes = getChimneyBoxes(pieces, x, z, level, turn)
		return boxes, string.format("Chimney%d|%.2f|%.2f", #boxes, boxes[1][1].Y, boxes[1][2].Y)
	end
	return BuildCatalog.Boxes[info.Id], info.Id
end

-- 땅의 높이. 물이거나 땅이 없으면 nil
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { workspace.Terrain }
function BuildCatalog.GetGround(x: number, z: number): number?
	local hit = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -600, 0), groundParams)
	return if hit and hit.Material ~= Enum.Material.Water then hit.Position.Y else nil
end

-- 칸 안의 가장 높은 땅과 가장 낮은 땅
function BuildCatalog.GetGroundRange(x: number, z: number): (number?, number?)
	local high, low = -math.huge, math.huge
	for i = 0, 2 do
		for j = 0, 2 do
			local ground = BuildCatalog.GetGround((x + 0.02 + i * 0.48) * CELL, (z + 0.02 + j * 0.48) * CELL)
			if not ground then
				return nil, nil
			end
			high, low = math.max(high, ground), math.min(low, ground)
		end
	end
	return high, low
end

-- 칸에 나무, 집, 물건이 있는지 (지은 부품과 사람은 빼고)
local function isOccupied(x: number, z: number, base: number): boolean
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local ignored: { Instance } = { workspace.Terrain }
	local buildings = workspace:FindFirstChild("Buildings")
	if buildings then
		table.insert(ignored, buildings)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignored, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignored
	local center = CFrame.new((x + 0.5) * CELL, base + 4, (z + 0.5) * CELL)
	return #workspace:GetPartBoundsInBox(center, Vector3.new(CELL - 0.4, 10, CELL - 0.4), params) > 0
end

-- 칸의 땅 높이를 잠깐 기억해 둠 (미리보기가 둘레의 칸까지 1초에 10번씩 물어보기 때문)
local RANGE_SECONDS = 1
local ranges: { [string]: { High: number?, Low: number?, At: number } } = {}
local rangesAt = 0 -- 기억한 것을 마지막으로 비운 때
local function getRecentRange(x: number, z: number): (number?, number?)
	local now = os.clock()
	if now - rangesAt > 30 then -- 지나간 칸이 계속 쌓이지 않게 비움
		ranges, rangesAt = {}, now
	end
	local key = x .. "|" .. z
	local range = ranges[key]
	if not range or now - range.At > RANGE_SECONDS then
		local high, low = BuildCatalog.GetGroundRange(x, z)
		range = { High = high, Low = low, At = now }
		ranges[key] = range
	end
	return range.High, range.Low
end

-- 바닥 하나를 base 높이에 놓았을 때, 그 둘레의 칸 (x, z) 에도 같은 높이로 바닥을 이을 수 있는지
-- 나무나 물건은 치울 수 있으므로 땅의 높이와 이미 지은 바닥만 봄
local function canJoin(pieces: Pieces, x: number, z: number, base: number): boolean
	local floor = pieces[getKey("Floor", x, z, 1, 0)]
	if floor then
		return math.abs(floor.Base - base) <= 0.05
	end
	local high, low = getRecentRange(x, z)
	if not high or not low or high > base + SINK or low < base - MAX_DEPTH then
		return false
	end
	for _, side in SIDES do -- 그 칸에 닿은 다른 바닥과 높이가 다르면 이을 수 없음
		local other = pieces[getKey("Floor", x + side.X, z + side.Z, 1, 0)]
		if other and math.abs(other.Base - base) > 0.05 then
			return false
		end
	end
	return true
end

-- 옆에 이어진 바닥이 없는 첫 바닥의 높이: 둘레 8칸 가운데 가장 많은 칸에 바닥을 이을 수 있는 높이. 같으면 낮은 쪽
-- high, low: 이 칸의 가장 높은 땅과 가장 낮은 땅
local function findFirstBase(pieces: Pieces, x: number, z: number, high: number, low: number): number
	local bases = { high + FLOOR_GAP }
	for dx = -2, 2 do
		for dz = -2, 2 do
			local floor = pieces[getKey("Floor", x + dx, z + dz, 1, 0)]
			if floor then -- 가까이에 떨어져 있는 바닥: 사이를 이을 수 있게 같은 높이도 살펴봄
				if floor.Base >= high - SINK then
					table.insert(bases, floor.Base)
				end
			elseif math.abs(dx) <= 1 and math.abs(dz) <= 1 and (dx ~= 0 or dz ~= 0) then
				local ground = getRecentRange(x + dx, z + dz)
				if ground and ground > high then -- 둘레의 땅이 더 높으면 그 위로 올라오는 높이
					table.insert(bases, ground + FLOOR_GAP)
				end
			end
		end
	end
	local best, bestCount = bases[1], -1
	for _, base in bases do
		if low >= base - MAX_DEPTH then
			local count = 0
			for dx = -1, 1 do
				for dz = -1, 1 do
					if (dx ~= 0 or dz ~= 0) and canJoin(pieces, x + dx, z + dz, base) then
						count += 1
					end
				end
			end
			if count > bestCount or (count == bestCount and base < best) then
				best, bestCount = base, count
			end
		end
	end
	return best
end

-- 바닥을 놓을 높이. 이웃한 바닥이 있으면 그 높이에 맞추고, 없으면 둘레에 가장 많이 이을 수 있는 높이. 놓을 수 없으면 nil 과 이유
local function findBase(pieces: Pieces, x: number, z: number): (number?, string?)
	if Vector3.new((x + 0.5) * CELL, 0, (z + 0.5) * CELL).Magnitude < PLANE_DISTANCE then
		return nil, "비행기와 너무 가까워요"
	end
	local high, low = BuildCatalog.GetGroundRange(x, z)
	if not high or not low then
		return nil, "땅 위에만 지을 수 있어요"
	end
	local base: number? = nil
	for _, side in SIDES do
		local neighbor = pieces[getKey("Floor", x + side.X, z + side.Z, 1, 0)]
		if neighbor then
			if base and math.abs(base - neighbor.Base) > 0.05 then
				return nil, "양옆 바닥의 높이가 서로 달라요"
			end
			base = neighbor.Base
		end
	end
	if base then
		if high > base + SINK then
			return nil, "땅이 옆 바닥보다 높아요"
		elseif low < base - MAX_DEPTH then
			return nil, "땅이 옆 바닥보다 너무 낮아요"
		end
	else
		if high - low > MAX_SLOPE then
			return nil, "땅이 너무 기울었어요"
		end
		base = findFirstBase(pieces, x, z, high, low)
	end
	if isOccupied(x, z, base :: number) then
		return nil, "나무나 물건이 자리를 막고 있어요"
	end
	return base, nil
end

-- 천장이 벽에 받쳐져 있는지: 이어진 천장 중 하나라도 벽이 닿아 있으면 됨
local function isTopSupported(pieces: Pieces, x: number, z: number, level: number): boolean
	local open, seen = { { x, z } }, { [getKey("Top", x, z, level, 0)] = true }
	while #open > 0 do
		local cell = table.remove(open) :: { number }
		for _, side in SIDES do
			if BuildCatalog.GetWall(pieces, cell[1], cell[2], level, side) then
				return true
			end
			local key = getKey("Top", cell[1] + side.X, cell[2] + side.Z, level, 0)
			if pieces[key] and not seen[key] then
				seen[key] = true
				table.insert(open, { cell[1] + side.X, cell[2] + side.Z })
			end
		end
	end
	return false
end

-- 부품을 받쳐 줄 것이 있는지. 없으면 이유 (놓을 때와 철거할 때 함께 사용)
function BuildCatalog.GetMissingSupport(pieces: Pieces, info: any, x: number, z: number, level: number, turn: number): string?
	if info.Place == "Floor" then
		return nil
	elseif info.Place == "Edge" then
		local isHeld = hasFloor(pieces, x, z, level) or hasFloor(pieces, if turn == 0 then x - 1 else x, if turn == 0 then z else z - 1, level)
		return if isHeld then nil else "먼저 바닥이 있어야 벽을 세울 수 있어요"
	elseif info.Place == "Lamp" then -- 바깥 면에도 달 수 있으므로 그 칸에 바닥이 없어도 됨
		return if BuildCatalog.GetWall(pieces, x, z, level, SIDES[turn + 1]) then nil else "지은 벽에만 달 수 있어요"
	elseif not hasFloor(pieces, x, z, level) then
		return "아래에 바닥이 있어야 해요"
	elseif info.Place == "Top" then
		return if isTopSupported(pieces, x, z, level) then nil else "받쳐 줄 벽이 있어야 해요"
	elseif info.Id == "Fireplace" then
		local wall = BuildCatalog.GetWall(pieces, x, z, level, SIDES[turn + 1])
		return if wall and (wall.Kind == "Wall" or wall.Kind == "StoneWall" or wall.Kind == "GraniteWall") then nil else "문과 창문이 없는 벽에 붙여야 해요"
	elseif info.Id == "Chimney" then
		local inside = pieces[getKey("Inside", x, z, level, 0)]
		local below = if level == 2 then pieces[getKey("Chimney", x, z, 1, 0)] else nil
		local isJoined = (inside ~= nil and inside.Kind == "Fireplace" and inside.Turn == turn) or (below ~= nil and below.Turn == turn)
		return if isJoined then nil else "벽난로나 아래층 굴뚝 위에 이어야 해요"
	end
	return nil
end

-- key 의 부품을 철거하면 무너질 부품의 정보. 없으면 nil (철거해도 됨)
function BuildCatalog.GetHeld(pieces: Pieces, key: string): any
	local piece = pieces[key]
	pieces[key] = nil -- 없다고 치고 확인한 뒤 되돌림
	local held
	for _, other in pieces do
		local info = BuildCatalog.ById[other.Kind]
		if BuildCatalog.GetMissingSupport(pieces, info, other.X, other.Z, other.Level, other.Turn) then
			held = info
			break
		end
	end
	pieces[key] = piece
	return held
end

-- 놓을 수 있는지. 돌려주는 값: 이유(놓을 수 있으면 nil), 1층 바닥 높이(모르면 nil), 다른 재료의 벽에서 바꿔 짓는 것인지
function BuildCatalog.Check(pieces: Pieces, info: any, x: number, z: number, level: number, turn: number): (string?, number?, boolean)
	local current = pieces[getKey(info.Place, x, z, level, turn)]
	if info.Place == "Floor" then
		if current then
			return "이미 지은 자리예요", current.Base, false
		end
		local base, reason = findBase(pieces, x, z)
		return reason, base, false
	end

	-- 닿아 있는 1층 바닥의 높이를 따라감
	local floor = pieces[getKey("Floor", x, z, 1, 0)]
	if not floor and info.Place == "Edge" then
		floor = pieces[getKey("Floor", if turn == 0 then x - 1 else x, if turn == 0 then z else z - 1, 1, 0)]
	end
	if not floor and info.Place == "Lamp" then -- 벽의 바깥 면: 벽 너머 칸의 바닥
		floor = pieces[getKey("Floor", x + SIDES[turn + 1].X, z + SIDES[turn + 1].Z, 1, 0)]
		if not floor then
			return "지은 벽에만 달 수 있어요", nil, false
		end
	end
	if not floor then
		return if info.Place == "Edge" then "먼저 바닥이 있어야 벽을 세울 수 있어요" else "아래에 바닥이 있어야 해요", nil, false
	end
	if current then
		if info.UpgradeFrom and table.find(info.UpgradeFrom, current.Kind) then
			return nil, floor.Base, true
		end
		return "이미 지은 자리예요", floor.Base, false
	end
	if info.Place == "Storage" then
		local inside = pieces[getKey("Inside", x, z, level, 0)]
		if inside and (inside.Kind == "Stairs" or inside.Turn == turn) then
			return "계단이나 벽난로와 자리가 겹쳐요", floor.Base, false
		end
		local chimney = pieces[getKey("Chimney", x, z, level, 0)]
		if chimney and chimney.Turn == turn then
			return "굴뚝과 자리가 겹쳐요", floor.Base, false
		end
	elseif info.Place == "Inside" then
		local chest = pieces[getKey("Storage", x, z, level, 0)]
		if chest and (info.Id == "Stairs" or chest.Turn == turn) then
			return "공용상자와 자리가 겹쳐요", floor.Base, false
		end
		local chimney = pieces[getKey("Chimney", x, z, level, 0)]
		if chimney and chimney.Turn ~= turn then
			return "아래층에서 올라온 굴뚝에 붙여야 해요", floor.Base, false
		end
	elseif info.Place == "Chimney" then
		local chest = pieces[getKey("Storage", x, z, level, 0)]
		if chest and chest.Turn == turn then
			return "공용상자와 자리가 겹쳐요", floor.Base, false
		elseif pieces[getKey("Lamp", x, z, level, turn)] then
			return "벽 조명과 자리가 겹쳐요", floor.Base, false
		end
	elseif info.Place == "Lamp" then
		local chimney = pieces[getKey("Chimney", x, z, level, 0)]
		if chimney and chimney.Turn == turn then
			return "굴뚝과 자리가 겹쳐요", floor.Base, false
		end
	end
	if info.Id == "UpperFloor" or info.Id == "Roof" then
		local inside = pieces[getKey("Inside", x, z, level, 0)]
		if inside and inside.Kind == "Stairs" then
			return "계단 위는 비워 두어야 해요", floor.Base, false
		end
	elseif info.Id == "Stairs" and pieces[getKey("Top", x, z, level, 0)] then
		return "계단 위에 천장이 없어야 해요", floor.Base, false
	end
	return BuildCatalog.GetMissingSupport(pieces, info, x, z, level, turn), floor.Base, false
end

return BuildCatalog
