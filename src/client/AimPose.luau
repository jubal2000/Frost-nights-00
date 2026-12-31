-- StarterPlayer -> StarterPlayerScripts -> AimPose (ModuleScript)
-- 로컬 파일: src/client/AimPose.luau
--
-- 소총·권총·활을 두 손으로 겨누는 자세를 계산함 (표시만). 관절에 쓰는 것은 SwingMotion
--   무기를 놓을 자리를 먼저 정하고, 두 손이 무기에 닿도록 어깨·팔꿈치·손목의 각도를 거꾸로 계산하므로 팔 길이가 다른 아바타도 맞음
--   소총은 겨누지 않을 때도 두 손으로 몸 앞에 비스듬히 들고 있음 (READY). 다른 도구를 들고만 있는 자세는 SwingMotion 의 CARRY
--   소총: 개머리판을 어깨에 대고 왼손으로 총열 아래를 받침, 권총: 얼굴 앞에서 두 손으로 쥠
--   활: 허리에서 화살을 꺼냄(REACH) → 시위에 걸음(NOCK) → 활을 들어 올리며 얼굴 앞까지 당김(DRAW). 쏘면 시위를 놓고 처음부터 다시
--   화살을 다 걸었는지(IsNocked)는 Hunting 이 보고, 그때부터 조준 표시가 나오고 쏠 수 있음
--   화살과 당겨진 시위는 내 화면에만 만들어 붙임. 팔꿈치가 없는 옛 몸(R6)은 자세 없이 화살을 거는 시간만 잼
--   불 피우기와 제작의 두 손 자세(GetHands)도 같은 계산을 씀 (WorkPose 가 부름)
-- 좌표: 무기 기준은 손이 (0, 0, 0), 위 +Y, 앞 -Z. 몸 기준은 두 어깨의 가운데가 (0, 0, 0)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GearMeshes = require(ReplicatedStorage:WaitForChild("GearMeshes"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local ItemLooks = require(ReplicatedStorage:WaitForChild("ItemLooks"))

local AimPose = {}

local V = Vector3.new
local BLEND_SECONDS = 0.18 -- 겨누는 자세로 바뀌거나 돌아오는 데 걸리는 시간 (초)
local ARM_LENGTH = 1.488 -- 아래의 자리들을 정한 표준 몸의 팔 길이 (어깨에서 손목까지)
local PALM = 0.1 -- 손목에서 손의 가운데를 지나 손바닥까지 더 나가는 거리
local PITCH_LIMIT = { math.rad(-40), math.rad(45) } -- 무기를 숙이고 드는 한계

-- 활: 겨누기 시작한 뒤의 시각 (초)
local REACH, NOCK, DRAW = 0.22, 0.5, 0.9
local RECOVER = 0.2 -- 쏜 뒤 시위를 놓은 자세로 있는 시간
local HIP = V(-1.1, -1.15, 0.1) -- 화살을 꺼내는 자리 (몸 기준)
local STRING = V(0, 0.2, 0.392) -- 당기지 않은 시위에 화살을 거는 자리 (무기 기준)
local REST = V(-0.1, 0.2, -0.05) -- 화살을 얹는 자리 (무기 기준)
local TIPS = { V(0, 2.02, 0.392), V(0, -2.02, 0.392) } -- 시위를 건 양 끝
local ANCHOR = 0.6 -- 다 당겼을 때 손이 몸의 가운데에서 앞으로 떨어진 거리 (얼굴 바로 앞)
local ARROW_END = V(0, 0.2, 1.33) -- 화살 모델에서 시위에 거는 끝

-- Twist: 허리 돌리기(도, +왼쪽), Position: 무기를 쥔 자리 (몸 기준), Roll: 무기를 옆으로 눕힌 각도, Tilt: 고개를 옆으로 기울이는 각도
-- Left: 왼손의 자리 (무기 기준. 활은 따로 계산), RightPole·LeftPole: 팔꿈치가 향하는 쪽
type Pose = { Twist: number, Position: Vector3, Roll: number, Tilt: number, Left: Vector3, RightPole: Vector3, LeftPole: Vector3 }
local POSES: { [string]: Pose } = {
	Rifle = { Twist = -32, Position = V(0.42, 0.1, -1.18), Roll = 0, Tilt = -8, Left = V(0, 0.08, -0.6), RightPole = V(0.45, -1, 0), LeftPole = V(-0.3, -1, 0) },
	Pistol = { Twist = 0, Position = V(0.1, 0.42, -1.5), Roll = 0, Tilt = 0, Left = V(-0.12, -0.12, 0), RightPole = V(0.5, -1, 0), LeftPole = V(-0.5, -1, 0) },
}
-- 겨누지 않고 들고 있는 소총. Dip: 총구를 든 각도 (-면 아래로), Yaw: 총구를 왼쪽으로 돌린 각도
local READY = { Twist = -8, Position = V(0.5, -0.75, -0.85), Dip = -22, Yaw = 48, Left = V(0, 0.08, -0.75), RightPole = V(0.6, -1, 0.5), LeftPole = V(-0.6, -1, 0) }
local BOW_LOW: Pose = { Twist = 8, Position = V(0.4, -0.4, -1.35), Roll = -20, Tilt = 0, Left = STRING, RightPole = V(0.5, -1, 0), LeftPole = V(-0.6, -1, 0) } -- 화살을 거는 동안
local BOW_HIGH: Pose = { Twist = 40, Position = V(0.22, 0.3, -2.2), Roll = 0, Tilt = 0, Left = STRING, RightPole = V(0.5, -1, 0), LeftPole = V(-1, 0.1, 0.6) } -- 다 당겼을 때
local HIP_POLE = V(-0.5, 0, 1) -- 화살을 꺼낼 때의 왼쪽 팔꿈치

local JOINT_NAMES = { "Root", "Waist", "Neck", "RightShoulder", "RightElbow", "RightWrist", "LeftShoulder", "LeftElbow", "LeftWrist" }

type Rig = { [string]: any }
type Visual = { Tool: Tool, Arrow: { { Weld: Weld, Part: BasePart, Place: CFrame } }, String: BasePart?, Nock: Attachment?, Lines: { Beam } }
type State = { Tool: Tool?, IsAiming: boolean, Time: number, IsRedraw: boolean, ShotAt: number, Weight: number, Raise: number, Pitch: number, Rig: Rig?, Visual: Visual? }
local states: { [Model]: State } = {}
local pitches: { [Model]: number } = {} -- 겨눈 곳의 높낮이 (라디안). 내 캐릭터만 알 수 있음

local function getState(character: Model): State
	local state = states[character]
	if not state then
		state = { Tool = nil, IsAiming = false, Time = 0, IsRedraw = false, ShotAt = -math.huge, Weight = 0, Raise = 0, Pitch = 0, Rig = nil, Visual = nil }
		states[character] = state
	end
	return state
end

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
local function mix(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- 관절 ------------------------------------------------------------------------
-- 모든 관절을 찾음. 하나라도 없으면(R6, 덜 불러온 캐릭터) nil
local function getRig(character: Model, state: State): Rig?
	local rig = state.Rig
	if rig then
		local isWhole = true
		for _, name in JOINT_NAMES do
			isWhole = isWhole and rig[name]:IsDescendantOf(character)
		end
		if isWhole then
			return rig
		end
		state.Rig = nil
	end
	local found: Rig = {}
	for _, object in character:GetDescendants() do
		if (object:IsA("Motor6D") or object:IsA("AnimationConstraint")) and table.find(JOINT_NAMES, object.Name) and not found[object.Name] then
			found[object.Name] = object
		end
	end
	for _, name in JOINT_NAMES do
		if not found[name] then
			return nil
		end
	end
	state.Rig = found
	return found
end

-- 관절의 자리: 부모 부위에서와 자식 부위에서
local function getEnds(joint: any): (CFrame, CFrame)
	if joint:IsA("Motor6D") then
		return joint.C0, joint.C1
	end
	local first, second = joint.Attachment0, joint.Attachment1
	return if first then first.CFrame else CFrame.identity, if second then second.CFrame else CFrame.identity
end

-- 부모 부위와 자식 부위의 회전에 맞는 관절의 값
local function getTransform(joint: any, parent: CFrame, child: CFrame): CFrame
	local first, second = getEnds(joint)
	return first.Rotation:Inverse() * parent.Rotation:Inverse() * child.Rotation * second.Rotation
end

-- direction 쪽으로 뻗은 부위의 회전. axis: 팔꿈치가 굽는 축, rest: 부위의 기준에서 관절 사이의 방향
local function alongLimb(axis: Vector3, direction: Vector3, rest: Vector3): CFrame
	local up = -direction.Unit
	local restUp = -V(0, rest.Y, rest.Z).Unit
	return CFrame.fromMatrix(Vector3.zero, axis, up, axis:Cross(up)) * CFrame.fromMatrix(Vector3.zero, Vector3.xAxis, restUp, Vector3.xAxis:Cross(restUp)):Inverse()
end

type Limb = { Shoulder: any, Elbow: any, Wrist: any }
local function getLimb(rig: Rig, side: string): Limb
	return { Shoulder = rig[side .. "Shoulder"], Elbow = rig[side .. "Elbow"], Wrist = rig[side .. "Wrist"] }
end

-- 위팔과 아래팔에서 관절 사이의 거리와 방향
local function getBones(limb: Limb): (Vector3, Vector3)
	local _, shoulder = getEnds(limb.Shoulder)
	local elbow, lowerElbow = getEnds(limb.Elbow)
	local wrist = getEnds(limb.Wrist)
	return elbow.Position - shoulder.Position, wrist.Position - lowerElbow.Position
end

local function getLength(limb: Limb): number
	local upper, lower = getBones(limb)
	return V(0, upper.Y, upper.Z).Magnitude + V(0, lower.Y, lower.Z).Magnitude
end

-- 어깨 관절(from)에서 손목이 wrist 에 닿게 하는 위팔과 아래팔의 회전. 멀어서 닿지 않으면 그쪽으로 곧게 뻗음. 돌려주는 값: 두 회전, 실제 손목의 자리
local function reach(limb: Limb, from: Vector3, wrist: Vector3, pole: Vector3): (CFrame, CFrame, Vector3)
	local upper, lower = getBones(limb)
	local a, b = V(0, upper.Y, upper.Z).Magnitude, V(0, lower.Y, lower.Z).Magnitude
	-- 팔은 어깨 관절에서 옆으로 shift 만큼 떨어진 평면 안에서 굽음. axis: 그 평면에 수직인 축
	local shift = upper.X + lower.X
	local offset = wrist - from
	local distance = math.max(offset.Magnitude, math.abs(shift) + 0.05)
	local toward = if offset.Magnitude > 0.001 then offset.Unit else -Vector3.yAxis
	local across = pole:Cross(toward)
	across = if across.Magnitude > 0.001 then across.Unit else Vector3.xAxis
	local lean = shift / distance
	local axis = toward * lean + across * math.sqrt(1 - lean * lean)
	local line = toward * distance - axis * shift
	local direction = line.Unit
	local length = math.clamp(line.Magnitude, math.abs(a - b) + 0.02, (a + b) * 0.998)
	local out = axis:Cross(direction) -- 팔꿈치가 나가는 쪽
	if out:Dot(pole) < 0 then
		out = -out
	end
	local along = (a * a - b * b + length * length) / (2 * length)
	local elbow = direction * along + out * math.sqrt(math.max(0, a * a - along * along))
	local finish = direction * length
	return alongLimb(axis, elbow, upper), alongLimb(axis, finish - elbow, lower), from + axis * shift + finish
end

-- 화살과 시위 -----------------------------------------------------------------
local function clearVisual(state: State)
	local visual = state.Visual
	if not visual then
		return
	end
	state.Visual = nil
	for _, piece in visual.Arrow do
		piece.Part:Destroy()
	end
	for _, line in visual.Lines do
		line:Destroy()
	end
	if visual.String then
		visual.String.Transparency = 0
	end
end

local function getVisual(state: State, tool: Tool, handle: BasePart): Visual
	if state.Visual then
		return state.Visual
	end
	local visual: Visual = { Tool = tool, Arrow = {}, String = nil, Nock = nil, Lines = {} }
	local function addPiece(part: BasePart, place: CFrame)
		part.Name = "NockedArrow"
		part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery, part.Massless = false, false, false, false, true
		part.Transparency = 1
		local weld = Instance.new("Weld")
		weld.Part0, weld.Part1 = handle, part
		weld.Parent = part
		part.Parent = tool
		table.insert(visual.Arrow, { Weld = weld, Part = part, Place = place })
	end
	if GearMeshes.Has("Arrow") then
		for _, name in GearMeshes.GetNames("Arrow") do
			local color, material = ItemLooks.GetLook(name)
			local part, place = GearMeshes.Make(name, Vector3.one, color, material)
			addPiece(part, place)
		end
	else -- 모델을 가져오지 않았으면 막대
		local part = Instance.new("Part")
		part.Size = V(0.08, 0.08, 2.9)
		part.Color, part.Material = ItemLooks.GearColors.Wood, Enum.Material.Wood
		addPiece(part, CFrame.new(0, 0.2, -0.12))
	end
	for _, part in tool:GetChildren() do
		if part:IsA("BasePart") and part:GetAttribute("Role") == "String" then
			visual.String = part
		end
	end
	if visual.String then
		local nock = Instance.new("Attachment")
		nock.Name = "Nock"
		nock.Parent = handle
		visual.Nock = nock
		for _, position in TIPS do
			local tip = Instance.new("Attachment")
			tip.Name = "BowTip"
			tip.Position = position
			tip.Parent = handle
			local line = Instance.new("Beam")
			line.Attachment0, line.Attachment1 = tip, nock
			line.Width0, line.Width1 = 0.05, 0.05
			line.Segments = 1
			line.FaceCamera = true
			line.LightInfluence = 1
			line.Transparency = NumberSequence.new(0)
			line.Color = ColorSequence.new(visual.String.Color)
			line.Enabled = false
			line.Parent = handle
			table.insert(visual.Lines, line)
		end
	end
	state.Visual = visual
	return visual
end

-- hand: 화살 끝을 쥔 손의 자리 (무기 기준. nil 이면 화살 없음), isDrawn: 시위가 손을 따라 당겨졌는지
local function showArrow(state: State, tool: Tool, handle: BasePart, hand: Vector3?, isDrawn: boolean)
	if not hand and not state.Visual then
		return
	end
	local visual = getVisual(state, tool, handle)
	local frame = CFrame.identity
	if hand then
		local back = (hand - REST).Unit
		local side = Vector3.yAxis:Cross(back)
		side = if side.Magnitude > 0.001 then side.Unit else Vector3.xAxis
		frame = CFrame.fromMatrix(hand, side, back:Cross(side)) * CFrame.new(-ARROW_END)
	end
	for _, piece in visual.Arrow do
		piece.Part.Transparency = if hand then 0 else 1
		if hand then
			piece.Weld.C0 = frame * piece.Place
		end
	end
	if visual.String and visual.Nock then
		visual.String.Transparency = if isDrawn then 1 else 0
		visual.Nock.Position = hand or STRING
		for _, line in visual.Lines do
			line.Enabled = isDrawn
		end
	end
end

-- 진행 ------------------------------------------------------------------------
-- 내가 겨누기 시작함. SwingMotion 의 다음 계산을 기다리지 않고 바로 처음부터
function AimPose.Begin(character: Model, tool: Tool)
	local state = getState(character)
	if state.Tool ~= tool then
		clearVisual(state)
		state.Tool = tool
	end
	state.IsAiming, state.IsRedraw, state.Time = true, false, 0
end

-- 쏨: 시위를 놓고, 계속 겨누고 있으면 다음 화살을 검. 내가 쏜 것은 클릭할 때와 서버가 알려 줄 때 두 번 불리므로 한 번만
function AimPose.Release(character: Model)
	local state = getState(character)
	if os.clock() - state.ShotAt < 0.35 then
		return
	end
	state.ShotAt = os.clock()
	state.IsRedraw, state.Time = true, -RECOVER
end

-- 마지막으로 쏜 시각
function AimPose.GetShotAt(character: Model): number
	local state = states[character]
	return if state then state.ShotAt else -math.huge
end

-- 화살을 시위에 다 걸었는지
function AimPose.IsNocked(character: Model): boolean
	local state = states[character]
	return state ~= nil and state.IsAiming and state.Time >= NOCK
end

-- 쏜 뒤의 자세가 끝나고 다음 화살을 꺼내는 중이거나 이미 걸었는지
function AimPose.IsLoading(character: Model): boolean
	local state = states[character]
	return state ~= nil and state.Time > 0
end

-- 겨눈 곳의 높낮이 (라디안)
function AimPose.SetPitch(character: Model, pitch: number)
	pitches[character] = math.clamp(pitch, PITCH_LIMIT[1], PITCH_LIMIT[2])
end

-- 떠난 캐릭터를 잊음
function AimPose.Forget(character: Model)
	states[character], pitches[character] = nil, nil
end

-- 매 프레임, 캐릭터마다 한 번. isAiming: 겨누는 중, isRaised: 겨누거나 방금 쏴서 들고 있는 중
-- 돌려주는 값: 관절마다의 값과 섞는 정도(0~1). 겨누는 자세가 없으면 nil
function AimPose.Update(character: Model, tool: Tool?, isAiming: boolean, isRaised: boolean, dt: number): ({ [any]: CFrame }?, number)
	local state = getState(character)
	local kind = if tool then Inventory.GetKind(tool.Name) else ""
	local isBow = kind == "Bow"
	if state.Tool ~= tool then
		clearVisual(state)
		state.Tool, state.IsAiming, state.Weight, state.Raise = tool, false, 0, 0
	end
	if not tool or not (isBow or POSES[kind]) then
		return nil, 0
	end
	if isAiming and not state.IsAiming then
		state.IsRedraw, state.Time = false, 0
	elseif isAiming then
		state.Time += dt
	end
	state.IsAiming = isAiming

	local step = dt / BLEND_SECONDS
	state.Raise += math.clamp((if isRaised then 1 else 0) - state.Raise, -step, step)
	state.Weight += math.clamp((if isRaised or kind == "Rifle" then 1 else 0) - state.Weight, -step, step)
	state.Pitch += ((pitches[character] or 0) - state.Pitch) * (1 - math.exp(-dt * 14))
	local handle = tool:FindFirstChild("Handle") :: BasePart?
	local hand = character:FindFirstChild("RightHand")
	local grip = hand and hand:FindFirstChild("RightGrip")
	local rig = getRig(character, state)
	if state.Weight <= 0 or not handle or not grip or not grip:IsA("JointInstance") or not rig then
		if handle then
			showArrow(state, tool, handle, nil, false)
		end
		return nil, 0
	end

	-- 지금 시각의 자세. raised: 활을 들어 올려 당긴 정도 (총은 항상 1)
	local time = state.Time
	local pose, raised = POSES[kind], 1
	local tilt = CFrame.identity -- 들고만 있을 때 무기를 비스듬히
	if isBow then
		raised = if time < 0 then 1 elseif time < NOCK then (if state.IsRedraw then 1 - smooth(time / REACH) else 0) else smooth((time - NOCK) / (DRAW - NOCK))
		local low, high = BOW_LOW, BOW_HIGH
		pose = {
			Twist = mix(low.Twist, high.Twist, raised), Position = low.Position:Lerp(high.Position, raised), Roll = mix(low.Roll, high.Roll, raised), Tilt = 0,
			Left = STRING, RightPole = low.RightPole:Lerp(high.RightPole, raised), LeftPole = low.LeftPole:Lerp(high.LeftPole, raised),
		}
	end

	if kind == "Rifle" and state.Raise < 1 then
		raised = smooth(state.Raise)
		pose = {
			Twist = mix(READY.Twist, pose.Twist, raised), Position = READY.Position:Lerp(pose.Position, raised), Roll = 0, Tilt = pose.Tilt * raised,
			Left = READY.Left:Lerp(pose.Left, raised), RightPole = READY.RightPole:Lerp(pose.RightPole, raised), LeftPole = READY.LeftPole:Lerp(pose.LeftPole, raised),
		}
		tilt = CFrame.Angles(0, math.rad(READY.Yaw) * (1 - raised), 0) * CFrame.Angles(math.rad(READY.Dip) * (1 - raised), 0, 0)
	end

	-- 허리: 걷느라 흔들리는 엉덩이와 상관없이 몸통이 항상 겨눈 쪽을 보게 함. 이 아래의 좌표는 모두 HumanoidRootPart 의 방향
	local rootFirst, rootSecond = getEnds(rig.Root)
	local lower = rootFirst * rig.Root.Transform * rootSecond:Inverse()
	local waistFirst, waistSecond = getEnds(rig.Waist)
	local twist = CFrame.Angles(0, math.rad(pose.Twist), 0)
	local torso = CFrame.new((lower * waistFirst).Position) * twist * CFrame.new(-(waistSecond.Position))
	local right, left = getLimb(rig, "Right"), getLimb(rig, "Left")
	local rightShoulder, leftShoulder = (torso * (getEnds(right.Shoulder))).Position, (torso * (getEnds(left.Shoulder))).Position
	local size = getLength(right) / ARM_LENGTH
	local pitch = state.Pitch * raised
	local body = CFrame.new((rightShoulder + leftShoulder) / 2) * CFrame.Angles(pitch, 0, 0)
	local turns: { [any]: CFrame } = {}
	turns[rig.Waist] = getTransform(rig.Waist, lower, torso)
	turns[rig.Neck] = getTransform(rig.Neck, torso, CFrame.Angles(pitch * 0.6, 0, 0) * CFrame.Angles(0, 0, math.rad(pose.Tilt)))

	-- 오른손: 무기의 방향이 그대로 손의 방향
	local gripOffset = grip.C0 * grip.C1:Inverse()
	local weapon = body * CFrame.new(pose.Position * size) * tilt * CFrame.Angles(0, 0, math.rad(pose.Roll))
	local rightHand = weapon * gripOffset:Inverse()
	local _, handWrist = getEnds(right.Wrist)
	local upperTurn, lowerTurn, wrist = reach(right, rightShoulder, (rightHand * handWrist).Position, body:VectorToWorldSpace(pose.RightPole))
	turns[right.Shoulder] = getTransform(right.Shoulder, torso, upperTurn)
	turns[right.Elbow] = getTransform(right.Elbow, upperTurn, lowerTurn)
	turns[right.Wrist] = getTransform(right.Wrist, lowerTurn, rightHand)
	weapon += wrist - (rightHand * handWrist).Position -- 팔이 짧아 못 뻗은 만큼 무기도 가까이

	-- 왼손
	local target, pole = (weapon * pose.Left), pose.LeftPole
	if isBow then
		local drawn = weapon * V(STRING.X, STRING.Y, math.max(STRING.Z, (-BOW_HIGH.Position.Z) * size - ANCHOR))
		local hip = body.Position + HIP * size
		if time < REACH then -- 화살을 꺼내러 감 (쏜 뒤에는 당기던 자리에서)
			local t = if time < 0 then 0 else smooth(time / REACH)
			target = if state.IsRedraw then drawn:Lerp(hip, t) else hip
			pole = if state.IsRedraw then BOW_HIGH.LeftPole:Lerp(HIP_POLE, t) else HIP_POLE
		elseif time < NOCK then -- 화살을 시위로
			local t = smooth((time - REACH) / (NOCK - REACH))
			target = hip:Lerp(target, t)
			pole = HIP_POLE:Lerp(pole, t)
		else -- 당김
			target = target:Lerp(drawn, raised)
		end
	end
	pole = body:VectorToWorldSpace(pole)
	local _, leftWrist = getEnds(left.Wrist)
	local length = leftWrist.Position.Magnitude + PALM
	local goal = target
	for _ = 1, 4 do -- 손은 아래팔과 나란하므로, 손바닥이 닿을 때까지 손목의 자리를 고침
		upperTurn, lowerTurn = reach(left, leftShoulder, goal, pole)
		goal = target + lowerTurn.UpVector * length
	end
	upperTurn, lowerTurn = reach(left, leftShoulder, goal, pole)
	turns[left.Shoulder] = getTransform(left.Shoulder, torso, upperTurn)
	turns[left.Elbow] = getTransform(left.Elbow, upperTurn, lowerTurn)
	turns[left.Wrist] = getTransform(left.Wrist, lowerTurn, lowerTurn)

	if isBow then
		showArrow(state, tool, handle, if isAiming and time >= REACH then weapon:PointToObjectSpace(target) else nil, isAiming and time >= NOCK)
	end
	return turns, smooth(state.Weight)
end

-- 두 손으로 하는 일(불 피우기, 제작)의 자세. 언제 어디로 손을 움직일지는 WorkPose 가 정함
-- Right·Left: 두 손목의 자리 (두 어깨의 가운데에서, 표준 몸 기준), RightBend·LeftBend: 손을 위로 꺾는 각도, Lean·Nod: 허리와 고개를 숙이는 각도, IsKneeling: 두 무릎을 꿇음
export type Hands = { Right: Vector3, Left: Vector3, RightBend: number, LeftBend: number, Lean: number, Nod: number, Twist: number, IsKneeling: boolean }
local KNEEL = math.rad(14) -- 무릎을 꿇을 때 허벅지가 앞으로 나온 각도. 크면 치마를 뚫고 나옴 (ClothingView 의 STEP_ANGLE 보다 작게)
local TOES = math.rad(-75) -- 꿇었을 때 발끝을 뒤로 편 각도
local WORK_RIGHT, WORK_LEFT = V(0.7, -1, 0.2), V(-0.7, -1, 0.2) -- 팔꿈치가 향하는 쪽

-- 돌려주는 값: 관절마다의 값. 옛 몸(R6)이나 덜 불러온 캐릭터는 nil
function AimPose.GetHands(character: Model, hands: Hands): { [any]: CFrame }?
	local rig = getRig(character, getState(character))
	local root, humanoid = character:FindFirstChild("HumanoidRootPart"), character:FindFirstChildOfClass("Humanoid")
	if not rig or not root or not root:IsA("BasePart") or not humanoid then
		return nil
	end
	local turns: { [any]: CFrame } = {}
	local rootFirst, rootSecond = getEnds(rig.Root)
	local lower = rootFirst * rootSecond:Inverse() -- 골반을 바로 세운 자리
	if hands.IsKneeling then
		local legs: { [string]: any } = {}
		for _, object in character:GetDescendants() do
			if (object:IsA("Motor6D") or object:IsA("AnimationConstraint")) and (string.match(object.Name, "Hip$") or string.match(object.Name, "Knee$") or string.match(object.Name, "Ankle$")) then
				legs[object.Name] = object
			end
		end
		local shin = character:FindFirstChild("LeftLowerLeg")
		if legs.LeftHip and legs.LeftKnee and shin and shin:IsA("BasePart") then
			-- 정강이가 바닥에 눕도록 골반을 내림
			local hipFirst, hipSecond = getEnds(legs.LeftHip)
			local thigh = math.abs(getEnds(legs.LeftKnee).Position.Y - hipSecond.Position.Y)
			local ground = -(root.Size.Y / 2 + humanoid.HipHeight)
			local drop = (lower * hipFirst).Position.Y - ground - thigh * math.cos(KNEEL) - shin.Size.Z / 2
			lower = CFrame.new(0, -math.max(0, drop), 0) * lower
			turns[rig.Root] = rootFirst:Inverse() * lower * rootSecond
			for name, joint in legs do
				local angle = if string.match(name, "Hip$") then KNEEL elseif string.match(name, "Knee$") then -KNEEL - math.pi / 2 else TOES
				local frame = getEnds(joint).Rotation
				turns[joint] = frame:Inverse() * CFrame.Angles(angle, 0, 0) * frame
			end
		end
	end

	local waistFirst, waistSecond = getEnds(rig.Waist)
	local torso = CFrame.new((lower * waistFirst).Position) * CFrame.Angles(0, math.rad(hands.Twist), 0) * CFrame.Angles(-math.rad(hands.Lean), 0, 0) * CFrame.new(-waistSecond.Position)
	turns[rig.Waist] = getTransform(rig.Waist, lower, torso)
	turns[rig.Neck] = getTransform(rig.Neck, torso, CFrame.Angles(-math.rad(hands.Nod), 0, 0))
	local right, left = getLimb(rig, "Right"), getLimb(rig, "Left")
	local rightShoulder, leftShoulder = (torso * (getEnds(right.Shoulder))).Position, (torso * (getEnds(left.Shoulder))).Position
	local middle, size = (rightShoulder + leftShoulder) / 2, getLength(right) / ARM_LENGTH
	local function place(limb: Limb, shoulder: Vector3, wrist: Vector3, pole: Vector3, bend: number)
		local upperTurn, lowerTurn = reach(limb, shoulder, middle + wrist * size, pole)
		turns[limb.Shoulder] = getTransform(limb.Shoulder, torso, upperTurn)
		turns[limb.Elbow] = getTransform(limb.Elbow, upperTurn, lowerTurn)
		turns[limb.Wrist] = getTransform(limb.Wrist, lowerTurn, lowerTurn * CFrame.Angles(math.rad(bend), 0, 0))
	end
	place(right, rightShoulder, hands.Right, WORK_RIGHT, hands.RightBend)
	place(left, leftShoulder, hands.Left, WORK_LEFT, hands.LeftBend)
	return turns
end

return AimPose
