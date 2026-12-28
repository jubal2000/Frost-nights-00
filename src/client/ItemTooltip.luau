-- StarterPlayer -> StarterPlayerScripts -> ItemTooltip (ModuleScript)
-- 로컬 파일: src/client/ItemTooltip.luau
--
-- 마우스를 따라다니는 아이템 정보 패널. 장비 창과 가방 창이 함께 사용
--   Show(owner, 아이템 Id, 남은 내구도) / Hide(owner): owner 는 부른 쪽의 이름. 다른 쪽이 띄운 패널은 숨기지 않음

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local FoodEffects = require(ReplicatedStorage:WaitForChild("FoodEffects"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))
local ItemIcon = require(script.Parent:WaitForChild("ItemIcon"))
local EquipmentSlots = require(ReplicatedStorage:WaitForChild("EquipmentSlots"))

local ItemTooltip = {}

local WIDTH = 262
local SIMPLE_HEIGHT, ROW = 62, 22
local MOUSE_GAP = 18
local GRAY = Color3.fromRGB(165, 180, 200)
local RED = Color3.fromRGB(248, 113, 113)
local STATS = { -- 아이템에 있는 것만 위에서부터 나옴
	{ Id = "Attack", Name = "⚔️ 공격력" },
	{ Id = "Work", Name = "⚙️ 효율" },
	{ Id = "Range", Name = "📏 사거리" },
	{ Id = "Warmth", Name = "🔥 방한" },
	{ Id = "Windproof", Name = "🌬️ 방풍" },
	{ Id = "Defense", Name = "🛡️ 방어력" },
}

local slotNames = {}
for _, slot in EquipmentSlots do
	slotNames[slot.Id] = slot.Name
end

local gui = Instance.new("ScreenGui")
gui.Name = "ItemTooltip"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true -- 마우스 좌표와 기준을 맞춤
gui.DisplayOrder = 20
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local panel = Instance.new("Frame")
panel.BackgroundColor3 = Color3.fromRGB(10, 14, 22)
panel.BackgroundTransparency = 0.05
panel.Visible = false
panel.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 10)
corner.Parent = panel
local border = Instance.new("UIStroke")
border.Thickness = 2
border.Parent = panel

local function addText(y: number, textSize: number, alignment: Enum.TextXAlignment, parent: Instance): TextLabel
	local label = Instance.new("TextLabel")
	label.Position = UDim2.fromOffset(12, y)
	label.Size = UDim2.new(1, -24, 0, 20)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = textSize
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextXAlignment = alignment
	label.Parent = parent
	return label
end

local iconLabel = addText(8, 26, Enum.TextXAlignment.Center, panel)
iconLabel.Position = UDim2.fromOffset(8, 8)
iconLabel.Size = UDim2.fromOffset(46, 46)
local nameLabel = addText(10, 16, Enum.TextXAlignment.Left, panel)
nameLabel.Position = UDim2.fromOffset(61, 10)
nameLabel.Size = UDim2.new(1, -67, 0, 20)
local kindLabel = addText(32, 13, Enum.TextXAlignment.Left, panel)
kindLabel.TextColor3 = GRAY
kindLabel.Position = UDim2.fromOffset(61, 32)
kindLabel.Size = UDim2.new(1, -67, 0, 20)
kindLabel.TextScaled = true -- 긴 설명은 글자를 줄여 한 줄에
local kindLimit = Instance.new("UITextSizeConstraint")
kindLimit.MaxTextSize = 13
kindLimit.Parent = kindLabel

-- 옷과 장비에만 보이는 부분: 능력치와 내구도 막대. 높이는 Show 에서 정함
local details = Instance.new("Frame")
details.Size = UDim2.fromScale(1, 1)
details.BackgroundTransparency = 1
details.Parent = panel
local statRows = {}
for _, stat in STATS do
	local name = addText(0, 14, Enum.TextXAlignment.Left, details)
	name.Text = stat.Name
	statRows[stat.Id] = { Name = name, Value = addText(0, 14, Enum.TextXAlignment.Right, details) }
end
local durabilityName = addText(0, 14, Enum.TextXAlignment.Left, details)
durabilityName.Text = "🧵 내구도"
local durabilityLabel = addText(0, 14, Enum.TextXAlignment.Right, details)
local barBack = Instance.new("Frame")
barBack.Size = UDim2.new(1, -24, 0, 8)
barBack.BackgroundColor3 = Color3.fromRGB(38, 48, 64)
barBack.BorderSizePixel = 0
barBack.Parent = details
local bar = Instance.new("Frame")
bar.BorderSizePixel = 0
bar.Parent = barBack

-- 마우스 오른쪽 아래에 놓고, 화면 밖으로 나가면 왼쪽·위로 옮김
local function followMouse()
	local mouse = UserInputService:GetMouseLocation()
	local screen, size = gui.AbsoluteSize, panel.Size
	local x = mouse.X + MOUSE_GAP
	if x + size.X.Offset > screen.X then
		x = mouse.X - MOUSE_GAP - size.X.Offset
	end
	local y = math.min(mouse.Y + MOUSE_GAP, screen.Y - size.Y.Offset - 8)
	panel.Position = UDim2.fromOffset(math.max(8, x), math.max(8, y))
end
RunService.RenderStepped:Connect(function()
	if panel.Visible then
		followMouse()
	end
end)

-- 요리의 효과나 조리법이 가르쳐 주는 요리. 한 줄에 하나씩
local extraLabel = addText(58, 14, Enum.TextXAlignment.Left, panel)
extraLabel.TextYAlignment = Enum.TextYAlignment.Top
extraLabel.TextColor3 = Color3.fromRGB(134, 239, 172)
local function getExtraLines(item: any, expire: number?): { string }
	local dish = if item.Teaches then Inventory.Items[item.Teaches] else item
	local lines = FoodEffects.Describe(dish)
	if #lines > 0 then
		lines[#lines] ..= string.format(" · %d분 동안", dish.EffectSeconds // 60)
	end
	if item.Hunger and item.Vitamin then -- 괴혈병을 막는 음식 (ScurvyService)
		table.insert(lines, string.format("🍊 비타민 +%d", item.Vitamin))
	elseif item.IsMeat then
		table.insert(lines, "🍊 비타민 감소")
	end
	local freshness, days = Inventory.GetFreshness(item.Id, expire)
	if freshness == 0 then
		return { "🤢 못쓰게됨 · 버리기만 가능" }
	elseif freshness then
		table.insert(lines, string.format("🕒 내구도 %d%% · %.1f일 남음", math.ceil(freshness * 100), math.max(0.1, days)))
		if Inventory.IsRisky(item.Id, expire) then
			table.insert(lines, "⚠️ 상해서 식중독 위험")
		end
	end
	if item.DriesTo and not item.IsWet then
		table.insert(lines, "🪢 건조대에 걸면 " .. Inventory.Items[item.DriesTo].Name)
	end
	if item.Teaches then
		table.insert(lines, 1, string.format("%s %s · 포만감 +%d", dish.Icon, dish.Name, dish.Hunger))
	end
	return lines
end

local currentOwner: string? = nil

function ItemTooltip.Hide(owner: string)
	if currentOwner == owner then
		currentOwner = nil
		panel.Visible = false
	end
end

-- count: 그 칸에 든 개수 (그림이 개수에 따라 다른 것이 있음), expire: 음식이 못쓰게 되는 때
function ItemTooltip.Show(owner: string, id: string, durability: number?, count: number?, expire: number?)
	local item = Inventory.Items[id]
	if not item then
		ItemTooltip.Hide(owner) -- 빈칸
		return
	end
	currentOwner = owner
	local isEquipment = item.Slots ~= nil and not item.IsWaist -- 허리에 차는 것은 능력치와 내구도가 없음
	local color = Inventory.GetColor(item)
	ItemIcon.Set(iconLabel, id, item.Icon, count)
	nameLabel.Text = item.Name
	nameLabel.TextColor3 = color
	border.Color = if item.Tier or item.BedTier then color else GRAY
	details.Visible = isEquipment
	local height = SIMPLE_HEIGHT

	if isEquipment then
		local places = {}
		for _, slotId in item.Slots do
			table.insert(places, slotNames[slotId])
		end
		local slotText = table.concat(places, ", ")
		kindLabel.Text = if item.IsGear
			then string.format("%d등급 · 손에 들 때 효과", item.Tier)
			elseif item.Quality then string.format("수제 · 성능 %.1f등급 · %s", item.Quality, slotText)
			else string.format("%d등급 · %s", item.Tier, slotText)
		local left = durability or 0
		local isWornOut = left <= 0
		local y = 60
		for _, stat in STATS do
			local row, value = statRows[stat.Id], item[stat.Id]
			row.Name.Visible, row.Value.Visible = value ~= nil, value ~= nil
			if value then
				if stat.Id == "Range" then
					value = SkillCatalog.GetRange(Players.LocalPlayer, item) -- 활은 내 활사격 레벨이 더해진 사거리
				end
				row.Name.Position, row.Value.Position = UDim2.fromOffset(12, y), UDim2.fromOffset(12, y)
				row.Value.Text = if stat.Id == "Work" then string.format("%d%%", math.round(value * 100)) elseif stat.Id == "Defense" then tostring(value) .. "%" else tostring(value)
				row.Value.TextColor3 = if isWornOut then GRAY else Color3.new(1, 1, 1)
				y += ROW
			end
		end
		durabilityName.Position, durabilityLabel.Position = UDim2.fromOffset(12, y + 4), UDim2.fromOffset(12, y + 4)
		barBack.Position = UDim2.fromOffset(12, y + 30)
		height = y + 52
		local ratio = math.clamp(left / item.Durability, 0, 1)
		durabilityLabel.Text = if isWornOut then "0 (효과 없음)" else string.format("%d / %d", left, item.Durability)
		durabilityLabel.TextColor3 = if ratio <= 0.25 then RED else Color3.new(1, 1, 1)
		bar.Size = UDim2.fromScale(ratio, 1)
		bar.BackgroundColor3 = if ratio <= 0.25 then RED else Color3.fromRGB(134, 239, 172)
	else
		kindLabel.Text = if item.BagSlots then string.format(if item.Slots[1] == "Back" then "등에 메면 가방 +%d칸" else "허리에 차면 가방 +%d칸", item.BagSlots)
			elseif item.IsHolster then "허리에 차면 권총 칸 +1"
			elseif item.Teaches then (if Players.LocalPlayer:GetAttribute("Recipe_" .. item.Teaches) then "이미 배운 요리 · 동료에게 주세요" else "고급요리 · 읽으면 배우고 사라짐")
			elseif item.IsSewTool then string.format("수선 재료 절반 · 내구도 %d / %d", durability or item.Durability, item.Durability)
			elseif item.IsCookTool then "요리 도구 · 요리해도 줄지 않음"
			elseif item.Uses
			then string.format("%s · %d / %d회 남음", if item.Hunger then "포만감 +" .. item.Hunger else item.Uses, durability or 0, item.Durability)
			elseif item.BedTier then string.format("%d등급 · 누우면 +%d°C · 눌러서 들기", item.BedTier, item.BedWarmth)
			elseif item.IsWet then "건조대에 걸어 말려야 쓸 수 있음"
			elseif item.IsProp then "누르면 두 손으로 들기"
			elseif item.FishingBonus then string.format("화려한 상자 · 낚시 +%d레벨", item.FishingBonus)
			elseif item.Cures or item.Heal or item.Energy or (item.Vitamin and not item.Hunger) then string.format("%s · 한 칸에 최대 %d개", item.UseText, item.Stack)
			elseif item.IsRaw then string.format("포만감 +%d · ⚠️ 감염 주의", item.Hunger)
			elseif item.IsHeated then string.format("포만감 +%d · 데우면 +%d", item.Hunger, Inventory.Items[item.CooksTo].Hunger)
			elseif item.FoodEnergy then string.format("포만감 +%d · 기력 +%d", item.Hunger, item.FoodEnergy)
			elseif item.Hunger then string.format("포만감 +%d · 한 칸에 최대 %d개", item.Hunger, item.Stack)
			else string.format("한 칸에 최대 %d개", item.Stack)
	end
	local lines = getExtraLines(item, expire)
	extraLabel.Visible = #lines > 0
	if #lines > 0 then
		extraLabel.Text = table.concat(lines, "\n")
		extraLabel.Size = UDim2.new(1, -24, 0, #lines * 18)
		height += #lines * 18 + 6
	end
	panel.Size = UDim2.fromOffset(WIDTH, height)
	followMouse()
	panel.Visible = true
end

return ItemTooltip
