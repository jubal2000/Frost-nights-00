-- ReplicatedStorage -> Inventory (ModuleScript)
-- 로컬 파일: src/replicated/Inventory.luau
--
-- 칸으로 나뉜 보관 공간. 플레이어의 가방과 수납 가구가 똑같이 사용
-- holder(플레이어 또는 가구 Model)의 속성에 저장: Capacity = 칸 수, Slot1 ~ SlotN = "아이템Id:개수" (빈칸은 "")
-- 옷은 남은 내구도까지 "아이템Id:1:내구도". 입은 옷은 플레이어 속성 "Equip_칸이름" 에 같은 형식으로 저장
-- 상하는 음식(ItemCatalog 의 Fresh)은 못쓰게 되는 때까지 "아이템Id:개수:내구도:때". 내구도가 없으면 "Meat:3::1500"
--   때는 Workspace 속성 FoodClock(사람이 있을 때만 가는 시계, SpoilService) 기준. 0 이면 건조대에 걸려 있어서 상하지 않음
-- 바꾸는 함수(Setup, Write, Add, Remove, Sort, SetEquipped)는 서버에서만 사용. 클라이언트는 읽기만 함

local ItemCatalog = require(script.Parent:WaitForChild("ItemCatalog"))
local EquipmentSlots = require(script.Parent:WaitForChild("EquipmentSlots"))

local Inventory = {}

Inventory.Items = {} -- 아이템 Id → 아이템 정보
local order: { [string]: number } = {} -- 아이템 Id → 목록에서의 순서 (정돈할 때 씀)
for index, item in ItemCatalog do
	Inventory.Items[item.Id] = item
	order[item.Id] = index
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

-- 돌려주는 값: Id, 개수, 내구도, 못쓰게 되는 때
local function decode(value: string?): (string, number, number?, number?)
	local id, count, durability, expire = string.match(value or "", "^(%w+):(%d+):?(%d*):?(%d*)$")
	return id or "", tonumber(count) or 0, tonumber(durability), tonumber(expire)
end

local function encode(id: string, count: number, durability: number?, expire: number?): string
	if count <= 0 then
		return ""
	end
	local item = Inventory.Items[id]
	local wear = if durability and item and item.Durability then ":" .. durability else ""
	if item and item.Fresh and expire then
		return string.format("%s:%d%s:%d", id, count, if wear == "" then ":" else wear, math.max(0, math.round(expire)))
	end
	return id .. ":" .. count .. wear
end

-- 상하는 음식 ----------------------------------------------------------------
-- 지금부터 새 음식이 못쓰게 되는 때. 상하지 않는 아이템이면 nil
function Inventory.GetNewExpire(id: string): number?
	local fresh = Inventory.Items[id].Fresh
	return if fresh then (workspace:GetAttribute("FoodClock") or 0) + (workspace:GetAttribute("Fresh" .. fresh) or 1) else nil
end

-- 음식의 남은 내구도 (0~1) 와 남은 날. 상하지 않는 아이템이거나 건조대에 걸려 있으면 nil
function Inventory.GetFreshness(id: string, expire: number?): (number?, number)
	local item = Inventory.Items[id]
	if not item or not item.Fresh or not expire or expire == 0 then
		return nil, 0
	end
	local left = math.max(0, expire - (workspace:GetAttribute("FoodClock") or 0))
	return math.min(1, left / (workspace:GetAttribute("Fresh" .. item.Fresh) or 1)), left / (workspace:GetAttribute("FreshDay") or 1)
end

-- 못쓰게 된 음식인지. 버리는 것 말고는 아무것도 할 수 없음
function Inventory.IsSpoiled(id: string, expire: number?): boolean
	return Inventory.GetFreshness(id, expire) == 0
end

-- 먹으면 식중독에 걸릴 수 있는지
function Inventory.IsRisky(id: string, expire: number?): boolean
	local ratio = Inventory.GetFreshness(id, expire)
	return ratio ~= nil and ratio <= (workspace:GetAttribute("PoisonBelow") or 0)
end

-- 칸의 아이템 Id, 개수, 남은 내구도(옷과 나눠 쓰는 것만), 못쓰게 되는 때(상하는 음식만). 빈칸이면 "", 0
function Inventory.Read(holder: Instance, slot: number): (string, number, number?, number?)
	return decode(holder:GetAttribute("Slot" .. slot))
end

-- expire 를 생략하면 같은 음식의 개수만 바꿀 때는 그대로 두고, 새로 담을 때는 새 음식
function Inventory.Write(holder: Instance, slot: number, id: string, count: number, durability: number?, expire: number?)
	if count > 0 and not expire and Inventory.Items[id].Fresh then
		local oldId, _, _, oldExpire = Inventory.Read(holder, slot)
		expire = if oldId == id and oldExpire then oldExpire else Inventory.GetNewExpire(id)
	end
	holder:SetAttribute("Slot" .. slot, encode(id, count, durability, expire))
end

-- 가방에서 먹을 칸을 고름: 상하지 않은 것부터, 그중에서는 이미 뜯어서 조금 남은 것부터. 못쓰게 된 것은 고르지 않음
-- 돌려주는 값: 칸 번호(없으면 nil), 식중독 위험이 있는지
function Inventory.FindFood(player: Player, id: string): (number?, boolean)
	local best, isRisky, fewest = nil, true, math.huge
	for slot = 1, Inventory.GetCapacity(player) do
		local slotId, _, left, expire = Inventory.Read(player, slot)
		if slotId ~= id or player:GetAttribute("Using" .. slot) or Inventory.IsSpoiled(id, expire) then
			continue
		end
		local risky = Inventory.IsRisky(id, expire)
		if not best or (isRisky and not risky) or (risky == isRisky and (left or 1) < fewest) then
			best, isRisky, fewest = slot, risky, left or 1
		end
	end
	return best, best ~= nil and isRisky
end

-- 장착 칸에 입은 옷의 Id 와 남은 내구도. 비어 있으면 "", 0
function Inventory.GetEquipped(player: Player, slotId: string): (string, number)
	local id, _, durability = decode(player:GetAttribute("Equip_" .. slotId))
	return id, durability or 0
end

function Inventory.SetEquipped(player: Player, slotId: string, id: string, durability: number)
	player:SetAttribute("Equip_" .. slotId, encode(id, if id == "" then 0 else 1, durability))
end

-- 허리에 이것을 차고 있으면 그 칸의 Id. field: ItemCatalog 의 "BagSlots" 또는 "IsHolster"
function Inventory.FindWaist(player: Player, field: string): string?
	for _, slotId in { "Waist1", "Waist2" } do
		local item = Inventory.Items[(Inventory.GetEquipped(player, slotId))]
		if item and item[field] then
			return slotId
		end
	end
	return nil
end

-- 지금 쓸 수 있는 장착 칸인지. 권총집(Gear4)은 홀스터를 찼을 때만 있음
function Inventory.HasSlot(player: Player, slotId: string): boolean
	return slotId ~= "Gear4" or Inventory.FindWaist(player, "IsHolster") ~= nil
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
		if not Inventory.HasSlot(player, slotId) then
			continue
		end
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

-- 아이템의 총 개수. 못쓰게 된 음식은 재료로도 쓸 수 없으므로 세지 않음
function Inventory.Count(holder: Instance, id: string): number
	local total = 0
	for slot = 1, Inventory.GetCapacity(holder) do
		local slotId, count, _, expire = Inventory.Read(holder, slot)
		total += if slotId == id and not Inventory.IsSpoiled(id, expire) then count else 0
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
-- durability 는 옷의 남은 내구도. 생략하면 새 옷. expire 는 음식이 못쓰게 되는 때. 생략하면 새 음식
-- 오래된 음식과 새 음식을 겹치면 내구도는 개수만큼 평균이 됨. 못쓰게 된 것은 멀쩡한 것과 겹치지 않음
function Inventory.Add(holder: Instance, id: string, amount: number, durability: number?, expire: number?): number
	local stack = getStack(holder, id)
	durability = durability or Inventory.Items[id].Durability
	expire = expire or Inventory.GetNewExpire(id)
	for _, target in { id, "" } do
		for slot = 1, Inventory.GetCapacity(holder) do
			if amount <= 0 then
				return 0
			end
			local slotId, count, _, oldExpire = Inventory.Read(holder, slot)
			local moved = math.min(amount, stack - count)
			if slotId == target and moved > 0 and (slotId == "" or Inventory.IsSpoiled(id, oldExpire) == Inventory.IsSpoiled(id, expire)) then
				local mixed = if expire and oldExpire then (expire * moved + oldExpire * count) / (moved + count) else expire
				Inventory.Write(holder, slot, id, count + moved, durability, mixed)
				amount -= moved
			end
		end
	end
	return amount
end

-- 정돈: 나뉘어 있는 같은 아이템을 한 칸에 모으고, 아이템 목록의 순서대로 앞 칸부터 채움. 빈칸은 뒤로 감
-- 내구도나 남은 횟수가 있는 것은 합치지 않고 많이 남은 것부터 놓음. 시작 재료처럼 한도를 넘게 담긴 칸은 나누지 않음
function Inventory.Sort(holder: Instance)
	local entries: { { Id: string, Count: number, Durability: number?, Expire: number? } } = {}
	local foods: { [string]: { { Count: number, Expire: number } } } = {} -- 합칠 음식. 내구도가 비슷한 것끼리 모음
	local loose: { [string]: number } = {} -- 합칠 아이템의 개수
	local capacity = Inventory.GetCapacity(holder)
	for slot = 1, capacity do
		local id, count, durability, expire = Inventory.Read(holder, slot)
		if id == "" then
			continue
		elseif durability or not order[id] or count >= getStack(holder, id) then
			table.insert(entries, { Id = id, Count = count, Durability = durability, Expire = expire })
		elseif expire then
			foods[id] = foods[id] or {}
			table.insert(foods[id], { Count = count, Expire = expire })
		else
			loose[id] = (loose[id] or 0) + count
		end
	end
	for id, total in loose do
		local stack = getStack(holder, id)
		while total > 0 do
			table.insert(entries, { Id = id, Count = math.min(total, stack), Durability = nil })
			total -= stack
		end
	end
	for id, piles in foods do
		table.sort(piles, function(a, b)
			return a.Expire < b.Expire
		end)
		local stack = getStack(holder, id)
		local current: any = nil -- 지금 채우는 칸
		for _, pile in piles do
			while pile.Count > 0 do
				if not current or current.Count >= stack or Inventory.IsSpoiled(id, current.Expire) ~= Inventory.IsSpoiled(id, pile.Expire) then
					current = { Id = id, Count = 0, Expire = 0 }
					table.insert(entries, current)
				end
				local moved = math.min(pile.Count, stack - current.Count)
				current.Expire = (current.Expire * current.Count + pile.Expire * moved) / (current.Count + moved)
				current.Count += moved
				pile.Count -= moved
			end
		end
	end
	table.sort(entries, function(a, b)
		if a.Id ~= b.Id then
			return (order[a.Id] or math.huge) < (order[b.Id] or math.huge)
		elseif a.Count ~= b.Count then
			return a.Count > b.Count
		elseif a.Durability ~= b.Durability then
			return (a.Durability or 0) > (b.Durability or 0)
		end
		return (a.Expire or 0) > (b.Expire or 0)
	end)
	for slot = 1, capacity do
		local entry = entries[slot]
		Inventory.Write(holder, slot, if entry then entry.Id else "", if entry then entry.Count else 0, if entry then entry.Durability else nil, if entry then entry.Expire else nil)
	end
end

-- 이 아이템을 몇 개까지 더 넣을 수 있는지
function Inventory.GetRoom(holder: Instance, id: string): number
	local stack = getStack(holder, id)
	local room = 0
	for slot = 1, Inventory.GetCapacity(holder) do
		local slotId, count, _, expire = Inventory.Read(holder, slot)
		room += if slotId == "" or (slotId == id and not Inventory.IsSpoiled(id, expire)) then math.max(0, stack - count) else 0 -- 시작 재료처럼 한도를 넘게 담긴 칸은 0
	end
	return room
end

-- 빼기: 뒤쪽 칸부터. 못쓰게 된 음식은 건너뜀. 가진 개수가 충분한지는 Count 로 먼저 확인
function Inventory.Remove(holder: Instance, id: string, amount: number)
	for slot = Inventory.GetCapacity(holder), 1, -1 do
		local slotId, count, _, expire = Inventory.Read(holder, slot)
		if slotId == id and amount > 0 and not Inventory.IsSpoiled(id, expire) then
			local taken = math.min(amount, count)
			Inventory.Write(holder, slot, id, count - taken)
			amount -= taken
		end
	end
end

return Inventory
