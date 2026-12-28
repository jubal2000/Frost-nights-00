-- StarterPlayer -> StarterPlayerScripts -> MoveControl (LocalScript)
-- 로컬 파일: src/client/MoveControl.client.luau
--
-- 키보드와 마우스의 이동 조작 두 가지. 카메라가 보는 쪽으로 나아가고, A·D 로 옆으로 비켜 갈 수 있음
--   마우스 전진: 오른쪽 버튼을 누른 채 왼쪽 버튼을 누르는 동안
--     왼쪽을 먼저 누르고 오른쪽을 누르는 것은 쏘기(AimMarker, Hunting)라서, 누른 순서로 구분함
--     오른쪽 버튼을 누르는 동안의 왼쪽 클릭으로는 도구를 쓰거나 불 메뉴를 열거나 짓지 않음 (FireMenu 와 BuildUI 도 오른쪽 버튼을 확인함)
--   자동 달리기: Z 키로 켜고 끔. W·S(위아래 화살표)를 누르거나, 쉬거나, 기절하거나, 패널이 뜨면 꺼짐

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local RUN_KEY = Enum.KeyCode.Z
local STOP_KEYS = { Enum.KeyCode.W, Enum.KeyCode.S, Enum.KeyCode.Up, Enum.KeyCode.Down }

local isRightHeld = false
local isMouseWalking = false
local isAutoRunning = false
local quietTool: Tool? = nil -- 왼쪽 클릭으로 쓰이지 않게 막아 둔 도구

local function stopAll()
	isMouseWalking, isAutoRunning = false, false
end

local function canMove(): boolean
	return not player:GetAttribute("ModalOpen") and not player:GetAttribute("Downed") and not player:GetAttribute("Editing")
		and not workspace:GetAttribute("LobbyOpen") and workspace:GetAttribute("Phase") ~= "Over"
end

-- 오른쪽 버튼을 누르고 있는 동안에는 왼쪽 클릭으로 손에 든 도구가 쓰이지 않게 함
local function updateTool()
	local tool = if isRightHeld and player.Character then player.Character:FindFirstChildOfClass("Tool") else nil
	if tool == quietTool then
		return
	end
	if quietTool then
		quietTool.ManualActivationOnly = false
	end
	if tool then
		tool.ManualActivationOnly = true
	end
	quietTool = tool
end

UserInputService.InputBegan:Connect(function(input, handled)
	if handled then
		return -- 버튼이나 창을 눌렀거나 글자를 입력하는 중
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		isRightHeld = true
		updateTool()
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		if isRightHeld and canMove() and not player:GetAttribute("Throwing") then -- 돌을 겨누는 중의 오른쪽 클릭은 던지기
			isMouseWalking, isAutoRunning = true, false
		end
	elseif input.KeyCode == RUN_KEY then
		isAutoRunning = not isAutoRunning and canMove()
	elseif table.find(STOP_KEYS, input.KeyCode) then
		isAutoRunning = false
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		isRightHeld, isMouseWalking = false, false
		updateTool()
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		isMouseWalking = false
	end
end)
UserInputService.WindowFocusReleased:Connect(function() -- 다른 창으로 넘어가면 버튼을 뗀 것을 알 수 없음
	isRightHeld, isMouseWalking = false, false
	updateTool()
end)
player:GetAttributeChangedSignal("Resting"):Connect(function()
	if (player:GetAttribute("Resting") or "") ~= "" then
		stopAll()
	end
end)
player.CharacterAdded:Connect(stopAll)

-- 기본 조작이 이동 방향을 정한 바로 뒤에 덮어씀
RunService:BindToRenderStep("MoveControl", Enum.RenderPriority.Input.Value + 1, function()
	updateTool() -- 누르고 있는 동안 도구를 바꿔 들 수 있음
	if not isMouseWalking and not isAutoRunning then
		return
	elseif not canMove() then
		stopAll()
		return
	end
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local camera = workspace.CurrentCamera.CFrame
	local side = camera.RightVector * Vector3.new(1, 0, 1)
	if side.Magnitude < 0.01 then
		return
	end
	side = side.Unit
	local direction = Vector3.yAxis:Cross(side) -- 카메라가 보는 쪽 (위나 아래를 보고 있어도 수평으로)
	if not UserInputService:GetFocusedTextBox() then
		direction += side * ((if UserInputService:IsKeyDown(Enum.KeyCode.D) then 1 else 0) - (if UserInputService:IsKeyDown(Enum.KeyCode.A) then 1 else 0))
	end
	humanoid:Move(direction.Unit)
end)
