-- StarterPlayer -> StarterPlayerScripts -> FireMenu (LocalScript)
-- 로컬 파일: src/client/FireMenu.client.luau
--
-- 모닥불과 난로 메뉴: 불을 클릭하거나 가까이에서 E 키를 누르면 나옴 (표시와 요청만. 판단은 서버). E 를 다시 누르면 닫힘
--   제목에 불이 더 탈 수 있는 시간이 나오고, 열려 있는 동안 계속 줄어듦 (불의 속성 BurnSeconds)
--   타고 있을 때: 앉아서 쉬기, 굽기, 요리법 보기(SkillUI 의 요리 탭), 나무토막 추가, 석탄 추가(가지고 있을 때만), 횃불 빼기, 끄기 / 꺼져 있을 때: 나무토막 추가, 불 피우기(꺼진 모닥불과 난로), 불 붙이기

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))
local FireTarget = require(script.Parent:WaitForChild("FireTarget"))
local GuideTarget = require(script.Parent:WaitForChild("GuideTarget")) -- 임무의 버튼 안내가 가리킬 이름표

local WIDTH, ROW, HEADER = 230, 38, 32
local WHITE = Color3.new(1, 1, 1)

local gui = Instance.new("ScreenGui")
gui.Name = "FireMenu"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true -- 마우스 좌표와 기준을 맞춤
gui.DisplayOrder = 7
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local cover = Instance.new("TextButton") -- 메뉴 바깥을 누르면 닫히게 화면 전체를 덮는 투명한 버튼
cover.Text = ""
cover.AutoButtonColor = false
cover.Size = UDim2.fromScale(1, 1)
cover.BackgroundTransparency = 1
cover.Parent = gui

local function addCorner(instance: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local menu = Instance.new("Frame")
menu.BackgroundColor3 = Color3.fromRGB(10, 14, 22)
menu.Active = true
menu.ZIndex = 2
menu.Parent = cover
addCorner(menu, 10)
local border = Instance.new("UIStroke")
border.Color = Color3.fromRGB(249, 115, 22)
border.Thickness = 1.5
border.Parent = menu
local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, 0, 0, HEADER)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 15
title.TextColor3 = Color3.fromRGB(253, 186, 116)
title.ZIndex = 3
title.Parent = menu

local current: Instance? = nil -- 메뉴를 연 불
local connections: { RBXScriptConnection } = {}
local SAME_PRESS = 0.15 -- 이 시간(초) 안에 온 신호는 같은 E 한 번으로 봄
local openedAt, closedAt = 0, 0 -- 메뉴를 연 때, E 로 닫은 때

local function close()
	gui.Enabled = false
	current = nil
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end
cover.Activated:Connect(close)
cover.MouseButton2Click:Connect(close)

-- 가방에 있는 날고기와 물고기, 옥수수처럼 구울 수 있는 것의 개수와, 그 가운데 데우는 음식(통조림 등)의 개수
local function countRaw(): (number, number)
	local count, heated = 0, 0
	for id, item in Inventory.Items do
		local owned = if item.CooksTo then Inventory.Count(player, id) else 0
		count += owned
		heated += if item.IsHeated then owned else 0
	end
	return count, heated
end

-- 제목: 타고 있으면 남은 시간, 아니면 꺼짐
local function updateTitle(source: Instance)
	local seconds = source:GetAttribute("BurnSeconds") or 0
	local state = "꺼짐"
	if source:GetAttribute("Lit") == true then
		state = if seconds >= 60 then string.format("%d분 %d초 남음", seconds // 60, seconds % 60)
			elseif seconds > 0 then string.format("%d초 남음", seconds)
			else "타는 중"
		state ..= if source:GetAttribute("IsCoal") then " ⚫" else "" -- 석탄이 타서 더 뜨거움
	end
	title.Text = string.format("%s · %s", source:GetAttribute("FireName") or "불", state)
end

local function open(source: Instance, position: Vector2)
	close()
	if player:GetAttribute("Downed") or workspace:GetAttribute("Phase") == "Over" then
		return
	end
	for _, child in menu:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	local rows = 0
	-- canUse 가 false 면 흐리게 보이고, 눌러도 반응하지 않음
	local function addRow(text: string, action: string, color: Color3, canUse: boolean, onClick: (() -> ())?)
		local button = Instance.new("TextButton")
		button.Position = UDim2.fromOffset(5, HEADER + rows * ROW)
		button.Size = UDim2.new(1, -10, 0, ROW - 3)
		button.BackgroundColor3 = Color3.fromRGB(38, 48, 64)
		button.Font = Enum.Font.GothamBold
		button.TextSize = 15
		button.TextColor3 = color
		button.TextTransparency = if canUse then 0 else 0.55
		button.AutoButtonColor = canUse
		button.TextXAlignment = Enum.TextXAlignment.Left
		button.Text = "   " .. text
		button.ZIndex = 3
		button.Parent = menu
		addCorner(button, 7)
		GuideTarget.Set(button, if canUse then "Fire:" .. (if action == "" then "Recipes" else action) else nil)
		button.Activated:Connect(function()
			if canUse then
				close()
				if onClick then
					onClick()
				else
					PlayerAction:FireServer("Fire", source, action)
				end
			end
		end)
		rows += 1
	end

	local isLit = source:GetAttribute("Lit") == true
	local igniteWood = source:GetAttribute("IgniteWood") -- 꺼진 모닥불과 꺼진 난로에만 있음
	local wood = Inventory.Count(player, "Wood")
	local raw, heated = countRaw()
	if isLit then
		if (player:GetAttribute("Resting") or "") == "" then
			addRow("😌 앉아서 쉬기 · 기력 회복", "Rest", WHITE, (player:GetAttribute("Carrying") or "") == "")
		end
		addRow(string.format("🍖 %s · 재료 %d개", if heated == 0 then "굽기" elseif heated == raw then "데우기" else "굽기·데우기", raw), "Cook", WHITE, raw > 0)
		addRow("🍲 요리하기 · 요리법 보기", "", WHITE, true, function()
			player:SetAttribute("SkillTab", "Cook") -- SkillUI 가 보고 요리 탭을 엶
		end)
	end
	if igniteWood then
		local chance = if (player:GetAttribute("TutorialMission") or 0) > 0 then 1 -- 임무 중에는 항상 성공 (서버)
			else math.min(1, SkillCatalog.GetChance(SkillCatalog.GetLevel(player, "Fire")) + (source:GetAttribute("IgniteBonus") or 0))
		addRow(string.format("🔥 불 피우기%s · %d%%", if igniteWood > 0 then string.format(" · 나무토막 %d개", igniteWood) else "", math.round(chance * 100)), "Ignite", WHITE, wood >= igniteWood)
	end
	addRow(string.format("🪵 나무토막 추가 · %d개 있음", wood), "Wood", WHITE, wood > 0)
	local coal = Inventory.Count(player, "Coal")
	if coal > 0 then
		addRow(string.format("⚫ 석탄 추가 · %d개 · 열기 2배", coal), "Coal", WHITE, true)
	end
	if isLit then
		addRow("🔥 횃불 빼기 · 나무토막 1개만큼 씀", "Torch", WHITE, true)
		addRow("💨 끄기", "PutOut", Color3.fromRGB(252, 165, 165), true)
	elseif source:GetAttribute("NeedsMatch") then
		addRow("🧨 불 붙이기 · 성냥", "Light", WHITE, Inventory.Count(player, "Match") > 0)
	end

	updateTitle(source)
	local height = HEADER + rows * ROW + 4
	local screen = gui.AbsoluteSize
	menu.Size = UDim2.fromOffset(WIDTH, height)
	menu.Position = UDim2.fromOffset(
		math.clamp(position.X + 10, 8, math.max(8, screen.X - WIDTH - 8)),
		math.clamp(position.Y - height / 2, 8, math.max(8, screen.Y - height - 8))
	)
	current = source
	openedAt = os.clock()
	table.insert(connections, source:GetAttributeChangedSignal("Lit"):Connect(close)) -- 메뉴의 내용이 달라지므로 닫음
	table.insert(connections, source:GetAttributeChangedSignal("BurnSeconds"):Connect(function()
		updateTitle(source)
	end))
	gui.Enabled = true
end

-- 클릭: 창 위를 누른 것은 여기로 오지 않음
mouse.Button1Down:Connect(function()
	if player:GetAttribute("BuildMode") or UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
		return -- 건축 중의 클릭은 짓기에, 오른쪽 버튼을 누른 채의 클릭은 전진(MoveControl)에 씀
	end
	local source = FireTarget.GetUnderMouse()
	if source then
		open(source, UserInputService:GetMouseLocation())
	end
end)

-- E 키나 화면의 안내 버튼 (터치와 게임패드 포함): 화면에서 불이 보이는 자리에 띄움
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	local source = FireTarget.FindSource(prompt.Parent)
	if source and source == current then
		close() -- 게임패드 등으로 다시 누름
		closedAt = os.clock()
	elseif source and os.clock() - closedAt > SAME_PRESS then
		local point = workspace.CurrentCamera:WorldToViewportPoint((source :: PVInstance):GetPivot().Position)
		local screen = workspace.CurrentCamera.ViewportSize
		open(source, if point.Z > 0 then Vector2.new(point.X, point.Y) else screen / 2)
	end
end)

-- 열려 있을 때 E 를 다시 누르면 닫음. 여는 E 와 닫는 E 의 신호가 위와 여기 두 곳에 모두 오므로, 같은 한 번은 한쪽만 씀
UserInputService.InputBegan:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.E and current and os.clock() - openedAt > SAME_PRESS and not UserInputService:GetFocusedTextBox() then
		close()
		closedAt = os.clock()
	end
end)

-- 멀어지거나 기절했거나 불이 사라지면 닫음
while true do
	task.wait(0.2)
	if current and (not current.Parent or not FireTarget.IsNear(current) or player:GetAttribute("Downed") or workspace:GetAttribute("Phase") == "Over") then
		close()
	end
end
