-- StarterPlayer -> StarterPlayerScripts -> LobbyUI (LocalScript)
-- 로컬 파일: src/client/LobbyUI.client.luau
--
-- 로비 화면 (표시와 요청만. 방의 상태와 시작은 서버의 LobbyService)
--   랭킹: 인원별(4·3·2·1인) 버틴 밤 순위와 내 최고 기록 (보드는 RankBoard. 게임 중에는 RankingUI)
--   방 목록 → 방 만들기(제목·최대 인원·암호) 또는 참여하기 → 방 안(OK·친구 초대·나가기, 방장은 방 설정·시작하기·내보내기·밴)
--   Workspace 속성 LobbyOpen 이 켜져 있을 때만 나옴. 섬으로 떠나면 캐릭터가 생길 때까지 화면을 가리고 있다가 사라짐

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local player = Players.LocalPlayer
local LobbyEvent = ReplicatedStorage:WaitForChild("LobbyEvent")
local RankBoard = require(script.Parent:WaitForChild("RankBoard"))

while not workspace:GetAttribute("LobbyOpen") do
	workspace:GetAttributeChangedSignal("LobbyOpen"):Wait() -- 섬(게임 서버)에서는 켜지지 않으므로 아무것도 그리지 않음
end

local BACKGROUND = Color3.fromRGB(18, 24, 34)
local ROW_COLOR = Color3.fromRGB(38, 48, 64)
local FIELD_COLOR = Color3.fromRGB(10, 14, 22)
local GOLD = Color3.fromRGB(253, 224, 71)
local GRAY = Color3.fromRGB(165, 180, 200)
local WHITE = Color3.new(1, 1, 1)
local GREEN = Color3.fromRGB(46, 125, 80)
local BLUE = Color3.fromRGB(45, 95, 155)
local RED = Color3.fromRGB(140, 58, 58)
local DISABLED = Color3.fromRGB(54, 62, 76)
local PANEL = Vector2.new(720, 460)
local LEFT, CENTER = Enum.TextXAlignment.Left, Enum.TextXAlignment.Center

-- =========================================================================
-- 화면 만들기
-- =========================================================================
local function make(className: string, parent: Instance?, properties: { [string]: any }): any
	local instance = Instance.new(className) :: any
	for name, value in properties do
		instance[name] = value
	end
	instance.Parent = parent
	return instance
end

local function round(instance: Instance, radius: number)
	make("UICorner", instance, { CornerRadius = UDim.new(0, radius) })
end

local function addBox(parent: Instance, position: UDim2, size: UDim2, color: Color3): Frame
	local box = make("Frame", parent, { Position = position, Size = size, BackgroundColor3 = color, BorderSizePixel = 0 })
	round(box, 10)
	return box
end

-- isName: 플레이어가 지은 제목이나 이름. 번역표의 낱말과 같아도 번역하지 않음
local function addText(parent: Instance, position: UDim2, size: UDim2, textSize: number, text: string, color: Color3, align: Enum.TextXAlignment, isName: boolean?): TextLabel
	return make("TextLabel", parent, {
		Position = position, Size = size, BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = textSize,
		TextColor3 = color, TextXAlignment = align, TextTruncate = Enum.TextTruncate.AtEnd, AutoLocalize = not isName, Text = text,
	})
end

local function addButton(parent: Instance, position: UDim2, size: UDim2, text: string, color: Color3, onClick: () -> ()): TextButton
	local button = make("TextButton", parent, {
		Position = position, Size = size, BackgroundColor3 = color, BorderSizePixel = 0, Font = Enum.Font.GothamBold,
		TextSize = 16, TextColor3 = WHITE, Text = text,
	})
	round(button, 10)
	button.Activated:Connect(onClick)
	return button
end

local function setEnabled(button: TextButton, isEnabled: boolean, color: Color3)
	button.Active, button.AutoButtonColor, button.Interactable = isEnabled, isEnabled, isEnabled
	button.BackgroundColor3 = if isEnabled then color else DISABLED
	button.TextTransparency = if isEnabled then 0 else 0.5
end

local function addField(parent: Instance, position: UDim2, size: UDim2, placeholder: string): TextBox
	local box = make("TextBox", parent, {
		Position = position, Size = size, BackgroundColor3 = FIELD_COLOR, BorderSizePixel = 0, Font = Enum.Font.GothamMedium,
		TextSize = 16, TextColor3 = WHITE, PlaceholderText = placeholder, PlaceholderColor3 = Color3.fromRGB(110, 124, 145),
		Text = "", ClearTextOnFocus = false, TextXAlignment = LEFT, AutoLocalize = false, ClipsDescendants = true,
	})
	round(box, 8)
	make("UIPadding", box, { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) })
	return box
end

local gui = make("ScreenGui", nil, { Name = "Lobby", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 200, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
local backdrop = make("TextButton", gui, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, AutoButtonColor = false, Text = "" }) -- 버튼이라서 뒤의 화면이 눌리지 않음
make("UIGradient", backdrop, { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(12, 18, 32), Color3.fromRGB(70, 96, 128)) })

local root = make("Frame", backdrop, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.53), Size = UDim2.fromOffset(PANEL.X, PANEL.Y + 80), BackgroundTransparency = 1 })
local scale = make("UIScale", root, {})
local function fitScreen()
	scale.Scale = math.clamp(math.min(gui.AbsoluteSize.X / (PANEL.X + 32), gui.AbsoluteSize.Y / (PANEL.Y + 150)), 0.3, 1.4)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitScreen)

addText(root, UDim2.new(), UDim2.new(1, 0, 0, 48), 38, "❄️ FROST NIGHTS", WHITE, CENTER, true)
local panel = addBox(root, UDim2.fromOffset(0, 60), UDim2.fromOffset(PANEL.X, PANEL.Y), BACKGROUND)
local message = addText(backdrop, UDim2.new(0, 0, 1, -44), UDim2.new(1, 0, 0, 30), 18, "", GOLD, CENTER)

local function addPage(): Frame
	return make("Frame", panel, { Position = UDim2.fromOffset(20, 16), Size = UDim2.new(1, -40, 1, -32), BackgroundTransparency = 1, Visible = false })
end
local listPage, formPage, roomPage, passwordPage, movePage, rankPage = addPage(), addPage(), addPage(), addPage(), addPage(), addPage()

-- 화면 아래에 잠깐 나오는 알림
local messageCount = 0
local function showMessage(text: string)
	messageCount += 1
	local mine = messageCount
	message.Text = text
	task.delay(4, function()
		if messageCount == mine then
			message.Text = ""
		end
	end)
end

-- =========================================================================
-- 상태와 페이지
-- =========================================================================
local state: any = nil -- 서버가 보낸 마지막 상태
local form: string? = nil -- 방 설정 화면을 여는 중이면 "Create" 또는 "Edit"
local askedRoom: string? = nil -- 암호를 묻는 중인 방
local formMax = 4
local isRankOpen = false -- 랭킹 보드를 보는 중인지
local refresh: () -> () -- 아래에서 정의

-- 방 목록
addText(listPage, UDim2.new(), UDim2.new(0.5, 0, 0, 40), 22, "방 목록", WHITE, LEFT)
local titleField, passwordField -- 방 설정 화면의 입력 칸
local function openForm(kind: string)
	local room = state and state.Room
	form = kind
	titleField.Text = if kind == "Edit" and room then room.Title else ""
	passwordField.Text = if kind == "Edit" and room then room.Password or "" else ""
	formMax = if kind == "Edit" and room then room.Max elseif state then state.MaxMembers else 4
	refresh()
end
addButton(listPage, UDim2.new(1, -170, 0, 0), UDim2.fromOffset(170, 40), "➕ 방 만들기", GREEN, function()
	openForm("Create")
end)
addButton(listPage, UDim2.new(1, -310, 0, 0), UDim2.fromOffset(130, 40), "🏆 랭킹", BLUE, function()
	isRankOpen = true
	refresh()
end)
local returnButton = addButton(listPage, UDim2.fromOffset(0, 52), UDim2.new(1, 0, 0, 40), "↩️ 하던 판으로 돌아가기", BLUE, function()
	LobbyEvent:FireServer("Return")
end)
local list = make("ScrollingFrame", listPage, {
	BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, ScrollingDirection = Enum.ScrollingDirection.Y,
	CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
})
make("UIListLayout", list, { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder })
local emptyText = addText(listPage, UDim2.fromScale(0, 0.45), UDim2.new(1, 0, 0, 40), 17, "아직 방이 없어요. 새로 만들어 보세요!", GRAY, CENTER)

-- 랭킹 보드
local rankBoard = RankBoard.new(rankPage)
addButton(rankPage, UDim2.new(1, -140, 0, 0), UDim2.fromOffset(140, 40), "↩️ 방 목록", DISABLED, function()
	isRankOpen = false
	refresh()
end)

-- 방 설정 (만들기와 바꾸기가 함께 씀)
local formTitle = addText(formPage, UDim2.new(), UDim2.new(1, 0, 0, 40), 22, "", WHITE, LEFT)
addText(formPage, UDim2.fromOffset(0, 66), UDim2.fromOffset(130, 44), 17, "방 제목", GRAY, LEFT)
titleField = addField(formPage, UDim2.fromOffset(140, 66), UDim2.new(1, -140, 0, 44), "비워 두면 이름으로 정해요")
addText(formPage, UDim2.fromOffset(0, 134), UDim2.fromOffset(130, 44), 17, "최대 인원", GRAY, LEFT)
local maxButtons: { TextButton } = {}
addText(formPage, UDim2.fromOffset(0, 202), UDim2.fromOffset(130, 44), 17, "암호", GRAY, LEFT)
passwordField = addField(formPage, UDim2.fromOffset(140, 202), UDim2.new(1, -140, 0, 44), "비워 두면 누구나 들어올 수 있어요")
addText(formPage, UDim2.fromOffset(140, 252), UDim2.new(1, -140, 0, 24), 14, "초대한 친구는 암호 없이 들어와요", GRAY, LEFT)
addButton(formPage, UDim2.new(0, 0, 1, -48), UDim2.fromOffset(160, 48), "취소", DISABLED, function()
	form = nil
	refresh()
end)
local saveButton = addButton(formPage, UDim2.new(1, -240, 1, -48), UDim2.fromOffset(240, 48), "", GREEN, function()
	if form then
		LobbyEvent:FireServer(form, { Title = titleField.Text, Max = formMax, Password = passwordField.Text })
		if form == "Edit" then
			form = nil
			refresh()
		end
	end
end)

-- 암호 묻기
addText(passwordPage, UDim2.fromOffset(0, 90), UDim2.new(1, 0, 0, 40), 22, "🔒 암호를 입력하세요", WHITE, CENTER)
local answerField = addField(passwordPage, UDim2.new(0.5, -160, 0, 150), UDim2.fromOffset(320, 48), "암호")
local function sendPassword()
	if askedRoom and answerField.Text ~= "" then
		LobbyEvent:FireServer("Join", askedRoom, answerField.Text)
	end
end
answerField.FocusLost:Connect(function(isEnter)
	if isEnter then
		sendPassword()
	end
end)
addButton(passwordPage, UDim2.new(0.5, -160, 0, 220), UDim2.fromOffset(150, 48), "취소", DISABLED, function()
	askedRoom = nil
	refresh()
end)
addButton(passwordPage, UDim2.new(0.5, 10, 0, 220), UDim2.fromOffset(150, 48), "참여하기", GREEN, sendPassword)

-- 방 안
local roomTitle = addText(roomPage, UDim2.new(), UDim2.new(1, -300, 0, 40), 22, "", WHITE, LEFT, true)
local editButton = addButton(roomPage, UDim2.new(1, -290, 0, 0), UDim2.fromOffset(140, 40), "⚙️ 방 설정", DISABLED, function()
	openForm("Edit")
end)
addButton(roomPage, UDim2.new(1, -140, 0, 0), UDim2.fromOffset(140, 40), "🚪 나가기", RED, function()
	LobbyEvent:FireServer("Leave")
end)
local seats = make("Frame", roomPage, { Position = UDim2.fromOffset(0, 54), Size = UDim2.new(1, 0, 0, 270), BackgroundTransparency = 1 })
make("UIListLayout", seats, { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder })
local statusText = addText(roomPage, UDim2.new(0, 0, 1, -88), UDim2.new(1, 0, 0, 28), 16, "", GOLD, CENTER)
local inviteButton = addButton(roomPage, UDim2.new(0, 0, 1, -50), UDim2.fromOffset(200, 50), "👋 친구 초대", BLUE, function()
	local room = state and state.Room
	if not room then
		return
	elseif not room.LaunchData then
		showMessage("Studio 와 비공개 서버에서는 초대할 수 없어요.")
		return
	end
	local isOk, canInvite = pcall(SocialService.CanSendGameInviteAsync, SocialService, player)
	if not isOk or not canInvite then
		showMessage("이 계정이나 기기에서는 초대를 보낼 수 없어요.")
		return
	end
	local options = Instance.new("ExperienceInviteOptions")
	options.LaunchData = room.LaunchData -- 초대를 누른 친구를 이 방으로 데려옴
	pcall(SocialService.PromptGameInvite, SocialService, player, options)
end)
local startButton = addButton(roomPage, UDim2.new(0.5, -110, 1, -50), UDim2.fromOffset(220, 50), "▶️ 시작하기", GREEN, function()
	LobbyEvent:FireServer("StartNow")
end)
local readyButton = addButton(roomPage, UDim2.new(1, -200, 1, -50), UDim2.fromOffset(200, 50), "", GREEN, function()
	local room = state and state.Room
	if room then
		for _, member in room.Members do
			if member.UserId == player.UserId then
				LobbyEvent:FireServer("Ready", not member.IsReady)
			end
		end
	end
end)

addText(movePage, UDim2.fromScale(0, 0.42), UDim2.new(1, 0, 0, 50), 24, "✈️ 이동하는 중이에요...", WHITE, CENTER)

-- =========================================================================
-- 그리기
-- =========================================================================
-- 줄을 모두 지우고 다시 만듦
local function clearRows(parent: Instance)
	for _, child in parent:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
end

local function drawList()
	returnButton.Visible = state.Return ~= nil
	local top = if state.Return then 104 else 54
	list.Position = UDim2.fromOffset(0, top)
	list.Size = UDim2.new(1, 0, 1, -top)
	emptyText.Visible = #state.Rooms == 0
	clearRows(list)
	for index, room in state.Rooms do
		local row = addBox(list, UDim2.new(), UDim2.new(1, -12, 0, 58), ROW_COLOR)
		row.LayoutOrder = index
		addText(row, UDim2.fromOffset(16, 7), UDim2.new(1, -330, 0, 24), 17, (if room.IsLocked then "🔒 " else "") .. room.Title, WHITE, LEFT, true)
		addText(row, UDim2.fromOffset(16, 31), UDim2.new(1, -330, 0, 20), 13, "👑 " .. room.Host, GRAY, LEFT, true)
		addText(row, UDim2.new(1, -304, 0, 0), UDim2.new(0, 110, 1, 0), 14, if room.IsPlaying then string.format("🌙 %d밤째", room.Nights + 1) else "기다리는 중", if room.IsPlaying then GOLD else GRAY, CENTER)
		addText(row, UDim2.new(1, -190, 0, 0), UDim2.new(0, 60, 1, 0), 16, string.format("%d / %d", room.Count, room.Max), WHITE, CENTER)
		local isFull = room.Count >= room.Max
		local button = addButton(row, UDim2.new(1, -122, 0.5, -19), UDim2.fromOffset(110, 38), if isFull then "가득 참" else "참여하기", GREEN, function()
			LobbyEvent:FireServer("Join", room.Id, "") -- 암호가 있으면 서버가 물어봄
		end)
		setEnabled(button, not isFull, GREEN)
	end
end

local function drawForm()
	formTitle.Text = if form == "Edit" then "⚙️ 방 설정" else "➕ 방 만들기"
	saveButton.Text = if form == "Edit" then "저장" else "만들기"
	for count = #maxButtons + 1, state.MaxMembers do
		maxButtons[count] = addButton(formPage, UDim2.fromOffset(140 + (count - 1) * 74, 134), UDim2.fromOffset(64, 44), tostring(count), ROW_COLOR, function()
			formMax = count
			refresh()
		end)
	end
	local members = if form == "Edit" and state.Room then #state.Room.Members else 1
	for count, button in maxButtons do
		setEnabled(button, count >= members, if count == formMax then BLUE else ROW_COLOR) -- 지금 있는 사람보다 적게는 못 고름
	end
end

local function updateStatus()
	local room = state and state.Room
	if not room then
		return
	end
	statusText.TextSize = if room.StartAt then 26 else 16
	if room.StartAt then
		statusText.Text = string.format("⏱️ 모두 준비됐어요! %d초 뒤 시작해요", math.max(1, math.ceil(room.StartAt - workspace:GetServerTimeNow())))
	elseif #room.Members == 1 and room.Max > 1 then
		statusText.Text = "혼자 시작하려면 OK 를 누르세요"
	else
		statusText.Text = "모두 OK 하면 시작해요"
	end
end

-- 내보내기와 밴은 두 번 눌러야 함. 첫 번째로 누른 버튼을 잠시 기억함 (줄은 상태가 올 때마다 다시 만들어지므로 따로 적어 둠)
local asked = { UserId = 0, Kind = "", Until = 0 }
local function addRemoveButton(row: Frame, x: number, kind: string, userId: number)
	local isAsked = asked.UserId == userId and asked.Kind == kind and os.clock() < asked.Until
	local text = if isAsked then "정말요?" elseif kind == "Ban" then "밴" else "내보내기"
	addButton(row, UDim2.new(1, x, 0.5, -18), UDim2.fromOffset(84, 36), text, if isAsked then RED else DISABLED, function()
		if asked.UserId == userId and asked.Kind == kind and os.clock() < asked.Until then
			asked.Until = 0
			LobbyEvent:FireServer(kind, userId)
			return
		end
		asked = { UserId = userId, Kind = kind, Until = os.clock() + 3 }
		refresh()
		task.delay(3.1, refresh)
	end)
end

local function drawRoom()
	local room = state.Room
	roomTitle.Text = (if room.IsLocked then "🔒 " else "") .. room.Title
	editButton.Visible, startButton.Visible = room.IsHost, room.IsHost
	clearRows(seats)
	local isReady = false
	for index = 1, room.Max do
		local member = room.Members[index]
		local row = addBox(seats, UDim2.new(), UDim2.new(1, 0, 0, 58), if member then ROW_COLOR else FIELD_COLOR)
		row.LayoutOrder = index
		if member then
			local face = make("ImageLabel", row, {
				Position = UDim2.fromOffset(9, 9), Size = UDim2.fromOffset(40, 40), BackgroundColor3 = BACKGROUND, BorderSizePixel = 0,
				Image = if member.UserId > 0 then string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=48&h=48", member.UserId) else "", -- 테스트용 가짜 플레이어는 그림이 없음
			})
			round(face, 20)
			local canRemove = room.IsHost and member.UserId ~= player.UserId
			local right = if canRemove then 184 else 0 -- 방장에게만 나오는 버튼 두 개의 자리
			if canRemove then
				addRemoveButton(row, -184, "Kick", member.UserId)
				addRemoveButton(row, -94, "Ban", member.UserId)
			end
			addText(row, UDim2.fromOffset(62, 0), UDim2.new(1, -230 - right, 1, 0), 17, (if index == 1 then "👑 " else "") .. member.Name, WHITE, LEFT, true)
			addText(row, UDim2.new(1, -150 - right, 0, 0), UDim2.new(0, 134, 1, 0), 16, if member.IsReady then "✅ OK" else "기다리는 중", if member.IsReady then Color3.fromRGB(134, 239, 172) else GRAY, CENTER)
			isReady = isReady or member.UserId == player.UserId and member.IsReady
		else
			addText(row, UDim2.fromOffset(62, 0), UDim2.new(1, -80, 1, 0), 15, "빈자리", Color3.fromRGB(95, 108, 128), LEFT)
		end
	end
	readyButton.Text = if isReady then "OK 취소" else "👍 OK"
	readyButton.BackgroundColor3 = if isReady then DISABLED else GREEN
	setEnabled(startButton, room.StartAt ~= nil, GREEN) -- 모두 OK 하기 전에는 누를 수 없음
	setEnabled(inviteButton, #room.Members < room.Max, BLUE)
	updateStatus()
end

function refresh()
	if not state then
		return
	end
	local isMoving = state.IsMoving or state.Room and state.Room.IsStarting
	local page = if isMoving then movePage
		elseif form then formPage
		elseif state.Room then roomPage
		elseif askedRoom then passwordPage
		elseif isRankOpen then rankPage
		else listPage
	for _, other in { listPage, formPage, roomPage, passwordPage, movePage, rankPage } do
		other.Visible = other == page
	end
	if page == formPage then
		drawForm()
	elseif page == roomPage then
		drawRoom()
	elseif page == listPage then
		drawList()
	elseif page == rankPage then
		rankBoard.Refresh()
	end
end

-- =========================================================================
-- 서버의 소식
-- =========================================================================
local connection = LobbyEvent.OnClientEvent:Connect(function(kind, value)
	if kind == "State" then
		local hadRoom, room = state and state.Room, value.Room
		state = value
		if room then
			askedRoom, isRankOpen = nil, false
			if form == "Create" or form == "Edit" and not room.IsHost then
				form = nil -- 방이 만들어졌거나 다른 방에 들어옴
			end
		elseif hadRoom then
			form = nil
		end
		refresh()
	elseif kind == "Ranking" then
		rankBoard.SetRanking(value)
	elseif kind == "Notice" then
		showMessage(value)
	elseif kind == "AskPassword" then
		askedRoom, form = value, nil
		answerField.Text = ""
		refresh()
		answerField:CaptureFocus()
	end
end)

-- 로비에서는 게임의 단축키(가방, 장비 창 등)가 뒤에서 열리지 않게 막음. 글자를 입력하는 동안에는 상관없음
local KEYS = { "B", "C", "E", "F", "G", "K", "L", "M", "P", "Q", "R", "V", "X", "One", "Two", "Three" }
local codes = {}
for _, name in KEYS do
	table.insert(codes, (Enum.KeyCode :: any)[name])
end
ContextActionService:BindActionAtPriority("LobbyKeys", function()
	return Enum.ContextActionResult.Sink
end, false, Enum.ContextActionPriority.High.Value + 1000, table.unpack(codes))

gui.Parent = player:WaitForChild("PlayerGui")
fitScreen()
LobbyEvent:FireServer("Hello")

while workspace:GetAttribute("LobbyOpen") do
	task.wait(0.2)
	updateStatus() -- 남은 초
end

-- 섬으로: 캐릭터가 생길 때까지 가리고 있음 (Studio 에서만 여기까지 옴. 실제 게임에서는 다른 서버로 옮겨짐)
connection:Disconnect()
state = { IsMoving = true }
refresh()
if not player.Character then
	player.CharacterAdded:Wait()
end
task.wait(1) -- 시작 지점에 자리 잡는 동안
ContextActionService:UnbindAction("LobbyKeys")
gui:Destroy()
