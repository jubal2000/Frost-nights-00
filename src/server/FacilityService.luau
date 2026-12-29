-- ServerScriptService -> FacilityService (ModuleScript)
-- 로컬 파일: src/server/FacilityService.luau
--
-- 맵 에디터의 "야외시설" 탭으로 놓는 것들: 담장, 놀이터, 야외 가구, 교통 표지판, 보관함 등 (모양은 FacilityShapes)
--   저장한 자리는 MapLayout.Facilities. Id 는 "O번호"
--   GameConfig.Containers.Kinds 에 같은 이름이 있는 종류는 집 안의 가구처럼 여는 보관함이 됨 (채우는 것은 MainGameServer)
--   장작더미는 나무토막이 들어 있고, 꺼낸 만큼 통나무가 줄어 보임
--   나무 담장과 울타리는 지도에 그린 선(AddLine)을 따라 이어 놓음. 놓인 뒤에는 하나씩 옮기고 지울 수 있음
--   수정 광석(CaveCrystal)은 지형 탭에 나오고, 동굴이나 동굴 길 위에 놓으면 그 바닥에 놓임. 동굴 밖의 땅에도 놓을 수 있음
--     수정 광석은 곡괭이나 망치로 깰 수 있음 (HitCrystal). 깨진 것은 모델만 감추므로 저장에는 그대로 남고, 새 판에 다시 나타남 (Reset)
--   담장은 끝이 다른 담장의 끝과 가까우면 딱 맞게 이어짐

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local ContainerBuilder = require(ServerScriptService:WaitForChild("ContainerBuilder"))
local FacilityShapes = require(ServerScriptService:WaitForChild("FacilityShapes"))
local GameConfig = require(ServerScriptService:WaitForChild("GameConfig"))
local LandscapeBuilder = require(ServerScriptService:WaitForChild("LandscapeBuilder"))
local MapLayout = require(ServerScriptService:WaitForChild("MapLayout"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))

local FacilityService = {}

local MAX_DROP = 3.5 -- 담장의 끝이 가운데보다 이만큼까지만 높거나 낮게 따라감 (절벽에서 지나치게 늘어나지 않게)

type OnOpen = (Player, Model) -> ()
-- Length: 담장의 길이 (담장만)
-- Slope: 만들 때의 양 끝 높이 차이 (담장만. 땅이 바뀌면 다시 만들어야 하는지 알기 위해)
export type Facility = { Id: string, Kind: string, X: number, Y: number, Z: number, Turn: number, Length: number?, Slope: string, Model: Model, Hits: number? }
local facilities: { Facility } = {}
local count = 0
local folder: Folder? = nil
local onOpen: OnOpen

local function getFolder(): Folder
	if not folder then
		local new = Instance.new("Folder")
		new.Name = "Facilities"
		new.Parent = workspace:WaitForChild("FrostWorld")
		folder = new
	end
	return folder :: Folder
end

function FacilityService.IsKind(kind: string): boolean
	return FacilityShapes.Build[kind] ~= nil
end

-- 열어서 물건을 넣고 꺼내는 종류인지
function FacilityService.IsContainer(kind: string): boolean
	return FacilityService.IsKind(kind) and GameConfig.Containers.Kinds[kind] ~= nil
end

local function getFrame(x: number, y: number, z: number, turn: number): CFrame
	return CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(turn), 0)
end

-- 놓일 바닥의 높이. 수정 광석은 동굴 안이면 동굴 바닥
local function getFloor(kind: string, x: number, z: number): number
	return (if FacilityShapes.InCaves[kind] then LandscapeBuilder.GetHollowFloor(x, z) else nil) or LandscapeBuilder.GetGround(x, z)
end

-- 가운데에서 옆으로 x 만큼 떨어진 땅의 높이 차이
local function getDrop(frame: CFrame, x: number): number
	local spot = frame * Vector3.new(x, 0, 0)
	return math.clamp(LandscapeBuilder.GetGround(spot.X, spot.Z) - frame.Y, -MAX_DROP, MAX_DROP)
end

local function getSlope(frame: CFrame, length: number?): string
	if not length then
		return ""
	end
	local reach = length / 2
	return string.format("%.1f,%.1f,%.1f", getDrop(frame, -reach), getDrop(frame, 0), getDrop(frame, reach))
end

-- 남은 물건의 수만큼 통나무를 보여 줌
local function showLogs(model: Model)
	local left = Inventory.CountAll(model)
	for index = 1, FacilityShapes.LogCount do
		local log = model:FindFirstChild("Log" .. index)
		for _, part in if log then log:GetChildren() else {} do
			local isShown = index <= left
			part.Transparency = if isShown then 0 else 1
			if part:GetAttribute("IsSolid") == nil then
				part:SetAttribute("IsSolid", part.CanCollide)
			end
			part.CanCollide = isShown and part:GetAttribute("IsSolid") == true
			part.CanQuery = part.CanCollide
		end
	end
end

local function getScale(kind: string): number
	return GameConfig.Facilities.Scale[kind] or 1
end

local function build(kind: string, frame: CFrame, length: number?): Model
	local model: Model
	if FacilityService.IsContainer(kind) then
		model = ContainerBuilder.Create(kind, frame, getFolder(), onOpen)
		if kind == "WoodPile" then
			local isQueued = false
			model.AttributeChanged:Connect(function()
				if not isQueued then -- 여러 칸이 한꺼번에 바뀌어도 한 번만
					isQueued = true
					task.defer(function()
						isQueued = false
						showLogs(model)
					end)
				end
			end)
		end
		return model
	end
	model = Instance.new("Model")
	model.Name = kind
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- 스트리밍: 통째로 나타남
	FacilityShapes.Build[kind](frame, model, function(x)
		return getDrop(frame, x)
	end, length or 0)
	ContainerBuilder.Resize(frame, model, getScale(kind)) -- 앉는 자리는 앉는 판에서 잰 위치라서 저절로 맞음
	model.WorldPivot = frame
	model.Parent = getFolder()
	return model
end

local function create(kind: string, x: number, z: number, turn: number, length: number?): Facility
	length = if FacilityShapes.Fences[kind] then length or FacilityShapes.FenceLength else nil
	count += 1
	local y = getFloor(kind, x, z)
	local frame = getFrame(x, y, z, turn)
	local facility: Facility = { Id = "O" .. count, Kind = kind, X = x, Y = y, Z = z, Turn = turn, Length = length, Slope = getSlope(frame, length), Model = build(kind, frame, length) }
	table.insert(facilities, facility)
	return facility
end

-- 바뀐 자리나 땅의 높이에 맞춤. 보관함은 든 물건을 잃지 않게 통째로 옮기고, 담장은 비탈에 맞춰 다시 만듦
local function align(facility: Facility)
	local y = getFloor(facility.Kind, facility.X, facility.Z)
	local frame = getFrame(facility.X, y, facility.Z, facility.Turn)
	local slope, pivot = getSlope(frame, facility.Length), facility.Model:GetPivot()
	facility.Y = y
	if slope ~= facility.Slope then
		facility.Slope = slope
		facility.Model:Destroy()
		facility.Model = build(facility.Kind, frame, facility.Length)
	elseif not pivot:FuzzyEq(frame, 0.02) then
		ContainerBuilder.Move(facility.Model, frame)
	end
end

function FacilityService.GetAll(): { Facility }
	return facilities
end

function FacilityService.Get(id: string): Facility?
	for _, facility in facilities do
		if facility.Id == id then
			return facility
		end
	end
	return nil
end

-- 바다, 얼음, 물 위에는 놓을 수 없음. 수정 광석은 동굴 안과 입구에도 놓을 수 있음
function FacilityService.CanPlace(x: number, z: number, kind: string?): boolean
	if kind and FacilityShapes.InCaves[kind] and (LandscapeBuilder.GetHollowFloor(x, z) or LandscapeBuilder.IsCaveOpening(x, z)) then
		return true -- 동굴 안과 입구 앞의 길
	end
	return LandscapeBuilder.IsLand(x, z)
end

-- 담장이면 끝이 가까운 다른 담장의 끝에 붙인 자리를 돌려줌. id: 옮기는 담장 자신
function FacilityService.Snap(id: string?, kind: string, x: number, z: number, turn: number): (number, number)
	if not FacilityShapes.Fences[kind] then
		return x, z
	end
	local own = if id then FacilityService.Get(id) else nil
	local length = own and own.Length or FacilityShapes.FenceLength
	local function getEnds(atX: number, atZ: number, atTurn: number, atLength: number): { Vector3 }
		local reach = atLength / 2
		local frame = getFrame(atX, 0, atZ, atTurn)
		return { frame * Vector3.new(-reach, 0, 0), frame * Vector3.new(reach, 0, 0) }
	end
	local best, shift = GameConfig.MapEditor.FenceSnap, Vector3.zero
	for _, other in facilities do
		if other.Id ~= id and other.Length then
			for _, theirs in getEnds(other.X, other.Z, other.Turn, other.Length) do
				for _, mine in getEnds(x, z, turn, length) do
					local offset = theirs - mine
					local lands = Vector3.new(x, 0, z) + offset
					if offset.Magnitude < best and (lands - Vector3.new(other.X, 0, other.Z)).Magnitude > 1 then -- 같은 자리에 겹치지는 않게
						best, shift = offset.Magnitude, offset
					end
				end
			end
		end
	end
	return x + shift.X, z + shift.Z
end

function FacilityService.Add(kind: string, x: number, z: number, turn: number): Facility
	return create(kind, x, z, turn)
end

function FacilityService.IsLine(kind: string): boolean
	return FacilityShapes.Lines[kind] == true
end

-- 점들을 잇는 선을 따라 담장을 이어 놓음. points: 실제 자리의 (x, z). canPlace 가 아닌 곳은 비워 둠
-- 돌려주는 값: 놓은 것들, 비워 둔 개수
function FacilityService.AddLine(kind: string, points: { Vector2 }, canPlace: (number, number) -> boolean): ({ Facility }, number)
	local added, skipped = {}, 0
	for i = 1, #points - 1 do
		local path = points[i + 1] - points[i]
		if path.Magnitude < 1 then
			continue
		end
		local pieces = math.max(1, math.round(path.Magnitude / FacilityShapes.FenceLength))
		for piece = 1, pieces do
			local center = points[i] + path * ((piece - 0.5) / pieces)
			if canPlace(center.X, center.Y) then
				table.insert(added, create(kind, center.X, center.Y, math.deg(math.atan2(-path.Y, path.X)), path.Magnitude / pieces))
			else
				skipped += 1
			end
		end
	end
	return added, skipped
end

function FacilityService.Move(facility: Facility, x: number, z: number, turn: number)
	facility.X, facility.Z, facility.Turn = x, z, turn
	align(facility)
end

function FacilityService.Remove(facility: Facility)
	facility.Model:Destroy()
	local index = table.find(facilities, facility)
	if index then
		table.remove(facilities, index)
	end
end

-- 맵을 고친 뒤: 바뀐 땅에 맞추고, 물에 잠기거나 건물(isBlocked)과 겹치게 된 것을 돌려줌 (지우는 것은 부른 쪽에서)
function FacilityService.Settle(isBlocked: (number, number) -> boolean): { Facility }
	local lost = {}
	for _, facility in facilities do
		if not FacilityService.CanPlace(facility.X, facility.Z, facility.Kind) or isBlocked(facility.X, facility.Z) then
			table.insert(lost, facility)
		else
			align(facility)
		end
	end
	return lost
end

-- 앞에 있는 수정 광석을 한 번 침. hitsNeeded: 깨질 때까지 치는 횟수
-- 돌려주는 값: 맞힌 자리(앞에 없으면 nil), 깨진 수정의 자리와 모델(아직 안 깨졌으면 nil)
function FacilityService.HitCrystal(from: CFrame, hitsNeeded: number): (Vector3?, Vector3?, Model?)
	local nearest: Facility?, nearestDistance = nil, GameConfig.CaveCrystal.HitRange
	for _, facility in facilities do
		if facility.Kind == "CaveCrystal" and facility.Model.Parent and math.abs(from.Y - facility.Y) < 9 then
			local offset = Vector3.new(facility.X - from.X, 0, facility.Z - from.Z)
			local distance = offset.Magnitude
			if distance <= nearestDistance and (distance < 0.1 or from.LookVector:Dot(offset.Unit) > 0.3) then
				nearest, nearestDistance = facility, distance
			end
		end
	end
	if not nearest then
		return nil, nil, nil
	end
	local crystal = nearest :: Facility
	local base = Vector3.new(crystal.X, crystal.Y, crystal.Z)
	local toward = (from.Position - base) * Vector3.new(1, 0, 1)
	local hitPoint = base + (if toward.Magnitude > 0.1 then toward.Unit else Vector3.xAxis) * 1.8 + Vector3.new(0, 2.5, 0)
	local hits = (crystal.Hits or 0) + 1
	crystal.Hits = hits
	if hits < hitsNeeded then
		return hitPoint, nil, nil
	end
	crystal.Hits = 0
	crystal.Model.Parent = nil -- 빛도 함께 사라짐
	return hitPoint, base, crystal.Model
end

-- 새 판: 깨진 수정 광석을 되살림
function FacilityService.Reset()
	for _, facility in facilities do
		facility.Hits = nil
		if not facility.Model.Parent then
			facility.Model.Parent = getFolder()
		end
	end
end

-- 야외 테이블의 자리. 집 안 테이블(윗면의 높이 3)과 같은 방법으로 물건을 놓고 내리게, 윗면이 3 위에 오도록 올린 자리를 돌려줌
local INDOOR_TOP = 3
function FacilityService.GetTableFrame(facility: Facility): CFrame
	return facility.Model:GetPivot() * CFrame.new(0, FacilityShapes.TableTop * getScale(facility.Kind) - INDOOR_TOP, 0)
end

-- 물건이 놓일 수 있는 야외 테이블들 (LooseItems)
function FacilityService.GetTables(): { CFrame }
	local tables = {}
	for _, facility in facilities do
		if facility.Kind == "PicnicTable" then
			table.insert(tables, FacilityService.GetTableFrame(facility))
		end
	end
	return tables
end

-- 저장된 것을 놓음. newOnOpen: 보관함을 열 때 부를 것. 돌려주는 값: 보관함들
function FacilityService.Load(newOnOpen: OnOpen): { Model }
	onOpen = newOnOpen
	for kind, builder in FacilityShapes.Build do
		if FacilityService.IsContainer(kind) then
			ContainerBuilder.Builders[kind] = function(frame, model)
				builder(frame, model)
				ContainerBuilder.Resize(frame, model, getScale(kind))
			end
		end
	end
	local containers = {}
	for _, saved in MapLayout.Facilities or {} do
		if FacilityService.IsKind(saved[1]) then
			local facility = create(saved[1], saved[2], saved[3], saved[4], saved[5])
			if FacilityService.IsContainer(facility.Kind) then
				table.insert(containers, facility.Model)
			end
		end
	end
	task.spawn(function() -- 먼 곳의 지형은 나중에 만들어지므로, 다 되면 실제 땅에 다시 맞춤
		while not LandscapeBuilder.GetRockSpots() do
			task.wait(1)
		end
		for _, facility in facilities do
			align(facility)
		end
	end)
	print(string.format("[FacilityService] 야외시설 %d개", #facilities))
	return containers
end

return FacilityService
