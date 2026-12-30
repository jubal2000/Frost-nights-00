-- ServerScriptService -> BodyService (ModuleScript)
-- 로컬 파일: src/server/BodyService.luau
--
-- 모든 플레이어의 체형을 맞춤: 어떤 아바타든 부위마다 GameConfig.Body.Size 의 크기로 바꿈 (좁은 어깨, 가는 팔, 네모난 다리)
--   파트의 크기만 바꾸면 관절이 벌어지므로, 그 부위에 있는 관절과 Attachment 의 자리도 같은 비율로 옮김
--   팔다리의 길이는 상자가 아니라 관절 사이의 거리로 맞춤 (아바타마다 상자와 관절의 비율이 다름)
--   다리 길이가 달라진 만큼 걷는 높이(HipHeight)도 고쳐서 발이 땅에 닿음
--   머리카락과 모자 같은 액세서리도 그 부위와 함께 줄임
--   매끈한 몸의 모양(잘록한 허리, 네모난 다리, 둥근 손)은 클라이언트의 ClothingView 가 모델(Body_...)로 덮어 그림
--   옷(ClothingView)은 부위의 크기와 관절을 보고 입히므로 저절로 맞음. 옷 모델도 같은 값으로 만듦 (tools/body_shape.py)
--   옛 몸(R6)은 부위가 나뉘어 있지 않아서 바꾸지 않음

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))

local Config = GameConfig.Body

local BodyService = {}

-- 지금 맞출 체형. 플레이어 속성 Gender 가 "M" 이면 GameConfig.Body.Male 의 값을 씀
type Shape = { Gender: string, Size: { [string]: { number } }, ShoulderWidth: number }
local function getShape(player: Player): Shape
	if player:GetAttribute("Gender") == "F" then
		return { Gender = "F", Size = Config.Size, ShoulderWidth = Config.ShoulderWidth }
	end
	local size = table.clone(Config.Size) :: any
	for name, value in Config.Male.Size do
		size[name] = value
	end
	return { Gender = "M", Size = size, ShoulderWidth = Config.Male.ShoulderWidth }
end

-- 표준 몸에서 위아래 관절 사이의 거리를 부위의 높이로 나눈 값 { 위 관절, 아래 관절, 값 }
local LENGTHS: { [string]: { any } } = {
	UpperTorso = { "Neck", "Waist", 1 },
	UpperArm = { "Shoulder", "Elbow", 0.728 / 1.17 }, LowerArm = { "Elbow", "Wrist", 0.76 / 1.05 },
	UpperLeg = { "Hip", "Knee", 0.822 / 1.2 }, LowerLeg = { "Knee", "Ankle", 0.926 / 1.2 },
}

local function move(frame: CFrame, scale: Vector3): CFrame
	return CFrame.new(frame.Position * scale) * frame.Rotation
end

-- 부위에 있는 관절의 자리. 없으면 nil
local function findRig(character: Model, partName: string, joint: string): Attachment?
	local part = character:FindFirstChild(partName)
	local point = part and part:FindFirstChild(joint .. "RigAttachment")
	return if point and point:IsA("Attachment") then point else nil
end

local function getScale(character: Model, part: BasePart, name: string, side: string, shape: Shape): Vector3
	local size = shape.Size[name]
	if name == "Head" then
		-- 얼굴이 찌그러지지 않게 가로세로를 똑같이 줄임. 옛 머리(SpecialMesh)는 보이는 크기가 파트 높이의 1.2배
		local mesh = part:FindFirstChildWhichIsA("SpecialMesh")
		local tall = if mesh then part.Size.Y * 1.2 else part.Size.Y
		local wide = if mesh then tall else math.max(part.Size.X, part.Size.Z)
		return Vector3.one * math.min(size[2] / tall, size[1] / wide)
	end
	local height = size[2] / part.Size.Y
	local info = LENGTHS[name]
	if info then
		local prefix = if name == "UpperTorso" then "" else side
		local top, bottom = findRig(character, side .. name, prefix .. info[1]), findRig(character, side .. name, prefix .. info[2])
		if top and bottom and top.Position.Y - bottom.Position.Y > 0.05 then
			height = size[2] * info[3] / (top.Position.Y - bottom.Position.Y)
		end
	end
	return Vector3.new(size[1] / part.Size.X, height, size[3] / part.Size.Z)
end

-- 골반에서 발바닥까지의 길이. 관절을 못 찾으면 nil
local function getLegLength(character: Model): number?
	local total = 0
	for _, pair in { { "LowerTorso", "Root", "LeftHip" }, { "LeftUpperLeg", "LeftHip", "LeftKnee" }, { "LeftLowerLeg", "LeftKnee", "LeftAnkle" } } do
		local top, bottom = findRig(character, pair[1], pair[2]), findRig(character, pair[1], pair[3])
		if not (top and bottom) then
			return nil
		end
		total += top.Position.Y - bottom.Position.Y
	end
	local ankle, foot = findRig(character, "LeftFoot", "LeftAnkle"), character:FindFirstChild("LeftFoot")
	return if ankle and foot and foot:IsA("BasePart") then total + ankle.Position.Y + foot.Size.Y / 2 else nil
end

-- 어깨와 골반의 관절을 정해진 자리로 옮기고, 팔은 몸에서 조금 벌림. 관절(Motor6D)과 Attachment 를 똑같이 고침
-- isAgain: 성별을 바꿔 다시 맞추는 중. 목의 길이와 팔의 각도는 이미 고쳐져 있음
local function placeLimbs(character: Model, shape: Shape, isAgain: boolean)
	-- 목: 머리를 목의 길이만큼 위로 올림
	local head = character:FindFirstChild("Head")
	local headNeck, neckJoint = findRig(character, "Head", "Neck"), head and head:FindFirstChild("Neck")
	if headNeck and not isAgain then
		headNeck.Position -= Vector3.new(0, Config.NeckLength, 0)
	end
	if neckJoint and neckJoint:IsA("Motor6D") and not isAgain then
		neckJoint.C1 = CFrame.new(0, -Config.NeckLength, 0) * neckJoint.C1
	end
	local width = shape.ShoulderWidth
	local neck = findRig(character, "UpperTorso", "Neck")
	local shoulderY = if neck then neck.Position.Y - Config.ShoulderDown else nil -- 어깨는 목 바로 아래. 아바타마다 다른 높이를 맞춤
	for side, sign in { Left = -1, Right = 1 } do
		-- 팔꿈치와 무릎 등은 팔다리의 한가운데로. 아바타마다 옆으로 조금 비켜 있어서 팔과 다리가 어긋나 보임
		for _, info in { { "Elbow", "UpperArm", "LowerArm" }, { "Wrist", "LowerArm", "Hand" }, { "Knee", "UpperLeg", "LowerLeg" }, { "Ankle", "LowerLeg", "Foot" } } do
			for _, name in { info[2], info[3] } do
				local point = findRig(character, side .. name, side .. info[1])
				if point then
					point.Position *= Vector3.new(0, 1, 1)
				end
			end
			local lower = character:FindFirstChild(side .. info[3])
			local joint = lower and lower:FindFirstChild(side .. info[1])
			if joint and joint:IsA("Motor6D") then
				joint.C0 -= Vector3.new(joint.C0.X, 0, 0)
				joint.C1 -= Vector3.new(joint.C1.X, 0, 0)
			end
		end
		local arm, hip = shape.Size.UpperArm[1] / 2 * Config.ShoulderIn, Config.Size.LowerTorso[1] / 4
		-- { 관절의 이름, 위 부위에서의 좌우, 아래 부위에서의 좌우, 벌리는 각도 }
		for _, info in { { "Shoulder", "UpperTorso", "UpperArm", width / 2, -arm, if isAgain then 0 else Config.ArmTilt }, { "Hip", "LowerTorso", "UpperLeg", hip, 0, 0 } } do
			local function fixFirst(frame: CFrame): CFrame
				local y = if info[1] == "Shoulder" and shoulderY then shoulderY else frame.Y
				return CFrame.new(sign * info[4], y, frame.Z) * CFrame.Angles(0, 0, math.rad(info[6]) * sign) * frame.Rotation
			end
			local function fixSecond(frame: CFrame): CFrame
				return CFrame.new(sign * info[5], frame.Y, frame.Z) * frame.Rotation
			end
			local lower = character:FindFirstChild(side .. info[3])
			local first, second = findRig(character, info[2], side .. info[1]), findRig(character, side .. info[3], side .. info[1])
			if first then
				first.CFrame = fixFirst(first.CFrame)
			end
			if second then
				second.CFrame = fixSecond(second.CFrame)
			end
			local joint = lower and lower:FindFirstChild(side .. info[1])
			if joint and joint:IsA("Motor6D") then
				joint.C0, joint.C1 = fixFirst(joint.C0), fixSecond(joint.C1)
			end
		end
	end
end

-- 액세서리가 붙어 있는 몸의 부위
local function getHost(handle: BasePart): Instance?
	local weld = handle:FindFirstChild("AccessoryWeld")
	if weld and weld:IsA("JointInstance") then
		return if weld.Part0 == handle then weld.Part1 else weld.Part0
	end
	return nil
end

-- 아바타의 모습이 다 갖춰진 뒤에 불러야 함 (부위가 나중에 바뀌면 원래 크기로 돌아감)
local function reshape(character: Model, humanoid: Humanoid, shape: Shape)
	local isAgain = character:GetAttribute("BodyShape") ~= nil
	local scales: { [Instance]: Vector3 } = {}
	for name in shape.Size do
		for _, side in { "", "Left", "Right" } do
			local part = character:FindFirstChild(side .. name)
			if part and part:IsA("BasePart") and part:GetAttribute("BodyShape") ~= shape.Gender then
				scales[part] = getScale(character, part, name, side, shape)
			end
		end
	end
	if next(scales) == nil then
		return -- 이미 바꾼 몸
	end
	for _, accessory in character:GetChildren() do
		local handle = if accessory:IsA("Accessory") then accessory:FindFirstChild("Handle") else nil
		-- 입체 옷(WrapLayer)은 몸의 모양을 따라 저절로 늘고 줄어듦
		if handle and handle:IsA("BasePart") and not handle:FindFirstChildWhichIsA("WrapLayer") and handle:GetAttribute("BodyShape") ~= shape.Gender then
			local host = scales[getHost(handle) :: any]
			if host then
				scales[handle] = Vector3.one * math.clamp(host.X, 0.5, 1.5) -- 모양이 찌그러지지 않게 똑같이
			end
		end
	end
	humanoid.AutomaticScalingEnabled = false -- Roblox 가 크기를 다시 계산해 되돌리지 않게
	local before = getLegLength(character)
	for _, object in character:GetDescendants() do
		if object:IsA("JointInstance") then
			local first, second = scales[object.Part0 :: any], scales[object.Part1 :: any]
			if first then
				object.C0 = move(object.C0, first)
			end
			if second then
				object.C1 = move(object.C1, second)
			end
		elseif object:IsA("Attachment") and scales[object.Parent :: any] then
			local scale = scales[object.Parent :: any]
			object.Position *= scale
			local original = object:FindFirstChild("OriginalPosition")
			if original and original:IsA("Vector3Value") then
				original.Value *= scale
			end
		elseif object:IsA("SpecialMesh") and object.MeshType == Enum.MeshType.FileMesh and scales[object.Parent :: any] then
			object.Scale *= scales[object.Parent :: any] -- 파일로 된 모양은 파트의 크기를 따라가지 않음
			object.Offset *= scales[object.Parent :: any]
		end
	end
	for part, scale in scales do
		local body = part :: BasePart
		body.Size *= scale
		body:SetAttribute("BodyShape", shape.Gender) -- 두 번 바꾸지 않게
		local original = body:FindFirstChild("OriginalSize")
		if original and original:IsA("Vector3Value") then
			original.Value *= scale
		end
	end
	placeLimbs(character, shape, isAgain)
	character:SetAttribute("BodyShape", shape.Gender)
	local after = getLegLength(character)
	if before and after then
		humanoid.HipHeight += after - before
	end
end

-- 캐릭터가 새로 생길 때마다 부름. 아바타의 모습을 기다리므로 잠깐 멈출 수 있음
function BodyService.Apply(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not Config.IsCustom or not (humanoid and humanoid:IsA("Humanoid")) then
		return
	end
	local limit = os.clock() + 8
	while not player:HasAppearanceLoaded() and os.clock() < limit do
		task.wait(0.1)
	end
	if player.Character == character and humanoid.RigType == Enum.HumanoidRigType.R15 then
		reshape(character, humanoid, getShape(player))
		-- 성별을 바꾸면 바로 다시 맞춤 (저장된 성별이 늦게 도착했을 때도)
		local connection = player:GetAttributeChangedSignal("Gender"):Connect(function()
			if player.Character == character and character.Parent then
				reshape(character, humanoid, getShape(player))
			end
		end)
		character.Destroying:Once(function()
			connection:Disconnect()
		end)
	end
end

return BodyService
