-- StarterPlayer -> StarterPlayerScripts -> CarryPose (LocalScript)
-- 로컬 파일: src/client/CarryPose.client.luau
--
-- 창문이나 가구를 든 플레이어(속성 Carrying)의 두 팔을 앞으로 뻗게 하고,
-- 불 앞에 앉아 쉬는 플레이어(속성 Resting 이 "Fire")의 두 다리를 앞으로 뻗게 함.
-- 의자에 앉으면("Chair") 무릎을 굽혀 발을 아래로 내림 (무릎이 없는 R6 는 다리를 뻗음). 표시만 함

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ARMS = CFrame.Angles(math.rad(75), 0, 0) -- 몸 기준으로 팔을 앞으로 드는 회전
local LEGS = CFrame.Angles(math.rad(88), 0, 0) -- 앉을 때 다리를 앞으로 드는 회전
local KNEES = CFrame.Angles(math.rad(-88), 0, 0) -- 의자에 앉을 때 무릎 아래를 다시 내리는 회전
local SHOULDERS = { RightShoulder = true, LeftShoulder = true, ["Right Shoulder"] = true, ["Left Shoulder"] = true } -- R15 와 R6 의 이름
local HIPS = { RightHip = true, LeftHip = true, ["Right Hip"] = true, ["Left Hip"] = true }

local KNEE_NAMES = { RightKnee = true, LeftKnee = true }

type Joint = { Object: any, Turn: CFrame }
type Joints = { Arms: { Joint }, Legs: { Joint }, Knees: { Joint } }
local cache: { [Model]: Joints } = {}

local function getJoints(character: Model): Joints
	local joints = cache[character]
	if joints then
		return joints
	end
	joints = { Arms = {}, Legs = {}, Knees = {} }
	for _, object in character:GetDescendants() do
		local isMotor = object:IsA("Motor6D")
		local isArm, isKnee = SHOULDERS[object.Name] == true, KNEE_NAMES[object.Name] == true
		if (isArm or isKnee or HIPS[object.Name]) and (isMotor or object:IsA("AnimationConstraint")) then
			local frame = if isMotor then (object :: Motor6D).C0.Rotation else CFrame.identity -- 관절마다 기준 방향이 다름
			local turn = if isArm then ARMS elseif isKnee then KNEES else LEGS
			table.insert(if isArm then joints.Arms elseif isKnee then joints.Knees else joints.Legs, { Object = object, Turn = frame:Inverse() * turn * frame })
		end
	end
	if #joints.Arms > 0 and #joints.Legs > 0 then -- 캐릭터가 아직 덜 불러와졌으면 다음에 다시 찾음
		cache[character] = joints
	end
	return joints
end

-- 기본 동작이 관절을 정한 바로 뒤에 덮어씀
RunService.PreSimulation:Connect(function()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and (player:GetAttribute("Carrying") or "") ~= "" then
			for _, joint in getJoints(character).Arms do
				joint.Object.Transform = joint.Turn
			end
		end
		local resting = player:GetAttribute("Resting")
		if character and (resting == "Fire" or resting == "Chair") then
			local joints = getJoints(character)
			for _, joint in joints.Legs do
				joint.Object.Transform = joint.Turn
			end
			if resting == "Chair" then
				for _, joint in joints.Knees do
					joint.Object.Transform = joint.Turn
				end
			end
		end
	end
	for character in cache do
		if not character.Parent then
			cache[character] = nil
		end
	end
end)
