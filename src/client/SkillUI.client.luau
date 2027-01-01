-- StarterPlayer -> StarterPlayerScripts -> SkillUI (LocalScript)
-- 로컬 파일: src/client/SkillUI.client.luau
--
-- 스킬 창: K 키 또는 "스킬" 버튼으로 열고 닫음. "제작"과 "재봉" 버튼은 그 탭을 바로 열고, 건축 모드(BuildUI)는 장비 칸 왼쪽의 단축 버튼으로도 켬 (표시와 요청만. 판단은 서버)
--   "만들기"를 누르면 몇 번 만들지 고르는 창(AmountPanel)이 나옴
--   탭 네 개: 스킬(레벨·효과·사용 버튼) / 제작(제작기술) / 재봉(옷 수선과 제작) / 요리(항상 성공. 대부분 불 옆에서)
--   다른 화면에서 속성 SkillTab 에 탭 이름을 적으면 그 탭을 엶 (불 메뉴의 요리하기)
--   스킬의 별표를 켜면 장비 칸 왼쪽에 단축 버튼이 나옴 (SkillShortcuts)
--   직접 쓰는 스킬은 창을 열지 않고 단축키로도 사용 (SkillCatalog 의 Key)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local FoodEffects = require(ReplicatedStorage:WaitForChild("FoodEffects"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local AmountPanel = require(script.Parent:WaitForChild("AmountPanel")) -- 몇 개 만들지 고르는 팝업
local ButtonLock = require(script.Parent:WaitForChild("ButtonLock"))
local GuideTarget = require(script.Parent:WaitForChild("GuideTarget")) -- 임무의 버튼 안내가 가리킬 이름표
local MenuButtons = require(script.Parent:WaitForChild("MenuButtons")) -- 오른쪽 아래 버튼 묶음의 크기와 자리
local ItemIcon = require(script.Parent:WaitForChild("ItemIcon"))
local EquipmentSlots = require(ReplicatedStorage:WaitForChild("EquipmentSlots"))
local RecipeCatalog = require(ReplicatedStorage:WaitForChild("RecipeCatalog"))
local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))
local SkillShortcuts = require(script.Parent:WaitForChild("SkillShortcuts")) -- 장비 칸 왼쪽의 단축 버튼
local MissionReveal = require(script.Parent:WaitForChild("MissionReveal")) -- 임무에서 아직 배우지 않은 것은 감춤

local BACKGROUND = Color3.fromRGB(18, 24, 34)
local ROW_COLOR = Color3.fromRGB(38, 48, 64)
local BUTTON_COLOR = Color3.fromRGB(46, 125, 80)
local REPAIR_COLOR = Color3.fromRGB(48, 108, 190) -- 수선 버튼 (만들기의 초록과 구분)
local DISABLED_COLOR = Color3.fromRGB(54, 62, 76)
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

-- 오른쪽 아래의 버튼 (자리와 모양은 MenuButtons. 장비와 가방 버튼은 EquipmentUI 와 InventoryUI 가 만듦)
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local function addOpenButton(id: string, icon: string, name: string, key: string?)
	local button = addText("TextButton", UDim2.new(), UDim2.new(), 12, "", gui)
	MenuButtons.Place(button, id, icon, name, key)
	return button
end
local openButton = addOpenButton("Skills", "⭐", "스킬", "K")
local craftButton = addOpenButton("Craft", "🛠️", "제작", "N")
local sewButton = addOpenButton("Sew", "🧵", "재봉")
GuideTarget.Set(openButton, "OpenSkills")
GuideTarget.Set(craftButton, "OpenCraft")
ButtonLock.Add(openButton, "OpenSkills") -- 임무 중에는 필요한 단계에서만 누를 수 있음
ButtonLock.Add(craftButton, "OpenCraft")
ButtonLock.Add(sewButton, "Tab:Sew")
MissionReveal.Add(openButton, "Skills", "OpenSkills")
MissionReveal.Add(craftButton, "Craft", "OpenCraft")
MissionReveal.Add(sewButton, "Sew", "Tab:Sew")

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
-- itemId: 아이템의 줄이면 그 Id. 이미지가 있으면 이모지(icon) 대신 보여 줌. note: 셋째 줄 (있으면 줄이 높아짐)
local function addRow(icon: string, title: string, titleColor: Color3, text: string, itemId: string?, note: string?): Frame
	local row = Instance.new("Frame")
	row.LayoutOrder = #rows
	row.Size = UDim2.new(1, -10, 0, if note then ROW_HEIGHT + 18 else ROW_HEIGHT)
	row.BackgroundColor3 = ROW_COLOR
	row.Parent = list
	addCorner(row, 10)
	ItemIcon.Set(addText("TextLabel", UDim2.fromOffset(3, 4), UDim2.new(0, 52, 1, -8), 28, "", row), itemId or "", icon)
	local titleLabel = addText("TextLabel", UDim2.fromOffset(58, 8), UDim2.new(1, -190, 0, 20), 16, title, row)
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextColor3 = titleColor
	local textLabel = addText("TextLabel", UDim2.fromOffset(58, 30), UDim2.new(1, -190, 0, 18), 13, text, row)
	textLabel.TextXAlignment = Enum.TextXAlignment.Left
	textLabel.TextTruncate = Enum.TextTruncate.AtEnd
	textLabel.TextColor3 = GRAY
	if note then
		local noteLabel = addText("TextLabel", UDim2.fromOffset(58, 50), UDim2.new(1, -190, 0, 18), 13, note, row)
		noteLabel.TextXAlignment = Enum.TextXAlignment.Left
		noteLabel.TextTruncate = Enum.TextTruncate.AtEnd
		noteLabel.TextColor3 = Color3.fromRGB(134, 239, 172)
	end
	table.insert(rows, row)
	return row
end

local function isCrafting(): boolean
	return (player:GetAttribute("CraftName") or "") ~= ""
end

-- guide: 임무의 버튼 안내가 가리킬 이름표. color: 버튼 색 (생략하면 초록). 누를 수 없을 때는 어둡게 하되, 따로 정한 색은 옅게 남겨서 구분되게 함
local function addButton(row: Frame, text: string, enabled: boolean, onClick: () -> (), color: Color3?, guide: string?)
	local button = addText("TextButton", UDim2.new(1, -124, 0.5, -18), UDim2.fromOffset(112, 36), 14, text, row)
	button.BackgroundTransparency = 0
	button.BackgroundColor3 = if enabled then color or BUTTON_COLOR elseif color then DISABLED_COLOR:Lerp(color, 0.35) else DISABLED_COLOR
	button.TextTransparency = if enabled then 0 else 0.4
	button.AutoButtonColor = enabled
	addCorner(button, 8)
	GuideTarget.Set(button, if enabled then guide else nil)
	button.Activated:Connect(function()
		if enabled then
			onClick()
		end
	end)
end

local function close()
	player:SetAttribute("OpenWindow", "")
end

local toggleTab: (string) -> () -- 아래에서 정함
local function useSkill(id: string)
	if id == "Craft" then
		if panel.Visible or not ButtonLock.IsLocked("OpenCraft") then
			toggleTab("Craft") -- 제작 탭을 열고, 이미 열려 있으면 닫음
		end
		return
	elseif id == "Build" then
		if player:GetAttribute("BuildMode") ~= true and ButtonLock.IsLocked("OpenBuild") then
			return
		end
		player:SetAttribute("BuildMode", player:GetAttribute("BuildMode") ~= true) -- 건축 모드 켜고 끄기 (BuildUI)
		return
	end
	local picked = player:FindFirstChild("SelectedAnimal") :: ObjectValue? -- 오른쪽 클릭으로 고른 동물 (AnimalSelect)
	PlayerAction:FireServer("UseSkill", id, if id == "Track" and picked then picked.Value else nil)
end

-- 별표. 켜져 있으면 노란색
local STAR_SPACE = 40
local function addStar(row: Frame, id: string)
	local isOn = SkillShortcuts.IsOn(id)
	local star = addText("TextButton", UDim2.new(1, -124 - STAR_SPACE, 0.5, -18), UDim2.fromOffset(36, 36), 26, if isOn then "★" else "☆", row)
	star.TextColor3 = if isOn then Color3.fromRGB(253, 224, 71) else GRAY
	star.Activated:Connect(function()
		SkillShortcuts.Toggle(id)
	end)
	for _, child in row:GetChildren() do -- 글이 별표와 겹치지 않게 줄임
		if child:IsA("TextLabel") and child.Position.X.Offset == 58 then
			child.Size -= UDim2.fromOffset(STAR_SPACE, 0)
		end
	end
end

-- 탭: 스킬
local function drawSkills()
	for _, skill in SkillCatalog.List do
		local level = SkillCatalog.GetLevel(player, skill.Id)
		local isMax = level >= SkillCatalog.MaxLevel
		local uses = player:GetAttribute("SkillUses_" .. skill.Id) or 0
		local needed = SkillCatalog.GetUsesNeeded(level)
		local progress = if isMax then "최고 레벨" else string.format("%d / %d번", uses, needed)
		local row = addRow(skill.Icon, string.format("%s  Lv.%d   %s", skill.Name, level, progress), WHITE, skill.Describe(level), nil, skill.DescribeNext and skill.DescribeNext(level))
		if skill.IsUsable then
			addStar(row, skill.Id)
		end
		local back = Instance.new("Frame")
		back.Position = UDim2.new(0, 58, 1, -8)
		back.Size = UDim2.new(1, -190, 0, 4)
		back.BackgroundColor3 = BACKGROUND
		back.BorderSizePixel = 0
		back.Parent = row
		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(if isMax then 1 else uses / needed, 1)
		fill.BackgroundColor3 = Color3.fromRGB(253, 224, 71)
		fill.BorderSizePixel = 0
		fill.Parent = back
		-- 임무(튜토리얼) 중에는 불 피우기 버튼만 보임. 건축은 건축을 배우는 단계부터
		local isShown = (player:GetAttribute("TutorialMission") or 0) == 0 or skill.Id == "Fire" or (skill.Id == "Build" and not ButtonLock.IsLocked("OpenBuild"))
		if skill.Action and isShown then
			addButton(row, if isTouch then skill.Action else string.format("%s (%s)", skill.Action, skill.Key), true, function()
				if skill.Id ~= "Craft" then -- 제작은 이 창의 제작 탭으로 바뀜
					close() -- 결과가 보이게 창을 닫음
				end
				useSkill(skill.Id)
			end, nil, "Skill:" .. skill.Id)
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

-- 만들 수 있는 순서: 바로 만들 수 있는 것 → 재료가 덜 모자란 것 → 레벨이 모자란 것(낮은 레벨부터) → 아직 배우지 않은 고급요리
local function sortRecipes(skillId: string, level: number): { any }
	local entries = {}
	for index, recipe in RecipeCatalog.List do
		if recipe.Skill ~= skillId then
			continue
		end
		if recipe.LegendHide and Inventory.Count(player, recipe.LegendHide) <= 0 then
			continue -- 특수 가죽 옷은 종류가 많아서 그 가죽을 가지고 있을 때만 보여 줌
		end
		local needed, missing = 0, 0
		for _, entry in recipe.Cost do
			needed += entry[2]
			missing += math.max(0, entry[2] - Inventory.Count(player, entry[1]))
		end
		local rank = if not RecipeCatalog.IsKnown(player, recipe) then 1000 elseif level < recipe.Level then 100 + recipe.Level else missing / needed -- 0 이면 바로 만들 수 있음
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

-- 제작법의 그림으로 쓸 아이템. 결과가 여럿 중 하나인 옷은 끝 숫자를 뺀 이름(종류와 등급)
local function getRecipeItem(recipe: any): string
	local id = recipe.Items and recipe.Items[1] or recipe.Id
	return if recipe.Items and #recipe.Items > 1 then string.sub(id, 1, -2) else id
end

-- "만들기"를 누름: 두 번 이상 만들 수 있으면 몇 번 만들지 고르는 창을 띄움. 임무 중에는 버튼 안내를 가리지 않게 바로 하나만 만듦
local function startCraft(recipe: any)
	local most = RecipeCatalog.GetMaxAmount(player, recipe)
	if most <= 1 or (player:GetAttribute("TutorialMission") or 0) > 0 then
		PlayerAction:FireServer("Craft", recipe.Id, 1)
		return
	end
	local chance = if recipe.IsSure then 100 else math.round(SkillCatalog.GetCraftChance(SkillCatalog.GetLevel(player, recipe.Skill), recipe.Level) * 100)
	AmountPanel.Open({
		Id = getRecipeItem(recipe),
		Icon = recipe.Icon,
		Title = recipe.Name,
		Max = most,
		Button = "만들기",
		GetInfo = function(amount: number): string
			local parts = {}
			for _, entry in recipe.Cost do
				local item = Inventory.Items[entry[1]]
				table.insert(parts, string.format("%s %s %d개", item.Icon, item.Name, entry[2] * amount))
			end
			local text = "재료: " .. table.concat(parts, "   ")
			if recipe.Count > 1 then
				text = string.format("한 번에 %d개씩, 모두 %d개\n", recipe.Count, recipe.Count * amount) .. text
			end
			return if recipe.Skill == "Cook" then text else text .. string.format("\n성공률 %d%% · 실패한 만큼 적게 만들어져요", chance)
		end,
		OnConfirm = function(amount: number)
			PlayerAction:FireServer("Craft", recipe.Id, amount) -- 만들 수 있는지는 서버가 하나마다 다시 확인
		end,
	})
end

local function drawRecipes(skillId: string)
	local level = SkillCatalog.GetLevel(player, skillId)
	for _, entry in sortRecipes(skillId, level) do
		local recipe = entry.Recipe
		if level < recipe.Level then
			if skillId == "Craft" or recipe.LegendHide then -- 옷은 종류가 많아서 만들 수 있는 등급만 보여 줌. 특수 가죽 옷은 가죽이 있으면 보여 줌
				addButton(addRow(recipe.Icon, recipe.Name, GRAY, if skillId == "Craft" then "🔒 제작기술 레벨이 더 필요해요" else "🔒 재봉기술 레벨이 더 필요해요", getRecipeItem(recipe)), string.format("Lv.%d 필요", recipe.Level), false, function() end)
			end
			continue
		end
		if not RecipeCatalog.IsKnown(player, recipe) then
			local food = Inventory.Items[recipe.Items[1]]
			local place = if Inventory.Items["Recipe" .. recipe.Id].Source == "Fishing" then "낚시로 건진 상자" else "섬의 가구와 상자"
			addButton(addRow(recipe.Icon, string.format("🔒 %s   포만감 +%d", recipe.Name, food.Hunger), GRAY, string.format("📜 조리법이 있는 곳: %s", place), getRecipeItem(recipe), table.concat(FoodEffects.Describe(food), "   ")), "안 배움", false, function() end)
			continue
		end
		local costText, enough = describeCost(recipe.Cost)
		local note: string? = nil
		local chance = if recipe.IsSure then 100 else math.round(SkillCatalog.GetCraftChance(level, recipe.Level) * 100)
		local title = string.format("%s%s   성공률 %d%%", recipe.Name, if recipe.Count > 1 then " x" .. recipe.Count else "", chance)
		if recipe.IsRandom then
			note = "🎲 성능은 2~3등급 사이에서 무작위"
		end
		if skillId == "Cook" then
			local food = Inventory.Items[recipe.Items[1]]
			title = string.format("%s   포만감 +%d%s", recipe.Name, food.Hunger, if food.Uses then string.format(" x %d번", food.Durability) else "")
			local needs = {}
			if recipe.Tool then -- 가지고 있어야 하는 요리 도구
				local tool, hasTool = Inventory.Items[recipe.Tool], Inventory.Count(player, recipe.Tool) > 0
				table.insert(needs, string.format("%s %s %s", tool.Icon, tool.Name, if hasTool then "있음" else "필요"))
				enough = enough and hasTool
			end
			if recipe.NeedsFire then
				table.insert(needs, "🔥 불 옆에서")
			end
			for _, line in FoodEffects.Describe(food) do
				table.insert(needs, line)
			end
			note = table.concat(needs, "   ")
		end
		local color = if recipe.Tier then Inventory.TierColors[recipe.Tier] else WHITE
		addButton(addRow(recipe.Icon, title, color, costText, getRecipeItem(recipe), note), "만들기", enough and not isCrafting() and not ButtonLock.IsRecipeLocked(recipe.Id), function()
			startCraft(recipe)
		end, nil, "Recipe:" .. recipe.Id)
	end
end

local function drawRepairs()
	local costText, enough = describeCost(RecipeCatalog.GetRepairCost(player))
	local note = if RecipeCatalog.HasRepairTool(player) then "🪡 바느질도구 있음" else "🪡 바느질도구가 있으면 재료가 절반만 들어요"
	local function addRepair(place: string, key: any, id: string, durability: number, where: string)
		local item = Inventory.Items[id]
		if not item or not item.Tier or item.IsGear or durability >= item.Durability then
			return
		end
		local title = string.format("%s (%s)   내구도 %d / %d", item.Name, where, durability, item.Durability)
		addButton(addRow(item.Icon, title, Inventory.TierColors[item.Tier], costText, id, note), "수선", enough and not isCrafting() and not ButtonLock.IsRecipeLocked("Repair"), function()
			PlayerAction:FireServer("Repair", place, key)
		end, REPAIR_COLOR)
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
		GuideTarget.Set(button, if id == currentTab then nil else "Tab:" .. id)
	end
	if currentTab == "Skills" then
		drawSkills()
	elseif currentTab == "Craft" then
		drawRecipes("Craft")
	elseif currentTab == "Cook" then
		drawRecipes("Cook")
	else
		drawRepairs()
		drawRecipes("Sew")
	end
end

for index, tab in { { "Skills", "⭐ 스킬" }, { "Craft", "🛠️ 제작" }, { "Sew", "🧵 재봉" }, { "Cook", "🍲 요리" } } do
	local button = addText("TextButton", UDim2.fromOffset(14 + (index - 1) * 122, 10), UDim2.fromOffset(114, 36), 16, tab[2], panel)
	button.BackgroundTransparency = 0
	addCorner(button, 8)
	ButtonLock.Add(button, "Tab:" .. tab[1])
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
	local isRelated = string.match(attribute, "^Slot%d") or string.match(attribute, "^Skill") or string.match(attribute, "^Recipe_") or attribute == "TutorialMission" or attribute == "TutorialStep" or string.match(attribute, "^TutorialFact_") or attribute == "CraftName" or attribute == "Shortcuts" or attribute == "Bleeding" or attribute == "Fracture"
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
function toggleTab(tab: string)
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
	else
		AmountPanel.Close()
	end
end)
player:GetAttributeChangedSignal("SkillTab"):Connect(function()
	local tab = player:GetAttribute("SkillTab") or ""
	if tab ~= "" then
		player:SetAttribute("SkillTab", "") -- 다음에 같은 탭을 또 열 수 있게
		if not (panel.Visible and currentTab == tab) then
			toggleTab(tab)
		end
	end
end)
openButton.Activated:Connect(toggle)
craftButton.Activated:Connect(function()
	toggleTab("Craft")
end)
sewButton.Activated:Connect(function()
	toggleTab("Sew")
end)
-- 단축 버튼을 눌렀을 때: 던지기는 겨누기(ThrowAim)를 시작하고, 나머지는 단축키와 같음
task.spawn(SkillShortcuts.Setup, function(id: string)
	if id == "Throw" then
		player:SetAttribute("ThrowAim", true)
	else
		if id == "Build" then
			close() -- 창이 열려 있으면 건축 모드가 바로 꺼지므로 먼저 닫음
		end
		useSkill(id)
	end
end)
GuideTarget.Set(closeButton, "CloseCraft")
closeButton.Activated:Connect(close)
UserInputService.InputBegan:Connect(function(input, typing)
	if typing then
		return
	end
	if input.KeyCode == Enum.KeyCode.K then
		if panel.Visible or not ButtonLock.IsLocked("OpenSkills") then
			toggle()
		elseif not ButtonLock.IsLocked("OpenCraft") then
			toggleTab("Craft") -- 임무 중에 제작만 쓸 수 있을 때
		end
		return
	end
	for _, skill in SkillCatalog.List do
		if skill.Key and input.KeyCode == Enum.KeyCode[skill.Key] then
			useSkill(skill.Id)
		end
	end
end)
