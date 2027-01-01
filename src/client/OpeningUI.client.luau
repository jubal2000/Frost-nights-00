-- StarterPlayer -> StarterPlayerScripts -> OpeningUI (LocalScript)
-- 로컬 파일: src/client/OpeningUI.client.luau
--
-- 판이 시작될 때의 추락 장면. 내 화면에만 보이고, 실제 날씨(추위, 불, 바람)는 바뀌지 않음
--   0) 처음에는 검은 화면(ReplicatedFirst 의 BootCover)에서 눈보라색으로 서서히 바뀌고, 캐릭터와 눈보라가 준비되면 걷음 (맑은 섬이 잠깐 보였다가 바뀌며 깜빡이지 않게)
--   1) 다른 UI 와 조작을 모두 막고, 아주 거센 눈보라 속에서 화면 가운데에 안내를 크게 보여 줌
--   2) Workspace 속성 OpeningSeconds 가 지나면 UI 와 조작이 돌아오고 임무가 시작됨. 눈보라는 OpeningFade 동안 서서히 약해짐
-- 서버가 플레이어 속성 OpeningNumber 를 올리면 시작함 (판에 다시 들어온 사람은 0 이라 나오지 않음). 시간 설정은 GameConfig.Opening
-- 내 화면에서만 쓰는 플레이어 속성: OpeningOn(안내가 나오는 중), OpeningStorm(눈보라의 세기 0~1. StormFX 와 SnowFX 가 그림)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local ModalPanel = require(script.Parent:WaitForChild("ModalPanel"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- 처음에 화면을 덮는 덮개. ReplicatedFirst 의 BootCover 가 검은색으로 먼저 만들어 둠
-- 화면 크기가 자리 잡으면 눈보라색으로 서서히 바꾸고, 준비가 끝나면 걷고 다시 쓰지 않음
local STORM_COLOR = Color3.fromRGB(218, 226, 234) -- StormFX 의 낮 눈보라색(DAY_COLOR)과 같게
local COLOR_SECONDS, CLEAR_SECONDS = 1, 1.2 -- 검은색에서 눈보라색으로 바뀌는 시간, 걷히는 시간
local coverGui = playerGui:WaitForChild("OpeningCover", 1) -- 없으면(Rojo 가 아직 옮기지 않음) 덮개 없이 시작
local bootCover = coverGui and coverGui:FindFirstChild("Cover")

local isColored = bootCover == nil -- 눈보라색으로 다 바뀌었는지
task.spawn(function()
	if not bootCover then
		return
	end
	-- 창 크기가 0.3초 동안 그대로일 때까지 (길어도 3초)
	local endsAt, size, sameSince = os.clock() + 3, Vector2.zero, os.clock()
	while os.clock() < endsAt and os.clock() - sameSince < 0.3 do
		local camera = workspace.CurrentCamera
		if camera and camera.ViewportSize ~= size then
			size, sameSince = camera.ViewportSize, os.clock()
		end
		task.wait()
	end
	local tween = TweenService:Create(bootCover, TweenInfo.new(COLOR_SECONDS), { BackgroundColor3 = STORM_COLOR })
	tween:Play()
	tween.Completed:Wait()
	isColored = true
end)

local isCleared = bootCover == nil
local function clearCover()
	if isCleared then
		return
	end
	isCleared = true
	local tween = TweenService:Create(bootCover, TweenInfo.new(CLEAR_SECONDS), { BackgroundTransparency = 1 })
	tween.Completed:Once(function()
		coverGui:Destroy()
	end)
	tween:Play()
end

-- 로비 화면이 걷히고 캐릭터가 생길 때까지 기다림 (길어도 30초)
local function waitForCharacter()
	local waitUntil = os.clock() + 30
	while os.clock() < waitUntil and (workspace:GetAttribute("LobbyOpen") or playerGui:FindFirstChild("Lobby") or not (player.Character and player.Character:FindFirstChild("HumanoidRootPart"))) do
		task.wait(0.1)
	end
	if not isCleared then
		task.wait(0.5) -- 카메라가 캐릭터에게 가고 눈보라가 그려지는 동안
		while not isColored do
			task.wait()
		end
	end
end

local MESSAGE = "폭설에 착륙하던 비행기가 추락했습니다.\n구조가 될 때까지 생존해야 합니다."

-- 감출 화면. 잠깐씩만 켜지는 것(메뉴, 조준경, 제작 진행 등)은 시작할 때 꺼져 있으므로 넣지 않음
local HIDDEN = {
	"SurvivalHUD", "FrostOverlay", "HurtFlash", "GearBar", "InventoryUI", "EquipmentUI", "SkillUI", "MarketUI", "BaitPicker",
	"MemberUI", "SettingsUI", "RankingUI", "MapEditor", "ItemGiver", "TutorialUI", "AnimalSelect", "TouchGui",
}
local CORE = { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Chat, Enum.CoreGuiType.EmotesMenu, Enum.CoreGuiType.Health }

local gui = Instance.new("ScreenGui")
gui.Name = "Opening"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 150 -- 로비(200)보다는 뒤
gui.Enabled = false
gui.Parent = playerGui
local cover = Instance.new("TextButton") -- 클릭과 손가락이 게임에 전해지지 않게 화면을 덮음
cover.Size = UDim2.fromScale(1, 1)
cover.BackgroundColor3 = Color3.new(0, 0, 0)
cover.BackgroundTransparency = 0.6
cover.BorderSizePixel = 0
cover.AutoButtonColor = false
cover.Text = ""
cover.Modal = true
cover.Parent = gui
local label = Instance.new("TextLabel")
label.AnchorPoint = Vector2.new(0.5, 0.5)
label.Position = UDim2.fromScale(0.5, 0.5)
label.Size = UDim2.fromScale(0.86, 0.36)
label.BackgroundTransparency = 1
label.Font = Enum.Font.GothamBlack
label.TextScaled = true -- 휴대폰에서도 넘치지 않게
label.TextColor3 = Color3.new(1, 1, 1)
label.TextStrokeColor3 = Color3.fromRGB(10, 16, 28)
label.Text = MESSAGE
label.Parent = cover
local sizeLimit = Instance.new("UITextSizeConstraint")
sizeLimit.MaxTextSize = 52
sizeLimit.Parent = label

-- UI 감추기 --------------------------------------------------------------------
local isHiding = false
local hiddenCore = {}
local function applyHide()
	for _, name in HIDDEN do -- 나중에 만들어진 것도 감추도록 계속 확인
		local other = playerGui:FindFirstChild(name)
		if other and other:IsA("ScreenGui") then
			other.Enabled = false
		end
	end
end
RunService.RenderStepped:Connect(function()
	if isHiding then
		applyHide()
	end
end)
local function setHidden(isHidden: boolean)
	if isHiding == isHidden then
		return
	end
	isHiding = isHidden
	if isHidden then
		applyHide()
		hiddenCore = {}
		for _, kind in CORE do
			if StarterGui:GetCoreGuiEnabled(kind) then
				table.insert(hiddenCore, kind)
				StarterGui:SetCoreGuiEnabled(kind, false)
			end
		end
	else
		for _, name in HIDDEN do
			local other = playerGui:FindFirstChild(name)
			if other and other:IsA("ScreenGui") then
				other.Enabled = true
			end
		end
		for _, kind in hiddenCore do
			StarterGui:SetCoreGuiEnabled(kind, true)
		end
	end
end

-- 장면 ------------------------------------------------------------------------
local isPlaying = false
local playNumber = 0 -- 새로 시작하면 앞서 약해지던 눈보라는 멈춤

local function play()
	if isPlaying then
		return
	end
	isPlaying = true
	playNumber += 1
	local number = playNumber
	player:SetAttribute("OpeningOn", true)
	player:SetAttribute("OpeningStorm", 1)
	player:SetAttribute("OpenWindow", "") -- 앞 판에서 열어 둔 창을 닫음
	setHidden(true)
	ModalPanel.SetBlock(true)
	cover.BackgroundTransparency = 0.6
	label.TextTransparency, label.TextStrokeTransparency = 1, 1
	gui.Enabled = true

	waitForCharacter() -- 이때부터 시간을 셈
	clearCover()
	TweenService:Create(label, TweenInfo.new(1.2), { TextTransparency = 0, TextStrokeTransparency = 0.3 }):Play()
	task.wait(workspace:GetAttribute("OpeningSeconds") or 10)
	local fade = TweenInfo.new(1)
	TweenService:Create(label, fade, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	TweenService:Create(cover, fade, { BackgroundTransparency = 1 }):Play()
	task.wait(1)

	gui.Enabled = false
	ModalPanel.SetBlock(false)
	setHidden(false)
	isPlaying = false
	player:SetAttribute("OpeningOn", false) -- 임무 안내(TutorialUI)가 이때부터 나옴

	-- 눈보라가 서서히 약해짐
	local seconds = math.max(0.1, workspace:GetAttribute("OpeningFade") or 12)
	local startedAt = os.clock()
	while number == playNumber do
		local left = 1 - (os.clock() - startedAt) / seconds
		player:SetAttribute("OpeningStorm", math.max(0, left))
		if left <= 0 then
			break
		end
		task.wait(0.1)
	end
end

local function check()
	if (player:GetAttribute("OpeningNumber") or 0) > 0 then
		task.spawn(play)
	end
end

-- 서버가 상태를 정해 줄 때까지는 빈 게이지와 버튼이 잠깐 보이지 않게 감춰 둠
setHidden(true)
player:GetAttributeChangedSignal("OpeningNumber"):Connect(check)
while player:GetAttribute("HP") == nil do
	task.wait()
end
check()
if not isPlaying then -- 추락 장면이 없는 사람(다시 들어온 사람 등)도 준비되면 화면을 걷음
	setHidden(false)
	waitForCharacter()
	if not isPlaying then
		clearCover()
	end
end
