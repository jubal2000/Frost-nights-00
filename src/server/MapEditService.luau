-- ServerScriptService -> MapEditService (ModuleScript)
-- 로컬 파일: src/server/MapEditService.luau
--
-- 맵 에디터의 서버 쪽. Studio 에서 테스트할 때만 동작함 (화면은 클라이언트의 MapEditor)
--   클라이언트는 MapEdit(RemoteFunction)으로 요청하고, 여기서 확인한 뒤 실제 맵을 바꿈
--   ("Open", 지형 그림도 필요한지) / ("Close") / ("Add", 종류, x, z, 각도, 밭의 꼭짓점들) / ("Move", Id, x, z, 각도) / ("Remove", Id) / ("Goto", x, z) / ("Save")
--   ("Watcher"): 저장을 파일로 옮기는 tools/save_map.py 가 켜져 있는지. { State = "On", "Off", "Blocked"(HTTP 요청이 꺼져 있어 알 수 없음), "Unknown"(그 밖의 까닭은 Problem) }
--   종류가 "TreeArea", "ConiferArea" 면 꼭짓점 안에 나무를 여러 그루 심고, 심은 나무의 Id 를 Area 로 돌려줌. ("RemoveAll", Id 들)은 한꺼번에 지우기
--   지형 종류(바닥 재질 Floor..., Water, Cliff, RockMountain)도 밭처럼 다각형으로 놓음. 물과 절벽, 바위산은 땅의 높이가 바뀌므로 그 위의 나무·가구·밭도 새 땅에 맞춤
--   바꾸는 요청에 돌려주는 값: { Error = 안 된 까닭 } 또는 { Set = { 바뀐 것들 }, Removed = { 없어진 Id }, Id = 다룬 것의 Id }
--   나무 담장과 울타리는 꺾은선의 점들을 보내면 선을 따라 이어 놓고, 놓은 것의 Id 를 Area 로, 놓지 못한 수를 Skipped 로 돌려줌
--   동굴(Cave)은 다각형, 동굴 입구(CaveMouth)는 한 점으로 놓음. 입구의 방향은 저절로 정하고(각도 0), 가까운 입구와 동굴은 LandscapeBuilder 가 이음. Notice: 아직 이어지지 않은 까닭 등, Links: 지도에 그릴 이어진 길들
-- 물건의 Id: 집 "H번호", 주거용 컨테이너 "C번호", 부두 "D번호", 가구 "P번호", 나무 "T번호", 여행가방 "S번호", 화강암 덩어리 "R번호", 야외시설 "O번호", 밭 "F번호", 지형 "G번호", 동굴 "V번호", 동굴 입구 "E번호", 시작 지점 "Start"
-- 고친 맵은 Play 를 멈추면 사라짐. 저장하면 전체 배치를 출력 창에 남기고, tools/save_map.py 가 MapLayouts 의 파일로 옮김
--   에디터를 닫을 때와 Play 를 멈출 때는 고친 것이 있으면 자동으로 저장함

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local CoastBuilder = require(ServerScriptService:WaitForChild("CoastBuilder"))
local ContainerBuilder = require(ServerScriptService:WaitForChild("ContainerBuilder"))
local StaminaService = require(ServerScriptService:WaitForChild("StaminaService"))
local FacilityService = require(ServerScriptService:WaitForChild("FacilityService"))
local FieldService = require(ServerScriptService:WaitForChild("FieldService"))
local GameConfig = require(ServerScriptService:WaitForChild("GameConfig"))
local GraniteService = require(ServerScriptService:WaitForChild("GraniteService"))
local HouseBuilder = require(ServerScriptService:WaitForChild("HouseBuilder"))
local LandscapeBuilder = require(ServerScriptService:WaitForChild("LandscapeBuilder"))
local PropService = require(ServerScriptService:WaitForChild("PropService"))
local WorldBuilder = require(ServerScriptService:WaitForChild("WorldBuilder"))
local AreaShape = require(ReplicatedStorage:WaitForChild("AreaShape"))
local MapEdit = ReplicatedStorage:WaitForChild("MapEdit") :: RemoteFunction

local MapEditService = {}

type Handlers = {
	Containers: { [Model]: boolean }, -- MainGameServer 의 보관함 목록
	OnOpen: (Player, Model) -> (),
	Fill: (Model) -> (),              -- 보관함에 무작위 아이템을 채움
	OnNewHouse: (number) -> (),       -- 새 집의 난로 시간을 준비
}
local handlers: Handlers

local FLOOR = 0.4 -- 건물 바닥 판의 윗면
local PROP_KINDS = { Cabinet = true, Drawers = true, Chest = true, Bed = true, Chair = true, Table = true }

local hasChanges = false -- 마지막으로 저장한 뒤에 고친 것이 있는지
local suitcases: { [string]: Model } = {}
local suitcaseCount = 0
local anchored: { [Player]: BasePart } = {} -- 에디터를 여는 동안 붙잡아 둔 몸

type Item = { Id: string, Kind: string, X: number, Z: number, Turn: number, Corners: { number }?, Length: number? } -- Length: 담장의 길이, Corners: 밭과 풀밭의 꼭짓점 (FieldService 참고)

local function getTurn(frame: CFrame): number
	local _, y = frame:ToOrientation()
	return math.round(math.deg(y) * 10) / 10
end

local function describe(id: string, kind: string, frame: CFrame): Item
	return { Id = id, Kind = kind, X = frame.X, Z = frame.Z, Turn = getTurn(frame) }
end

-- 건물(집과 컨테이너)을 같은 방법으로 다루기 -----------------------------------------
type Building = { Kind: string, Index: number, Frame: CFrame, Size: Vector3 }
local function getBuilding(id: string): Building?
	local prefix, index = string.sub(id, 1, 1), tonumber(string.sub(id, 2))
	local record: any = nil
	if index and prefix == "H" then
		record = HouseBuilder.GetAll()[index]
	elseif index and prefix == "C" then
		record = CoastBuilder.GetHomes()[index]
	end
	if not record or record.IsRemoved then
		return nil
	end
	return {
		Kind = if prefix == "C" then "Home" elseif record.IsWhole then "WholeHouse" else "House",
		Index = index :: number,
		Frame = record.Frame,
		Size = if prefix == "H" then HouseBuilder.Footprint else CoastBuilder.HomeFootprint,
	}
end

local function eachBuilding(action: (string, Building) -> ())
	for prefix, list in { H = HouseBuilder.GetAll() :: { any }, C = CoastBuilder.GetHomes() :: { any } } do
		for index = 1, #list do
			local building = getBuilding(prefix .. index)
			if building then
				action(prefix .. index, building)
			end
		end
	end
end

-- (x, z)가 들어 있는 건물의 Id
local function getBuildingAt(x: number, z: number): (string?, Building?)
	local foundId, found = nil, nil
	eachBuilding(function(id, building)
		local offset = building.Frame:PointToObjectSpace(Vector3.new(x, building.Frame.Y, z))
		if math.abs(offset.X) < building.Size.X / 2 and math.abs(offset.Z) < building.Size.Z / 2 then
			foundId, found = id, building
		end
	end)
	return foundId, found
end

-- 두 건물이 겹치는지 (둘 다 감싸는 원으로 어림)
local function isOverlapping(ownId: string?, x: number, z: number, size: Vector3): boolean
	local overlaps = false
	eachBuilding(function(id, building)
		local distance = math.sqrt((building.Frame.X - x) ^ 2 + (building.Frame.Z - z) ^ 2)
		if id ~= ownId and distance < (math.min(size.X, size.Z) + math.min(building.Size.X, building.Size.Z)) / 2 then
			overlaps = true
		end
	end)
	return overlaps
end

-- 가구나 사람이 설 바닥의 높이. 공장 같은 시설 안이면 그 바닥
local function getFloor(x: number, z: number): number
	local ground = LandscapeBuilder.GetHeight(x, z)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local ignored: { Instance } = {}
	for _, home in PropService.GetHomes() do
		if home.Model and (home.Frame.Position - Vector3.new(x, home.Frame.Y, z)).Magnitude < 12 then
			table.insert(ignored, home.Model)
		end
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignored, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignored
	local hit = workspace:Raycast(Vector3.new(x, ground + 4, z), Vector3.new(0, -7, 0), params)
	return if hit then hit.Position.Y else ground
end

-- 가구가 놓일 자리와 속할 건물
local function getPropPlace(x: number, z: number, turn: number): (CFrame?, string?)
	local owner, building = getBuildingAt(x, z)
	if not building and not LandscapeBuilder.IsLand(x, z) then
		return nil, nil
	end
	local y = if building then building.Frame.Y + FLOOR else getFloor(x, z)
	return CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(turn), 0), owner or "Free"
end

local function findHome(id: string): PropService.Home?
	for _, home in PropService.GetHomes() do
		if home.Key == id and home.Owner and home.Id ~= "Window" then
			return home
		end
	end
	return nil
end

-- 건물과 그 안의 가구를 화면에 다시 그리도록 모음
local function describeBuilding(id: string): { Item }
	local building = getBuilding(id) :: Building
	local items = { describe(id, building.Kind, building.Frame) }
	for _, home in PropService.GetHomes() do
		if home.Owner == id and home.Id ~= "Window" then
			table.insert(items, describe(home.Key, home.Id, home.Frame))
		end
	end
	return items
end

-- 땅을 고르고, 자리를 차지한 나무를 치움. 돌려주는 값: 땅 높이, 없앤 나무들
local function prepareGround(id: string, kind: string, x: number, z: number): (number, { string })
	local config = GameConfig.MapEditor
	local radius = config.PadRadius[kind]
	eachBuilding(function(otherId, other)
		local distance = math.sqrt((other.Frame.X - x) ^ 2 + (other.Frame.Z - z) ^ 2)
		local otherRadius = config.PadRadius[other.Kind]
		if otherId ~= id and not LandscapeBuilder.HasPad(otherId) and distance < radius + otherRadius + config.PadEdge * 2 and not LandscapeBuilder.GetPadProblem(other.Frame.X, other.Frame.Z, otherRadius) then
			LandscapeBuilder.KeepPad(otherId, other.Frame.Position, otherRadius)
			WorldBuilder.SettleTrees(other.Frame.X, other.Frame.Z, 0, otherRadius + config.PadEdge)
		end
	end)
	local old = getBuilding(id)
	local hadPad = LandscapeBuilder.HasPad(id)
	local y = LandscapeBuilder.MovePad(id, x, z, radius)
	if old and hadPad then
		WorldBuilder.SettleTrees(old.Frame.X, old.Frame.Z, 0, radius + config.PadEdge) -- 원래대로 돌아간 옛 자리의 나무
	end
	return y, WorldBuilder.SettleTrees(x, z, radius, radius + config.PadEdge)
end

local function getBuildingProblem(id: string?, kind: string, x: number, z: number): string?
	local size = if kind == "Home" then CoastBuilder.HomeFootprint else HouseBuilder.Footprint
	if isOverlapping(id, x, z, size) then
		return "다른 건물과 겹쳐요."
	elseif math.sqrt(x * x + z * z) < 60 then
		return "비행기 자리에는 건물을 놓을 수 없어요."
	end
	return LandscapeBuilder.GetPadProblem(x, z, GameConfig.MapEditor.PadRadius[kind])
end

-- 시작 지점은 하나뿐이라 새로 놓아도 옮기는 것과 같음
local function moveStart(x: number, z: number, turn: number): any
	if not LandscapeBuilder.IsLand(x, z) or getBuildingAt(x, z) then
		return { Error = "시작 지점은 건물 밖의 땅 위에만 둘 수 있어요." }
	end
	local frame = CFrame.new(x, LandscapeBuilder.GetHeight(x, z), z) * CFrame.Angles(0, math.rad(turn), 0)
	WorldBuilder.SetStart(frame)
	return { Set = { describe("Start", "Start", frame) }, Removed = {}, Id = "Start" }
end

local function describeField(field: FieldService.Field): Item
	return { Id = field.Id, Kind = field.Kind, X = field.X, Z = field.Z, Turn = field.Turn, Corners = field.Corners }
end

-- 지형 (바닥 재질, 물, 절벽) ------------------------------------------------------
local function describeTerrain(area: LandscapeBuilder.TerrainArea): Item
	return { Id = area.Id, Kind = area.Kind, X = area.X, Z = area.Z, Turn = area.Turn, Corners = area.Values }
end

-- 물이나 절벽 영역에 건물이 걸쳐 있는지. 재질만 바꾸는 바닥은 건물 밑에도 칠할 수 있음
local function hasBuildingOn(area: LandscapeBuilder.TerrainArea): boolean
	if area.Material then
		return false
	end
	local config, found = GameConfig.MapEditor, false
	eachBuilding(function(_, building)
		local margin = config.PadRadius[building.Kind] + (if area.Kind == "Water" then config.PadEdge else 0)
		local x, z = building.Frame.X, building.Frame.Z
		if LandscapeBuilder.GetTerrainDepth(area, x, z) > -margin then
			found = true
		end
		for i = 0, 8 do -- 절벽 뒤에서 함께 올라오는 땅에 건물이 묻히지 않게, 가운데와 둘레 여덟 곳을 확인
			local angle, away = i / 8 * math.pi * 2, if i == 0 then 0 else margin
			if LandscapeBuilder.GetTerrainRaise(area, x + math.cos(angle) * away, z + math.sin(angle) * away) > 0.5 then
				found = true
			end
		end
	end)
	return found
end

-- 땅의 높이가 바뀐 영역(areas) 안의 것을 새 땅 위로 옮김. 물에 잠긴 나무와 가구는 없앰. 돌려주는 값: 없앤 것의 Id
local function settleItems(areas: { LandscapeBuilder.TerrainArea }): { string }
	local removed = {}
	local function isInside(position: Vector3): boolean
		for _, area in areas do
			if not area.Material and (LandscapeBuilder.GetTerrainDepth(area, position.X, position.Z) > -4 or LandscapeBuilder.GetTerrainRaise(area, position.X, position.Z) > 0.05) then
				return true
			end
		end
		return false
	end
	for _, tree in table.clone((WorldBuilder.GetTrees())) do
		local position = tree.Home.Position
		if isInside(position) then
			if LandscapeBuilder.IsWater(position.X, position.Z) then
				table.insert(removed, tree.Id)
				WorldBuilder.RemoveTree(tree)
			else
				WorldBuilder.MoveTree(tree, position.X, position.Z)
			end
		end
	end
	for _, home in table.clone(PropService.GetHomes()) do
		if home.Owner == "Free" and isInside(home.Frame.Position) then
			local frame = getPropPlace(home.Frame.X, home.Frame.Z, getTurn(home.Frame))
			if frame then
				PropService.MoveHome(home, frame)
			else
				table.insert(removed, home.Key)
				PropService.RemoveHome(home)
			end
		end
	end
	for id, model in table.clone(suitcases) do
		local pivot = model:GetPivot()
		if isInside(pivot.Position) then
			local frame = getPropPlace(pivot.X, pivot.Z, getTurn(pivot))
			if frame then
				ContainerBuilder.Move(model, frame)
			else
				table.insert(removed, id)
				handlers.Containers[model] = nil
				model:Destroy()
				suitcases[id] = nil
			end
		end
	end
	for _, field in table.clone(FieldService.GetAll()) do -- 조금이라도 겹칠 수 있는 밭은 다시 심음
		local reach = 0
		for i = 1, #field.Corners - 1, 2 do
			reach = math.max(reach, math.sqrt(field.Corners[i] ^ 2 + field.Corners[i + 1] ^ 2))
		end
		local hasPlants = field.Kind == "Grass" or field.Kind == "Reed" -- 바닥 재질만 바뀌어도, 바위가 된 곳은 풀과 부들을 다시 정함
		for _, area in areas do
			if (hasPlants or not area.Material) and LandscapeBuilder.GetTerrainDepth(area, field.X, field.Z) > -(reach + LandscapeBuilder.GetTerrainReach(area)) then
				FieldService.Move(field, field.X, field.Z, field.Turn)
				break
			end
		end
	end
	local start = WorldBuilder.GetStart()
	if isInside(start.Position) then
		WorldBuilder.SetStart(CFrame.new(start.X, LandscapeBuilder.GetHeight(start.X, start.Z), start.Z) * start.Rotation)
	end
	for _, player in Players:GetPlayers() do -- 솟아오른 땅에 파묻히지 않게
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and isInside(root.Position) then
			local ground = LandscapeBuilder.GetHeight(root.Position.X, root.Position.Z)
			if root.Position.Y < ground + 3 then
				root.CFrame = root.CFrame.Rotation + Vector3.new(root.Position.X, ground + 4, root.Position.Z)
			end
		end
	end
	return removed
end

-- 새로 놓거나(id 가 nil) 옮김
local function setTerrain(id: string?, kind: string, x: number, z: number, turn: number, corners: any): any
	local problem = FieldService.GetProblem(corners, true) or LandscapeBuilder.GetTerrainProblem(id, kind, x, z, turn, corners)
	if problem then
		return { Error = problem }
	end
	local old = if id then LandscapeBuilder.GetTerrainArea(id) else nil
	if old and hasBuildingOn(old) then
		return { Error = "위나 바로 옆에 있는 건물을 먼저 옮겨 주세요." }
	end
	local planned = LandscapeBuilder.PlanTerrain(kind, x, z, turn, corners)
	if LandscapeBuilder.HasMouthOn(planned) or (old and LandscapeBuilder.HasMouthOn(old)) then
		return { Error = "여기에 동굴 입구가 있어요. 입구를 먼저 지우거나 옮겨 주세요." }
	end
	if hasBuildingOn(planned) then
		return { Error = if kind == "Cliff" then "절벽이나 그 뒤에서 함께 올라오는 땅에 건물이 있어요. 건물을 옮기거나 절벽을 더 떨어뜨려 그려 주세요." else "건물과 너무 가까워요. 바닥 재질만 건물 밑에 칠할 수 있어요." }
	end
	local start = WorldBuilder.GetStart()
	if kind == "Water" and LandscapeBuilder.GetTerrainDepth(planned, start.X, start.Z) > -8 then
		return { Error = "시작 지점과 너무 가까워요." }
	end
	local area = LandscapeBuilder.SetTerrain(id, kind, x, z, turn, corners)
	local removed = settleItems(if old then { old, area } else { area })
	return { Set = { describeTerrain(area) }, Removed = removed, Id = area.Id, Links = LandscapeBuilder.GetCaveLinks() }
end

-- 동굴과 동굴 입구 -----------------------------------------------------------------
local function describeCave(cave: LandscapeBuilder.Cave): Item
	return { Id = cave.Id, Kind = "Cave", X = cave.X, Z = cave.Z, Turn = cave.Turn, Corners = cave.Values }
end
local function describeMouth(mouth: LandscapeBuilder.CaveMouth): Item
	return { Id = mouth.Id, Kind = "CaveMouth", X = mouth.X, Z = mouth.Z, Turn = mouth.Turn }
end

-- 땅속을 파거나 메우는 일(action)을 하는 동안 동굴 안에 있던 사람이 땅에 묻히면 위로 올림
local function digSafely(action: () -> ())
	local inside: { [BasePart]: boolean } = {}
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and LandscapeBuilder.IsInCave(root.Position) then
			inside[root] = true
		end
	end
	action()
	for root in inside do
		if root.Parent and not LandscapeBuilder.IsInCave(root.Position) then
			root.CFrame = root.CFrame.Rotation + Vector3.new(root.Position.X, LandscapeBuilder.GetHeight(root.Position.X, root.Position.Z) + 4, root.Position.Z)
		end
	end
end

local function setCave(id: string?, x: number, z: number, turn: number, corners: any): any
	local problem = FieldService.GetProblem(corners, true) or LandscapeBuilder.GetCaveProblem(id, x, z, turn, corners)
	if problem then
		return { Error = problem }
	end
	local cave: any
	digSafely(function()
		cave = LandscapeBuilder.SetCave(id, x, z, turn, corners)
	end)
	return { Set = { describeCave(cave) }, Removed = {}, Id = cave.Id, Notice = cave.Problem, Links = LandscapeBuilder.GetCaveLinks() }
end

-- 입구로 파낼 길(from → to)에 이미 놓인 것이 있으면 까닭을 돌려줌
local function getMouthObstacle(from: Vector3, to: Vector3): string?
	local radius, flat = GameConfig.Terrain.Cave.TunnelRadius, Vector3.new(1, 0, 1)
	local function isOnPath(position: Vector3, margin: number): boolean
		local path, offset = (to - from) * flat, (position - from) * flat
		local t = math.clamp(offset:Dot(path) / path:Dot(path), 0, 1)
		return (offset - path * t).Magnitude < radius + margin
	end
	local problem: string? = nil
	eachBuilding(function(_, building)
		if isOnPath(building.Frame.Position, GameConfig.MapEditor.PadRadius[building.Kind]) then
			problem = "건물과 너무 가까워요."
		end
	end)
	for _, home in PropService.GetHomes() do
		if home.Owner == "Free" and isOnPath(home.Frame.Position, 3) then
			problem = "입구를 팔 자리에 가구가 있어요. 먼저 옮겨 주세요."
		end
	end
	for _, model in suitcases do
		if isOnPath(model:GetPivot().Position, 3) then
			problem = "입구를 팔 자리에 여행가방이 있어요. 먼저 옮겨 주세요."
		end
	end
	for _, facility in FacilityService.GetAll() do
		if isOnPath(Vector3.new(facility.X, facility.Y, facility.Z), 3) then
			problem = "입구를 팔 자리에 야외시설이 있어요. 먼저 옮겨 주세요."
		end
	end
	for _, field in FieldService.GetAll() do
		local area = LandscapeBuilder.PlanTerrain("FloorSoil", field.X, field.Z, field.Turn, field.Corners)
		for i = 0, 8 do
			local point = from:Lerp(to, i / 8)
			if LandscapeBuilder.GetTerrainDepth(area, point.X, point.Z) > -radius then
				problem = "밭과 너무 가까워요."
			end
		end
	end
	if isOnPath(WorldBuilder.GetStart().Position, 6) then
		problem = "시작 지점과 너무 가까워요."
	end
	return problem
end

-- turn 이 nil 이면 땅이 높아지는 쪽을 뒤로 해서 방향을 저절로 정함
local function setCaveMouth(id: string?, x: number, z: number, turn: number?): any
	local plan, problem = LandscapeBuilder.PlanCaveMouth(id, x, z, turn)
	if plan then
		problem = getMouthObstacle(plan.From, plan.To)
	end
	if not plan or problem then
		return { Error = problem }
	end
	local mouth: any
	digSafely(function()
		mouth = LandscapeBuilder.SetCaveMouth(id, x, plan.Y, z, plan.Turn)
	end)
	local removed = {}
	for _, tree in table.clone((WorldBuilder.GetTrees())) do -- 파낸 자리의 나무는 없앰
		if LandscapeBuilder.IsCaveOpening(tree.Home.X, tree.Home.Z) then
			table.insert(removed, tree.Id)
			WorldBuilder.RemoveTree(tree)
		end
	end
	return { Set = { describeMouth(mouth) }, Removed = removed, Id = mouth.Id, Notice = mouth.Problem, Links = LandscapeBuilder.GetCaveLinks() }
end

-- 영역으로 심는 종류 → 나무의 종류
local AREA_KINDS = { TreeArea = "Tree", ConiferArea = "Conifer" }

-- 다각형으로 그린 영역에 나무를 심음. 바다, 얼음, 건물과 구조물, 시작 지점은 비워 둠
local function plantArea(kind: string, x: number, z: number, corners: any): any
	local problem = FieldService.GetProblem(corners) -- 밭과 같은 크기 제한
	if problem then
		return { Error = problem }
	end
	local ignored: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignored, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local start = WorldBuilder.GetStart().Position
	local planted = WorldBuilder.PlantArea(AREA_KINDS[kind], x, z, corners, function(px, pz)
		if not LandscapeBuilder.IsLand(px, pz) or getBuildingAt(px, pz) or (px - start.X) ^ 2 + (pz - start.Z) ^ 2 < 12 * 12 then
			return false
		end
		-- 위에서 내려다봐서 땅보다 먼저 닿는 것이 있으면(공장, 등대, 비행기, 다리) 심지 않음
		local hit = workspace:Raycast(Vector3.new(px, LandscapeBuilder.GetHeight(px, pz) + 80, pz), Vector3.new(0, -100, 0), params)
		return hit == nil or hit.Instance == workspace.Terrain
	end)
	if #planted == 0 then
		return { Error = "이 영역에는 나무를 심을 자리가 없어요." }
	end
	local set, ids = {}, {}
	for index, tree in planted do
		set[index], ids[index] = describe(tree.Id, tree.Kind, CFrame.new(tree.Home.Position)), tree.Id
	end
	return { Set = set, Removed = {}, Area = ids }
end

-- 부두: 바다와 해변에 걸쳐 놓이므로 땅인지는 따지지 않고, 가파른 곳과 건물만 피함
local function getPier(id: string): (number?, CoastBuilder.PierRecord?)
	local index = if string.sub(id, 1, 1) == "D" then tonumber(string.sub(id, 2)) else nil
	local pier = index and CoastBuilder.GetPiers()[index]
	if not pier or pier.IsRemoved then
		return nil, nil
	end
	return index, pier
end

local function getPierPlace(x: number, z: number, turn: number): (CFrame, string?)
	local frame = CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(turn), 0)
	local reach = CoastBuilder.PierFootprint.Z / 2
	for step = -4, 4 do
		local spot = frame * Vector3.new(0, 0, step / 4 * reach)
		if getBuildingAt(spot.X, spot.Z) then
			return frame, "건물과 겹쳐요."
		end
	end
	return frame, CoastBuilder.GetPierProblem(frame)
end

-- 요청 처리 -------------------------------------------------------------------
local function describeGranite(lump: GraniteService.Lump): Item
	return { Id = lump.Id, Kind = "Granite", X = lump.X, Z = lump.Z, Turn = lump.Turn }
end

-- 야외시설 -------------------------------------------------------------------
local function describeFacility(facility: FacilityService.Facility): Item
	return { Id = facility.Id, Kind = facility.Kind, X = facility.X, Z = facility.Z, Turn = facility.Turn, Length = facility.Length }
end

-- 점들(x, z 에서 잰 자리)을 잇는 선을 따라 담장을 놓음
local MAX_LINE = 2400 -- 한 번에 그릴 수 있는 길이 (스터드)
local function addFenceLine(kind: string, x: number, z: number, corners: any): any
	local count = #corners
	if count < 4 or count % 2 ~= 0 or count > (AreaShape.MaxPoints + 1) * 2 then
		return { Error = "점을 두 개 이상 찍어 주세요." }
	end
	local points: { Vector2 }, length = {}, 0
	for i = 1, count - 1, 2 do
		local dx, dz = corners[i], corners[i + 1]
		if typeof(dx) ~= "number" or typeof(dz) ~= "number" or not (math.abs(dx) < 10000 and math.abs(dz) < 10000) then
			return { Error = "선의 모양이 올바르지 않아요." }
		end
		table.insert(points, Vector2.new(x + dx, z + dz))
		if #points > 1 then
			length += (points[#points] - points[#points - 1]).Magnitude
		end
	end
	if length > MAX_LINE then
		return { Error = string.format("선이 너무 길어요. %d 스터드까지 한 번에 놓을 수 있어요.", MAX_LINE) }
	end
	local added, skipped = FacilityService.AddLine(kind, points, function(px, pz)
		return FacilityService.CanPlace(px, pz) and not getBuildingAt(px, pz)
	end)
	if #added == 0 then
		return { Error = "바다나 얼음, 건물 위에는 놓을 수 없어요." }
	end
	local set, ids = {}, {}
	for index, facility in added do
		set[index], ids[index] = describeFacility(facility), facility.Id
	end
	return { Set = set, Removed = {}, Area = ids, Skipped = skipped }
end

local function removeFacility(facility: FacilityService.Facility)
	local frame = FacilityService.GetTableFrame(facility) -- 테이블일 때만 씀
	handlers.Containers[facility.Model] = nil
	FacilityService.Remove(facility)
	if facility.Kind == "PicnicTable" then
		WorldBuilder.DropFromTable(frame) -- 위에 놓여 있던 물건을 바닥으로
	end
end

-- 새로 놓거나(old 가 nil) 옮김. 담장은 가까운 담장의 끝에 이어 붙임 (제자리에서 돌리기만 할 때는 그대로)
local function setFacility(old: FacilityService.Facility?, kind: string, x: number, z: number, turn: number): any
	if not old or math.abs(old.X - x) > 0.05 or math.abs(old.Z - z) > 0.05 then
		x, z = FacilityService.Snap(old and old.Id, kind, x, z, turn)
	end
	if not FacilityService.CanPlace(x, z, kind) or getBuildingAt(x, z) then
		return { Error = "바다나 얼음, 건물 위에는 놓을 수 없어요." }
	end
	local facility
	if old then
		local before = FacilityService.GetTableFrame(old)
		FacilityService.Move(old, x, z, turn)
		if kind == "PicnicTable" then
			WorldBuilder.DropFromTable(before)
		end
		facility = old
	else
		facility = FacilityService.Add(kind, x, z, turn)
		if FacilityService.IsContainer(kind) then
			handlers.Containers[facility.Model] = true
			handlers.Fill(facility.Model)
		end
	end
	return { Set = { describeFacility(facility) }, Removed = {}, Id = facility.Id }
end

-- 맵을 고칠 때마다: 야외시설을 바뀐 땅에 맞추고, 물에 잠기거나 건물과 겹친 것은 없앰 (settleGranites 다음에 부름)
local function settleFacilities(result: any)
	for _, facility in FacilityService.Settle(function(x, z)
		return getBuildingAt(x, z) ~= nil
	end) do
		table.insert(result.Removed, facility.Id)
		removeFacility(facility)
	end
end

-- 맵을 고칠 때마다: 화강암 덩어리를 바뀐 땅과 동굴 바닥에 맞추고, 놓을 수 없게 된 것은 없앤 목록에 더함
local function settleGranites(result: any)
	task.wait() -- 바뀐 지형을 레이캐스트로 확인할 수 있을 때까지
	task.wait()
	local removed, moved = GraniteService.Settle(function(x, z)
		return getBuildingAt(x, z) ~= nil
	end)
	for _, id in removed do
		table.insert(result.Removed, id)
	end
	for _, lump in moved do -- 땅이 가팔라져서 절벽 아래로 옮겨진 것
		result.Set = result.Set or {}
		table.insert(result.Set, describeGranite(lump))
	end
end

local function add(kind: string, x: number, z: number, turn: number, corners: any): any
	if kind == "House" or kind == "WholeHouse" or kind == "Home" then
		local isHouse = kind ~= "Home"
		local problem = getBuildingProblem(nil, kind, x, z)
		if problem then
			return { Error = problem }
		end
		local index = (if isHouse then #HouseBuilder.GetAll() else #CoastBuilder.GetHomes()) + 1
		local id = (if isHouse then "H" else "C") .. index
		local y, removed = prepareGround(id, kind, x, z)
		local frame = CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(turn), 0)
		if isHouse then
			handlers.OnNewHouse(HouseBuilder.Add(frame, if kind == "WholeHouse" then HouseBuilder.PickWholeStyle() else nil))
		else
			CoastBuilder.AddHome(frame, index)
		end
		for _, home in table.clone(PropService.GetHomes()) do -- 새 건물의 창문과 가구를 놓음
			if home.Owner == id then
				PropService.MoveHome(home, home.Frame)
				if home.Model and handlers.Containers[home.Model] then
					handlers.Fill(home.Model)
				end
			end
		end
		return { Set = describeBuilding(id), Removed = removed, Id = id }
	elseif kind == "Pier" then
		local frame, problem = getPierPlace(x, z, turn)
		if problem then
			return { Error = problem }
		end
		local id = "D" .. CoastBuilder.AddPier(frame)
		return { Set = { describe(id, kind, frame) }, Removed = {}, Id = id }
	elseif kind == "Start" then
		return moveStart(x, z, turn)
	elseif FacilityService.IsLine(kind) and typeof(corners) == "table" then
		return addFenceLine(kind, x, z, corners)
	elseif FacilityService.IsKind(kind) then
		return setFacility(nil, kind, x, z, turn)
	elseif FieldService.Kinds[kind] then
		local problem = FieldService.GetProblem(corners)
		if problem then
			return { Error = problem }
		elseif not FieldService.CanPlace(kind, x, z, turn, corners) then
			return { Error = if kind == "Reed" then "바다에는 놓을 수 없어요." else "바다나 얼음 위에는 놓을 수 없어요." }
		end
		local rounded = {}
		for i = 1, #corners do
			rounded[i] = math.round(corners[i] * 10) / 10
		end
		local field = FieldService.Add(kind, x, z, turn, rounded)
		return { Set = { describeField(field) }, Removed = {}, Id = field.Id }
	elseif kind == "Granite" then
		local restX, restZ = GraniteService.FindRest(x, z) -- 절벽 중간이면 바로 아래의 땅에 놓음
		x, z = restX or x, restZ or z
		if not GraniteService.CanPlace(x, z) or getBuildingAt(x, z) then
			return { Error = "바다나 얼음, 건물 위에는 놓을 수 없어요." }
		end
		local lump = GraniteService.Add(x, z, turn)
		return { Set = { describeGranite(lump) }, Removed = {}, Id = lump.Id }
	elseif kind == "CaveMouth" then
		return setCaveMouth(nil, x, z, if turn == 0 then nil else turn)
	elseif kind == "Cave" or LandscapeBuilder.IsTerrainKind(kind) then
		local rounded = {}
		if typeof(corners) == "table" then
			for i = 1, math.min(#corners, AreaShape.MaxPoints * 2 + 1) do -- 하나 더 옮겨서, 너무 많으면 setTerrain 이 거절하게
				local value = corners[i]
				rounded[i] = if typeof(value) == "number" then math.round(value * 10) / 10 else value
			end
		end
		if kind == "Cave" then
			return setCave(nil, x, z, turn, rounded)
		end
		return setTerrain(nil, kind, x, z, turn, rounded)
	elseif AREA_KINDS[kind] then
		return plantArea(kind, x, z, corners)
	elseif kind == "Tree" or kind == "Conifer" then
		if not LandscapeBuilder.IsLand(x, z) or getBuildingAt(x, z) then
			return { Error = "여기에는 나무를 심을 수 없어요." }
		end
		local tree = WorldBuilder.AddTree(x, z, kind)
		return { Set = { describe(tree.Id, tree.Kind, CFrame.new(tree.Home.Position)) }, Removed = {}, Id = tree.Id }
	elseif kind == "Suitcase" or PROP_KINDS[kind] then
		local frame, owner = getPropPlace(x, z, turn)
		if not frame then
			return { Error = "바다나 얼음 위에는 놓을 수 없어요." }
		end
		if kind == "Suitcase" then
			suitcaseCount += 1
			local id = "S" .. suitcaseCount
			local model = ContainerBuilder.Create("Suitcase", frame, workspace:WaitForChild("FrostWorld"), handlers.OnOpen)
			suitcases[id], handlers.Containers[model] = model, true
			handlers.Fill(model)
			return { Set = { describe(id, kind, frame) }, Removed = {}, Id = id }
		end
		local home = PropService.AddHome(kind, frame)
		home.Owner = owner
		PropService.MoveHome(home, frame)
		if home.Model and handlers.Containers[home.Model] then
			handlers.Fill(home.Model)
		end
		return { Set = { describe(home.Key, kind, frame) }, Removed = {}, Id = home.Key }
	end
	return { Error = "알 수 없는 종류예요." }
end

local function move(id: string, x: number, z: number, turn: number): any
	local building = getBuilding(id)
	if building then
		local old = building.Frame
		local y, removed = old.Y, {}
		if math.abs(old.X - x) > 0.05 or math.abs(old.Z - z) > 0.05 then -- 방향만 돌릴 때는 땅을 건드리지 않음
			local problem = getBuildingProblem(id, building.Kind, x, z)
			if problem then
				return { Error = problem }
			end
			y, removed = prepareGround(id, building.Kind, x, z)
		end
		local frame = CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(turn), 0)
		if building.Kind ~= "Home" then
			HouseBuilder.Move(building.Index, frame)
		else
			CoastBuilder.MoveHome(building.Index, frame)
		end
		for _, home in table.clone(PropService.GetHomes()) do -- 창문과 가구도 함께
			if home.Owner == id then
				PropService.MoveHome(home, frame * old:ToObjectSpace(home.Frame))
			end
		end
		return { Set = describeBuilding(id), Removed = removed, Id = id }
	end

	local field = FieldService.GetAll()[id]
	if id == "Start" then
		return moveStart(x, z, turn)
	elseif field then
		if not FieldService.CanPlace(field.Kind, x, z, turn, field.Corners) then
			return { Error = "여기에는 놓을 수 없어요." }
		end
		FieldService.Move(field, x, z, turn)
		return { Set = { describeField(field) }, Removed = {}, Id = id }
	end
	local terrain = LandscapeBuilder.GetTerrainArea(id)
	if terrain then
		return setTerrain(id, terrain.Kind, x, z, turn, terrain.Values)
	end
	local cave, mouth = LandscapeBuilder.GetCave(id), LandscapeBuilder.GetCaveMouth(id)
	if cave then
		return setCave(id, x, z, turn, cave.Values)
	elseif mouth then
		local isMoved = math.abs(mouth.X - x) > 0.05 or math.abs(mouth.Z - z) > 0.05
		return setCaveMouth(id, x, z, if isMoved then nil else turn) -- 자리를 옮기면 방향을 새로 정함
	end

	local pierIndex = getPier(id)
	if pierIndex then
		local frame, problem = getPierPlace(x, z, turn)
		if problem then
			return { Error = problem }
		end
		CoastBuilder.MovePier(pierIndex, frame)
		return { Set = { describe(id, "Pier", frame) }, Removed = {}, Id = id }
	end

	local tree = WorldBuilder.GetTree(id)
	if tree then
		if not LandscapeBuilder.IsLand(x, z) or getBuildingAt(x, z) then
			return { Error = "여기에는 나무를 심을 수 없어요." }
		end
		WorldBuilder.MoveTree(tree, x, z)
		return { Set = { describe(id, tree.Kind, CFrame.new(tree.Home.Position)) }, Removed = {}, Id = id }
	end

	local lump = GraniteService.Get(id)
	if lump then
		local restX, restZ = GraniteService.FindRest(x, z) -- 절벽 중간이면 바로 아래의 땅에 놓음
		x, z = restX or x, restZ or z
		if not GraniteService.CanPlace(x, z) or getBuildingAt(x, z) then
			return { Error = "바다나 얼음, 건물 위에는 놓을 수 없어요." }
		end
		GraniteService.Move(lump, x, z, turn)
		return { Set = { describeGranite(lump) }, Removed = {}, Id = id }
	end

	local facility = FacilityService.Get(id)
	if facility then
		return setFacility(facility, facility.Kind, x, z, turn)
	end

	local suitcase, home = suitcases[id], findHome(id)
	if not suitcase and not home then
		return { Error = "이미 없어진 것이에요." }
	end
	local frame, owner = getPropPlace(x, z, turn)
	if not frame then
		return { Error = "바다나 얼음 위에는 놓을 수 없어요." }
	end
	if suitcase then
		ContainerBuilder.Move(suitcase, frame)
		return { Set = { describe(id, "Suitcase", frame) }, Removed = {}, Id = id }
	end
	local prop = home :: PropService.Home
	prop.Owner = owner
	PropService.MoveHome(prop, frame)
	return { Set = { describe(id, prop.Id, frame) }, Removed = {}, Id = id }
end

local function remove(id: string): any
	local building, removed = getBuilding(id), { id }
	local tree, home, field = WorldBuilder.GetTree(id), findHome(id), FieldService.GetAll()[id]
	local pierIndex, terrain = getPier(id), LandscapeBuilder.GetTerrainArea(id)
	if id == "Start" then
		return { Error = "시작 지점은 지울 수 없어요. 옮기기만 할 수 있어요." }
	elseif field then
		FieldService.Remove(field)
	elseif terrain then
		if hasBuildingOn(terrain) then
			return { Error = "위나 바로 옆에 있는 건물을 먼저 옮겨 주세요." }
		elseif LandscapeBuilder.HasMouthOn(terrain) then
			return { Error = "여기에 동굴 입구가 있어요. 입구를 먼저 지워 주세요." }
		end
		LandscapeBuilder.RemoveTerrain(id)
		local gone = settleItems({ terrain })
		table.move(gone, 1, #gone, 2, removed)
	elseif LandscapeBuilder.GetCave(id) or LandscapeBuilder.GetCaveMouth(id) then
		digSafely(function()
			LandscapeBuilder.RemoveCave(id)
		end)
	elseif pierIndex then
		CoastBuilder.RemovePier(pierIndex)
	elseif building then
		for _, prop in table.clone(PropService.GetHomes()) do
			if prop.Owner == id then
				table.insert(removed, prop.Key)
				PropService.RemoveHome(prop)
			end
		end
		if building.Kind ~= "Home" then
			HouseBuilder.Remove(building.Index)
		else
			CoastBuilder.RemoveHome(building.Index)
		end
		if LandscapeBuilder.HasPad(id) then
			local config = GameConfig.MapEditor
			LandscapeBuilder.RemovePad(id)
			WorldBuilder.SettleTrees(building.Frame.X, building.Frame.Z, 0, config.PadRadius[building.Kind] + config.PadEdge)
		end
	elseif tree then
		WorldBuilder.RemoveTree(tree)
	elseif home then
		PropService.RemoveHome(home)
	elseif GraniteService.Get(id) then
		GraniteService.Remove(GraniteService.Get(id) :: any)
	elseif FacilityService.Get(id) then
		removeFacility(FacilityService.Get(id) :: any)
	elseif suitcases[id] then
		handlers.Containers[suitcases[id]] = nil
		suitcases[id]:Destroy()
		suitcases[id] = nil
	end
	return { Set = {}, Removed = removed, Links = LandscapeBuilder.GetCaveLinks() }
end

-- 여러 개를 한꺼번에 지움. 나무를 먼저 지워서, 건물을 지울 때 곧 없어질 나무를 옮기지 않게 함. 그다음은 동굴 입구(입구가 있으면 절벽을 지울 수 없음). 시작 지점은 남김
local function removeAll(ids: { any }): any
	local trees, entrances, others, removed = {}, {}, {}, {}
	local problem: string? = nil
	for _, id in ids do
		if typeof(id) == "string" and id ~= "Start" then
			local prefix = string.sub(id, 1, 1)
			table.insert(if prefix == "T" then trees elseif prefix == "E" then entrances else others, id)
		end
	end
	for _, list in { trees, entrances, others } do
		for _, id in list do
			local ok, result = pcall(remove, id) -- 하나가 잘못되어도 나머지는 지움. 건물과 함께 이미 없어진 가구는 그냥 넘어감
			if ok and result.Error then -- 위에 건물이 있는 절벽 등
				problem = result.Error
			elseif ok then
				table.move(result.Removed, 1, #result.Removed, #removed + 1, removed)
			else
				warn(string.format("[MapEditService] %s 를 지우지 못함: %s", id, tostring(result)))
			end
		end
	end
	if #removed == 0 and problem then
		return { Error = problem }
	end
	return { Set = {}, Removed = removed, Links = LandscapeBuilder.GetCaveLinks() }
end

-- 지도에 이름만 표시하는, 옮길 수 없는 곳
local function getLandmarks(): { any }
	local list = {}
	local function mark(name: string, position: Vector3)
		table.insert(list, { Name = name, X = position.X, Z = position.Z })
	end
	mark("✈️ 비행기", Vector3.zero)
	mark("📡 송신탑", LandscapeBuilder.TowerFrame.Position)
	mark("♨️ 온천", Vector3.new(GameConfig.Springs.X, 0, GameConfig.Springs.Z))
	local names = { Fish = "🐟 생선 공장", Cannery = "🥫 통조림 공장", Lighthouse = "🗼 등대", Homes = "🏚️ 등대지기 집" }
	for _, site in LandscapeBuilder.CoastSites do
		mark(names[site.Kind] or site.Kind, site.Frame.Position)
	end
	for _, step in LandscapeBuilder.RiverSteps do
		mark(if step.Kind == "Dam" then "⚡ 수력 발전소" else "🧊 얼어붙은 폭포", step.Frame.Position)
	end
	for _, bridge in LandscapeBuilder.GetBridges() do
		mark("🌉 다리", (bridge.From + bridge.To) / 2)
	end
	return list
end

-- 옮길 수 없는 시설(비행기, 다리, 공장, 등대, 송신탑, 댐, 폭포, 온천)의 실제 모양. 파트를 하나씩 위에서 내려다본 네모나 타원으로 바꿈
--   한 개에 24바이트: 가운데 x, z, 가로, 세로, 화면에서 도는 각도(도) (f32 다섯 개), 색 r, g, b, 둥근지(1/0). 낮은 것부터라서 순서대로 그리면 위의 것이 덮음
local MAX_SHAPES = 5000
local function getStructures(): buffer
	type Shape = { X: number, Z: number, Width: number, Depth: number, Turn: number, Color: Color3, IsRound: boolean, Top: number }
	local shapes: { Shape } = {}
	local function add(part: BasePart)
		if part.Transparency > 0.9 then
			return
		end
		local frame, size = part.CFrame, part.Size
		if part.Name == "SpringWater" then
			size *= Vector3.new(1, 0.8, 0.8) -- 온천의 물은 웅덩이보다 넓은 원판이고 가장자리는 땅에 묻혀 있음
		end
		local flat = Vector3.new(1, 0, 1)
		local sides = { frame.RightVector * size.X * flat, frame.UpVector * size.Y * flat, frame.LookVector * size.Z * flat }
		local mesh = part:FindFirstChildOfClass("SpecialMesh")
		local isRound = mesh ~= nil and mesh.MeshType == Enum.MeshType.Sphere
		local isCylinder = part:IsA("Part") and part.Shape == Enum.PartType.Cylinder -- 길이 방향이 X
		-- 가장 길게 보이는 변을 가로로 삼고, 나머지 변이 가로와 세로로 얼마나 더 뻗는지 더함
		local along = sides[1]
		if not isCylinder then
			for _, side in sides do
				if side.Magnitude > along.Magnitude then
					along = side
				end
			end
		end
		local direction = if along.Magnitude > 0.01 then along.Unit else Vector3.xAxis
		local across = Vector3.new(-direction.Z, 0, direction.X)
		local width, depth = 0, 0
		if isCylinder then
			isRound = math.abs(frame.RightVector.Y) > 0.9 -- 세워 놓은 원통
			width, depth = sides[1].Magnitude + size.Y * math.abs(frame.RightVector.Y), size.Y
		else
			for _, side in sides do
				width += math.abs(side:Dot(direction))
				depth += math.abs(side:Dot(across))
			end
		end
		local long = math.max(width, depth)
		if long < 2.5 or (width * depth < 3 and long < 6) then
			return -- 지도에서 보이지 않을 만큼 작은 장식
		end
		table.insert(shapes, {
			X = frame.X, Z = frame.Z, Width = width, Depth = depth, Turn = math.deg(math.atan2(direction.Z, direction.X)),
			Color = part.Color, IsRound = isRound,
			Top = frame.Y + (math.abs(frame.RightVector.Y) * size.X + math.abs(frame.UpVector.Y) * size.Y + math.abs(frame.LookVector.Y) * size.Z) / 2,
		})
	end
	local function addAll(parent: Instance)
		for _, child in parent:GetChildren() do
			if child:IsA("BasePart") then
				add(child)
			end
			if child.Name ~= "Home" and child.Name ~= "Pier" then -- 컨테이너와 부두는 옮길 수 있는 물건으로 따로 그림
				addAll(child)
			end
		end
	end
	for _, part in WorldBuilder.GetPlaneParts() do
		if part.Parent then
			add(part)
		end
	end
	local world = workspace:WaitForChild("FrostWorld")
	for _, name in { "Rivers", "Coast", "Springs" } do
		local folder = world:FindFirstChild(name)
		if folder then
			addAll(folder)
		end
	end
	if #shapes > MAX_SHAPES then -- 너무 많으면 큰 것만
		table.sort(shapes, function(a, b)
			return a.Width * a.Depth > b.Width * b.Depth
		end)
		shapes = table.move(shapes, 1, MAX_SHAPES, 1, {})
	end
	table.sort(shapes, function(a, b)
		return a.Top < b.Top
	end)
	local data = buffer.create(#shapes * 24)
	for index, shape in shapes do
		local at = (index - 1) * 24
		for i, value in { shape.X, shape.Z, shape.Width, shape.Depth, shape.Turn } do
			buffer.writef32(data, at + (i - 1) * 4, value)
		end
		for i, value in { shape.Color.R, shape.Color.G, shape.Color.B } do
			buffer.writeu8(data, at + 19 + i, math.round(math.clamp(value, 0, 1) * 255))
		end
		buffer.writeu8(data, at + 23, if shape.IsRound then 1 else 0)
	end
	return data
end

local function close(player: Player)
	player:SetAttribute("Editing", nil)
	local root = anchored[player]
	anchored[player] = nil
	if root and root.Parent and not player:GetAttribute("Downed") then
		root.Anchored = false
	end
end

local function open(player: Player, needsMap: any): any
	StaminaService.Stop(player)
	PropService.Drop(player)
	player:SetAttribute("Editing", true)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and not root.Anchored then
		root.Anchored = true -- 지도를 보는 동안 걸어가지 않게
		anchored[player] = root
	end
	local items: { Item } = {}
	eachBuilding(function(id, building)
		table.insert(items, describe(id, building.Kind, building.Frame))
	end)
	for index, pier in CoastBuilder.GetPiers() do
		if not pier.IsRemoved then
			table.insert(items, describe("D" .. index, "Pier", pier.Frame))
		end
	end
	for _, home in PropService.GetHomes() do
		if home.Owner and home.Id ~= "Window" then
			table.insert(items, describe(home.Key, home.Id, home.Frame))
		end
	end
	for id, model in suitcases do
		table.insert(items, describe(id, "Suitcase", model:GetPivot()))
	end
	for _, lump in GraniteService.GetPlaced() do
		table.insert(items, describeGranite(lump))
	end
	for _, facility in FacilityService.GetAll() do
		table.insert(items, describeFacility(facility))
	end
	for _, field in FieldService.GetAll() do
		table.insert(items, describeField(field))
	end
	for _, area in LandscapeBuilder.GetTerrainAreas() do -- 아래에 깔린 것부터
		table.insert(items, describeTerrain(area))
	end
	for _, cave in LandscapeBuilder.GetCaves() do
		table.insert(items, describeCave(cave))
	end
	for _, mouth in LandscapeBuilder.GetCaveMouths() do
		table.insert(items, describeMouth(mouth))
	end
	table.insert(items, describe("Start", "Start", WorldBuilder.GetStart()))
	for _, tree in WorldBuilder.GetTrees() do
		table.insert(items, { Id = tree.Id, Kind = tree.Kind, X = tree.Home.X, Z = tree.Home.Z, Turn = 0 })
	end
	return {
		Stage = GameConfig.Stage,
		Center = Vector2.new(GameConfig.World.Center.X, GameConfig.World.Center.Z),
		Size = GameConfig.World.Size,
		Cells = GameConfig.MapEditor.MapCells,
		Map = if needsMap then LandscapeBuilder.GetMap(GameConfig.MapEditor.MapCells) else nil,
		Footprints = { House = HouseBuilder.Footprint, WholeHouse = HouseBuilder.Footprint, Home = CoastBuilder.HomeFootprint, Pier = CoastBuilder.PierFootprint },
		Items = items,
		Links = LandscapeBuilder.GetCaveLinks(),
		Landmarks = getLandmarks(),
		Structures = if needsMap then getStructures() else nil,
	}
end

-- 전체 배치를 출력 창에 남김 (형식은 MapLayout 맨 위 주석)
local function save(): any
	local function round(value: number): number
		return math.round(value * 100) / 100
	end
	local layout = { Houses = {}, Homes = {}, Props = {}, Piers = {}, Suitcases = {}, Granites = {}, Facilities = {}, Fields = {}, Terrains = {}, CaveMouths = {}, Caves = {}, Start = {}, Forests = {}, Trees = "" }
	local newIds: { [string]: string } = { Free = "Free" } -- 없앤 건물을 빼고 번호를 다시 매김
	for prefix, records in { H = HouseBuilder.GetAll() :: { any }, C = CoastBuilder.GetHomes() :: { any } } do
		local list = if prefix == "H" then layout.Houses else layout.Homes
		for index, record in records do
			if not record.IsRemoved then
				local frame, id = record.Frame, prefix .. index
				table.insert(list, { round(frame.X), round(frame.Y), round(frame.Z), getTurn(frame), record.Style, if LandscapeBuilder.HasPad(id) then 1 else 0, record.Plan }) -- Plan 은 집에만 있음
				newIds[id] = prefix .. #list
			end
		end
	end
	for _, home in PropService.GetHomes() do
		if home.Owner and home.Id ~= "Window" then
			local frame = home.Frame
			table.insert(layout.Props, { home.Id, round(frame.X), round(frame.Y), round(frame.Z), getTurn(frame), newIds[home.Owner] or "Free", home.Bonus or "" })
		end
	end
	for _, pier in CoastBuilder.GetPiers() do
		if not pier.IsRemoved then
			table.insert(layout.Piers, { round(pier.Frame.X), round(pier.Frame.Z), getTurn(pier.Frame) })
		end
	end
	for _, model in suitcases do
		local frame = model:GetPivot()
		table.insert(layout.Suitcases, { round(frame.X), round(frame.Z), getTurn(frame) })
	end
	for _, lump in GraniteService.GetPlaced() do
		table.insert(layout.Granites, { round(lump.X), round(lump.Z), round(lump.Turn) })
	end
	for _, facility in FacilityService.GetAll() do
		table.insert(layout.Facilities, { facility.Kind, round(facility.X), round(facility.Z), math.round(facility.Turn * 10) / 10, facility.Length and round(facility.Length) })
	end
	local start = WorldBuilder.GetStart()
	layout.Start = { round(start.X), round(start.Z), getTurn(start) }
	for _, field in FieldService.GetAll() do
		table.insert(layout.Fields, { field.Kind, round(field.X), round(field.Z), field.Turn, field.Corners })
	end
	for _, area in LandscapeBuilder.GetTerrainAreas() do
		table.insert(layout.Terrains, { area.Kind, round(area.X), round(area.Z), area.Turn, area.Values, area.Level }) -- Level 은 물에만 있음
	end
	for _, mouth in LandscapeBuilder.GetCaveMouths() do
		table.insert(layout.CaveMouths, { round(mouth.X), round(mouth.Y), round(mouth.Z), mouth.Turn })
	end
	for _, cave in LandscapeBuilder.GetCaves() do
		table.insert(layout.Caves, { round(cave.X), round(cave.Z), cave.Turn, cave.Values })
	end
	local trees, forests = WorldBuilder.GetTrees()
	local forestIndex = {}
	for index, forest in forests do
		forestIndex[forest] = index
		layout.Forests[index] = { math.round(forest.Distance), if forest.IsValley then 1 else 0 }
	end
	local parts = table.create(#trees)
	for index, tree in trees do
		parts[index] = string.format("%.1f,%.1f,%d%s", tree.Home.X, tree.Home.Z, tree.Forest and forestIndex[tree.Forest] or 0, if tree.Kind == "Conifer" then ",C" else "")
	end
	layout.Trees = table.concat(parts, ";")

	-- 한 줄이 너무 길면 잘리므로 나눠서 출력: [MapSave] 스테이지 저장번호 순서/전체 |내용|
	local text, LENGTH = HttpService:JSONEncode(layout), 900
	local id, total = DateTime.now().UnixTimestampMillis, math.ceil(#text / LENGTH)
	for i = 1, total do
		print(string.format("[MapSave] %s %d %d/%d |%s|", GameConfig.Stage, id, i, total, string.sub(text, (i - 1) * LENGTH + 1, i * LENGTH)))
	end
	hasChanges = false
	return { Saved = true }
end

-- 고친 것이 있으면 저장
local function autoSave()
	if hasChanges then
		local ok, problem = pcall(save)
		if not ok then
			warn("[MapEditService] 저장하지 못했습니다: " .. tostring(problem))
		end
	end
end

-- 저장을 파일로 옮기는 프로그램(tools/save_map.py --watch)이 켜져 있는지 물어봄
local function getWatcherState(): (string, string?)
	local ok, answer = pcall(function()
		-- 127.0.0.1 로 적으면 Roblox 가 막으므로 localhost 로 적음
		return HttpService:GetAsync("http://localhost:" .. GameConfig.MapEditor.WatcherPort, true)
	end)
	if ok then
		return if answer == "frost-nights-save-map" then "On" else "Off"
	end
	local problem = string.lower(tostring(answer))
	if string.find(problem, "not enabled", 1, true) then
		return "Blocked"
	elseif string.find(problem, "connectfail", 1, true) or string.find(problem, "refused", 1, true) then
		return "Off" -- 대답하는 프로그램이 없음
	end
	return "Unknown", tostring(answer)
end

local function goTo(player: Player, x: number, z: number): any
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or player:GetAttribute("Downed") then
		return { Error = "지금은 이동할 수 없어요." }
	end
	local _, building = getBuildingAt(x, z)
	local position = Vector3.new(x, 0, z)
	if building then -- 건물이면 입구 앞으로
		position = building.Frame * Vector3.new(0, 0, -building.Size.Z / 2 - 8)
	end
	pcall(player.RequestStreamAroundAsync, player, position, 5) -- 그 둘레를 먼저 내려받게 (스트리밍)
	if not root.Parent then
		return { Error = "지금은 이동할 수 없어요." }
	end
	local floor = math.max(getFloor(position.X, position.Z), -4)
	root.CFrame = CFrame.new(position.X, floor + 4, position.Z)
	close(player)
	autoSave()
	return { Closed = true }
end

-- 클라이언트가 보낸 값이라 모두 확인
local function isNumber(value: any): boolean
	return typeof(value) == "number" and value == value and math.abs(value) < 10000
end

function MapEditService.Setup(newHandlers: Handlers)
	if not RunService:IsStudio() then
		return -- 실제 게임에서는 요청을 받지 않음
	end
	handlers = newHandlers
	for model in handlers.Containers do
		if model.Name == "Suitcase" then
			suitcaseCount += 1
			suitcases["S" .. suitcaseCount] = model
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		anchored[player] = nil
	end)

	game:BindToClose(autoSave) -- 에디터를 연 채로 Play 를 멈췄을 때

	local isBusy = false -- 한 번에 하나씩
	MapEdit.OnServerInvoke = function(player: Player, action: any, a: any, b: any, c: any, d: any, e: any): any
		if action == "Open" then
			return open(player, a)
		elseif action == "Close" then
			close(player)
			autoSave()
			return {}
		elseif action == "Watcher" then -- 다른 요청을 처리하는 중에도 대답함
			local state, problem = getWatcherState()
			return { State = state, Problem = problem }
		elseif not player:GetAttribute("Editing") or isBusy then
			return { Error = "잠시 뒤에 다시 해 주세요." }
		end
		isBusy = true
		local ok, result = pcall(function(): any
			if action == "Add" and typeof(a) == "string" and isNumber(b) and isNumber(c) and isNumber(d) then
				return add(a, b, c, d, e)
			elseif action == "Move" and typeof(a) == "string" and isNumber(b) and isNumber(c) and isNumber(d) then
				return move(a, b, c, d)
			elseif action == "Remove" and typeof(a) == "string" then
				return remove(a)
			elseif action == "RemoveAll" and typeof(a) == "table" then
				return removeAll(a)
			elseif action == "Goto" and isNumber(a) and isNumber(b) then
				return goTo(player, a, b)
			elseif action == "Save" then
				return save()
			end
			return { Error = "알 수 없는 요청이에요." }
		end)
		if ok and result.Set and not result.Error then
			local isSettled, problem = pcall(settleGranites, result)
			if not isSettled then
				warn("[MapEditService] 화강암 덩어리를 맞추지 못함: " .. tostring(problem))
			end
			isSettled, problem = pcall(settleFacilities, result)
			if not isSettled then
				warn("[MapEditService] 야외시설을 맞추지 못함: " .. tostring(problem))
			end
		end
		isBusy = false
		if not ok then
			warn("[MapEditService] " .. tostring(result))
			return { Error = "문제가 생겼어요. 출력 창을 확인해 주세요." }
		end
		if result.Set and not result.Error then -- 놓기, 옮기기, 지우기에 성공
			hasChanges = true
		end
		return result
	end
end

return MapEditService
