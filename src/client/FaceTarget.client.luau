-- StarterPlayer -> StarterPlayerScripts -> FaceTarget (LocalScript)
-- 로컬 파일: src/client/FaceTarget.client.luau
--
-- 상호작용할 때 내 캐릭터가 그쪽으로 몸을 돌림
--   줍기·열기·문·나무토막 넣기: 프롬프트를 누르기 시작할 때
--   도끼질·때리기: 클릭한 쪽 (걷는 중에도). 맞힌 나무나 동물이 다른 쪽이면 서버가 GameEvent "Face" 로 알려 준 쪽
--   총·활: 클릭한 곳

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local TURN_SPEED = 18 -- 클수록 빨리 돌아봄
local TURN_SECONDS = 0.3 -- 이 시간까지만 돌림

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local SwingMotions = require(ReplicatedStorage:WaitForChild("SwingMotions"))

local target: Vector3? = nil
local endsAt = 0

local locked: Humanoid? = nil -- 걷는 중에도 돌리려고 자동 회전을 꺼 둔 상태

local function stopFacing()
	target = nil
	if locked then
		locked.AutoRotate = true
		locked = nil
	end
end

-- swingSeconds: 휘두르는 시간. 이 동안은 걷고 있어도 position 쪽을 바라봄
local function faceTo(position: Vector3, swingSeconds: number?)
	target = position
	endsAt = math.max(if locked then endsAt else 0, os.clock() + (swingSeconds or TURN_SECONDS))
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if swingSeconds and humanoid and not locked then
		locked = humanoid
		humanoid.AutoRotate = false
	end
end

RunService.RenderStepped:Connect(function(dt)
	if not target then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	-- 휘두를 때가 아니면 걷는 방향이 먼저. 기절했거나 시점 고정(Shift Lock) 중이면 돌리지 않음
	if os.clock() > endsAt or not root or not humanoid or humanoid.Health <= 0 or root.Anchored
		or (not locked and humanoid.MoveDirection.Magnitude > 0.1) or UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
		stopFacing()
		return
	end
	local offset = (target - root.Position) * Vector3.new(1, 0, 1)
	if offset.Magnitude < 0.5 then
		return -- 바로 위나 아래에 있음
	end
	local goal = CFrame.lookAt(root.Position, root.Position + offset)
	root.CFrame = root.CFrame:Lerp(goal, 1 - math.exp(-dt * TURN_SPEED))
end)

local function facePrompt(prompt: ProximityPrompt)
	local parent = prompt.Parent
	if not parent then
		return
	elseif parent:IsA("Attachment") then
		faceTo(parent.WorldPosition)
	elseif parent:IsA("PVInstance") then -- Part 또는 Model
		faceTo(parent:GetPivot().Position)
	end
end
ProximityPromptService.PromptButtonHoldBegan:Connect(facePrompt)
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt.HoldDuration <= 0 then -- 꾹 누르지 않는 프롬프트
		facePrompt(prompt)
	end
end)

GameEvent.OnClientEvent:Connect(function(eventType, payload)
	if eventType == "Face" then
		faceTo(payload.Position)
	end
end)

-- 클릭한 곳. 로컬 LLM 테스터는 마우스 대신 속성 TesterAim 으로 겨눔
local function getAim(): Vector3
	return player:GetAttribute("TesterAim") or mouse.Hit.Position
end

-- 총과 활, 근접 도구
local function watchTool(tool: Instance)
	if tool:IsA("Tool") then
		tool.Activated:Connect(function()
			if tool:GetAttribute("Ranged") then
				faceTo(getAim())
			else
				local motion = SwingMotions[Inventory.GetKind(tool.Name)]
				if motion then
					faceTo(getAim(), motion.Follow)
				end
			end
		end)
	end
end
local function watchCharacter(character: Model)
	character.ChildAdded:Connect(watchTool)
	for _, child in character:GetChildren() do
		watchTool(child)
	end
end
player.CharacterAdded:Connect(watchCharacter)
if player.Character then
	watchCharacter(player.Character)
end
