-- StarterPlayer -> StarterPlayerScripts -> RestControl (LocalScript)
-- 로컬 파일: src/client/RestControl.client.luau
--
-- 침대나 의자, 불 앞에서 쉬는 동안(속성 Resting) 움직이거나 뛰어오르려고 하면 서버에 일어나겠다고 알림
--   쉬는 동안에는 몸이 고정돼 있어서, 이동 키와 조이스틱의 입력을 직접 확인
--   (PlayerModule 은 Studio 버전에 따라 없을 수 있어서 쓰지 않음)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local MOVE_KEYS = {
	Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.Up, Enum.KeyCode.Down,
	Enum.KeyCode.DPadUp, Enum.KeyCode.DPadDown, Enum.KeyCode.DPadLeft, Enum.KeyCode.DPadRight,
}

local isReady = false -- 걷던 키를 한 번 놓은 뒤부터 확인 (걸으면서 누웠을 때 바로 일어나지 않게)
local lastSent = 0

local function isResting(): boolean
	return (player:GetAttribute("Resting") or "") ~= ""
end

-- 지금 움직이려고 하는지: 키보드, 게임패드, 그 밖의 조작(모바일 조이스틱)
local function isTryingToMove(): boolean
	if UserInputService:GetFocusedTextBox() then
		return false -- 채팅을 입력하는 중
	end
	for _, key in MOVE_KEYS do
		if UserInputService:IsKeyDown(key) or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, key) then
			return true
		end
	end
	for _, input in UserInputService:GetGamepadState(Enum.UserInputType.Gamepad1) do
		if input.KeyCode == Enum.KeyCode.Thumbstick1 and Vector2.new(input.Position.X, input.Position.Y).Magnitude > 0.3 then
			return true
		end
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.MoveDirection.Magnitude > 0.1
end

local function stand()
	if isResting() and not player:GetAttribute("ModalOpen") and os.clock() - lastSent > 0.3 then
		lastSent = os.clock()
		PlayerAction:FireServer("StopRest")
	end
end

UserInputService.JumpRequest:Connect(stand)
RunService.Heartbeat:Connect(function()
	if not isResting() then
		isReady = false
		return
	end
	local isMoving = isTryingToMove()
	if not isMoving then
		isReady = true
	elseif isReady then
		stand()
	end
end)
