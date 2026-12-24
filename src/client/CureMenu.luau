-- StarterPlayer -> StarterPlayerScripts -> CureMenu (ModuleScript)
-- 로컬 파일: src/client/CureMenu.luau
--
-- 디버프 아이콘을 오른쪽 클릭하면 뜨는 치료 아이템 목록. SurvivalHUD 가 사용
--   가방에 있는 것은 눌러서 바로 쓰고, 없는 것은 흐리게 보임. 실제 치료는 서버가 판단 (PlayerAction "UseSlot")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))

local CureMenu = {}

local WIDTH, HEADER, ROW = 230, 34, 38

local gui = Instance.new("ScreenGui")
gui.Name = "CureMenu"
gui.ResetOnSpawn = false
gui.DisplayOrder = 20
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local function addCorner(instance: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

-- 메뉴 바깥 아무 곳이나 누르면 닫힘
local cover = Instance.new("TextButton")
cover.Size = UDim2.fromScale(1, 1)
cover.BackgroundTransparency = 1
cover.AutoButtonColor = false
cover.Text = ""
cover.ZIndex = 1
cover.Parent = gui

local menu = Instance.new("Frame")
menu.BackgroundColor3 = Color3.fromRGB(18, 24, 34)
menu.BackgroundTransparency = 0.05
menu.Active = true
menu.ZIndex = 2
menu.Parent = gui
addCorner(menu, 10)
local border = Instance.new("UIStroke")
border.Thickness = 2
border.Parent = menu

local title = Instance.new("TextLabel")
title.Position = UDim2.fromOffset(12, 0)
title.Size = UDim2.new(1, -24, 0, HEADER)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.TextSize = 15
title.TextXAlignment = Enum.TextXAlignment.Left
title.ZIndex = 3
title.Parent = menu

local current: string? = nil -- 메뉴를 연 디버프

function CureMenu.Close()
	gui.Enabled = false
	current = nil
end
cover.Activated:Connect(CureMenu.Close)
cover.MouseButton2Click:Connect(CureMenu.Close)

-- 다 나은 디버프의 메뉴가 열려 있으면 닫음
function CureMenu.CloseFor(debuffId: string)
	if current == debuffId then
		CureMenu.Close()
	end
end

-- 가방에서 그 아이템이 든 첫 번째 칸을 씀
local function use(itemId: string)
	for slot = 1, Inventory.GetCapacity(player) do
		if Inventory.Read(player, slot) == itemId then
			PlayerAction:FireServer("UseSlot", slot, itemId)
			return
		end
	end
end

-- info: SurvivalHUD 의 디버프 한 줄 (Id, Name, Icon, Color, Cures), tile: 누른 아이콘
function CureMenu.Open(info: any, tile: GuiObject)
	for _, child in menu:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	-- 가지고 있는 것부터 위에
	local cures = {}
	for _, id in info.Cures do
		table.insert(cures, { Item = Inventory.Items[id], Count = Inventory.Count(player, id) })
	end
	table.sort(cures, function(a, b)
		return a.Count > b.Count
	end)
	for index, cure in cures do
		local canUse = cure.Count > 0
		local button = Instance.new("TextButton")
		button.Position = UDim2.fromOffset(5, HEADER + (index - 1) * ROW)
		button.Size = UDim2.new(1, -10, 0, ROW - 4)
		button.BackgroundColor3 = Color3.fromRGB(38, 48, 64)
		button.Font = Enum.Font.GothamBold
		button.TextSize = 15
		button.TextColor3 = Color3.new(1, 1, 1)
		button.TextTransparency = if canUse then 0 else 0.55
		button.AutoButtonColor = canUse
		button.TextXAlignment = Enum.TextXAlignment.Left
		button.Text = string.format("   %s %s · %s", cure.Item.Icon, cure.Item.Name, if canUse then string.format("%d개", cure.Count) else "없음")
		button.ZIndex = 3
		button.Parent = menu
		addCorner(button, 7)
		button.Activated:Connect(function()
			if canUse then
				CureMenu.Close()
				use(cure.Item.Id)
			end
		end)
	end
	title.Text = string.format("%s %s 치료", info.Icon, info.Name)
	title.TextColor3 = info.Color
	border.Color = info.Color

	-- 아이콘 바로 위에, 화면을 벗어나지 않게
	local height = HEADER + #cures * ROW + 3
	menu.Size = UDim2.fromOffset(WIDTH, height)
	menu.Position = UDim2.fromOffset(
		math.clamp(tile.AbsolutePosition.X, 8, math.max(8, gui.AbsoluteSize.X - WIDTH - 8)),
		math.max(8, tile.AbsolutePosition.Y - height - 8)
	)
	current = info.Id
	gui.Enabled = true
end

return CureMenu
