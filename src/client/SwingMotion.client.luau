-- StarterPlayer -> StarterPlayerScripts -> SwingMotion (LocalScript)
-- 로컬 파일: src/client/SwingMotion.client.luau
--
-- 근접 도구를 휘두르는 동작을 그림 (표시만. 자세는 ReplicatedStorage 의 SwingMotions)
--   휘두르는 동안 도구마다 다른 궤적이 남음 (맞았을 때의 효과는 ToolEffects)
--   걷기 같은 기본 동작 위에 오른팔과 허리만 덮어씀. 다리는 그대로라서 걸으면서도 휘두를 수 있음
--   총은 쏜 뒤에 왼손으로 노리쇠나 슬라이드를 당김 (장비의 Reload 동작)
--   내 동작은 클릭하자마자, 동료의 동작은 서버가 GameEvent "Effect" 로 알려 줄 때 시작

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local SwingMotions = require(ReplicatedStorage:WaitForChild("SwingMotions"))

-- 움직이는 관절과 그 회전. 옛 몸(R6)에는 어깨만 있음
local JOINTS = {
	RightShoulder = function(pose) return CFrame.Angles(0, math.rad(pose.Side), 0) * CFrame.Angles(math.rad(pose.Arm), 0, 0) end,
	["Right Shoulder"] = function(pose) return CFrame.Angles(0, math.rad(pose.Side), 0) * CFrame.Angles(math.rad(pose.Arm), 0, 0) end,
	RightElbow = function(pose) return CFrame.Angles(math.rad(pose.Elbow), 0, 0) end,
	RightWrist = function(pose) return CFrame.Angles(math.rad(pose.Wrist), 0, 0) end,
	LeftShoulder = function(pose) return CFrame.Angles(0, math.rad(pose.LeftSide), 0) * CFrame.Angles(math.rad(pose.LeftArm), 0, 0) end,
	["Left Shoulder"] = function(pose) return CFrame.Angles(0, math.rad(pose.LeftSide), 0) * CFrame.Angles(math.rad(pose.LeftArm), 0, 0) end,
	LeftElbow = function(pose) return CFrame.Angles(math.rad(pose.LeftElbow), 0, 0) end,
	Waist = function(pose) return CFrame.Angles(0, math.rad(pose.Twist), 0) * CFrame.Angles(math.rad(pose.Lean), 0, 0) end,
}

type Joint = { Object: any, Turns: { CFrame }, Base: CFrame, Last: CFrame? }
type Swing = { StartedAt: number, Motion: any, Joints: { Joint } }
local swings: { [Model]: Swing } = {}
local swingCount = 0
local RELOAD_DELAY = 0.12 -- 쏜 뒤 장전 동작을 시작하기까지 (초. 탄피를 그리는 ToolEffects 와 같은 값)

-- 도구별 궤적. Seconds: 남아 있는 시간, Width: 도구 끝에서부터의 너비 (도구 길이의 비율)
local TRAILS = {
	Axe = { From = Color3.fromRGB(255, 255, 255), To = Color3.fromRGB(150, 196, 240), Seconds = 0.2, Width = 0.5, Light = 0.7 },
	Hammer = { From = Color3.fromRGB(255, 236, 190), To = Color3.fromRGB(170, 160, 150), Seconds = 0.24, Width = 0.6, Light = 0.4 },
	Knife = { From = Color3.fromRGB(255, 255, 255), To = Color3.fromRGB(110, 210, 255), Seconds = 0.14, Width = 0.7, Light = 1 },
	Torch = { From = Color3.fromRGB(255, 220, 120), To = Color3.fromRGB(255, 80, 20), Seconds = 0.34, Width = 0.6, Light = 1 },
}

local function showTrail(tool: Tool, motion: any)
	local style = TRAILS[Inventory.GetKind(tool.Name)]
	local handle = tool:FindFirstChild("Handle") :: BasePart?
	if not style or not handle then
		return
	end
	-- 손잡이에서 가장 먼 파트가 도구의 끝
	local tip = Vector3.new(0, handle.Size.Y / 2, 0)
	for _, part in tool:GetChildren() do
		if part:IsA("BasePart") then
			local position = handle.CFrame:PointToObjectSpace(part.Position)
			local top = position.Y + part.Size.Y / 2
			if top > tip.Y then
				tip = Vector3.new(position.X, top, position.Z)
			end
		end
	end
	local outer, inner = Instance.new("Attachment"), Instance.new("Attachment")
	outer.Position = tip
	inner.Position = tip * (1 - style.Width)
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = outer, inner
	trail.Lifetime = style.Seconds
	trail.Color = ColorSequence.new(style.From, style.To)
	trail.Transparency = NumberSequence.new(0.25, 1)
	trail.WidthScale = NumberSequence.new(1, 0.4)
	trail.LightEmission = style.Light
	trail.FaceCamera = false
	outer.Parent, inner.Parent, trail.Parent = handle, handle, handle

	local embers: ParticleEmitter? = nil
	if Inventory.GetKind(tool.Name) == "Torch" then -- 횃불은 불티를 흘림
		embers = Instance.new("ParticleEmitter")
		embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		embers.Color = ColorSequence.new(Color3.fromRGB(255, 200, 90), Color3.fromRGB(255, 80, 20))
		embers.Size = NumberSequence.new(0.35, 0)
		embers.Lifetime = NumberRange.new(0.4, 0.8)
		embers.Speed = NumberRange.new(1, 4)
		embers.SpreadAngle = Vector2.new(180, 180)
		embers.Acceleration = Vector3.new(0, -6, 0)
		embers.LightEmission = 1
		embers.Rate = 90
		embers.Parent = outer
	end
	for _, item in { outer, inner, trail } do
		Debris:AddItem(item, motion.Length + 1)
	end
	-- 들어 올릴 때는 빼고, 내려치는 동안만 궤적이 남음
	trail.Enabled = false
	task.delay(motion.Raise, function()
		trail.Enabled = true
	end)
	task.delay(motion.Follow, function()
		trail.Enabled = false
		if embers then
			embers.Enabled = false
		end
	end)
end

-- name: 동작 이름. 생략하면 도구 이름과 같은 동작. thrower: 도구 없이 움직일 캐릭터 (돌 던지기)
local function play(tool: Tool?, name: string?, thrower: Model?)
	local motion = SwingMotions[name or (tool and Inventory.GetKind(tool.Name)) or ""]
	local character = thrower or (tool and tool.Parent)
	if not motion or not character or not character:IsA("Model") then
		return
	end
	swingCount += 1
	local poses = motion.Poses[swingCount % #motion.Poses + 1]
	local joints: { Joint } = {}
	for _, object in character:GetDescendants() do
		local getTurn = JOINTS[object.Name]
		local isMotor = object:IsA("Motor6D")
		if string.match(object.Name, "^Left") and not poses[1].LeftArm then
			continue -- 왼팔을 쓰지 않는 동작
		end
		if getTurn and (isMotor or object:IsA("AnimationConstraint")) then
			-- 관절마다 기준 방향이 달라서, 몸 기준의 회전을 관절 기준으로 바꿈
			local frame = if isMotor then (object :: Motor6D).C0.Rotation else CFrame.identity
			local turns = {}
			for index, pose in poses do
				turns[index] = frame:Inverse() * getTurn(pose) * frame
			end
			table.insert(joints, { Object = object, Turns = turns, Base = CFrame.identity, Last = nil })
		end
	end
	if tool then
		showTrail(tool, motion)
	end
	swings[character] = { StartedAt = os.clock(), Motion = motion, Joints = joints }
end

-- 지금 시각의 자세. base: 기본 동작의 자세
local function getTurn(time: number, motion: any, base: CFrame, turns: { CFrame }): CFrame
	if time < motion.Raise then
		local t = time / motion.Raise
		return base:Lerp(turns[1], 1 - (1 - t) ^ 2) -- 들어 올리며 느려짐
	elseif time < motion.Strike then
		local t = (time - motion.Raise) / (motion.Strike - motion.Raise)
		return turns[1]:Lerp(turns[2], t * t) -- 점점 빨라지며 내려침
	elseif time < motion.Follow then
		local t = (time - motion.Strike) / (motion.Follow - motion.Strike)
		return turns[2]:Lerp(turns[3], 1 - (1 - t) ^ 2)
	end
	local t = math.clamp((time - motion.Follow) / (motion.Length - motion.Follow), 0, 1)
	return turns[3]:Lerp(base, t * t * (3 - 2 * t))
end

-- 기본 동작이 관절을 정한 바로 뒤에 덮어씀
RunService.PreSimulation:Connect(function()
	for character, swing in swings do
		local time = os.clock() - swing.StartedAt
		local isDone = time >= swing.Motion.Length or not character.Parent
		for _, joint in swing.Joints do
			local now = joint.Object.Transform
			if now ~= joint.Last then
				joint.Base = now -- 기본 동작이 새로 정한 자세 (그대로면 내가 써 둔 값이라 무시)
			end
			local turn = if isDone then joint.Base else getTurn(time, swing.Motion, joint.Base, joint.Turns)
			joint.Object.Transform = turn
			joint.Last = joint.Object.Transform
		end
		if isDone then
			swings[character] = nil
		end
	end
end)

-- 내 도구: 서버의 답을 기다리지 않고 바로 움직임. 휘두를 수 없는 상태면 움직이지 않음
local lastSwing = 0
local function watchTool(tool: Instance)
	local motion = SwingMotions[Inventory.GetKind(tool.Name)]
	if not tool:IsA("Tool") or not motion or motion.FromServer then
		return
	end
	tool.Activated:Connect(function()
		local _, durability = Inventory.GetEquipped(player, player:GetAttribute("HeldSlot") or "")
		local isBlocked = durability <= 0 or player:GetAttribute("Downed") or workspace:GetAttribute("Phase") == "Over"
		if isBlocked or os.clock() - lastSwing < (tool:GetAttribute("Cooldown") or 0.6) then
			return
		end
		lastSwing = os.clock()
		play(tool)
	end)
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

GameEvent.OnClientEvent:Connect(function(eventType, payload)
	if eventType == "Effect" and payload.Kind == "Shot" and payload.Tool then -- 총을 쏜 뒤의 장전 (활은 Reload 가 없음)
		local item = Inventory.Items[payload.ToolId]
		if item and item.Reload then
			task.delay(RELOAD_DELAY, play, payload.Tool, item.Reload)
		end
		return
	end
	if eventType == "Effect" and payload.Kind == "Throw" and payload.Character then
		play(nil, "Throw", payload.Character)
		return
	end
	if eventType ~= "Effect" or payload.Kind ~= "Swing" or not payload.Tool then
		return
	end
	if payload.Tool.Parent == player.Character then
		if os.clock() - lastSwing < 0.5 then
			return -- 이미 클릭할 때 움직였음
		end
		lastSwing = os.clock()
	end
	play(payload.Tool, payload.Motion)
end)
