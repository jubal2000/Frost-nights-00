-- StarterPlayer -> StarterPlayerScripts -> StandPose (ModuleScript)
-- 로컬 파일: src/client/StandPose.luau
--
-- 가만히 서 있을 때 두 다리를 곧게 펴고 옆으로 살짝 벌림 (표시만). 기본 동작은 무릎을 굽힘
--   골반도 함께 바로 세워서 발이 땅에서 뜨거나 파묻히지 않음. 허리 위의 숨 쉬는 동작은 그대로
--   걷거나 뛰거나 떨어질 때, 앉거나 쉬거나 기절했을 때, 춤 같은 감정 표현을 할 때는 건드리지 않음
--   AimPose 가 골반의 자세를 읽으므로, SwingMotion 이 다른 자세를 계산하기 전에 부름

local Players = game:GetService("Players")

local StandPose = {}

local BEND_SECONDS, STRAIGHT_SECONDS = 0.1, 0.2 -- 걷기 시작할 때 풀리는 시간과, 멈춘 뒤 곧게 펴지는 시간
local STILL_SPEED = 0.5 -- 이보다 느리면 서 있는 것 (스터드/초)
local SPREAD = math.rad(3) -- 서 있을 때 두 다리를 옆으로 벌리는 각도 (한쪽)
local EMOTE_CHECK = 0.2 -- 감정 표현을 하는지 확인하는 간격 (초)
-- R15 와 옛 몸(R6)의 관절 이름
local JOINTS = { "Root", "LeftHip", "RightHip", "LeftKnee", "RightKnee", "LeftAnkle", "RightAnkle", "RootJoint", "Left Hip", "Right Hip" }
-- 캐릭터의 Animate 스크립트에서 감정 표현이 아닌 기본 동작의 이름
local BASIC = { "idle", "walk", "run", "jump", "fall", "climb", "sit", "swim", "swimidle", "toolnone", "toolslash", "toollunge", "pose", "mood" }

-- 다리는 골반에서 벌리고, 발목은 반대로 돌려 신발 바닥이 땅에 평평하게 닿음 (R15 만)
local GOALS: { [string]: CFrame } = {
	LeftHip = CFrame.Angles(0, 0, -SPREAD), LeftAnkle = CFrame.Angles(0, 0, SPREAD),
	RightHip = CFrame.Angles(0, 0, SPREAD), RightAnkle = CFrame.Angles(0, 0, -SPREAD),
}

type Stand = { Joints: { any }, Weight: number, CheckedAt: number, IsEmoting: boolean }
local stands: { [Model]: Stand } = {}

local function getStand(character: Model): Stand?
	local stand = stands[character]
	if stand and stand.Joints[1].Parent then
		return stand
	end
	local joints = {}
	for _, object in character:GetDescendants() do
		if (object:IsA("Motor6D") or object:IsA("AnimationConstraint")) and table.find(JOINTS, object.Name) then
			table.insert(joints, object)
		end
	end
	if #joints < 3 then
		return nil -- 몸이 아직 덜 불러와짐
	end
	local new = { Joints = joints, Weight = 0, CheckedAt = 0, IsEmoting = false }
	-- 부위가 다 오기 전이면 다음에 다시 찾음
	if #joints >= 7 or character:FindFirstChild("Torso") then
		stands[character] = new
		return new
	end
	return nil
end

local function isEmoting(character: Model, humanoid: Humanoid): boolean
	local animate, animator = character:FindFirstChild("Animate"), humanoid:FindFirstChildOfClass("Animator")
	if not animate or not animator then
		return false
	end
	local basic: { [string]: boolean } = {}
	for _, name in BASIC do
		local group = animate:FindFirstChild(name)
		for _, object in if group then group:GetChildren() else {} do
			if object:IsA("Animation") then
				basic[object.AnimationId] = true
			end
		end
	end
	for _, track in animator:GetPlayingAnimationTracks() do
		if track.WeightTarget > 0.01 and track.Animation and not basic[track.Animation.AnimationId] then
			return true
		end
	end
	return false
end

function StandPose.Update(dt: number)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local stand = if character and humanoid and root then getStand(character) else nil
		if not (character and humanoid and root and root:IsA("BasePart") and stand) then
			continue
		end
		local velocity = root.AssemblyLinearVelocity
		local isStanding = velocity.Magnitude < STILL_SPEED and humanoid.MoveDirection.Magnitude < 0.05 and not humanoid.Sit
			and (player:GetAttribute("Resting") or "") == "" and not player:GetAttribute("Downed")
		if isStanding and os.clock() - stand.CheckedAt > EMOTE_CHECK then
			stand.CheckedAt = os.clock()
			stand.IsEmoting = isEmoting(character, humanoid)
		end
		local goal = if isStanding and not stand.IsEmoting then 1 else 0
		stand.Weight += math.clamp(goal - stand.Weight, -dt / BEND_SECONDS, dt / STRAIGHT_SECONDS)
		if stand.Weight > 0 then
			for _, joint in stand.Joints do
				joint.Transform = joint.Transform:Lerp(GOALS[joint.Name] or CFrame.identity, stand.Weight)
			end
		end
	end
	for character in stands do
		if not character.Parent then
			stands[character] = nil
		end
	end
end

return StandPose
