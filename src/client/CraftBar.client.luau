-- StarterPlayer -> StarterPlayerScripts -> CraftBar (LocalScript)
-- 로컬 파일: src/client/CraftBar.client.luau
--
-- 제작·재봉·수선과 구급상자 사용, 불 피우기, 잡은 동물 확인의 진행 게이지. 플레이어 속성 CraftName, CraftStartedAt, CraftSeconds 를 보고 그림
-- 여러 개를 이어서 만드는 중이면 "그만" 버튼이 함께 나옴
-- 실패하면(GameEvent "CraftEnd") 멈춘 자리에서 붉게 바뀐 뒤 사라짐. 성공 여부는 끝나야 알 수 있음

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")

local RESULT_SECONDS = 1.2 -- 결과를 보여 주는 시간
local YELLOW, GREEN, RED = Color3.fromRGB(253, 224, 71), Color3.fromRGB(74, 222, 128), Color3.fromRGB(239, 68, 68)

local gui = Instance.new("ScreenGui")
gui.Name = "CraftBar"
gui.ResetOnSpawn = false
gui.DisplayOrder = 15 -- 제작 창 위에 보이게
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local function addCorner(instance: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0)
panel.Position = UDim2.new(0.5, 0, 0, 104) -- 위쪽 알림 바로 아래
panel.Size = UDim2.fromOffset(320, 58)
panel.BackgroundColor3 = Color3.fromRGB(18, 24, 34)
panel.BackgroundTransparency = 0.1
panel.Parent = gui
addCorner(panel, 10)
local border = Instance.new("UIStroke")
border.Color = Color3.fromRGB(74, 98, 132)
border.Parent = panel
local label = Instance.new("TextLabel")
label.Position = UDim2.fromOffset(14, 6)
label.Size = UDim2.new(1, -28, 0, 24)
label.BackgroundTransparency = 1
label.Font = Enum.Font.GothamBold
label.TextSize = 15
label.TextColor3 = Color3.new(1, 1, 1)
label.TextXAlignment = Enum.TextXAlignment.Left
label.TextTruncate = Enum.TextTruncate.AtEnd
label.Parent = panel
local back = Instance.new("Frame")
back.Position = UDim2.fromOffset(14, 35)
back.Size = UDim2.new(1, -28, 0, 12)
back.BackgroundColor3 = Color3.fromRGB(50, 60, 78)
back.Parent = panel
addCorner(back, 6)
local fill = Instance.new("Frame")
fill.Size = UDim2.fromScale(0, 1)
fill.BorderSizePixel = 0
fill.Parent = back
addCorner(fill, 6)

-- 여러 개를 이어서 만드는 동안(속성 CraftBatch)에만 나오는 버튼. 지금 만드는 것까지만 만들고 끝남
local stopButton = Instance.new("TextButton")
stopButton.Position = UDim2.new(1, -74, 0, 6)
stopButton.Size = UDim2.fromOffset(60, 25)
stopButton.BackgroundColor3 = Color3.fromRGB(150, 56, 56)
stopButton.Font = Enum.Font.GothamBold
stopButton.TextSize = 14
stopButton.TextColor3 = Color3.new(1, 1, 1)
stopButton.Text = "그만"
stopButton.Visible = false
stopButton.Parent = panel
addCorner(stopButton, 6)
stopButton.Activated:Connect(function()
	stopButton.Visible = false
	ReplicatedStorage:WaitForChild("PlayerAction"):FireServer("StopCraft")
end)
player:GetAttributeChangedSignal("CraftBatch"):Connect(function()
	local isBatch = player:GetAttribute("CraftBatch") == true
	stopButton.Visible = isBatch
	label.Size = UDim2.new(1, if isBatch then -96 else -28, 0, 24)
end)

local name = "" -- 만들고 있는(또는 방금 끝난) 것
local ratio = 0
local hideAt = 0 -- 끝난 뒤 사라질 시각

GameEvent.OnClientEvent:Connect(function(eventType, payload)
	if eventType ~= "CraftEnd" or type(payload) ~= "table" then
		return
	end
	hideAt = os.clock() + RESULT_SECONDS
	if payload.IsSuccess then
		ratio = 1
	end
	label.Text = name .. "   " .. (payload.Text or if payload.IsSuccess then "완성!" else "실패")
	fill.BackgroundColor3 = if payload.IsSuccess then GREEN else RED
	fill.Size = UDim2.fromScale(ratio, 1)
end)

RunService.RenderStepped:Connect(function()
	local current = player:GetAttribute("CraftName") or ""
	if current ~= "" then
		name = current
		local passed = workspace:GetServerTimeNow() - (player:GetAttribute("CraftStartedAt") or 0)
		ratio = math.clamp(passed / math.max(0.1, player:GetAttribute("CraftSeconds") or 1), 0, 1)
		label.Text = string.format("%s   %d%%", name, math.floor(ratio * 100))
		fill.BackgroundColor3 = YELLOW
		fill.Size = UDim2.fromScale(ratio, 1)
		hideAt = os.clock() + 0.2 -- 결과가 도착할 때까지 잠깐 남겨 둠
	end
	gui.Enabled = os.clock() < hideAt
end)
