-- ModalPanel (ModuleScript)
-- 화면을 반투명한 검정으로 가리고 가운데에 띄우는 안내 패널. 확인을 누를 때까지 다른 조작(이동, 단축키, 클릭, 상호작용)을 막음
--   게임은 멈추지 않으므로(여럿이 하는 게임) 위험할 때는 띄우지 말 것
-- 쓰는 법:
--   local panel = ModalPanel.new({ Width = 440 })   -- 한 번 만들어 두고 계속 씀. 설정은 모두 생략할 수 있음
--   panel:Show({ Title = "미션1 - 추락", Head = "👉 다음 할 일", Text = "가방 열기", Hint = "B 키를 누르세요.", Button = "확인", OnConfirm = function() end })
--     적지 않은 글은 나오지 않음. 이미 떠 있으면 내용만 바뀜
--   panel:Close()   -- 확인을 누르지 않아도 닫음 (OnConfirm 은 부르지 않음)
--   panel:IsOpen()
--   ModalPanel.SetBlock(true)   -- 패널 없이 조작만 막음 (OpeningUI). 클릭은 막지 않으므로 화면을 덮는 버튼을 따로 둘 것
-- 확인은 버튼, Enter 키, 게임패드 A
-- 하나라도 떠 있는 동안 플레이어 속성 ModalOpen 이 true (입력을 직접 확인하는 코드는 이 속성을 볼 것)

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

local SINK = "ModalPanelSink"
local STOP = "ModalPanelStop"
local CONFIRM_DELAY = 0.3 -- 뜨자마자 다른 것을 누르던 클릭으로 닫히지 않게 (초)
local WHITE = Color3.fromRGB(241, 245, 249)
local YELLOW = Color3.fromRGB(253, 224, 71)

export type Content = { Title: string?, Head: string?, Text: string?, Hint: string?, Button: string?, OnConfirm: (() -> ())? }

local ModalPanel = {}
ModalPanel.__index = ModalPanel

local opened: { any } = {} -- 떠 있는 패널. 마지막 것이 가장 앞

-- 조작 막기 -------------------------------------------------------------------
local function onInput(_, state: Enum.UserInputState, input: InputObject)
	local key = input.KeyCode
	if state == Enum.UserInputState.Begin and (key == Enum.KeyCode.Return or key == Enum.KeyCode.KeypadEnter or key == Enum.KeyCode.ButtonA) then
		local top = opened[#opened]
		if top then
			task.defer(top.Confirm, top)
		end
	end
	return Enum.ContextActionResult.Sink
end

local isBlocked = false -- 패널 없이 막고 있는지
local function updateBlock()
	local isOpen = isBlocked or #opened > 0
	if isOpen == (player:GetAttribute("ModalOpen") == true) then
		return
	end
	player:SetAttribute("ModalOpen", isOpen)
	if isOpen then
		-- 키보드와 게임패드의 입력이 게임에 전해지지 않게 함. 마우스와 손가락은 화면을 덮은 버튼이 막음
		ContextActionService:BindActionAtPriority(SINK, onInput, false, Enum.ContextActionPriority.High.Value + 200,
			Enum.UserInputType.Keyboard, Enum.UserInputType.Gamepad1, Enum.UserInputType.MouseWheel, Enum.UserInputType.MouseButton2, Enum.UserInputType.MouseButton3)
		-- 이미 누르고 있던 키나 조이스틱으로 계속 걷지 않게, 조작이 계산된 바로 뒤에 멈춤
		RunService:BindToRenderStep(STOP, Enum.RenderPriority.Input.Value + 1, function()
			local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid:Move(Vector3.zero)
			end
		end)
	else
		ContextActionService:UnbindAction(SINK)
		RunService:UnbindFromRenderStep(STOP)
	end
end

function ModalPanel.SetBlock(isOn: boolean)
	isBlocked = isOn
	updateBlock()
end

-- 모양 ------------------------------------------------------------------------
local function addCorner(instance: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local function addText(parent: Instance, order: number, textSize: number, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.LayoutOrder = order
	label.Size = UDim2.fromScale(1, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = textSize
	label.TextColor3 = color
	label.TextWrapped = true
	label.Parent = parent
	return label
end

function ModalPanel.new(options: { Width: number?, Color: Color3?, DisplayOrder: number? }?)
	local settings: any = options or {}
	local self: any = setmetatable({ OpenedAt = 0 }, ModalPanel)

	local gui = Instance.new("ScreenGui")
	gui.Name = "ModalPanel"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = settings.DisplayOrder or 60 -- 다른 창과 버튼 안내(45)보다 앞
	gui.Enabled = false

	local cover = Instance.new("TextButton") -- 화면을 덮어 뒤의 버튼과 클릭을 막음
	cover.Name = "Cover"
	cover.Size = UDim2.fromScale(1, 1)
	cover.BackgroundColor3 = Color3.new(0, 0, 0)
	cover.BackgroundTransparency = 0.45
	cover.BorderSizePixel = 0
	cover.AutoButtonColor = false
	cover.Text = ""
	cover.Modal = true -- 시점 고정이나 1인칭에서도 마우스를 쓸 수 있게
	cover.Parent = gui

	local box = Instance.new("Frame")
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromScale(0.5, 0.45)
	box.Size = UDim2.new(1, -32, 0, 0)
	box.AutomaticSize = Enum.AutomaticSize.Y
	box.BackgroundColor3 = Color3.fromRGB(15, 23, 42)
	box.BackgroundTransparency = 0.05
	box.Parent = cover
	addCorner(box, 14)
	local limit = Instance.new("UISizeConstraint") -- 좁은 화면에서는 화면에 맞춰 줄어듦
	limit.MaxSize = Vector2.new(settings.Width or 440, math.huge)
	limit.Parent = box
	local border = Instance.new("UIStroke")
	border.Color = settings.Color or YELLOW
	border.Thickness = 1.5
	border.Parent = box
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 20), UDim.new(0, 20)
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 16), UDim.new(0, 16)
	padding.Parent = box
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 8)
	layout.Parent = box

	self.Labels = {
		Title = addText(box, 1, 18, settings.Color or YELLOW),
		Head = addText(box, 2, 13, Color3.fromRGB(148, 163, 184)),
		Text = addText(box, 3, 22, WHITE),
		Hint = addText(box, 4, 15, Color3.fromRGB(203, 213, 225)),
	}
	local button = Instance.new("TextButton")
	button.LayoutOrder = 5
	button.Size = UDim2.fromOffset(160, 42)
	button.BackgroundColor3 = Color3.fromRGB(37, 99, 235)
	button.Font = Enum.Font.GothamBold
	button.TextSize = 17
	button.TextColor3 = WHITE
	button.Parent = box
	addCorner(button, 10)
	button.Activated:Connect(function()
		self:Confirm()
	end)

	self.Gui, self.Button = gui, button
	gui.Parent = player:WaitForChild("PlayerGui")
	return self
end

function ModalPanel:IsOpen(): boolean
	return self.Gui.Enabled
end

function ModalPanel:Show(content: Content)
	for name, label in self.Labels do
		local text = (content :: any)[name] or ""
		label.Text = text
		label.Visible = text ~= ""
	end
	self.Button.Text = content.Button or "확인"
	self.OnConfirm = content.OnConfirm
	self.OpenedAt = os.clock()
	if not self.Gui.Enabled then
		self.Gui.Enabled = true
		table.insert(opened, self)
		updateBlock()
	end
	if player:GetAttribute("Tester") then -- 로컬 LLM 테스터는 버튼을 누를 수 없으므로 잠깐 뒤 저절로 확인
		local openedAt = self.OpenedAt
		task.delay(2, function()
			if self.Gui.Enabled and self.OpenedAt == openedAt then
				self:Confirm()
			end
		end)
	end
end

function ModalPanel:Close()
	if self.Gui.Enabled then
		self.Gui.Enabled = false
		table.remove(opened, table.find(opened, self))
		updateBlock()
	end
end

-- 확인을 눌렀을 때
function ModalPanel:Confirm()
	if not self.Gui.Enabled or os.clock() - self.OpenedAt < CONFIRM_DELAY then
		return
	end
	self:Close()
	if self.OnConfirm then
		self.OnConfirm()
	end
end

return ModalPanel
