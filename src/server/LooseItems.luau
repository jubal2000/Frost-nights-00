-- ServerScriptService -> LooseItems (ModuleScript)
-- 로컬 파일: src/server/LooseItems.luau
--
-- 테이블 위와 집 바닥에 놓인 물건. 새 판마다 테이블 하나와 집 하나마다 1~2개씩 새로 놓음
--   테이블에는 누가 쓰다 둔 도구나 먹을 것, 바닥에는 떨어진 나뭇가지나 천 같은 것. 비중은 GameConfig.LooseItems
--   바닥에 버린 아이템과 똑같이 누구나 줍고, 새 판이 시작되면 WorldBuilder.ResetTrees 가 치움

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local CoastBuilder = require(script.Parent:WaitForChild("CoastBuilder"))
local FacilityService = require(script.Parent:WaitForChild("FacilityService"))
local HouseBuilder = require(script.Parent:WaitForChild("HouseBuilder"))
local PropService = require(script.Parent:WaitForChild("PropService"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))

local LooseItems = {}

local TABLE_TOP = 3 -- 테이블 윗면의 높이 (PropService 의 Table 모양)
local FLOOR = 0.4 -- 집과 컨테이너의 바닥 판 윗면
local CLEAR = Vector3.new(2.6, 2, 2.6) -- 바닥에 놓을 때 비어 있어야 하는 공간

-- 아이템, 개수, 놓을 곳의 바로 위, 방향(생략하면 무작위)
type Place = (any, number, Vector3, CFrame?) -> ()
local place: Place

function LooseItems.Setup(newPlace: Place)
	place = newPlace
end

-- 비중 표에서 하나를 무작위로 고름. skip: 이번에는 나오지 않을 것
local function pickWeighted(weights: { [any]: number }, skip: { [any]: boolean }?): any
	local total = 0
	for key, weight in weights do
		total += if skip and skip[key] then 0 else weight
	end
	local roll = math.random() * total
	local picked
	for key, weight in weights do
		if skip and skip[key] then
			continue
		end
		picked = key
		roll -= weight
		if roll <= 0 then
			break
		end
	end
	return picked
end

-- 표에서 하나를 뽑아 아이템 Id 로 바꿈. 두 번째 값: 그 종류. skip: 나오지 않을 종류
local function pickItem(list: any, skip: { [any]: boolean }?): (string, string)
	local kind = pickWeighted(list.Weights, skip)
	local id = kind
	if kind == "Gear" then
		id = Inventory.GetGearId(pickWeighted(list.GearWeights), pickWeighted(GameConfig.Gear.TierWeights))
	elseif kind == "Food" then
		id = pickWeighted(GameConfig.FoodWeights)
	elseif kind == "Medicine" then
		id = pickWeighted(GameConfig.Containers.Loot.MedicineWeights)
	elseif kind == "CookTool" then
		id = pickWeighted(GameConfig.Containers.Loot.CookToolWeights)
	end
	return id, kind
end

local function put(id: string, position: Vector3, turn: CFrame?)
	local range = GameConfig.LooseItems.AmountByItem[id] or { 1, 1 }
	place(Inventory.Items[id], math.random(range[1], range[2]), position, turn)
end

-- 테이블 하나: 두 개면 앞뒤로 나란히 놓아 겹치지 않게
local function fillTable(frame: CFrame)
	local config = GameConfig.LooseItems
	local count = math.random(config.Amount[1], config.Amount[2])
	local used = {}
	local onlyOne = GameConfig.Containers.Loot.OnlyOne
	local hasOne = false -- 도구가 이미 놓였는지. 테이블 하나에 도구는 하나만
	for index = 1, count do
		local id, kind = pickItem(config.Table, if hasOne then onlyOne else nil)
		hasOne = hasOne or onlyOne[kind] == true
		if used[id] then
			continue -- 같은 것이 두 번 나오면 하나만
		end
		used[id] = true
		local z = if count == 1 then math.random(-6, 6) / 10 else (index - 1.5) * 2
		put(id, (frame * CFrame.new(math.random(-3, 3) / 10, TABLE_TOP + 0.5, z)).Position, frame.Rotation * CFrame.Angles(0, math.rad(math.random(-12, 12)), 0))
	end
end

-- 방 안에서 가구·벽·난로에 막히지 않은 바닥을 찾음. 없으면 nil
--   front: 방 앞쪽(-Z)으로 어디까지 놓을지 (부서진 집은 앞쪽에 눈이 쌓여 있어 묻힘), stove: 난로 (둘레에 장작이 있어 피함)
--   left: 왼쪽(-X) 벽에서 비워 둘 폭 (컨테이너의 이층 침대)
local function findFloor(frame: CFrame, size: Vector3, front: number, stove: BasePart?, left: number?): Vector3?
	local halfX, back = size.X / 2 - 2, size.Z / 2 - 2
	local minX = math.max(-halfX, -size.X / 2 + (left or 0) + CLEAR.X / 2)
	for _ = 1, 24 do
		local x = minX + math.random() * (halfX - minX)
		local z = front + math.random() * (back - front)
		local spot = (frame * CFrame.new(x, FLOOR, z)).Position
		if stove and ((stove.Position - spot) * Vector3.new(1, 0, 1)).Magnitude < 6.5 then
			continue
		end
		local above = CFrame.new(spot + Vector3.new(0, CLEAR.Y / 2 + 0.15, 0)) * frame.Rotation
		if #workspace:GetPartBoundsInBox(above, CLEAR) > 0 then
			continue
		end
		local hit = workspace:Raycast(spot + Vector3.new(0, 1, 0), Vector3.new(0, -2, 0))
		if hit and math.abs(hit.Position.Y - spot.Y) < 0.2 then
			return hit.Position
		end
	end
	return nil
end

local function fillFloor(frame: CFrame, size: Vector3, front: number, stove: BasePart?, left: number?)
	local config = GameConfig.LooseItems
	for _ = 1, math.random(config.Amount[1], config.Amount[2]) do
		local spot = findFloor(frame, size, front, stove, left)
		if spot then
			local id = pickItem(config.Floor)
			put(id, spot + Vector3.new(0, 0.5, 0))
		end
	end
end

-- 새 판: 가구를 제자리에 놓은 뒤에 부를 것 (PropService.Reset)
function LooseItems.Fill()
	for _, home in PropService.GetHomes() do
		if home.Id == "Table" and home.Model and home.Model.Parent then
			fillTable(home.Frame)
		end
	end
	for _, frame in FacilityService.GetTables() do -- 야외 테이블은 가끔만. 긴 쪽으로 나란히 놓이게 돌림
		if math.random() < GameConfig.LooseItems.OutdoorChance then
			fillTable(frame * CFrame.Angles(0, math.pi / 2, 0))
		end
	end
	for _, house in HouseBuilder.GetAll() do
		if not house.IsRemoved then
			fillFloor(house.Frame, house.Size, if house.IsWhole then 2 - house.Size.Z / 2 else -house.Size.Z * 0.15, house.Stove)
		end
	end
	for _, home in CoastBuilder.GetHomes() do
		if not home.IsRemoved then
			local size = CoastBuilder.HomeFootprint
			fillFloor(home.Frame, size, 2 - size.Z / 2, nil, CoastBuilder.HomeBedSide)
		end
	end
end

return LooseItems
