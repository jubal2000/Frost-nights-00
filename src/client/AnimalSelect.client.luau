-- StarterPlayer -> StarterPlayerScripts -> AnimalSelect (LocalScript)
-- 로컬 파일: src/client/AnimalSelect.client.luau
--
-- 동물 고르기: 멀리 있는 동물도 짧게 오른쪽 클릭하면(터치는 톡 누르면) 외곽선이 생기고 화면 위쪽에 이름과 선공/비선공이 나옴. 내 화면에만 보임
--   동물지식 레벨이 오르면 속도, 공격력, 방어력이 차례로 더 나오고 최고 레벨이면 HP 막대도 나옴 (SkillCatalog 의 AnimalInfo)
--   고른 채로 동물추적(T)을 쓰면 가장 가까운 동물 대신 고른 동물을 가리킴
--   빈 곳을 오른쪽 클릭하거나 ✕ 를 누르면 풀림. 죽거나, 너무 멀어지거나, 눈보라에 가려 안 보이게 되어도 풀림
--   끌어서 화면 돌리기, 겨누는 중에 쏘기, 두 버튼 전진(MoveControl)은 클릭으로 치지 않음

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))
local AimMarker = require(script.Parent:WaitForChild("AimMarker"))

local CLICK_SECONDS = 0.3 -- 이보다 오래 누르면 클릭이 아님 (초)
local CLICK_MOVE = 8 -- 누른 채 이보다 많이 움직이면 클릭이 아님 (픽셀)
local RANGE = 800 -- 이 거리 안의 동물을 고를 수 있음 (스터드)
local TOP, CRAFT_HEIGHT = 104, 66 -- 위쪽 알림 바로 아래. 제작 막대(CraftBar)가 나와 있으면 그만큼 더 아래로
local WHITE, GRAY = Color3.new(1, 1, 1), Color3.fromRGB(148, 158, 172)
local RED, GREEN = Color3.fromRGB(248, 113, 113), Color3.fromRGB(74, 222, 128)
local YELLOW, ORANGE = Color3.fromRGB(253, 224, 71), Color3.fromRGB(251, 146, 60)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- 화면 ----------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "AnimalSelect"
gui.ResetOnSpawn = false
gui.Parent = playerGui

local function addCorner(instance: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local function addLabel(size: number, color: Color3, parent: Instance): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = size
	label.TextColor3 = color
	label.Parent = parent
	return label
end

local WIDTH = 320
local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0)
panel.BackgroundColor3 = Color3.fromRGB(18, 24, 34)
panel.BackgroundTransparency = 0.2
panel.Visible = false
panel.Parent = gui
addCorner(panel, 10)
local border = Instance.new("UIStroke")
border.Thickness = 1.5
border.Parent = panel

local nameLabel = addLabel(20, WHITE, panel)
nameLabel.Position = UDim2.fromOffset(36, 4)
nameLabel.Size = UDim2.new(1, -72, 0, 30)
nameLabel.TextTruncate = Enum.TextTruncate.AtEnd

local typeLabel = addLabel(14, WHITE, panel) -- 먼저 공격하는 동물인지. 레벨과 상관없이 항상 나옴
typeLabel.Position = UDim2.fromOffset(0, 33)
typeLabel.Size = UDim2.new(1, 0, 0, 18)

local closeButton = Instance.new("TextButton")
closeButton.AnchorPoint = Vector2.new(1, 0)
closeButton.Position = UDim2.new(1, -4, 0, 4)
closeButton.Size = UDim2.fromOffset(30, 30)
closeButton.BackgroundTransparency = 1
closeButton.Font = Enum.Font.GothamBold
closeButton.TextSize = 16
closeButton.TextColor3 = GRAY
closeButton.Text = "✕"
closeButton.Parent = panel

-- HP 막대
local hpBack = Instance.new("Frame")
hpBack.Size = UDim2.new(1, -28, 0, 20)
hpBack.BackgroundColor3 = Color3.fromRGB(50, 60, 78)
hpBack.Parent = panel
addCorner(hpBack, 6)
local hpFill = Instance.new("Frame")
hpFill.BackgroundColor3 = Color3.fromRGB(220, 60, 60)
hpFill.BorderSizePixel = 0
hpFill.Parent = hpBack
addCorner(hpFill, 6)
local hpLabel = addLabel(13, WHITE, hpBack)
hpLabel.Size = UDim2.fromScale(1, 1)
hpLabel.ZIndex = 2
hpLabel.TextStrokeTransparency = 0.5

-- 속도, 공격력, 방어력: 이름과 숫자를 나눠야 이름이 번역표와 똑같음. "방어"는 물고기 이름이라 쓰지 않음
type Stat = { Info: any, Frame: Frame, Value: TextLabel }
local stats: { Stat } = {}
for _, info in SkillCatalog.AnimalInfo do
	if info.Id == "HP" then
		continue
	end
	local frame = Instance.new("Frame")
	frame.BackgroundTransparency = 1
	frame.Parent = panel
	local title = addLabel(14, GRAY, frame)
	title.Size = UDim2.new(0.5, -4, 1, 0)
	title.TextXAlignment = Enum.TextXAlignment.Right
	title.Text = info.Name
	local value = addLabel(16, WHITE, frame)
	value.Position = UDim2.new(0.5, 4, 0, 0)
	value.Size = UDim2.new(0.5, -4, 1, 0)
	value.TextXAlignment = Enum.TextXAlignment.Left
	table.insert(stats, { Info = info, Frame = frame, Value = value })
end

local outline = Instance.new("Highlight")
outline.Name = "AnimalOutline"
outline.FillTransparency = 1
outline.DepthMode = Enum.HighlightDepthMode.Occluded -- 나무나 언덕 너머로 비쳐 보이지 않게
outline.Enabled = false
outline.Parent = playerGui

-- 고르기 --------------------------------------------------------------------
local selected: Model? = nil
local selectedValue = Instance.new("ObjectValue") -- 고른 동물을 동물추적(SkillUI)에 알려 줌
selectedValue.Name = "SelectedAnimal"
selectedValue.Parent = player

-- 지금 동물을 볼 수 있는 거리. 극한 눈보라에서는 안개 너머의 외곽선이 비치지 않게 보이는 만큼만
local function getRange(): number
	local sight = workspace:GetAttribute("Sight") or 0
	return if sight > 0 then math.min(RANGE, sight) else RANGE
end

local function canSelect(): boolean
	local camera = workspace.CurrentCamera
	return not (player:GetAttribute("BuildMode") or player:GetAttribute("Throwing") or player:GetAttribute("Editing") or player:GetAttribute("ModalOpen") or workspace:GetAttribute("LobbyOpen"))
		and camera ~= nil and camera.CameraType ~= Enum.CameraType.Scriptable -- 소총의 조준경을 보는 중
end

local function refresh()
	local model = selected
	local root = model and model:FindFirstChild("Root") :: BasePart?
	local character = player.Character
	local isGone = not model or not root or not model:IsDescendantOf(workspace) or model:GetAttribute("State") == "Dead"
		or not character or (character:GetPivot().Position - root.Position).Magnitude > getRange() + 20 or workspace:GetAttribute("LobbyOpen")
	selectedValue.Value = if isGone then nil else model
	if isGone then
		selected = nil
		panel.Visible = false
		outline.Enabled, outline.Adornee = false, nil
		return
	end
	local link = (root :: BasePart):FindFirstChild("BodyLink") :: ObjectValue? -- AnimalView 가 그린 몸
	outline.Adornee = link and link.Value
	outline.Enabled = outline.Adornee ~= nil

	local animal = model :: Model
	local color = if animal:GetAttribute("Legend") then ORANGE else YELLOW
	outline.OutlineColor, border.Color = color, color
	nameLabel.TextColor3 = if animal:GetAttribute("Legend") then ORANGE else WHITE
	nameLabel.Text = animal:GetAttribute("DisplayName") or ""

	local isAggressive = animal:GetAttribute("IsAggressive") == true
	typeLabel.Text = if isAggressive then "선공" else "비선공"
	typeLabel.TextColor3 = if isAggressive then RED else GREEN

	local level = SkillCatalog.GetLevel(player, "Animal")
	local height = 58
	hpBack.Visible = level >= SkillCatalog.GetAnimalInfoLevel("HP")
	if hpBack.Visible then
		local hp, maxHP = math.ceil(animal:GetAttribute("HP") or 0), math.max(1, animal:GetAttribute("MaxHP") or 1)
		hpBack.Position = UDim2.fromOffset(14, height)
		hpFill.Size = UDim2.fromScale(math.clamp(hp / maxHP, 0, 1), 1)
		hpLabel.Text = string.format("%d / %d", hp, maxHP)
		height += 26
	end
	local shown: { Stat } = {}
	for _, stat in stats do
		stat.Frame.Visible = level >= stat.Info.Level
		if stat.Frame.Visible then
			stat.Value.Text = tostring(math.round(animal:GetAttribute(stat.Info.Id) or 0))
			table.insert(shown, stat)
		end
	end
	for index, stat in shown do -- 보이는 것끼리 한 줄에 고르게
		stat.Frame.Position = UDim2.new((index - 1) / #shown, 0, 0, height)
		stat.Frame.Size = UDim2.new(1 / #shown, 0, 0, 24)
	end
	height += if #shown > 0 then 28 else 0

	local craftBar = playerGui:FindFirstChild("CraftBar") :: ScreenGui?
	panel.Position = UDim2.new(0.5, 0, 0, TOP + (if craftBar and craftBar.Enabled then CRAFT_HEIGHT else 0))
	panel.Size = UDim2.fromOffset(WIDTH, height)
	panel.Visible = true
end

closeButton.Activated:Connect(function()
	selected = nil
	refresh()
end)

-- 클릭 ----------------------------------------------------------------------
local LEFT, RIGHT, TOUCH = Enum.UserInputType.MouseButton1, Enum.UserInputType.MouseButton2, Enum.UserInputType.Touch
type Press = { Input: InputObject, Since: number, Moved: number, Point: Vector2 }
local press: Press? = nil

UserInputService.InputBegan:Connect(function(input, handled)
	local kind = input.UserInputType
	if kind == LEFT then
		press = nil -- 오른쪽 버튼과 함께 누르면 클릭이 아님 (전진)
	end
	if kind ~= RIGHT and kind ~= TOUCH then
		return
	end
	-- 왼쪽 버튼을 누른 채(쏘기)이거나 두 손가락(확대)이면 클릭이 아님
	local isAlone = press == nil and not UserInputService:IsMouseButtonPressed(LEFT)
	if handled or not isAlone or not canSelect() then
		press = nil
		return
	end
	local point = if kind == TOUCH then Vector2.new(input.Position.X, input.Position.Y) + GuiService:GetGuiInset() else UserInputService:GetMouseLocation()
	press = { Input = input, Since = os.clock(), Moved = 0, Point = point }
end)
UserInputService.InputChanged:Connect(function(input)
	if press and (input.UserInputType == Enum.UserInputType.MouseMovement or input == press.Input) then
		press.Moved += Vector2.new(input.Delta.X, input.Delta.Y).Magnitude
	end
end)
UserInputService.InputEnded:Connect(function(input)
	local now = press
	if not now or input.UserInputType ~= now.Input.UserInputType then
		return
	end
	press = nil
	if os.clock() - now.Since > CLICK_SECONDS or now.Moved > CLICK_MOVE or not canSelect() then
		return
	end
	local root = AimMarker.FindAnimal(now.Point, getRange())
	if root then
		selected = root.Parent :: Model
	elseif input.UserInputType == RIGHT then
		selected = nil -- 터치로 빈 곳을 누르는 것은 도구를 쓰는 것일 수 있어 그대로 둠
	end
	refresh()
end)
UserInputService.WindowFocusReleased:Connect(function()
	press = nil
end)

while true do -- HP 와 레벨이 바뀌거나 동물이 멀어지는 것을 따라감
	task.wait(0.1)
	if selected then
		refresh()
	end
end
