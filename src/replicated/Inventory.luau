-- ReplicatedStorage -> Inventory (ModuleScript)
-- 로컬 파일: src/replicated/Inventory.luau
--
-- 칸으로 나뉜 보관 공간. 플레이어의 가방과 수납 가구가 똑같이 사용
-- holder(플레이어 또는 가구 Model)의 속성에 저장: Capacity = 칸 수, Slot1 ~ SlotN = "아이템Id:개수" (빈칸은 "")
-- 옷은 남은 내구도까지 "아이템Id:1:내구도". 입은 옷은 플레이어 속성 "Equip_칸이름" 에 같은 형식으로 저장
-- 바꾸는 함수(Setup, Write, Add, Remove, SetEquipped)는 서버에서만 사용. 클라이언트는 읽기만 함

local ItemCatalog = require(script.Parent:WaitForChild("ItemCatalog"))
local EquipmentSlots = require(script.Parent:WaitForChild("EquipmentSlots"))

local Inventory = {}

Inventory.Items = {} -- 아이템 Id → 아이템 정보
for _, item in ItemCatalog do
	Inventory.Items[item.Id] = item
end

-- 손에 드는 장비의 종류 이름 (예: "Axe3" → "Axe"). 장비가 아니면 Id 그대로
function Inventory.GetKind(id: string): string
	local item = Inventory.Items[id]
	return if item and item.Kind then item.Kind else id
end

-- 종류와 등급으로 장비의 Id 를 만듦
function Inventory.GetGearId(kind: string, tier: number): string
	return if tier == 1 then kind else kind .. tier
end

function Inventory.GetCapacity(holder: Instance): number
	return holder:GetAttribute("Capacity") or 0
end

local function decode(value: string?): (string, number, number?)
	local id, count, durability = string.match(value or "", "^(%w+):(%d+):?(%d*)$")
	return id or "", tonumber(count) or 0, tonumber(durability)
end

local function encode(id: string, count: number, durability: number?): string
	if count <= 0 then
		return ""
	end
	return id .. ":" .. count .. (if durability then ":" .. durability else "")
end

-- 칸의 아이템 Id, 개수, 남은 내구도(옷만). 빈칸이면 "", 0
function Inventory.Read(holder: Instance, slot: number): (string, number, number?)
	return decode(holder:GetAttribute("Slot" .. slot))
end

function Inventory.Write(holder: Instance, slot: number, id: string, count: number, durability: number?)
	holder:SetAttribute("Slot" .. slot, encode(id, count, durability))
end

-- 장착 칸에 입은 옷의 Id 와 남은 내구도. 비어 있으면 "", 0
function Inventory.GetEquipped(player: Player, slotId: string): (string, number)
	local id, _, durability = decode(player:GetAttribute("Equip_" .. slotId))
	return id, durability or 0
end

function Inventory.SetEquipped(player: Player, slotId: string, id: string, durability: number)
	player:SetAttribute("Equip_" .. slotId, encode(id, if id == "" then 0 else 1, durability))
end

-- 주 스탯 값(옷은 방한). 내구도가 0 이면 효과가 없으므로 0
local function getMainStat(id: string, durability: number?): number
	local item = Inventory.Items[id]
	if not item or not item.MainStat or (durability or 0) <= 0 then
		return 0
	end
	return item[item.MainStat] or 0
end

-- 이 아이템을 장착할 칸. 빈칸이 먼저이고, 없으면 주 스탯이 가장 낮은 것과 교체 (양말은 칸이 두 개).
-- 손에 드는 장비는 빈칸이 없으면 지금 들고 있는 것과 교체 (빈손이면 위와 같음)
function Inventory.GetEquipTarget(player: Player, id: string): string?
	local item = Inventory.Items[id]
	if not item or not item.Slots then
		return nil -- 장착할 수 없는 아이템
	end
	local target, lowest = nil, math.huge
	for _, slotId in item.Slots do
		local wornId, wornDurability = Inventory.GetEquipped(player, slotId)
		local value = if wornId == "" then -1 else getMainStat(wornId, wornDurability)
		if value < lowest then
			target, lowest = slotId, value
		end
	end
	local heldSlot = player:GetAttribute("HeldSlot")
	if item.IsGear and lowest >= 0 and table.find(item.Slots, heldSlot) and Inventory.GetEquipped(player, heldSlot) ~= "" then
		return heldSlot
	end
	return target
end

-- 장착하면 지금보다 주 스탯이 높아지는지 (장착 칸이 비어 있으면 0 과 비교)
function Inventory.IsUpgrade(player: Player, id: string, durability: number?): boolean
	local target = Inventory.GetEquipTarget(player, id)
	return target ~= nil and getMainStat(id, durability) > getMainStat(Inventory.GetEquipped(player, target))
end

-- 장착한 것의 능력치 합계. 내구도가 0 이면 효과가 없고, 도구와 무기는 손에 든 것(속성 HeldSlot)만 셈
function Inventory.GetStats(player: Player): { Warmth: number, Windproof: number, Defense: number, Attack: number }
	local total = { Warmth = 0, Windproof = 0, Defense = 0, Attack = 0 }
	local heldSlot = player:GetAttribute("HeldSlot")
	for _, slot in EquipmentSlots do
		local id, durability = Inventory.GetEquipped(player, slot.Id)
		local item = Inventory.Items[id]
		if item and durability > 0 and (not item.IsGear or slot.Id == heldSlot) then
			for stat in total do
				total[stat] += item[stat] or 0
			end
		end
	end
	return total
end

-- 화면 표시용: 모든 빈 칸의 색 (진한 반투명 회색). 장비 창, 장비 막대, 가방, 가구가 함께 사용
Inventory.EmptySlotColor = Color3.fromRGB(50, 50, 52)
Inventory.EmptySlotTransparency = 0.45

-- 화면 표시용: 등급 색 (1~5등급)
Inventory.TierColors = {
	Color3.fromRGB(190, 198, 208),
	Color3.fromRGB(134, 239, 172),
	Color3.fromRGB(125, 190, 255),
	Color3.fromRGB(205, 150, 255),
	Color3.fromRGB(255, 205, 90),
}

-- 등급이 없는 아이템은 흰색
function Inventory.GetColor(item: any): Color3
	local tier = item.Tier or item.BedTier
	return if tier then Inventory.TierColors[tier] else Color3.new(1, 1, 1)
end

-- 칸 수를 정하고 모두 비움
function Inventory.Setup(holder: Instance, capacity: number)
	holder:SetAttribute("Capacity", capacity)
	for slot = 1, capacity do
		holder:SetAttribute("Slot" .. slot, "")
	end
end

-- 아이템의 총 개수
function Inventory.Count(holder: Instance, id: string): number
	local total = 0
	for slot = 1, Inventory.GetCapacity(holder) do
		local slotId, count = Inventory.Read(holder, slot)
		total += if slotId == id then count else 0
	end
	return total
end

-- 모든 아이템의 총 개수
function Inventory.CountAll(holder: Instance): number
	local total = 0
	for slot = 1, Inventory.GetCapacity(holder) do
		local _, count = Inventory.Read(holder, slot)
		total += count
	end
	return total
end

-- 한 칸에 겹칠 수 있는 개수. 공용상자처럼 속성 StackScale 이 있는 보관함은 그만큼 더 겹침 (원래 겹치는 아이템만)
local function getStack(holder: Instance, id: string): number
	if Inventory.Items[id].IsProp then
		return holder:GetAttribute("StackScale") or 0 -- 창문과 가구는 공용상자에만 들어감
	end
	local stack = Inventory.Items[id].Stack
	return if stack > 1 then stack * (holder:GetAttribute("StackScale") or 1) else stack
end

-- 넣기: 같은 아이템이 있는 칸을 먼저 채우고, 그다음 빈칸을 사용. 돌려주는 값: 자리가 없어 남은 개수.
-- durability 는 옷의 남은 내구도. 생략하면 새 옷
function Inventory.Add(holder: Instance, id: string, amount: number, durability: number?): number
	local stack = getStack(holder, id)
	durability = durability or Inventory.Items[id].Durability
	for _, target in { id, "" } do
		for slot = 1, Inventory.GetCapacity(holder) do
			if amount <= 0 then
				return 0
			end
			local slotId, count = Inventory.Read(holder, slot)
			local moved = math.min(amount, stack - count)
			if slotId == target and moved > 0 then
				Inventory.Write(holder, slot, id, count + moved, durability)
				amount -= moved
			end
		end
	end
	return amount
end

-- 이 아이템을 몇 개까지 더 넣을 수 있는지
function Inventory.GetRoom(holder: Instance, id: string): number
	local stack = getStack(holder, id)
	local room = 0
	for slot = 1, Inventory.GetCapacity(holder) do
		local slotId, count = Inventory.Read(holder, slot)
		room += if slotId == "" or slotId == id then math.max(0, stack - count) else 0 -- 시작 재료처럼 한도를 넘게 담긴 칸은 0
	end
	return room
end

-- 빼기: 뒤쪽 칸부터. 가진 개수가 충분한지는 Count 로 먼저 확인
function Inventory.Remove(holder: Instance, id: string, amount: number)
	for slot = Inventory.GetCapacity(holder), 1, -1 do
		local slotId, count = Inventory.Read(holder, slot)
		if slotId == id and amount > 0 then
			local taken = math.min(amount, count)
			Inventory.Write(holder, slot, id, count - taken)
			amount -= taken
		end
	end
end

return Inventory
