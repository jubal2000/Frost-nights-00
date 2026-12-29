-- ServerScriptService -> GraniteService (ModuleScript)
-- 로컬 파일: src/server/GraniteService.luau
--
-- 화강암 덩어리: 곡괭이(GearCatalog 의 MinesRock)를 들고 앞에서 클릭하면 화강암이 하나씩 떨어지고, 4~5개를 캐면 사라짐
--   두 가지가 있음
--     맵 에디터로 놓은 것: 저장한 자리(MapLayout.Granites)에 늘 있음. Id 는 "R번호"
--     저절로 놓이는 것: 바위 땅·벼랑 아래와 동굴 안에 새 판마다 무작위로 놓임. 에디터에는 나오지 않음
--   절벽 중간처럼 가파른 곳에 놓이면 바로 아래의 땅으로 옮겨짐 (FindRest). 맵 에디터로 놓거나, 지형을 바꿔서 가파르게 된 것도 같음
--   다 캔 것은 새 판이 시작되면 다시 생김. 설정은 GameConfig.Granite

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ServerScriptService:WaitForChild("GameConfig"))
local ItemModels = require(ServerScriptService:WaitForChild("ItemModels"))
local LandscapeBuilder = require(ServerScriptService:WaitForChild("LandscapeBuilder"))
local MapLayout = require(ServerScriptService:WaitForChild("MapLayout"))
local ShapeKit = require(ServerScriptService:WaitForChild("ShapeKit"))

local GraniteService = {}

local Config = GameConfig.Granite
local COLOR = Color3.fromRGB(150, 141, 140)
local SIZE = Vector3.new(5, 4, 4.6) -- 부딪히는 크기
local SUNK = 0.9 -- 땅에 묻힌 깊이

-- IsRolled: 절벽에서 굴러 내려온 것 (바위 땅이 아니어도 됨)
-- Left: 남은 화강암, Total: 처음의 개수, Hits: 다음 하나가 떨어질 때까지 친 횟수, Model: 다 캤으면 nil
export type Lump = { Id: string, X: number, Y: number, Z: number, Turn: number, IsAuto: boolean, IsRolled: boolean?, Left: number, Total: number, Hits: number, Model: Model? }
local lumps: { Lump } = {}
local count = 0 -- 에디터로 놓은 것의 마지막 번호
local folder: Folder? = nil

-- 놓일 바닥의 높이. 동굴이 있으면 동굴 바닥
local function getFloor(x: number, z: number): number
	return LandscapeBuilder.GetCaveFloor(x, z) or LandscapeBuilder.GetGround(x, z)
end

-- (x, z)에서 내려다본 가장 가파른 쪽으로 한 걸음 옮긴 자리. 둘레가 MaxSlope 보다 완만하면 nil
--   좁은 턱에 걸리지 않게 가까운 곳과 조금 먼 곳을 함께 봄
local STEEP = math.tan(math.rad(Config.MaxSlope))
local function stepDown(x: number, z: number): (number?, number?)
	local own = LandscapeBuilder.GetGround(x, z)
	local steepest, nextX, nextZ = STEEP, nil, nil
	for _, away in { 4, 8 } do
		for i = 0, 7 do
			local px, pz = x + math.cos(i * math.pi / 4) * away, z + math.sin(i * math.pi / 4) * away
			local slope = (own - LandscapeBuilder.GetGround(px, pz)) / away
			if slope > steepest then
				steepest, nextX, nextZ = slope, px, pz
			end
		end
	end
	return nextX, nextZ
end

-- 덩어리가 멈춰 설 자리. 가파르지 않으면 그대로이고, 절벽 중간이면 바로 아래의 땅
--   굴러 내려간 곳이 물이나 얼음처럼 놓을 수 없는 곳이면 nil
function GraniteService.FindRest(x: number, z: number): (number?, number?)
	if LandscapeBuilder.GetCaveFloor(x, z) then
		return x, z
	end
	local atX, atZ = x, z
	for _ = 1, 100 do
		local nextX, nextZ = stepDown(atX, atZ)
		if not nextX then
			break
		end
		atX, atZ = nextX, nextZ :: number
	end
	if atX == x and atZ == z then
		return x, z
	end
	for _ = 1, 4 do -- 절벽에 파묻히지 않게 벽에서 조금 떨어뜨림
		local own, push = LandscapeBuilder.GetGround(atX, atZ), Vector3.zero
		for i = 0, 7 do
			local side = Vector3.new(math.cos(i * math.pi / 4), 0, math.sin(i * math.pi / 4))
			if (LandscapeBuilder.GetGround(atX + side.X * 4, atZ + side.Z * 4) - own) / 4 > STEEP then
				push -= side
			end
		end
		if push.Magnitude < 0.1 then
			break
		end
		local moved = push.Unit * 1.5
		if stepDown(atX + moved.X, atZ + moved.Z) or not GraniteService.CanPlace(atX + moved.X, atZ + moved.Z) then
			break -- 더 물러나면 다시 가파르거나 물
		end
		atX, atZ = atX + moved.X, atZ + moved.Z
	end
	if stepDown(atX, atZ) or not GraniteService.CanPlace(atX, atZ) then
		return nil, nil
	end
	return atX, atZ
end

local function getFolder(): Folder
	if not folder then
		local new = Instance.new("Folder")
		new.Name = "Granites"
		new.Parent = workspace:WaitForChild("FrostWorld")
		folder = new
	end
	return folder :: Folder
end

local function getFrame(lump: Lump): CFrame
	return CFrame.new(lump.X, lump.Y - SUNK, lump.Z) * CFrame.Angles(0, math.rad(lump.Turn), 0)
end

-- 새 덩어리로 채움 (4~5개)
local function rebuild(lump: Lump)
	if lump.Model then
		lump.Model:Destroy()
	end
	lump.Total = math.random(Config.Amount[1], Config.Amount[2])
	lump.Left, lump.Hits = lump.Total, 0
	local frame = getFrame(lump)
	local model = Instance.new("Model")
	model.Name = "Granite"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- 스트리밍: 통째로 나타남
	local body = Instance.new("Part") -- 부딪히는 용도로만 쓰고, 보이는 것은 아래의 바윗덩이
	body.Name = "Body"
	body.Anchored = true
	body.Transparency = 1
	body.Size = SIZE
	body.CFrame = frame * CFrame.new(0, SIZE.Y / 2, 0)
	body.Parent = model
	local isInCave = LandscapeBuilder.GetCaveFloor(lump.X, lump.Z) ~= nil
	local hasModel = ItemModels.Build("GraniteLump" .. math.random(1, 2), frame, model, if isInCave then "Snow" else nil) -- Blender 로 만든 모양 2가지. 동굴에서는 눈을 뺌
	for _, rock in if hasModel then {} else { { 0, 1.9, 0, 5.2, 4.6, 4.4 }, { -1.5, 1.2, 0.9, 3.4, 3, 3.2 }, { 1.6, 1.1, -0.8, 3.2, 2.8, 3.4 }, { 0.9, 0.8, 1.6, 2.6, 2, 2.2 } } do
		local turn = CFrame.Angles((math.random() - 0.5) * 0.4, math.random() * 0.8, (math.random() - 0.5) * 0.4)
		ShapeKit.Blob(Vector3.new(rock[4], rock[5], rock[6]), frame * CFrame.new(rock[1], rock[2], rock[3]) * turn, ShapeKit.Vary(COLOR, 0.08), Enum.Material.Granite, model)
	end
	if not hasModel and not isInCave then
		ShapeKit.Blob(Vector3.new(3, 0.6, 2.6), frame * CFrame.new(0, 4.05, 0), Color3.fromRGB(236, 243, 250), Enum.Material.Snow, model)
	end
	model.WorldPivot = frame -- 캘수록 땅에 붙은 채로 작아지게
	model.Parent = getFolder()
	lump.Model = model
end

local function create(id: string, x: number, z: number, turn: number, isAuto: boolean, floor: number?): Lump
	local lump: Lump = { Id = id, X = x, Y = floor or getFloor(x, z), Z = z, Turn = turn, IsAuto = isAuto, Left = 0, Total = 0, Hits = 0, Model = nil }
	table.insert(lumps, lump)
	return lump
end

local function destroy(lump: Lump)
	if lump.Model then
		lump.Model:Destroy()
		lump.Model = nil
	end
	local index = table.find(lumps, lump)
	if index then
		table.remove(lumps, index)
	end
end

-- 바뀐 땅의 높이에 맞춤. 가파른 곳이 되었으면 아래로 옮김 (옮길 곳이 없으면 그대로 둠). 돌려주는 값: 옮겼는지
local function align(lump: Lump): boolean
	local x, z = GraniteService.FindRest(lump.X, lump.Z)
	local isMoved = x ~= nil and (x ~= lump.X or z ~= lump.Z)
	if isMoved then
		lump.X, lump.Z, lump.IsRolled = x :: number, z :: number, true
	end
	local y = getFloor(lump.X, lump.Z)
	if isMoved or math.abs(y - lump.Y) > 0.05 then
		lump.Y = y
		if lump.Model then
			lump.Model:PivotTo(getFrame(lump))
		end
	end
	return isMoved
end

-- 바위 땅과 동굴에 저절로 놓음. 지형이 다 만들어진 뒤 여러 프레임에 나눠서
local fill = 0 -- 새로 놓기 시작하면 바뀜. 앞서 놓던 것은 멈춤
local function scatter()
	fill += 1
	local own = fill
	task.spawn(function()
		while not LandscapeBuilder.GetRockSpots() do
			task.wait(1)
			if own ~= fill then
				return
			end
		end
		for _, lump in lumps do -- 땅을 만들기 전에 놓은 것(에디터로 놓은 것)을 실제 땅에 맞춤
			align(lump)
		end
		local spots = LandscapeBuilder.GetRockSpots() :: any
		local params = OverlapParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { workspace.Terrain }
		local function tryPlace(x: number, z: number, y: number, isRolled: boolean?): boolean
			for _, other in lumps do
				if (other.X - x) ^ 2 + (other.Z - z) ^ 2 < Config.Spacing ^ 2 and math.abs(other.Y - y) < 20 then
					return false
				end
			end
			if #workspace:GetPartBoundsInBox(CFrame.new(x, y + 3, z), Vector3.new(9, 5, 9), params) > 0 then
				return false -- 나무, 건물, 돌과 겹침
			end
			local lump = create("Auto", x, z, math.random(0, 359), true, y)
			lump.IsRolled = isRolled
			rebuild(lump)
			return true
		end

		local onLand, inCaves = 0, 0
		for _ = 1, Config.Count do
			local list = if math.random() < Config.Foot then spots.Foot else spots.Rock
			list = if #list > 0 then list elseif #spots.Rock > 0 then spots.Rock else spots.Foot
			if #list == 0 then
				break
			end
			for _ = 1, 20 do
				local spot = list[math.random(#list)]
				local x, z = spot.X + (math.random() - 0.5) * 8, spot.Y + (math.random() - 0.5) * 8
				if not LandscapeBuilder.IsStoneGround(x, z) or LandscapeBuilder.GetCaveFloor(x, z) then
					continue
				end
				local restX, restZ = GraniteService.FindRest(x, z) -- 절벽 중간이면 그 아래
				if restX and restZ and restX * restX + restZ * restZ >= GameConfig.Resources.MinDistance ^ 2
					and tryPlace(restX, restZ, LandscapeBuilder.GetGround(restX, restZ), restX ~= x or restZ ~= z) then
					onLand += 1
					break
				end
			end
			task.wait() -- 게임이 멈추지 않게 나눠서
			if own ~= fill then
				return
			end
		end
		local caves = 0
		for _, cave in LandscapeBuilder.GetCaves() do
			caves += if cave.Floor then 1 else 0
		end
		for index = 1, caves * Config.PerCave do
			for _ = 1, 10 do
				local spot = LandscapeBuilder.GetCaveSpot(index) -- index 를 늘리면 동굴마다 고르게 나뉨
				if spot and tryPlace(spot.X, spot.Z, spot.Y) then
					inCaves += 1
					break
				end
			end
		end
		print(string.format("[GraniteService] 화강암 덩어리: 바위 땅 %d개, 동굴 %d개", onLand, inCaves))
	end)
end

-- 새 판: 에디터로 놓은 것을 모두 되살리고, 저절로 놓이는 것은 새 자리에 놓음
function GraniteService.Reset()
	for _, lump in table.clone(lumps) do
		if lump.IsAuto then
			destroy(lump)
		else
			rebuild(lump)
		end
	end
	scatter()
end

-- 깬 것이 떨어질 바닥: 치는 사람 쪽(toward) 옆. 비탈이나 동굴에서도 바닥에 놓이게 바로 아래를 찾음. ignoredModel: 지금 치고 있는 것
function GraniteService.FindDrop(base: Vector3, toward: Vector3, ignoredModel: Instance?): Vector3
	local ignored: { Instance } = { getFolder() }
	if ignoredModel then
		table.insert(ignored, ignoredModel)
	end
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
	local angle = (if math.random() < 0.5 then -1 else 1) * math.rad(math.random(25, 75))
	local spot = base + CFrame.Angles(0, angle, 0):VectorToWorldSpace(toward) * (3.6 + math.random() * 1.2)
	local hit = workspace:Raycast(spot + Vector3.new(0, 5, 0), Vector3.new(0, -14, 0), params)
	return if hit then hit.Position else spot
end

-- 앞에 있는 덩어리를 곡괭이로 한 번 침. hitsNeeded: 하나가 떨어질 때까지 치는 횟수
-- 돌려주는 값: 맞힌 자리(없으면 nil), 화강암이 떨어졌으면 그 바닥 자리, 남은 개수
function GraniteService.Mine(from: CFrame, hitsNeeded: number): (Vector3?, Vector3?, number)
	local nearest: Lump?, nearestScore = nil, math.huge
	for _, lump in lumps do
		local offset = Vector3.new(lump.X - from.X, 0, lump.Z - from.Z)
		local distance = offset.Magnitude
		if lump.Model and distance <= Config.Range and math.abs(from.Y - lump.Y) < 9 then
			local isAhead = distance < 3 or from.LookVector:Dot(offset.Unit) > 0.3 -- 앞에 있는 것을 먼저 고름
			local score = distance + (if isAhead then 0 else Config.Range)
			if score < nearestScore then
				nearest, nearestScore = lump, score
			end
		end
	end
	if not nearest then
		return nil, nil, 0
	end
	local lump = nearest :: Lump
	local base = Vector3.new(lump.X, lump.Y, lump.Z)
	local toward = (from.Position - base) * Vector3.new(1, 0, 1)
	toward = if toward.Magnitude > 0.1 then toward.Unit else Vector3.xAxis
	local hitPoint = base + toward * 2 + Vector3.new(0, 2, 0)
	lump.Hits += 1
	if lump.Hits < hitsNeeded then
		return hitPoint, nil, lump.Left
	end
	lump.Hits = 0
	lump.Left -= 1
	if lump.Left <= 0 then
		(lump.Model :: Model):Destroy()
		lump.Model = nil
	else
		(lump.Model :: Model):ScaleTo(0.55 + 0.45 * lump.Left / lump.Total)
	end

	return hitPoint, GraniteService.FindDrop(base, toward), lump.Left
end

-- 맵 에디터 (MapEditService) ------------------------------------------------------
-- 에디터로 놓은 것들
function GraniteService.GetPlaced(): { Lump }
	local placed = {}
	for _, lump in lumps do
		if not lump.IsAuto then
			table.insert(placed, lump)
		end
	end
	return placed
end

function GraniteService.Get(id: string): Lump?
	for _, lump in lumps do
		if not lump.IsAuto and lump.Id == id then
			return lump
		end
	end
	return nil
end

-- 놓을 수 있는 땅인지 (동굴 안도 됨)
function GraniteService.CanPlace(x: number, z: number): boolean
	return LandscapeBuilder.GetCaveFloor(x, z) ~= nil or (LandscapeBuilder.IsLand(x, z) and not LandscapeBuilder.IsCaveOpening(x, z))
end

function GraniteService.Add(x: number, z: number, turn: number): Lump
	count += 1
	local lump = create("R" .. count, x, z, turn, false)
	rebuild(lump)
	return lump
end

function GraniteService.Move(lump: Lump, x: number, z: number, turn: number)
	lump.X, lump.Y, lump.Z, lump.Turn = x, getFloor(x, z), z, turn
	rebuild(lump)
end

function GraniteService.Remove(lump: Lump)
	destroy(lump)
end

-- 맵을 고친 뒤: 바뀐 땅에 맞추고, 물에 잠기거나 건물(isBlocked)과 겹친 것은 없앰. 돌려주는 값: 없앤 것의 Id, 절벽 아래로 옮긴 것 (에디터로 놓은 것만)
function GraniteService.Settle(isBlocked: (number, number) -> boolean): ({ string }, { Lump })
	local removed, moved = {}, {}
	for _, lump in table.clone(lumps) do
		local isLand = if lump.IsAuto and not lump.IsRolled
			then LandscapeBuilder.GetCaveFloor(lump.X, lump.Z) ~= nil or LandscapeBuilder.IsStoneGround(lump.X, lump.Z)
			else GraniteService.CanPlace(lump.X, lump.Z)
		local isMoved = isLand and align(lump)
		if not isLand or isBlocked(lump.X, lump.Z) then
			if not lump.IsAuto then
				table.insert(removed, lump.Id)
			end
			destroy(lump)
		elseif isMoved and not lump.IsAuto then
			table.insert(moved, lump)
		end
	end
	return removed, moved
end

-- 저장된 것. 모양은 Reset 에서 만듦 (지형의 높이가 정해진 뒤에 불러야 함)
function GraniteService.Load()
	for _, saved in MapLayout.Granites or {} do
		count += 1
		create("R" .. count, saved[1], saved[2], saved[3], false)
	end
end

return GraniteService
