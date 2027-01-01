-- MenuButtons (ModuleScript)
-- 로컬 파일: src/client/MenuButtons.luau
--
-- 오른쪽 아래에 한 줄로 놓인 버튼 묶음의 크기와 자리: 왼쪽부터 스킬, 장비, 제작, 재봉, 가방
--   건설은 장비 칸 왼쪽의 단축 버튼(SkillShortcuts)으로 나옴. 단축 버튼도 여기의 크기와 모양(Size, Draw)을 함께 씀
--   버튼은 각 화면(SkillUI, EquipmentUI, InventoryUI)이 자기 것을 만들고, 모양과 자리만 여기서 맞춤
--   크기를 바꾸면 이 묶음을 피해 놓이는 것(GearBar, BuildUI, MapEditor, ItemGiver, MarketUI, MemberUI, SettingsUI, RankingUI)도 함께 움직임

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local WindowLayout = require(ReplicatedStorage:WaitForChild("WindowLayout"))

local MenuButtons = {}

local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local SIZE = if isTouch then 52 else WindowLayout.Cell -- 버튼 하나의 크기. 가방의 아이템 칸과 같음. 터치 기기는 화면과 이동 조이스틱을 덜 가리게 작게
local GAP = WindowLayout.Gap -- 버튼 사이의 간격
local MARGIN = 16 -- 화면 가장자리와의 간격
local ORDER = { "Skills", "Equip", "Craft", "Sew", "Bag" } -- 왼쪽부터

local bottom = if isTouch then -190 else -MARGIN -- 터치 기기는 점프 버튼을 피해 위로

MenuButtons.Size = SIZE
MenuButtons.Width = MARGIN + #ORDER * (SIZE + GAP) - GAP -- 화면 오른쪽 끝에서 묶음의 왼쪽 끝까지
MenuButtons.Top = bottom - SIZE -- 화면 아래에서 묶음의 위쪽 끝까지 (음수)
MenuButtons.GaugeWidth = 290 -- 화면 왼쪽 아래의 게이지(SurvivalHUD)가 차지하는 너비. 가운데 아래에 놓이는 것(GearBar, BuildUI, SkillShortcuts)이 피해 감

local function addText(parent: Instance, position: UDim2, size: UDim2, textSize: number, text: string): TextLabel
	local label = Instance.new("TextLabel")
	label.Position = position
	label.Size = size
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = textSize
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = text
	label.Parent = parent
	return label
end

-- 버튼의 크기와 모양: 가운데에 큰 그림, 아래에 이름, 왼쪽 위에 단축키 (터치 기기에서는 단축키가 안 보임)
function MenuButtons.Draw(button: TextButton, icon: string, name: string, key: string?)
	button.Size = UDim2.fromOffset(SIZE, SIZE)
	button.Text = ""
	button.BackgroundColor3 = Color3.fromRGB(18, 24, 34)
	button.BackgroundTransparency = 0.3
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = button
	local border = Instance.new("UIStroke")
	border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	border.Color = Color3.fromRGB(74, 98, 132)
	border.Parent = button
	if isTouch then
		addText(button, UDim2.new(), UDim2.new(1, 0, 1, -12), 24, icon)
		addText(button, UDim2.new(0, 0, 1, -16), UDim2.new(1, 0, 0, 13), 10, name)
	else
		addText(button, UDim2.fromOffset(0, 5), UDim2.new(1, 0, 0, 38), 28, icon)
		addText(button, UDim2.new(0, 2, 1, -18), UDim2.new(1, -4, 0, 15), 11, name)
		local keyLabel = addText(button, UDim2.fromOffset(5, 2), UDim2.fromOffset(16, 14), 12, key or "")
		keyLabel.TextXAlignment = Enum.TextXAlignment.Left
		keyLabel.TextColor3 = Color3.fromRGB(165, 180, 200)
	end
end

-- button 을 묶음의 id 자리에 놓고 모양을 맞춤
function MenuButtons.Place(button: TextButton, id: string, icon: string, name: string, key: string?)
	local fromRight = #ORDER - (table.find(ORDER, id) :: number)
	MenuButtons.Draw(button, icon, name, key)
	button.AnchorPoint = Vector2.new(1, 1)
	button.Position = UDim2.new(1, -MARGIN - fromRight * (SIZE + GAP), 1, bottom)
end

return MenuButtons
