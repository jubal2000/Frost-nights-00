-- StarterPlayer -> StarterPlayerScripts -> SkillShortcuts (ModuleScript)
-- 로컬 파일: src/client/SkillShortcuts.luau
--
-- 스킬 단축 버튼: 스킬 창에서 별표를 켠 스킬이 중앙 아래 장비 칸(GearBar)의 왼쪽에 나옴. SkillUI 가 사용
--   켤 수 있는 것은 눌러서 할 일이 있는 스킬(SkillCatalog 의 IsUsable)뿐이고, 별표를 바꾼 적이 없으면 모두 켜져 있음 (DefaultShortcuts)
--   터치 기기는 화면이 낮으므로 두 줄만 보이고 나머지는 밀어서 봄
--   고른 것은 서버의 SettingsService 가 저장하고 플레이어 속성 Shortcuts("Fire,Track")로 알려 줌
--   동물추적은 다시 쓸 수 있을 때까지 남은 초를 보여 줌 (속성 TrackReadyAt)
--   건설은 오른쪽 아래 메뉴에 없고 여기에만 있음. 제작과 재봉은 오른쪽 아래 메뉴(MenuButtons)에 있어서 별표가 없음
--   장비 칸과 같은 화면(ScreenGui)에 있어서 건축하는 동안에는 함께 감춰짐
--   임무(튜토리얼) 중에는 별표와 상관없이 건설만, 임무에서 배웠거나 지금 눌러야 할 때 나오고 필요 없는 단계에서는 잠김

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))
local WindowLayout = require(ReplicatedStorage:WaitForChild("WindowLayout"))

local ButtonLock = require(script.Parent:WaitForChild("ButtonLock"))
local GuideTarget = require(script.Parent:WaitForChild("GuideTarget")) -- 임무의 버튼 안내가 가리킬 이름표
local MenuButtons = require(script.Parent:WaitForChild("MenuButtons"))
local MissionReveal = require(script.Parent:WaitForChild("MissionReveal"))

local player = Players.LocalPlayer
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local SIZE = MenuButtons.Size -- 오른쪽 아래 메뉴의 버튼과 같은 크기
local GAP = WindowLayout.Gap
local LEFT_SPACE = if isTouch then 150 else MenuButtons.GaugeWidth -- 화면 왼쪽에 비워 둘 너비(게이지, 터치 기기는 이동 조작). 여기까지 닿으면 위로 쌓음
local TOUCH_ROWS = 2 -- 터치 기기에서 한 번에 보이는 줄 수
local RAISED_SPACE = 8 -- 화면이 좁아 장비 칸이 게이지보다 위로 올라갔을 때 비워 둘 너비
local WHITE = Color3.new(1, 1, 1)

local SkillShortcuts = {}

local function getIds(): { string }
	local text = player:GetAttribute("Shortcuts") or SkillCatalog.DefaultShortcuts
	return if text == "" then {} else string.split(text, ",")
end

function SkillShortcuts.IsOn(id: string): boolean
	return table.find(getIds(), id) ~= nil
end

function SkillShortcuts.Toggle(id: string)
	PlayerAction:FireServer("Shortcut", id)
end

local function addText(position: UDim2, size: UDim2, textSize: number, text: string, parent: Instance): TextLabel
	local label = Instance.new("TextLabel")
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

local function addCorner(instance: Instance)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = instance
end

-- 한 번만 부름. use(스킬 Id): 버튼을 눌렀을 때 할 일
function SkillShortcuts.Setup(use: (string) -> ())
	local bar = player:WaitForChild("PlayerGui"):WaitForChild("GearBar"):WaitForChild("Bar") :: Frame
	local gui = bar.Parent :: ScreenGui
	local buttons: { TextButton } = {}
	local trackCover: TextLabel? = nil
	-- 장비 칸의 왼쪽에 붙는 버튼 묶음. 임무 중에 장비 칸이 감춰져 있어도 버튼은 보여야 하므로 장비 칸 안에 넣지 않음
	local area = Instance.new(if isTouch then "ScrollingFrame" else "Frame") :: any
	area.Name = "Shortcuts"
	area.AnchorPoint = Vector2.new(1, 1)
	area.BackgroundTransparency = 1
	area.BorderSizePixel = 0
	area.Parent = gui
	if isTouch then
		area.ScrollingDirection = Enum.ScrollingDirection.Y
		area.ScrollBarThickness = 3
	end

	local function place()
		local half = bar.Size.X.Offset / 2
		area.Position = UDim2.new(0.5, -half, 1, bar.Position.Y.Offset)
		local space = if not isTouch and bar.Position.Y.Offset < -100 then RAISED_SPACE else LEFT_SPACE
		local columns = math.max(1, (gui.AbsoluteSize.X / 2 - half - space) // (SIZE + GAP))
		local lines = math.ceil(#buttons / columns)
		local shownLines = if isTouch then math.min(lines, TOUCH_ROWS) else lines
		area.Size = UDim2.fromOffset(columns * (SIZE + GAP), shownLines * (SIZE + GAP))
		area.Visible = lines > 0
		if isTouch then
			area.CanvasSize = UDim2.fromOffset(0, lines * (SIZE + GAP))
			area.ScrollingEnabled = lines > shownLines
		end
		for index, button in buttons do
			local line = (index - 1) // columns
			local count = math.min(columns, #buttons - line * columns) -- 이 줄의 버튼 수
			local column = (index - 1) % columns
			-- 첫 줄이 맨 아래. 밀어서 보는 터치 기기는 처음 것들이 먼저 보이게 첫 줄이 맨 위
			local row = if isTouch then line else lines - 1 - line
			button.Position = UDim2.fromOffset((columns - count + column) * (SIZE + GAP), row * (SIZE + GAP) + GAP)
		end
	end

	local function draw()
		for _, button in buttons do
			button:Destroy()
		end
		table.clear(buttons)
		trackCover = nil
		local isMission = (player:GetAttribute("TutorialMission") or 0) ~= 0
		for _, id in if isMission then { "Build" } else getIds() do
			if isMission and not MissionReveal.IsShown(id, "Open" .. id) then
				continue -- 아직 배우지 않음
			end
			local info: any = nil
			for _, skill in SkillCatalog.List do
				info = if skill.Id == id then skill else info
			end
			if not info then
				continue
			end
			local button = Instance.new("TextButton")
			button.Name = "Shortcut" .. id
			button.Parent = area
			MenuButtons.Draw(button, info.Icon, info.ShortcutName or info.Name, info.Key or info.ShortcutKey)
			if id == "Track" then
				local cover = addText(UDim2.new(), UDim2.fromScale(1, 1), if isTouch then 20 else 24, "", button)
				cover.BackgroundColor3 = Color3.fromRGB(10, 14, 22)
				cover.BackgroundTransparency = 0.35
				cover.ZIndex = 3
				cover.Visible = false
				addCorner(cover)
				trackCover = cover
			end
			if id == "Build" then
				GuideTarget.Set(button, "Open" .. id)
				if ButtonLock.IsLocked("Open" .. id) then
					button.Interactable = false
					ButtonLock.AddCover(button, 8).Visible = true
				end
			end
			button.Activated:Connect(function()
				use(id)
			end)
			table.insert(buttons, button)
		end
		place()
	end

	player:GetAttributeChangedSignal("Shortcuts"):Connect(draw)
	ButtonLock.OnChange(draw)
	bar:GetPropertyChangedSignal("Position"):Connect(place)
	bar:GetPropertyChangedSignal("Size"):Connect(place)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	draw()

	while true do -- 동물추적의 남은 시간
		if trackCover then
			local left = (player:GetAttribute("TrackReadyAt") or 0) - workspace:GetServerTimeNow()
			trackCover.Visible = left > 0
			trackCover.Text = if left > 0 then tostring(math.ceil(left)) else ""
		end
		task.wait(0.2)
	end
end

return SkillShortcuts
