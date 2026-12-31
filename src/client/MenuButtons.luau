-- MenuButtons (ModuleScript)
-- 로컬 파일: src/client/MenuButtons.luau
--
-- 오른쪽 아래에 한 줄로 놓인 버튼 묶음의 크기와 자리: 왼쪽부터 스킬, 장비, 건설, 제작, 가방
--   버튼은 각 화면(SkillUI, EquipmentUI, InventoryUI)이 자기 것을 만들고, 모양과 자리만 여기서 맞춤
--   크기를 바꾸면 이 묶음을 피해 놓이는 것(GearBar, BuildUI, MapEditor, ItemGiver, MarketUI, MemberUI, SettingsUI, RankingUI)도 함께 움직임

local UserInputService = game:GetService("UserInputService")

local MenuButtons = {}

local SIZE = Vector2.new(64, 60) -- 버튼 하나의 크기
local GAP = 6 -- 버튼 사이의 간격
local MARGIN = 16 -- 화면 가장자리와의 간격
local TEXT_SIZE = 12
local ORDER = { "Skills", "Equip", "Build", "Craft", "Bag" } -- 왼쪽부터

local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local bottom = if isTouch then -190 else -MARGIN -- 터치 기기는 점프 버튼을 피해 위로

MenuButtons.Width = MARGIN + #ORDER * (SIZE.X + GAP) - GAP -- 화면 오른쪽 끝에서 묶음의 왼쪽 끝까지
MenuButtons.Top = bottom - SIZE.Y -- 화면 아래에서 묶음의 위쪽 끝까지 (음수)

-- button 을 묶음의 id 자리에 놓고 모양을 맞춤. key: 단축키 (터치 기기에서는 안 보임)
function MenuButtons.Place(button: TextButton, id: string, icon: string, name: string, key: string?)
	local fromRight = #ORDER - (table.find(ORDER, id) :: number)
	button.AnchorPoint = Vector2.new(1, 1)
	button.Position = UDim2.new(1, -MARGIN - fromRight * (SIZE.X + GAP), 1, bottom)
	button.Size = UDim2.fromOffset(SIZE.X, SIZE.Y)
	button.TextSize = TEXT_SIZE
	button.Text = icon .. "\n" .. name .. (if key and not isTouch then " (" .. key .. ")" else "")
	button.BackgroundColor3 = Color3.fromRGB(18, 24, 34)
	button.BackgroundTransparency = 0.3
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = button
end

return MenuButtons
