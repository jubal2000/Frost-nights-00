-- StarterPlayer -> StarterPlayerScripts -> SkillUI (LocalScript)
-- 로컬 파일: src/client/SkillUI.client.luau
--
-- 스킬 창: K 키 또는 "스킬" 버튼으로 열고 닫음. "제작" 버튼은 제작 탭을 바로 열고, "건설" 버튼은 건축 모드(BuildUI)를 켜고 끔 (표시와 요청만. 판단은 서버)
--   탭 세 개: 스킬(레벨·효과·사용 버튼) / 제작(제작기술) / 재봉(옷 수선과 제작)
--   직접 쓰는 스킬은 창을 열지 않고 단축키로도 사용 (SkillCatalog 의 Key)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local EquipmentSlots = require(ReplicatedStorage:WaitForChild("EquipmentSlots"))
local RecipeCatalog = require(ReplicatedStorage:WaitForChild("RecipeCatalog"))
local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))

local BACKGROUND = Color3.fromRGB(18, 24, 34)
local ROW_COLOR = Color3.fromRGB(38, 48, 64)
local BUTTON_COLOR = Color3.fromRGB(46, 125, 80)
local GRAY = Color3.fromRGB(165, 180, 200)
local WHITE = Color3.new(1, 1, 1)
local PANEL = Vector2.new(640, 470)
local ROW_HEIGHT = 62

local gui = Instance.new("ScreenGui")
gui.Name = "SkillUI"
gui.ResetOnSpawn = false
gui.DisplayOrder = 6
gui.Parent = player:WaitForChild("PlayerGui")

local function addCorner(instance: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local function addText(className: string, position: UDim2, size: UDim2, textSize: number, text: string, parent: Instance)
	local label = Instance.new(className)
	label.Position = position
	label.Size = size
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = textSize
	label.TextColor3 = WHITE
	label.Text = text
	label.Parent = parent
	return label
end

-- 오른쪽 아래의 버튼. 왼쪽부터 스킬, 장비(EquipmentUI), 건설, 제작
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local bottom = if isTouch then -190 else -16
local function addOpenButton(x: number, text: string)
	local button = addText("TextButton", UDim2.new(1, x, 1, bottom), UDim2.fromOffset(96, 88), 15, text, gui)
	button.AnchorPoint = Vector2.new(1, 1)
	button.BackgroundColor3 = BACKGROUND
	button.BackgroundTransparency = 0.3
	addCorner(button, 10)
	return button
end
local openButton = addOpenButton(-328, if isTouch then "⭐\n스킬" else "⭐\n스킬 (K)")
local buildButton = addOpenButton(-120, if isTouch then "🏗️\n건설" else "🏗️\n건설 (X)")
local craftButton = addOpenButton(-16, "🛠️\n제작")

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(PANEL.X, PANEL.Y)
panel.BackgroundColor3 = BACKGROUND
panel.BackgroundTransparency = 0.1
panel.Active = true
panel.Visible = false
panel.Parent = gui
addCorner(panel, 14)
local scale = Instance.new("UIScale")
scale.Parent = panel
local function fitScreen()
	scale.Scale = math.clamp(math.min(gui.AbsoluteSize.X / (PANEL.X + 24), gui.AbsoluteSize.Y / (PANEL.Y + 24)), 0.3, 1)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)
fitScreen()
local closeButton = addText("TextButton", UDim2.new(1, -46, 0, 8), UDim2.fromOffset(36, 36), 20, "X", panel)

local list = Instance.new("ScrollingFrame")
list.Position = UDim2.fromOffset(14, 56)
list.Size = UDim2.new(1, -28, 1, -70)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 6
list.CanvasSize = UDim2.new()
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.ScrollingDirection = Enum.ScrollingDirection.Y
list.Parent = panel
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 6)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = list

local rows: { GuiObject } = {}
local function addRow(icon: string, title: string, titleColor: Color3, text: string): Frame
	local row = Instance.new("Frame")
	row.LayoutOrder = #rows
	row.Size = UDim2.new(1, -10, 0, ROW_HEIGHT)
	row.BackgroundColor3 = ROW_COLOR
	row.Parent = list
	addCorner(row, 10)
	addText("TextLabel", UDim2.fromOffset(4, 0), UDim2.new(0, 50, 1, 0), 26, icon, row)
	local titleLabel = addText("TextLabel", UDim2.fromOffset(58, 8), UDim2.new(1, -190, 0, 20), 16, title, row)
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextColor3 = titleColor
	local textLabel = addText("TextLabel", UDim2.fromOffset(58, 30), UDim2.new(1, -190, 0, 18), 13, text, row)
	textLabel.TextXAlignment = Enum.TextXAlignment.Left
	textLabel.TextTruncate = Enum.TextTruncate.AtEnd
	textLabel.TextColor3 = GRAY
	table.insert(rows, row)
	return row
end

local function isCrafting(): boolean
	return (player:GetAttribute("CraftName") or "") ~= ""
end

local function addButton(row: Frame, text: string, enabled: boolean, onClick: () -> ())
	local button = addText("TextButton", UDim2.new(1, -124, 0.5, -18), UDim2.fromOffset(112, 36), 14, text, row)
	button.BackgroundTransparency = 0
	button.BackgroundColor3 = if enabled then BUTTON_COLOR else Color3.fromRGB(54, 62, 76)
	button.TextTransparency = if enabled then 0 else 0.4
	button.AutoButtonColor = enabled
	addCorner(button, 8)
	button.Activated:Connect(function()
		if enabled then
			onClick()
		end
	end)
end

local function close()
	player:SetAttribute("OpenWindow", "")
end

local function useSkill(id: string)
	if id == "Build" then
		player:SetAttribute("BuildMode", player:GetAttribute("BuildMode") ~= true) -- 건축 모드 켜고 끄기 (BuildUI)
		return
	end
	PlayerAction:FireServer("UseSkill", id)
end

-- 탭: 스킬
local function drawSkills()
	for _, skill in SkillCatalog.List do
		local level = SkillCatalog.GetLevel(player, skill.Id)
		local isMax = level >= SkillCatalog.MaxLevel
		local uses = player:GetAttribute("SkillUses_" .. skill.Id) or 0
		local needed = SkillCatalog.GetUsesNeeded(level)
		local progress = if isMax then "최고 레벨" else string.format("%d / %d번", uses, needed)
		local row = addRow(skill.Icon, string.format("%s  Lv.%d   %s", skill.Name, level, progress), WHITE, skill.Describe(level))
		local back = Instance.new("Frame")
		back.Position = UDim2.new(0, 58, 1, -10)
		back.Size = UDim2.new(1, -190, 0, 4)
		back.BackgroundColor3 = BACKGROUND
		back.BorderSizePixel = 0
		back.Parent = row
		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(if isMax then 1 else uses / needed, 1)
		fill.BackgroundColor3 = Color3.fromRGB(253, 224, 71)
		fill.BorderSizePixel = 0
		fill.Parent = back
		if skill.Action then
			addButton(row, if isTouch then skill.Action else string.format("%s (%s)", skill.Action, skill.Key), true, function()
				close() -- 결과가 보이게 창을 닫음
				useSkill(skill.Id)
			end)
		end
	end
end

-- 탭: 제작, 재봉
local function describeCost(cost: { any }): (string, boolean)
	local parts, enough = {}, true
	for _, entry in cost do
		local item, have = Inventory.Items[entry[1]], Inventory.Count(player, entry[1])
		table.insert(parts, string.format("%s %s %d/%d", item.Icon, item.Name, have, entry[2]))
		enough = enough and have >= entry[2]
	end
	return table.concat(parts, "   "), enough
end

-- 만들 수 있는 순서: 바로 만들 수 있는 것 → 재료가 덜 모자란 것 → 레벨이 모자란 것(낮은 레벨부터)
local function sortRecipes(skillId: string, level: number): { any }
	local entries = {}
	for index, recipe in RecipeCatalog.List do
		if recipe.Skill ~= skillId then
			continue
		end
		local needed, missing = 0, 0
		for _, entry in recipe.Cost do
			needed += entry[2]
			missing += math.max(0, entry[2] - Inventory.Count(player, entry[1]))
		end
		local rank = if level < recipe.Level then 100 + recipe.Level else missing / needed -- 0 이면 바로 만들 수 있음
		table.insert(entries, { Recipe = recipe, Rank = rank, Index = index })
	end
	table.sort(entries, function(a, b)
		if a.Rank ~= b.Rank then
			return a.Rank < b.Rank
		end
		return a.Index < b.Index -- 같으면 제작법 목록의 순서대로
	end)
	return entries
end

local function drawRecipes(skillId: string)
	local level = SkillCatalog.GetLevel(player, skillId)
	for _, entry in sortRecipes(skillId, level) do
		local recipe = entry.Recipe
		if level < recipe.Level then
			if skillId == "Craft" then -- 옷은 종류가 많아서 만들 수 있는 등급만 보여 줌
				addButton(addRow(recipe.Icon, recipe.Name, GRAY, "🔒 제작기술 레벨이 더 필요해요"), string.format("Lv.%d 필요", recipe.Level), false, function() end)
			end
			continue
		end
		local costText, enough = describeCost(recipe.Cost)
		local chance = math.round(SkillCatalog.GetCraftChance(level, recipe.Level) * 100)
		local title = string.format("%s%s   성공률 %d%%", recipe.Name, if recipe.Count > 1 then " x" .. recipe.Count else "", chance)
		local color = if recipe.Tier then Inventory.TierColors[recipe.Tier] else WHITE
		addButton(addRow(recipe.Icon, title, color, costText), "만들기", enough and not isCrafting(), function()
			PlayerAction:FireServer("Craft", recipe.Id)
		end)
	end
end

local function drawRepairs()
	local costText, enough = describeCost(RecipeCatalog.RepairCost)
	local function addRepair(place: string, key: any, id: string, durability: number, where: string)
		local item = Inventory.Items[id]
		if not item or not item.Tier or durability >= item.Durability then
			return
		end
		local title = string.format("%s (%s)   내구도 %d / %d", item.Name, where, durability, item.Durability)
		addButton(addRow(item.Icon, title, Inventory.TierColors[item.Tier], costText), "수선", enough and not isCrafting(), function()
			PlayerAction:FireServer("Repair", place, key)
		end)
	end
	for _, slot in EquipmentSlots do
		local id, durability = Inventory.GetEquipped(player, slot.Id)
		addRepair("Equip", slot.Id, id, durability, "입은 옷")
	end
	for slot = 1, Inventory.GetCapacity(player) do
		local id, _, durability = Inventory.Read(player, slot)
		addRepair("Bag", slot, id, durability or 0, "가방")
	end
end

local currentTab = "Skills"
local tabButtons = {}
local function refresh()
	for _, row in rows do
		row:Destroy()
	end
	table.clear(rows)
	for id, button in tabButtons do
		button.BackgroundColor3 = if id == currentTab then Color3.fromRGB(74, 98, 132) else ROW_COLOR
	end
	if currentTab == "Skills" then
		drawSkills()
	elseif currentTab == "Craft" then
		drawRecipes("Craft")
	else
		drawRepairs()
		drawRecipes("Sew")
	end
end

for index, tab in { { "Skills", "⭐ 스킬" }, { "Craft", "🛠️ 제작" }, { "Sew", "🧵 재봉" } } do
	local button = addText("TextButton", UDim2.fromOffset(14 + (index - 1) * 122, 10), UDim2.fromOffset(114, 36), 16, tab[2], panel)
	button.BackgroundTransparency = 0
	addCorner(button, 8)
	button.Activated:Connect(function()
		currentTab = tab[1]
		list.CanvasPosition = Vector2.zero
		refresh()
	end)
	tabButtons[tab[1]] = button
end

-- 가방, 입은 옷, 스킬이 바뀌면 다시 그림. 한꺼번에 여러 개 바뀌어도 한 번만
local refreshQueued = false
player.AttributeChanged:Connect(function(attribute)
	local isRelated = string.match(attribute, "^Slot%d") or string.match(attribute, "^Skill") or attribute == "CraftName"
		or (string.match(attribute, "^Equip_") and not string.match(attribute, "^Equip_Gear")) -- 타는 횃불 때문에 매초 다시 그리지 않게
	if not panel.Visible or refreshQueued or not isRelated then
		return
	end
	refreshQueued = true
	task.defer(function()
		refreshQueued = false
		refresh()
	end)
end)

-- 창을 그 탭으로 열기. 이미 그 탭이 열려 있으면 닫음
local function toggleTab(tab: string)
	if panel.Visible and currentTab == tab then
		close()
		return
	end
	currentTab = tab
	list.CanvasPosition = Vector2.zero
	if panel.Visible then
		refresh()
	else
		player:SetAttribute("OpenWindow", "Skills")
	end
end
local function toggle()
	if panel.Visible then
		close()
	else
		toggleTab("Skills")
	end
end
player:GetAttributeChangedSignal("OpenWindow"):Connect(function()
	panel.Visible = player:GetAttribute("OpenWindow") == "Skills"
	if panel.Visible then
		refresh()
	end
end)
openButton.Activated:Connect(toggle)
craftButton.Activated:Connect(function()
	toggleTab("Craft")
end)
buildButton.Activated:Connect(function()
	close() -- 창이 열려 있으면 건축 모드가 바로 꺼지므로 먼저 닫음
	useSkill("Build")
end)
player:GetAttributeChangedSignal("BuildMode"):Connect(function()
	buildButton.BackgroundColor3 = if player:GetAttribute("BuildMode") then Color3.fromRGB(180, 120, 40) else BACKGROUND
end)
closeButton.Activated:Connect(close)
UserInputService.InputBegan:Connect(function(input, typing)
	if typing then
		return
	end
	if input.KeyCode == Enum.KeyCode.K then
		toggle()
		return
	end
	for _, skill in SkillCatalog.List do
		if skill.Key and input.KeyCode == Enum.KeyCode[skill.Key] then
			useSkill(skill.Id)
		end
	end
end)
