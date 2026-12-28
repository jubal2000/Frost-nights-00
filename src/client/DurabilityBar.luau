-- DurabilityBar (ModuleScript)
-- 로컬 파일: src/client/DurabilityBar.luau
--
-- 아이템 칸의 맨 아래에 그리는 내구도 막대. 장비 칸(GearBar), 장비 창(EquipmentUI), 가방과 가구 창(InventoryUI)이 함께 사용
--   옷과 장비는 남은 내구도, 나눠 쓰는 아이템(성냥, 과자 등)은 남은 횟수. 4분의 1 이하로 남으면 빨간색
--   local update = DurabilityBar.Add(칸, 아래에서 떨어진 거리)  →  update(아이템 Id, 내구도, 음식이 못쓰게 되는 때). 내구도가 없는 아이템이나 빈칸이면 감춤

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))

local DurabilityBar = {}

local HEIGHT = 4
local LOW = 0.25 -- 이 비율 이하로 남으면 빨간색

function DurabilityBar.Add(slot: GuiObject, bottom: number): (string, number?, number?) -> ()
	local back = Instance.new("Frame")
	back.Name = "Durability"
	back.Position = UDim2.new(0, 8, 1, -bottom - HEIGHT)
	back.Size = UDim2.new(1, -16, 0, HEIGHT)
	back.BackgroundColor3 = Color3.fromRGB(10, 14, 22)
	back.BorderSizePixel = 0
	back.ZIndex = 2 -- 아이템 그림보다 위
	back.Visible = false
	back.Parent = slot
	local fill = Instance.new("Frame")
	fill.BorderSizePixel = 0
	fill.ZIndex = 2
	fill.Parent = back

	-- expire: 상하는 음식이 못쓰게 되는 때. 이런 음식은 남은 횟수 대신 상한 정도를 보여 줌
	return function(id: string, durability: number?, expire: number?)
		local item = Inventory.Items[id]
		local freshness = Inventory.GetFreshness(id, expire)
		if freshness then
			back.Visible = true
			fill.Size = UDim2.fromScale(freshness, 1)
			fill.BackgroundColor3 = if Inventory.IsRisky(id, expire) then Color3.fromRGB(248, 113, 113) else Color3.fromRGB(134, 239, 172)
			return
		end
		local full = item and item.Durability
		back.Visible = full ~= nil
		if full then
			local ratio = math.clamp((durability or full) / full, 0, 1)
			fill.Size = UDim2.fromScale(ratio, 1)
			fill.BackgroundColor3 = if ratio <= LOW then Color3.fromRGB(248, 113, 113) else Color3.fromRGB(134, 239, 172)
		end
	end
end

return DurabilityBar
