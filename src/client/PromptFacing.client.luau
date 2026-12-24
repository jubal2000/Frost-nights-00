-- StarterPlayer -> StarterPlayerScripts -> PromptFacing (LocalScript)
-- 로컬 파일: src/client/PromptFacing.client.luau
--
-- 내 캐릭터의 정면에 있는 사물 가운데 하나만 상호작용 안내가 나오게 함
--   가깝고 정면에 있을수록 먼저 고름(점수가 가장 낮은 것). 한 사물에 안내가 여럿이면("열기"와 "들기") 함께 나옴
--   고르지 않은 사물의 안내는 닿는 거리(MaxActivationDistance)를 내 화면에서만 0 으로 만듦
--   그래서 버튼(PromptBar)과 노란 점(PromptDot)이 나오지 않고 키도 듣지 않음
--   내가 끌고 있는 썰매는 늘 뒤에 있으므로 방향과 상관없이 항상 나옴
--   켜고 끄기(Enabled)는 서버와 PryPrompts 가 쓰므로 건드리지 않음

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")

local FRONT_ANGLE = 45 -- 몸이 향한 쪽에서 좌우로 이 각도 안이면 정면 (도)
local KEEP_ANGLE = 55 -- 이미 나온 안내는 이 각도까지 유지 (경계에서 깜박이지 않게)
local TOUCH_DISTANCE = 1.5 -- 바닥에 놓인 것은 이보다 가까우면 방향과 상관없이 정면으로 침 (스터드)
local LOOK_STEPS = { 1, 2.5, 5, 9 } -- 몸 앞으로 이만큼씩 떨어진 점에서 사물을 찾음 (스터드)
local ANGLE_WEIGHT = 4 -- 정면에서 FRONT_ANGLE 만큼 벗어난 것은 이만큼 더 먼 것으로 침 (스터드. 키우면 정면이 더 중요해짐)
local KEEP_BONUS = 0.7 -- 이미 고른 사물은 이만큼 더 가까운 것으로 침 (둘 사이에서 깜박이지 않게)
local CHECK_SECONDS = 0.05

local player = Players.LocalPlayer
local FLAT = Vector3.new(1, 0, 1)

local ranges: { [ProximityPrompt]: number } = {} -- 안내 → 서버가 정한 원래 거리
local held: { [ProximityPrompt]: boolean } = {} -- 꾹 누르는 중. 도중에 끊기지 않게 다른 사물로 바꾸지 않음
local chosen: Instance? = nil -- 지금 안내가 나오는 사물

local function getRoot(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- 사물이 정면에서 벗어난 각도(도)와, 내 몸에서 사물의 가장 가까운 부분까지의 거리 (높이는 무시)
-- 가운데 점만 보면, 창문처럼 넓은 것에 바짝 붙었을 때 가운데가 옆으로 벗어나 안내가 사라짐
local function measure(root: BasePart, part: BasePart, model: Model?): (number, number)
	local center, size = part.CFrame, part.Size
	if model then
		center, size = model:GetBoundingBox()
	end
	local half = size / 2
	local from = Vector3.new(root.Position.X, center.Position.Y, root.Position.Z)
	-- target 에서 가장 가까운 사물의 부분이 내 몸에서 어느 쪽에 있는지
	local function getOffset(target: Vector3): Vector3
		local point = center:PointToObjectSpace(target)
		local nearest = center:PointToWorldSpace(Vector3.new(
			math.clamp(point.X, -half.X, half.X), math.clamp(point.Y, -half.Y, half.Y), math.clamp(point.Z, -half.Z, half.Z)))
		return (nearest - from) * FLAT
	end
	local distance = getOffset(from).Magnitude

	local look = root.CFrame.LookVector * FLAT
	if look.Magnitude < 0.01 then
		return 0, distance
	end
	look = look.Unit
	local best = -1
	for _, step in LOOK_STEPS do -- 몸 앞쪽의 점마다 가장 가까운 부분을 찾아, 가장 정면인 것을 씀
		local offset = getOffset(from + look * step)
		best = math.max(best, if offset.Magnitude < 0.2 then 1 else look:Dot(offset.Unit))
	end
	local angle = math.deg(math.acos(math.clamp(best, -1, 1)))
	if not model and distance < TOUCH_DISTANCE then
		angle = math.min(angle, FRONT_ANGLE) -- 발밑에 놓인 작은 것
	end
	return angle, distance
end

local function setRange(prompt: ProximityPrompt, range: number)
	if prompt.MaxActivationDistance ~= range then
		prompt.MaxActivationDistance = range
	end
end

-- 안내를 붙인 파트와, 그 사물(모델이 있으면 모델)
local function getTarget(prompt: ProximityPrompt): (BasePart?, Model?)
	local part = prompt.Parent
	if not part or not part:IsA("BasePart") then
		return nil, nil
	end
	return part, part:FindFirstAncestorOfClass("Model")
end

local function isMySled(model: Model?): boolean
	return model ~= nil and model:GetAttribute("Puller") == player.UserId
end

-- 닿는 거리 안의 사물 가운데 가장 가깝고 정면인 것 하나
local function choose(root: BasePart): Instance?
	local best, bestScore = nil, math.huge
	local seen: { [Instance]: boolean } = {}
	for prompt, range in ranges do
		local part, model = getTarget(prompt)
		if not part or not prompt.Enabled or (part.Position - root.Position).Magnitude > range or isMySled(model) then
			continue
		end
		local target: Instance = model or part
		if seen[target] then
			continue
		end
		seen[target] = true
		local isChosen = target == chosen
		local angle, distance = measure(root, part, model)
		if angle <= (if isChosen then KEEP_ANGLE else FRONT_ANGLE) then
			local score = distance + angle / FRONT_ANGLE * ANGLE_WEIGHT - (if isChosen then KEEP_BONUS else 0)
			if score < bestScore then
				best, bestScore = target, score
			end
		end
	end
	return best
end

local function update(root: BasePart)
	if next(held) == nil then
		chosen = choose(root)
	end
	for prompt, range in ranges do
		local part, model = getTarget(prompt)
		if part and isMySled(model) then
			setRange(prompt, (model :: Model):GetAttribute("PullingRange") or range)
		elseif part and not held[prompt] then
			setRange(prompt, if (model or part) == chosen then range else 0)
		end
	end
end

local function add(prompt: Instance)
	if not prompt:IsA("ProximityPrompt") or ranges[prompt] then
		return
	end
	ranges[prompt] = prompt.MaxActivationDistance
	prompt.MaxActivationDistance = 0 -- 고르기 전에 잠깐 나타나지 않게
end

workspace.DescendantAdded:Connect(add)
workspace.DescendantRemoving:Connect(function(prompt)
	if prompt:IsA("ProximityPrompt") and ranges[prompt] then
		prompt.MaxActivationDistance = ranges[prompt] -- 다시 나타날 때 원래 거리를 알 수 있게 되돌림
		ranges[prompt] = nil
		held[prompt] = nil
	end
end)
for _, instance in workspace:GetDescendants() do
	add(instance)
end

ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt)
	if ranges[prompt] then
		held[prompt] = true
	end
end)
ProximityPromptService.PromptButtonHoldEnded:Connect(function(prompt)
	held[prompt] = nil
end)
ProximityPromptService.PromptHidden:Connect(function(prompt) -- 누르는 도중에 멀어지거나 꺼진 것
	held[prompt] = nil
end)

local waited = 0
RunService.Heartbeat:Connect(function(dt)
	waited += dt
	if waited < CHECK_SECONDS then
		return
	end
	waited = 0
	local root = getRoot()
	if root then
		update(root)
	end
end)
