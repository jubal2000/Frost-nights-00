-- ServerScriptService -> ItemModels (ModuleScript)
-- 로컬 파일: src/server/ItemModels.luau
--
-- 바닥에 놓인 아이템과 화강암 덩어리를 Blender 로 만든 모델(assets/FrostItems.glb, GearMeshes 의 "Item" 묶음)로 그림
--   아직 Studio 로 가져오지 않았으면 Has 가 false 이고, 부르는 쪽(WorldBuilder, GraniteService)이 코드로 만든 모양을 대신 씀
--   shape 는 아이템 Id 가 아니라 모양의 이름 (ItemLooks.GetShape 로 바꿈. 색도 ItemLooks 에 있음)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local GearMeshes = require(ReplicatedStorage:WaitForChild("GearMeshes"))
local ItemLooks = require(ReplicatedStorage:WaitForChild("ItemLooks"))
local ShapeKit = require(ServerScriptService:WaitForChild("ShapeKit"))

local ItemModels = {}

local M = Enum.Material

-- 손에 드는 장비면 모델의 이름, 등급, 손 기준의 가장 낮은·높은 꼭짓점. 장비가 아니거나 모델이 없으면 nil
local function getGear(shape: string): (string?, number, Vector3, Vector3)
	local item = Inventory.Items[shape]
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	local id = item and item.IsGear and (item.Shape or item.Kind)
	if not id or not GearMeshes.Has(id) then
		return nil, 1, low, high
	end
	for _, name in GearMeshes.GetNames(id) do
		local _, size, center = GearMeshes.GetInfo(name)
		low, high = low:Min(center - size / 2), high:Max(center + size / 2)
	end
	return id, item.Tier or 1, low, high
end

-- 버린 아이템의 모양 (WorldBuilder 의 RESOURCE_LOOKS 와 같은 형식). 모델이 없으면 nil
function ItemModels.GetLook(shape: string): any
	local gear, _, low, high = getGear(shape)
	if gear then -- 옆으로 눕혀 놓음: 길이(Y)가 X 방향, 두께(X)가 높이
		local size = high - low
		return { Size = Vector3.new(size.Y, size.X, size.Z), Color = Color3.new(1, 1, 1), Material = M.SmoothPlastic }
	end
	return if GearMeshes.Has(shape) then { Size = GearMeshes.GetSize(shape), Color = Color3.new(1, 1, 1), Material = M.SmoothPlastic } else nil
end

-- shape 모델을 만들어 parent 에 넣음. base: 바닥 가운데. skip: 빼고 만들 색 이름. id: 색만 바꿔 쓰는 아이템 (ItemLooks 의 RECOLORED). 돌려주는 값: 만들었는지 (모델이 없으면 false)
function ItemModels.Build(shape: string, base: CFrame, parent: Instance, skip: string?, id: string?): boolean
	local gear, tier, low, high = getGear(shape)
	if gear then
		local lying = base * CFrame.new((low.Y + high.Y) / 2, -low.X, -(low.Z + high.Z) / 2) * CFrame.Angles(0, 0, math.pi / 2)
		for _, name in GearMeshes.GetNames(gear) do
			local color, material = ItemLooks.GetGearLook(string.match(name, "_(%a+)$") :: string, tier)
			local part, place = GearMeshes.Make(name, Vector3.one, color, material)
			part.Name = "Detail"
			part.Anchored = true
			part.CFrame = lying * place
			part.Parent = parent
		end
		return true
	end
	if not GearMeshes.Has(shape) then
		return false
	end
	for _, name in GearMeshes.GetNames(shape) do
		if skip and string.match(name, "_(%a+)$") == skip then
			continue
		end
		local color, material = ItemLooks.GetLook(name, id)
		if material == M.Granite or material == M.Slate or material == M.Wood then
			color = ShapeKit.Vary(color, 0.05) -- 돌과 나무는 조금씩 다른 색으로
		end
		local part, place = GearMeshes.Make(name, Vector3.one, color, material)
		part.Name = "Detail"
		part.Anchored = true
		part.CFrame = base * place
		part.Parent = parent
	end
	return true
end

return ItemModels
