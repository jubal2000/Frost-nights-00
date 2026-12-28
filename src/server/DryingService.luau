-- ServerScriptService -> DryingService (ModuleScript)
-- 로컬 파일: src/server/DryingService.luau
--
-- 건조대(DryingRack): 힘줄, 날고기, 날생선·해산물, 가죽을 걸어 두면 아침이 GameConfig.Drying.Days 번 지난 뒤 마름
--   무엇이 되는지는 ItemCatalog 의 DriesTo, 하나를 말려서 나오는 개수는 DriesCount
--   건조대는 제작으로 만들고 다른 가구처럼 G 로 옮김 (PropService). 한 칸에 하나씩 걸리고, 걸려 있는 동안에는 상하지 않음
--   건조대 모델의 속성: Slot1 ~ SlotN(Inventory 의 칸), DryLeft칸번호(다 마를 때까지 남은 아침 수), Keep칸번호(걸 때 못쓰게 될 때까지 남아 있던 초)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))

local DryingService = {}

DryingService.Kind = "DryingRack"

-- 걸린 모습: 크기와, 마르기 전과 마른 뒤의 색
local LOOKS: { [string]: { Size: Vector3, Wet: Color3, Dried: Color3 } } = {
	Sinew = { Size = Vector3.new(0.17, 2.2, 0.17), Wet = Color3.fromRGB(240, 240, 236), Dried = Color3.fromRGB(214, 184, 132) },
	Meat = { Size = Vector3.new(0.6, 1.2, 0.25), Wet = Color3.fromRGB(178, 66, 60), Dried = Color3.fromRGB(104, 52, 36) },
	Fish = { Size = Vector3.new(0.38, 1.4, 0.2), Wet = Color3.fromRGB(116, 138, 160), Dried = Color3.fromRGB(172, 136, 92) },
	Hide = { Size = Vector3.new(0.86, 1.9, 0.08), Wet = Color3.fromRGB(178, 150, 120), Dried = Color3.fromRGB(140, 86, 46) },
}

-- 말릴 수 있는 것의 종류: 음식은 "Meat"/"Fish", 나머지는 아이템 Id. 말릴 수 없으면 nil
local function getKind(id: string): string?
	local item = Inventory.Items[id]
	return if item and item.DriesTo then item.Fresh or id else nil
end
local driedKinds: { [string]: string } = {} -- 다 마른 아이템 Id → 종류
for id, item in Inventory.Items do
	if item.DriesTo then
		driedKinds[item.DriesTo] = getKind(id) :: string
	end
end

function DryingService.IsRack(model: Instance): boolean
	return model.Name == DryingService.Kind
end

-- 아직 마르는 중인 것인지 ("모두 획득"으로는 꺼내지 않음)
function DryingService.IsWet(model: Instance, id: string): boolean
	return DryingService.IsRack(model) and getKind(id) ~= nil
end

-- 걸린 것을 칸의 내용에 맞춰 보여 줌. 조각(Strand)은 ContainerBuilder 가 미리 만들어 두고, 속성 Hang 이 매달린 위쪽 끝의 자리
function DryingService.Watch(model: Model)
	local function show(slot: number)
		local strand = model:FindFirstChild("Strand" .. slot) :: BasePart?
		if not strand then
			return
		end
		local id = Inventory.Read(model, slot)
		local wetKind = getKind(id)
		local look = LOOKS[wetKind or driedKinds[id] or ""]
		strand.Transparency = if look then 0 else 1
		if look then
			strand.Size = look.Size
			strand.Color = if wetKind then look.Wet else look.Dried
			strand.CFrame = model:GetPivot() * CFrame.new(strand:GetAttribute("Hang") :: Vector3) * CFrame.new(0, -look.Size.Y / 2, 0)
		end
	end
	for slot = 1, Inventory.GetCapacity(model) do
		show(slot)
	end
	model.AttributeChanged:Connect(function(name)
		local slot = tonumber(string.match(name, "^Slot(%d+)$"))
		if slot then
			show(slot)
		end
	end)
end

-- 가방 bagSlot 칸의 것을 빈칸에 하나씩 걺. 돌려주는 값: 안 되는 이유 (걸었으면 nil)
function DryingService.Put(player: Player, model: Model, bagSlot: number): string?
	local id, count, durability, expire = Inventory.Read(player, bagSlot)
	if count <= 0 then
		return nil
	end
	local kind = getKind(id)
	if not kind then
		return "🪢 건조대에는 힘줄, 날고기, 날생선, 가죽만 걸 수 있어요!"
	end
	local left = count
	for slot = 1, Inventory.GetCapacity(model) do
		if left > 0 and Inventory.Read(model, slot) == "" then
			model:SetAttribute("DryLeft" .. slot, GameConfig.Drying.Days[kind]) -- 새로 건 것은 처음부터 마름
			model:SetAttribute("Keep" .. slot, if expire then math.max(1, expire - workspace:GetAttribute("FoodClock")) else nil)
			Inventory.Write(model, slot, id, 1, nil, if expire then 0 else nil) -- 0: 걸려 있는 동안 상하지 않음
			left -= 1
		end
	end
	Inventory.Write(player, bagSlot, id, left, durability, expire)
	return if left > 0 then "🪢 건조대가 가득 찼어요!" else nil
end

-- slot 칸에서 꺼낸 음식이 못쓰게 되는 때. 상하지 않는 것이면 nil
function DryingService.GetExpire(model: Instance, slot: number): number?
	local item = Inventory.Items[(Inventory.Read(model, slot))]
	local keep = model:GetAttribute("Keep" .. slot)
	return if item and item.Fresh and keep then workspace:GetAttribute("FoodClock") + keep else nil
end

-- 아침마다: 건조대에 걸린 것을 하루씩 말림. 돌려주는 값: 새로 다 마른 개수
function DryingService.Age(model: Instance): number
	local done = 0
	for slot = 1, Inventory.GetCapacity(model) do
		local id = Inventory.Read(model, slot)
		if getKind(id) then
			local left = (model:GetAttribute("DryLeft" .. slot) or 1) - 1
			model:SetAttribute("DryLeft" .. slot, left)
			if left <= 0 then
				local item = Inventory.Items[id]
				Inventory.Write(model, slot, item.DriesTo, item.DriesCount or 1)
				done += 1
			end
		end
	end
	return done
end

return DryingService
