-- ServerScriptService -> FieldService (ModuleScript)
-- 로컬 파일: src/server/FieldService.luau
--
-- 맵 에디터로 놓는 밭(옥수수·감자·당근)과 마른풀밭·부들밭. 작물은 다섯 포기 가운데 하나(RipeEvery)만 익어서 거둘 수 있고, 시든 작물과 풀, 부들은 풍경임
--   영역은 지도에 찍은 다각형의 점들(Corners, 둘레 순서)로 정함. 가운데(X, Z)에서 잰 위치 { x1, z1, x2, z2, x3, z3, ... } 이고, 여기에 Turn 만큼 돌린 것이 실제 자리
--   땅은 밭의 종류에 따라 흙이나 잔디 재질로 칠함(LandscapeBuilder.SetGround). 짧은 풀은 엔진의 지형 잔디가 그림 (Studio 의 Terrain 속성 Decoration 을 켜야 보임)
--   서버는 밭마다 보이지 않는 파트 하나와, 작물 한 포기마다 보이지 않는 파트 하나(FrostWorld.Crops)를 둠. 보이는 모양은 클라이언트의 FieldView 가 가까운 곳에만 그림
--   마른풀밭에는 괴혈초가 몇 포기씩 무작위 자리에 남 (FrostWorld.FieldHerbs. 모양과 줍기는 WorldBuilder, 설정은 GameConfig.Fields.Herb)
--   거둔 포기는 파트를 빼 두었다가 RegrowDays 만큼 아침이 지나면 다시 넣음. 설정은 GameConfig.Fields

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local LandscapeBuilder = require(script.Parent:WaitForChild("LandscapeBuilder"))
local MapLayout = require(script.Parent:WaitForChild("MapLayout"))
local WorldBuilder = require(script.Parent:WaitForChild("WorldBuilder"))
local AreaShape = require(ReplicatedStorage:WaitForChild("AreaShape"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))

local FieldService = {}

FieldService.Kinds = { Corn = true, Potato = true, Carrot = true, Grass = true, Reed = true }

-- 작물 한 포기. TakenOn: 거둔 날 (nil 이면 자라 있음)
type Crop = { Part: Part, TakenOn: number? }
-- 풀밭의 괴혈초 한 포기. Part: 땅에 나 있는 것 (없으면 캤거나 자리를 못 찾음), TakenOn: 캔 날
type Herb = { Part: BasePart?, TakenOn: number? }
export type Field = { Id: string, Kind: string, X: number, Z: number, Turn: number, Corners: { number }, Part: Part, Crops: { Crop }, Herbs: { Herb } }
local fields: { [string]: Field } = {}
local count = 0
local folder = Instance.new("Folder")
folder.Name = "Fields"
local cropFolder = Instance.new("Folder")
cropFolder.Name = "Crops"
local herbFolder = Instance.new("Folder")
herbFolder.Name = "FieldHerbs"
local day = 0 -- 지금까지 지난 아침의 수
local onHarvest: (Player, string, number) -> boolean = function() -- 가방에 넣었으면 true (Build 에서 정함)
	return false
end

local onPickHerb: (Player, string) -> boolean = function() -- 가방에 넣었으면 true (Build 에서 정함)
	return false
end

-- 이번에 달리는 개수를 정함 (속성 Yield. 클라이언트가 그만큼 그림)
local function rollYield(part: Part, kind: string)
	local range = GameConfig.Fields.Crops[kind].Yield
	part:SetAttribute("Yield", math.random(range[1], range[2]))
end

-- 작물 한 포기 자리. isRipe: 익어서 거둘 수 있는지 (속성 Ripe 로 알려서 모양이 달라짐). kind 는 거두면 나오는 아이템의 Id 이기도 함
local function createCrop(kind: string, position: Vector3, isRipe: boolean): Crop
	local part = Instance.new("Part")
	part.Name = "Crop"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(1.6, 2.4, 1.6)
	part.CFrame = CFrame.new(position + Vector3.new(0, 1.2, 0))
	part:SetAttribute("Kind", kind)
	part:SetAttribute("Ripe", isRipe)
	local crop: Crop = { Part = part, TakenOn = nil }
	if not isRipe then
		part.Parent = cropFolder
		return crop
	end
	rollYield(part, kind)
	part:SetAttribute("Pickup", kind) -- 누르고 있으면 옆의 같은 작물을 이어서 거두게 (클라이언트의 PromptFacing)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.ActionText = "수확하기"
	prompt.ObjectText = Inventory.Items[kind].Name
	prompt.HoldDuration = GameConfig.Fields.HarvestSeconds
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	prompt.Triggered:Connect(function(player)
		if not crop.TakenOn and onHarvest(player, kind, part:GetAttribute("Yield")) then
			crop.TakenOn = day
			part.Parent = nil
		end
	end)
	part.Parent = cropFolder
	return crop
end

-- 밭의 꼭짓점들 안쪽인지
local function isInside(corners: { Vector3 }, x: number, z: number): boolean
	local result = false
	for i, from in corners do
		local to = corners[i % #corners + 1]
		if (from.Z > z) ~= (to.Z > z) and x < from.X + (z - from.Z) / (to.Z - from.Z) * (to.X - from.X) then
			result = not result
		end
	end
	return result
end

-- 이랑을 따라 작물을 심음. 이랑은 가장 긴 변과 나란하고, 그 방향과 간격을 밭 파트의 속성 RowTurn·RowSpacing 으로 알려서 클라이언트가 같은 자리에 흙 이랑을 그림
local function plantCrops(part: Part, kind: string, values: { number }): { Crop }
	local config = GameConfig.Fields
	local look = config.Crops[kind]
	if not look then
		return {} -- 풀밭
	end
	local world, longest, area = {}, Vector3.xAxis * 0.01, 0
	for i = 1, #values - 1, 2 do
		table.insert(world, part.CFrame * Vector3.new(values[i], 0, values[i + 1]))
	end
	for i, from in world do
		local to = world[i % #world + 1]
		area += (from.X - part.Position.X) * (to.Z - part.Position.Z) - (to.X - part.Position.X) * (from.Z - part.Position.Z)
		if (to - from).Magnitude > longest.Magnitude then
			longest = to - from
		end
	end
	local turn = -math.atan2(longest.Z, longest.X)
	local spacing = math.max(look.Spacing, math.abs(area) / 2 / look.Row / config.MaxCrops)
	part:SetAttribute("RowTurn", turn)
	part:SetAttribute("RowSpacing", look.Row)

	local frame = CFrame.new(part.Position) * CFrame.Angles(0, turn, 0)
	local corners, reachX, reachZ = {}, 0, 0
	for _, position in world do
		local offset = frame:PointToObjectSpace(position)
		table.insert(corners, offset)
		reachX, reachZ = math.max(reachX, math.abs(offset.X)), math.max(reachZ, math.abs(offset.Z))
	end
	local crops, ripeAt = {}, 1 -- ripeAt: 이번 묶음(RipeEvery 포기)에서 익은 것의 차례
	local random = Random.new(math.floor(math.abs(part.Position.X * 13 + part.Position.Z * 71))) -- 같은 밭은 늘 같은 자리에
	for row = -math.ceil(reachZ / look.Row), math.ceil(reachZ / look.Row) do
		for step = -math.ceil(reachX / spacing), math.ceil(reachX / spacing) do
			local x, z = step * spacing + random:NextNumber(-0.6, 0.6), row * look.Row + random:NextNumber(-0.25, 0.25)
			if random:NextNumber() < config.EmptyChance or not isInside(corners, x, z) then
				continue
			end
			local spot = frame * Vector3.new(x, 0, z)
			if LandscapeBuilder.IsLand(spot.X, spot.Z) then
				local turnInGroup = #crops % config.RipeEvery + 1
				if turnInGroup == 1 then
					ripeAt = random:NextInteger(1, config.RipeEvery)
				end
				table.insert(crops, createCrop(kind, Vector3.new(spot.X, LandscapeBuilder.GetHeight(spot.X, spot.Z), spot.Z), turnInGroup == ripeAt))
			end
		end
	end
	return crops
end

-- 풀밭 안의 무작위 자리에 괴혈초 한 포기를 놓음. 바위지대와, 건물이나 나무에 가린 자리는 피함
local function growHerb(field: Field, herb: Herb)
	local corners, low, high = {}, Vector3.one * math.huge, Vector3.one * -math.huge
	for i = 1, #field.Corners - 1, 2 do
		local corner = field.Part.CFrame * Vector3.new(field.Corners[i], 0, field.Corners[i + 1])
		table.insert(corners, corner)
		low, high = low:Min(corner), high:Max(corner)
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { workspace.Terrain }
	for _ = 1, 40 do
		local x, z = low.X + math.random() * (high.X - low.X), low.Z + math.random() * (high.Z - low.Z)
		if not isInside(corners, x, z) or not LandscapeBuilder.IsLand(x, z) or LandscapeBuilder.IsRocky(x, z) then
			continue
		end
		local ground = Vector3.new(x, LandscapeBuilder.GetHeight(x, z), z)
		if #workspace:GetPartBoundsInBox(CFrame.new(ground + Vector3.new(0, 3, 0)), Vector3.new(5, 5, 5), params) > 0 then
			continue
		end
		herb.TakenOn = nil
		herb.Part = WorldBuilder.PlaceHerb(GameConfig.Fields.Herb.Id, ground, herbFolder, function(player, kind)
			local isTaken = onPickHerb(player, kind)
			if isTaken then
				herb.Part = nil
				herb.TakenOn = day
			end
			return isTaken
		end)
		return
	end
end

local function clearHerbs(field: Field)
	for _, herb in field.Herbs do
		if herb.Part then
			herb.Part:Destroy()
		end
	end
	field.Herbs = {}
end

-- 풀밭의 괴혈초를 모두 새로 남 (포기 수도 다시 정함). 다른 밭에는 나지 않음
local function plantHerbs(field: Field)
	clearHerbs(field)
	if field.Kind ~= "Grass" then
		return
	end
	local range = GameConfig.Fields.Herb.Count
	for _ = 1, math.random(range[1], range[2]) do
		local herb: Herb = {}
		table.insert(field.Herbs, herb)
		growHerb(field, herb)
	end
end

local function clearCrops(field: Field)
	for _, crop in field.Crops do
		crop.Part:Destroy()
	end
	field.Crops = {}
end

-- 부들밭에 겹치는 바위산의 꼭짓점들 "x,z,x,z;x,z,..." (실제 자리). 꼭대기는 눈이라 재질로는 알 수 없어서 클라이언트에 알려 줌
local function getMountains(x: number, z: number, corners: { number }): string
	local reach, texts = 0, {}
	for i = 1, #corners - 1, 2 do
		reach = math.max(reach, math.sqrt(corners[i] ^ 2 + corners[i + 1] ^ 2))
	end
	for _, area in LandscapeBuilder.GetTerrainAreas() do
		if area.Kind == "RockMountain" and LandscapeBuilder.GetTerrainDepth(area, x, z) > -reach then
			local values = {}
			for _, corner in area.Corners do
				table.insert(values, string.format("%.1f,%.1f", corner.X, corner.Y))
			end
			table.insert(texts, table.concat(values, ","))
		end
	end
	return table.concat(texts, ";")
end

local function createPart(kind: string, x: number, z: number, turn: number, corners: { number }): Part
	local part = Instance.new("Part")
	part.Name = "Field"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(4, 1, 4)
	part.CFrame = CFrame.new(x, LandscapeBuilder.GetHeight(x, z), z) * CFrame.Angles(0, math.rad(turn), 0)
	part:SetAttribute("Kind", kind)
	part:SetAttribute("Corners", table.concat(corners, ","))
	if kind == "Reed" then
		part:SetAttribute("Mountains", getMountains(x, z, corners))
	end
	return part
end

function FieldService.Add(kind: string, x: number, z: number, turn: number, corners: { number }): Field
	count += 1
	local part = createPart(kind, x, z, turn, corners)
	local field: Field = { Id = "F" .. count, Kind = kind, X = x, Z = z, Turn = turn, Corners = corners, Part = part, Crops = plantCrops(part, kind, corners), Herbs = {} }
	part.Parent = folder -- 이랑의 방향까지 정한 뒤에
	fields[field.Id] = field
	plantHerbs(field)
	if not LandscapeBuilder.HasGround(field.Id) then
		LandscapeBuilder.SetGround(field.Id, kind, x, z, turn, corners)
	end
	return field
end

function FieldService.Move(field: Field, x: number, z: number, turn: number)
	-- 파트를 새로 만듦: 클라이언트가 새 자리의 땅에 맞춰 다시 그리게
	field.Part:Destroy()
	clearCrops(field)
	field.X, field.Z, field.Turn = x, z, turn
	field.Part = createPart(field.Kind, x, z, turn, field.Corners)
	field.Crops = plantCrops(field.Part, field.Kind, field.Corners)
	field.Part.Parent = folder
	plantHerbs(field)
	LandscapeBuilder.SetGround(field.Id, field.Kind, x, z, turn, field.Corners)
end

function FieldService.Remove(field: Field)
	field.Part:Destroy()
	clearCrops(field)
	clearHerbs(field)
	fields[field.Id] = nil
	LandscapeBuilder.RemoveGround(field.Id)
end

function FieldService.GetAll(): { [string]: Field }
	return fields
end

-- 클라이언트가 보낸 꼭짓점이 쓸 수 있는 모양인지. 안 되면 까닭을 돌려줌
--   isTerrain: 지형은 크기 제한이 없음 (잘못된 값만 막으려고 지도의 크기와 비교함)
function FieldService.GetProblem(corners: any, isTerrain: boolean?): string?
	if typeof(corners) ~= "table" or #corners % 2 ~= 0 or #corners < AreaShape.MinPoints * 2 or #corners > AreaShape.MaxPoints * 2 then
		return string.format("점 %d~%d개로 영역을 그려 주세요.", AreaShape.MinPoints, AreaShape.MaxPoints)
	end
	local config, area = GameConfig.Fields, 0
	local maxRadius = if isTerrain then GameConfig.World.Size else config.MaxRadius
	for i = 1, #corners do
		local value = corners[i]
		if typeof(value) ~= "number" or value ~= value or math.abs(value) > maxRadius then
			return string.format("영역이 너무 커요. 가로와 세로를 %d 스터드보다 작게 나눠 그려 주세요.", maxRadius * 2)
		end
	end
	local points: { Vector2 } = {}
	for i = 1, #corners, 2 do
		table.insert(points, Vector2.new(corners[i], corners[i + 1]))
	end
	if AreaShape.IsCrossed(points) then
		return "선이 서로 엇갈려요. 엇갈리지 않게 그려 주세요."
	end
	for i, from in points do
		area += from:Cross(points[i % #points + 1])
	end
	return if math.abs(area) / 2 < config.MinArea then "영역이 너무 작아요." else nil
end

-- 놓을 수 있는 땅인지. 부들은 얼어붙은 강과 호수 위에도 자람. corners 는 GetProblem 으로 확인한 것이어야 함
--   움푹 들어간 모양은 가운데가 영역 밖(바다 등)일 수 있으므로, 가운데와 꼭짓점 가운데 한 곳이라도 땅이면 됨
function FieldService.CanPlace(kind: string, x: number, z: number, turn: number, corners: { number }): boolean
	local isReed = kind == "Reed"
	if LandscapeBuilder.IsLand(x, z, isReed) then
		return true
	end
	local frame = CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(turn), 0)
	for i = 1, #corners - 1, 2 do
		local point = frame * Vector3.new(corners[i], 0, corners[i + 1])
		if LandscapeBuilder.IsLand(point.X, point.Z, isReed) then
			return true
		end
	end
	return false
end

local function regrow(canGrow: (Crop) -> boolean)
	for _, field in fields do
		for _, crop in field.Crops do
			if crop.TakenOn and canGrow(crop) then
				crop.TakenOn = nil
				rollYield(crop.Part, field.Kind)
				crop.Part.Parent = cropFolder
			end
		end
	end
end

-- 아침마다: 거둔 지 RegrowDays 가 지난 자리에 다시 자람
function FieldService.NewDay()
	day += 1
	regrow(function(crop)
		return day - (crop.TakenOn or day) >= GameConfig.Fields.RegrowDays
	end)
	for _, field in fields do
		for _, herb in field.Herbs do
			if not herb.Part and day - (herb.TakenOn or -math.huge) >= GameConfig.Fields.Herb.RegrowDays then
				growHerb(field, herb)
			end
		end
	end
end

-- 새 판: 모두 다시 자람
function FieldService.Reset()
	regrow(function()
		return true
	end)
	for _, field in fields do
		plantHerbs(field)
	end
end

-- 저장된 맵의 밭을 놓음. harvest(player, 작물 Id, 개수): 거둔 것을 가방에 넣고, 못 넣었으면 false. pickHerb(player, 아이템 Id): 풀밭의 괴혈초를 캘 때 (뜻은 같음)
function FieldService.Build(parent: Instance, harvest: (Player, string, number) -> boolean, pickHerb: (Player, string) -> boolean)
	onHarvest = harvest
	onPickHerb = pickHerb
	folder.Parent = parent
	cropFolder.Parent = parent
	herbFolder.Parent = parent
	for _, saved in MapLayout.Fields or {} do
		FieldService.Add(saved[1], saved[2], saved[3], saved[4], saved[5])
	end
end

return FieldService
