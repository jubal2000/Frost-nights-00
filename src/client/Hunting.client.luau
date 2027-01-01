-- StarterPlayer -> StarterPlayerScripts -> Hunting (LocalScript)
-- 로컬 파일: src/client/Hunting.client.luau
--
-- 총과 활: 겨눈 곳을 서버로 보냄. 맞았는지는 서버가 판단
-- 권총과 활: 돌 던지기(ThrowAim)와 같은 표시(AimMarker)가 마우스를 따라가고, 동물 위에 올리면 이름과 명중률이 나옴
--   왼쪽 버튼을 누르고 있는 동안 겨누고, 오른쪽 클릭하면 쏨 (조준은 유지). 떼면 쏘지 않고 조준만 풀림. 오래 겨눌수록 명중률이 오름
--   터치: 화면을 누르면 화면 가운데로 겨누기 시작하고, "발사"나 "취소" 버튼을 누름
--   겨누는 동안 내 화면의 속성 Shooting 이 true
--   활은 화살을 시위에 다 건 뒤에 표시가 나오고 쏠 수 있음. 쏠 때마다 다음 화살을 다시 검 (동작은 AimPose)
-- 소총: 왼쪽 버튼을 길게 누르면 십자선이 있는 조준경으로 확대해서 봄. 가운데 원이 초록색이면 가장 정확함
--   조준 중에는 오른쪽 클릭으로 발사 (조준은 유지). 왼쪽 버튼을 떼면 쏘지 않고 조준만 풀림
--   가운데가 사정거리 밖이면 조준점이 빨간 X 로 바뀌고, 4등급 이상 소총은 거리도 보임
--   동물을 겨누면 조준점 아래에 이름과 명중률이 나옴 (서버와 같은 식)
-- 동물추적: 서버가 알려 준 동물(고른 동물이나 가장 가까운 동물)을 화살표(GuideArrow)로 가리키고, 레벨만큼 정보를 보여 줌

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local FoodEffects = require(ReplicatedStorage:WaitForChild("FoodEffects"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))
local AimMarker = require(script.Parent:WaitForChild("AimMarker"))
local AimPose = require(script.Parent:WaitForChild("AimPose"))
local FireTarget = require(script.Parent:WaitForChild("FireTarget"))

local HOLD_SECONDS = 0.25 -- 이보다 길게 누르면 조준
local RANGEFINDER_ZOOM = 10 -- 4등급 이상 소총
local ZOOM = 14 -- 소총의 조준경 안의 시야각 (작을수록 크게 확대. 평소에는 70)
local TURN_PER_PIXEL = math.rad(0.25) -- 마우스 1픽셀에 도는 각도 (확대한 만큼 느려짐)

-- 조준경 화면: 가운데 동그라미만 보이고 바깥은 검은색
local ROWS = 90 -- 동그라미 바깥을 가리는 가로줄 수
local BLACK = Color3.new(0, 0, 0)

local gui = Instance.new("ScreenGui")
gui.Name = "Scope"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = -2 -- 체력 같은 다른 표시는 조준경 위에 보임
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local function addFrame(anchor: Vector2, position: UDim2, size: UDim2, color: Color3, parent: Instance): Frame
	local frame = Instance.new("Frame")
	frame.AnchorPoint = anchor
	frame.Position = position
	frame.Size = size
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end
local function makeRound(frame: Frame, thickness: number, color: Color3): UIStroke
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = frame
	local line = Instance.new("UIStroke")
	line.Thickness = thickness
	line.Color = color
	line.Parent = frame
	return line
end

local CENTER = Vector2.new(0.5, 0.5)
local lens = addFrame(CENTER, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.86, 0.86), BLACK, gui)
lens.BackgroundTransparency = 1
local square = Instance.new("UIAspectRatioConstraint") -- 화면 비율과 상관없이 정사각형
square.Parent = lens

-- 바깥 가리기: 정사각형의 위·아래·왼쪽·오른쪽, 그리고 동그라미와 모서리 사이는 가로줄로 채움
addFrame(Vector2.new(0.5, 1), UDim2.new(0.5, 0, 0, 1), UDim2.fromScale(9, 5), BLACK, lens)
addFrame(Vector2.new(0.5, 0), UDim2.new(0.5, 0, 1, -1), UDim2.fromScale(9, 5), BLACK, lens)
addFrame(Vector2.new(1, 0.5), UDim2.new(0, 1, 0.5, 0), UDim2.fromScale(5, 1.1), BLACK, lens)
addFrame(Vector2.new(0, 0.5), UDim2.new(1, -1, 0.5, 0), UDim2.fromScale(5, 1.1), BLACK, lens)
for row = 1, ROWS do
	local top, low = (row - 1) / ROWS - 0.5, row / ROWS - 0.5
	local nearest = if top * low <= 0 then 0 else math.min(math.abs(top), math.abs(low))
	local width = 0.5 - math.sqrt(0.25 - nearest * nearest) -- 이 줄에서 동그라미까지의 너비
	if width > 0.001 then
		local shift = if low <= 0 then -1 else 0 -- 줄 사이 틈을 1픽셀 겹쳐 막되, 동그라미 안쪽으로는 넘지 않게
		addFrame(Vector2.zero, UDim2.new(0, 0, top + 0.5, shift), UDim2.new(width, 0, 1 / ROWS, 1), BLACK, lens)
		addFrame(Vector2.new(1, 0), UDim2.new(1, 0, top + 0.5, shift), UDim2.new(width, 0, 1 / ROWS, 1), BLACK, lens)
	end
end
local rim = addFrame(CENTER, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1), BLACK, lens)
rim.BackgroundTransparency = 1
makeRound(rim, 18, BLACK) -- 가로줄의 계단 모양을 덮는 테두리

-- 십자선: 바깥은 굵고 가운데로 갈수록 가늘며, 눈금이 있음
for _, side in { -1, 1 } do
	for _, isAcross in { true, false } do
		local function addLine(from: number, to: number, thickness: number)
			local middle, length = 0.5 + side * (from + to) / 2, to - from
			local line = if isAcross
				then addFrame(CENTER, UDim2.fromScale(middle, 0.5), UDim2.new(length, 0, 0, thickness), BLACK, lens)
				else addFrame(CENTER, UDim2.fromScale(0.5, middle), UDim2.new(0, thickness, length, 0), BLACK, lens)
			local edge = Instance.new("UIStroke") -- 밤에도 보이게 옅은 테두리
			edge.Color = Color3.new(1, 1, 1)
			edge.Transparency = 0.75
			edge.Parent = line
		end
		addLine(0.022, 0.3, 2)
		addLine(0.3, 0.5, 6)
		for step = 1, 4 do
			local at = 0.5 + side * step * 0.06
			if isAcross then
				addFrame(CENTER, UDim2.fromScale(at, 0.5), UDim2.fromOffset(2, 12), BLACK, lens)
			else
				addFrame(CENTER, UDim2.fromScale(0.5, at), UDim2.fromOffset(12, 2), BLACK, lens)
			end
		end
	end
end
local dot = addFrame(CENTER, UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(5, 5), BLACK, lens)
makeRound(dot, 0, BLACK)
-- 조준할수록 작아지는 원. 다 줄어들면 초록색
local steadyRing = addFrame(CENTER, UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(90, 90), BLACK, lens)
steadyRing.BackgroundTransparency = 1
local steadyLine = makeRound(steadyRing, 2, BLACK)

-- 사정거리 밖 표시: 빨간 X
local RED = Color3.fromRGB(239, 68, 68)
local crossMarks: { Frame } = {}
for _, degrees in { -45, 45 } do
	local mark = addFrame(CENTER, UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(26, 4), RED, lens)
	mark.Rotation = degrees
	mark.Visible = false
	table.insert(crossMarks, mark)
end

-- 거리 표시 (4등급 이상 소총)
local distanceLabel = Instance.new("TextLabel")
distanceLabel.Position = UDim2.new(0.5, 24, 0.5, 12)
distanceLabel.Size = UDim2.fromOffset(110, 26)
distanceLabel.BackgroundTransparency = 1
distanceLabel.Font = Enum.Font.GothamBold
distanceLabel.TextSize = 20
distanceLabel.TextXAlignment = Enum.TextXAlignment.Left
distanceLabel.TextStrokeTransparency = 0.4
distanceLabel.Parent = lens

-- 겨눈 동물의 이름과 명중률
local chanceLabel = Instance.new("TextLabel")
chanceLabel.AnchorPoint = Vector2.new(0.5, 0)
chanceLabel.Position = UDim2.new(0.5, 0, 0.5, 56)
chanceLabel.Size = UDim2.fromOffset(260, 50)
chanceLabel.BackgroundTransparency = 1
chanceLabel.Font = Enum.Font.GothamBold
chanceLabel.TextSize = 20
chanceLabel.TextColor3 = Color3.fromRGB(74, 222, 128)
chanceLabel.TextStrokeTransparency = 0.2
chanceLabel.Text = ""
chanceLabel.Parent = lens

-- 조작 안내
local guide = Instance.new("TextLabel")
guide.AnchorPoint = CENTER
guide.Position = UDim2.fromScale(0.5, 0.76)
guide.AutomaticSize = Enum.AutomaticSize.X
guide.Size = UDim2.fromOffset(0, 34)
guide.BackgroundColor3 = Color3.fromRGB(18, 24, 34)
guide.BackgroundTransparency = 0.25
guide.Font = Enum.Font.GothamBold
guide.TextSize = 15
guide.TextColor3 = Color3.new(1, 1, 1)
guide.RichText = true
guide.Text = '🖱️ <font color="#FDE047">오른쪽 클릭: 발사</font>   ·   왼쪽 버튼 놓기: 조준 해제'
guide.Parent = lens
local guideCorner = Instance.new("UICorner")
guideCorner.CornerRadius = UDim.new(0, 8)
guideCorner.Parent = guide
local guidePadding = Instance.new("UIPadding")
guidePadding.PaddingLeft = UDim.new(0, 14)
guidePadding.PaddingRight = UDim.new(0, 14)
guidePadding.Parent = guide

local pressed: Tool? = nil -- 버튼을 누른 채 들고 있는 소총
local pressedAt = 0
local isAiming = false
local lastShot = 0 -- 마지막으로 쏜 시각. 다시 쏠 수 있을 때까지 가운데 원이 벌어졌다 줄어듦
local yaw, pitch = 0, 0 -- 조준경이 보는 방향 (라디안)
local normalView = 70 -- 조준하기 전의 시야각
local hidden: { BasePart } = {} -- 조준하는 동안 내 화면에서 숨기는 내 몸과 도구

-- 조준경의 눈 위치. 서버가 총알이 나가는 곳으로 보는 자리와 같음
local function getEye(): Vector3?
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return if root then root.Position + Vector3.new(0, 1.5, 0) else nil
end

local function getLook(): CFrame
	return CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
end

-- 조준경 가운데에 있는 것까지의 거리. 아무것도 없으면(하늘) nil. 동물이면 그 모델도 돌려줌
-- 서버의 판정(AnimalService.FindTarget)과 같이, 가운데에서 조금 벗어난 동물도 겨눈 것으로 봄
local function getAimDistance(eye: Vector3, direction: Vector3): (number?, Model?)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Model }
	local animals = workspace:FindFirstChild("Animals")
	local best, bestModel, bestAngle = nil, nil, math.huge
	for _, model in if animals then animals:GetChildren() else {} do
		local root = model:FindFirstChild("Root")
		if not root or model:GetAttribute("State") == "Dead" then
			continue
		end
		local offset = root.Position - eye
		local distance = offset.Magnitude
		if distance < 0.1 then
			continue
		end
		local angle = math.acos(math.clamp(direction:Dot(offset.Unit), -1, 1))
		if angle <= math.max(math.rad(3), math.atan((model:GetAttribute("HitSize") or 3) / distance)) and angle < bestAngle then
			local hit = workspace:Raycast(eye, offset, params)
			if not hit or hit.Distance > distance - 6 then -- 앞이 나무나 언덕에 가리지 않았을 때
				best, bestModel, bestAngle = distance, model, angle
			end
		end
	end
	if best then
		return best, bestModel
	end
	local hit = workspace:Raycast(eye, direction * 2000, params)
	return if hit then hit.Distance else nil, nil
end

local function stopAiming()
	pressed = nil
	if not isAiming then
		return
	end
	isAiming = false
	gui.Enabled = false
	for _, part in hidden do
		part.LocalTransparencyModifier = 0
	end
	table.clear(hidden)
	local camera = workspace.CurrentCamera
	camera.FieldOfView = normalView
	camera.CameraType = Enum.CameraType.Custom -- 보던 방향 그대로 평소 카메라로
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = true
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.AutoRotate = true
	end
end

-- 누른 것을 취소 (쏘지 않음)
local function cancel()
	if isAiming then
		PlayerAction:FireServer("Aim", false)
	end
	stopAiming()
end

local function startAiming()
	local eye = getEye()
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not eye or not humanoid then
		return
	end
	-- 마우스로 가리키던 곳을 조준경 가운데에 둠
	local offset = mouse.Hit.Position - eye
	local direction = if offset.Magnitude > 0.1 then offset.Unit else workspace.CurrentCamera.CFrame.LookVector
	yaw, pitch = math.atan2(-direction.X, -direction.Z), math.asin(math.clamp(direction.Y, -1, 1))

	isAiming = true
	gui.Enabled = true
	humanoid.AutoRotate = false -- 옆으로 걸어도 겨눈 쪽을 계속 바라봄
	local camera = workspace.CurrentCamera
	normalView = camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	UserInputService.MouseIconEnabled = false
	for _, part in (player.Character :: Model):GetDescendants() do
		if part:IsA("BasePart") then
			table.insert(hidden, part)
		end
	end
	PlayerAction:FireServer("Aim", true)
end

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.MouseButton1 or not pressed then
		return
	end
	if isAiming then
		cancel() -- 조준만 풀고 쏘지 않음
	else
		stopAiming() -- 조준하기 전에 뗌
	end
end)
-- 조준 중 오른쪽 클릭: 조준경 가운데로 쏨
UserInputService.InputBegan:Connect(function(input)
	local eye = getEye()
	if input.UserInputType ~= Enum.UserInputType.MouseButton2 or not isAiming or not pressed or not eye then
		return
	end
	if os.clock() - lastShot < (pressed:GetAttribute("Cooldown") or 0) then
		return -- 아직 다시 쏠 수 없음
	end
	lastShot = os.clock()
	PlayerAction:FireServer("Shoot", eye + getLook().LookVector * 1000)
end)
UserInputService.WindowFocusReleased:Connect(cancel) -- 다른 창으로 넘어가면 버튼을 뗀 것을 알 수 없음

RunService:BindToRenderStep("Scope", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if not pressed then
		return
	end
	local character = player.Character
	local eye = getEye()
	if not eye or pressed.Parent ~= character or player:GetAttribute("Downed") or workspace:GetAttribute("Phase") == "Over" then
		cancel() -- 장비를 바꿨거나 기절했으면 쏘지 않고 취소
		return
	end
	if not isAiming then
		if os.clock() - pressedAt >= HOLD_SECONDS then
			startAiming()
		end
		return
	end

	-- 마우스를 움직이면 조준경이 돌아감
	local camera = workspace.CurrentCamera
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	local delta = UserInputService:GetMouseDelta() * TURN_PER_PIXEL * camera.FieldOfView / 70
	yaw -= delta.X
	pitch = math.clamp(pitch - delta.Y, math.rad(-80), math.rad(80))
	camera.CFrame = CFrame.new(eye) * getLook()
	camera.Focus = camera.CFrame
	local item = Inventory.Items[pressed.Name]
	local goal = if item.Rangefinder then RANGEFINDER_ZOOM else ZOOM
	camera.FieldOfView += (goal - camera.FieldOfView) * (1 - math.exp(-dt * 16))
	for _, part in hidden do
		part.LocalTransparencyModifier = 1
	end

	local steady = math.clamp((os.clock() - pressedAt - HOLD_SECONDS) / (pressed:GetAttribute("AimSeconds") or 0.8), 0, 1)
	local aimed = steady -- 명중률은 조준한 시간만 봄
	steady = math.min(steady, (os.clock() - lastShot) / math.max(0.1, pressed:GetAttribute("Cooldown") or 0.1))
	local size = 90 - 66 * steady
	steadyRing.Size = UDim2.fromOffset(size, size)
	local color = if steady >= 1 then Color3.fromRGB(34, 197, 94) else Color3.fromRGB(239, 68, 68)
	steadyLine.Color, dot.BackgroundColor3 = color, color

	-- 사정거리 밖이면 조준점 대신 빨간 X
	local distance, animal = getAimDistance(eye, camera.CFrame.LookVector)
	local isTooFar = distance == nil or distance > item.Range
	dot.Visible, steadyRing.Visible = not isTooFar, not isTooFar
	for _, mark in crossMarks do
		mark.Visible = isTooFar
	end
	if animal and distance and not isTooFar then
		local chance = FoodEffects.Boost(player, "Aim", SkillCatalog.GetShotChance(item.Skill, SkillCatalog.GetLevel(player, item.Skill), distance / item.Range, (pressed:GetAttribute("MissReduction") or 0) * aimed))
		chanceLabel.Text = string.format("%s\n명중률 %d%%", animal:GetAttribute("DisplayName") or "", math.round(chance * 100))
	else
		chanceLabel.Text = ""
	end
	distanceLabel.Visible = item.Rangefinder == true
	distanceLabel.Text = if distance then string.format("%dm", distance) else "---"
	distanceLabel.TextColor3 = if isTooFar then RED else Color3.new(1, 1, 1)

	-- 몸도 겨눈 쪽으로
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and not root.Anchored then
		root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, yaw, 0)
	end
end)

-- 권총과 활의 겨누기 ---------------------------------------------------------
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local fireMarker: () -> ()
local marker = AimMarker.new("ShootAim", "🎯 발사", function()
	fireMarker()
end)
marker.SetHint('🖱️ <font color="#FDE047">오른쪽 클릭: 발사</font>   ·   왼쪽 버튼 놓기: 조준 해제')
local aiming: Tool? = nil -- 겨누고 있는 권총이나 활
local aimingAt = 0 -- 겨누기 시작한 시각
local target: BasePart? = nil -- 표시로 겨눈 동물의 몸통

local function stopMarker()
	if not aiming then
		return
	end
	aiming, target = nil, nil
	marker.Gui.Enabled = false
	player:SetAttribute("Shooting", nil)
	PlayerAction:FireServer("Aim", false)
end

local function canUseMarker(tool: Tool): boolean
	return tool.Parent == player.Character and getEye() ~= nil and not player:GetAttribute("Downed") and not player:GetAttribute("ModalOpen")
		and not player:GetAttribute("BuildMode") and not player:GetAttribute("Editing") and not player:GetAttribute("Throwing") and workspace:GetAttribute("Phase") ~= "Over"
end

local function startMarker(tool: Tool)
	if aiming or not canUseMarker(tool) then
		return
	end
	local item = Inventory.Items[tool.Name]
	if item.Ammo and Inventory.Count(player, item.Ammo) <= 0 then
		PlayerAction:FireServer("Shoot", mouse.Hit.Position) -- 총알이나 화살이 없다는 알림은 서버가 보냄
		return
	end
	aiming, aimingAt = tool, os.clock()
	AimPose.Begin(player.Character :: Model, tool)
	marker.SetReady(item.Kind ~= "Bow")
	marker.Gui.Enabled = true
	player:SetAttribute("Shooting", true)
	PlayerAction:FireServer("Aim", true) -- 겨눈 시간은 서버가 직접 잼
end

function fireMarker()
	local eye = getEye()
	if not aiming or not eye or os.clock() - lastShot < (aiming:GetAttribute("Cooldown") or 0) then
		return -- 아직 다시 쏠 수 없음
	end
	lastShot = os.clock()
	AimPose.Release(player.Character :: Model)
	local aim = if target and target.Parent then target.Position
		elseif isTouch then eye + workspace.CurrentCamera.CFrame.LookVector * SkillCatalog.GetRange(player, Inventory.Items[aiming.Name])
		else mouse.Hit.Position
	PlayerAction:FireServer("Shoot", aim) -- 겨눈 시간이 셈에 들어가게 조준을 풀기 전에 보냄
	if isTouch then
		stopMarker()
	end
end

RunService:BindToRenderStep("ShootAim", Enum.RenderPriority.Camera.Value + 2, function()
	local tool, eye = aiming, getEye()
	if not tool then
		return
	elseif not eye or not canUseMarker(tool) then
		stopMarker() -- 장비를 바꿨거나 기절했으면 쏘지 않고 취소
		return
	end
	local item = Inventory.Items[tool.Name]
	local character = player.Character :: Model
	if item.Kind == "Bow" then
		if AimPose.IsLoading(character) and Inventory.Count(player, item.Ammo) <= 0 then
			stopMarker() -- 마지막 화살을 쐈음
			return
		end
		marker.SetReady(AimPose.IsNocked(character))
	end
	target = marker.Update(eye, SkillCatalog.GetRange(player, item), function(reach)
		local aimed = math.clamp((os.clock() - aimingAt) / (tool:GetAttribute("AimSeconds") or 0.8), 0, 1)
		return FoodEffects.Boost(player, "Aim", SkillCatalog.GetShotChance(item.Skill, SkillCatalog.GetLevel(player, item.Skill), reach, (tool:GetAttribute("MissReduction") or 0) * aimed))
	end)
	local offset = marker.Point - eye
	if offset.Magnitude > 1 then
		AimPose.SetPitch(character, math.asin(math.clamp(offset.Unit.Y, -1, 1)))
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 and not isTouch then
		stopMarker()
	end
end)
UserInputService.WindowFocusReleased:Connect(stopMarker)
marker.CancelButton.Activated:Connect(stopMarker)

local function watchTool(tool: Instance)
	if tool:IsA("Tool") then
		tool.Activated:Connect(function()
			if not tool:GetAttribute("Ranged") or FireTarget.GetUnderMouse() then
				return -- 모닥불이나 난로를 누르면 쏘지 않고 메뉴(FireMenu)만 나옴
			end
			local isPressed = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)
			if Inventory.Items[tool.Name].Kind ~= "Rifle" and (isTouch or isPressed) then
				startMarker(tool)
			elseif isPressed then
				pressed, pressedAt = tool, os.clock()
			else
				PlayerAction:FireServer("Shoot", mouse.Hit.Position) -- 게임패드와 터치로 쓰는 소총은 바로 쏨
			end
		end)
	end
end

local function watchCharacter(character: Model)
	mouse.TargetFilter = character -- 내 몸을 겨누지 않게
	character.ChildAdded:Connect(watchTool)
	for _, child in character:GetChildren() do
		watchTool(child)
	end
end
player.CharacterAdded:Connect(watchCharacter)
if player.Character then
	watchCharacter(player.Character)
end

-- 동물추적: 가장 가까운 동물을 화살표로 가리킴. 레벨이 오를수록 정보가 더 나옴 (SkillCatalog 의 TrackInfo)
local STATE_NAMES = { Idle = "쉬는 중", Walk = "걷는 중", Run = "달리는 중", Warn = "위협하는 중", Bathe = "온천욕 중", Eat = "먹는 중" }
local TRACK_COLOR = Color3.fromRGB(253, 186, 116) -- 임무의 초록 화살표와 구분
local trackArrow = require(script.Parent:WaitForChild("GuideArrow")).new("TrackArrow", TRACK_COLOR, 7)
local trackPoint = Instance.new("Part") -- 동물이 있는 곳의 표식
trackPoint.Name = "TrackMarker"
trackPoint.Anchored = true
trackPoint.CanCollide, trackPoint.CanQuery, trackPoint.CanTouch = false, false, false
trackPoint.Transparency = 1
trackPoint.Size = Vector3.one
local trackBoard = Instance.new("BillboardGui")
trackBoard.AlwaysOnTop = true
trackBoard.Size = UDim2.fromOffset(240, 110)
trackBoard.Parent = trackPoint
local trackLabel = Instance.new("TextLabel")
trackLabel.Size = UDim2.fromScale(1, 1)
trackLabel.BackgroundTransparency = 1
trackLabel.Font = Enum.Font.GothamBold
trackLabel.TextSize = 17
trackLabel.TextColor3 = Color3.fromRGB(253, 224, 71)
trackLabel.TextStrokeTransparency = 0.3
trackLabel.Parent = trackBoard

-- 레벨로 볼 수 있는 정보만 한 줄씩
local function describeTrack(payload: any, animal: Model?, distance: number): string
	local values: { [string]: string? } = { Distance = string.format("거리 %dm", math.round(distance)) }
	if animal then
		values.State = STATE_NAMES[animal:GetAttribute("State")]
		values.HP = string.format("HP %d / %d", math.ceil(animal:GetAttribute("HP") or 0), animal:GetAttribute("MaxHP") or 0)
		local defense = animal:GetAttribute("Defense") or 0
		if defense > 0 then -- 전설의 동물
			values.HP ..= string.format(" · 방어력 %d", defense)
		end
		values.Notice = string.format("조준 중 들킬 거리 %dm", math.round(animal:GetAttribute("NoticeRange") or 0))
	end
	local lines = { "🐾 " .. payload.Name }
	for _, info in SkillCatalog.TrackInfo do
		if payload.Level >= info.Level and values[info.Id] then
			table.insert(lines, values[info.Id] :: string)
		end
	end
	return table.concat(lines, "\n")
end

local trackNumber = 0 -- 다시 쓰면 먼저 것은 끝냄
GameEvent.OnClientEvent:Connect(function(eventType, payload)
	if eventType ~= "Track" then
		return
	end
	trackNumber += 1
	local number = trackNumber
	local animal: Model? = payload.Animal -- 스트리밍으로 아직 없으면 nil. 그때는 추적한 순간의 자리를 가리킴
	local position: Vector3 = payload.Position
	local endsAt = os.clock() + payload.Seconds
	while number == trackNumber and os.clock() < endsAt do
		if animal and (not animal:IsDescendantOf(workspace) or animal:GetAttribute("State") == "Dead") then
			if animal:GetAttribute("State") == "Dead" then
				break -- 잡혔으면 끝
			end
			animal = nil -- 멀어져서 사라짐. 마지막으로 본 자리를 가리킴
		end
		local body = animal and animal:FindFirstChild("Root") :: BasePart?
		position = if body then body.Position else position
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local distance = if root then (position - root.Position).Magnitude else 0
		-- 레벨이 낮으면 실제 자리에서 어긋남. 가까이 갈수록 정확해짐
		local target = position + payload.Offset * math.clamp(distance / 150, 0, 1)
		local text = describeTrack(payload, animal, distance)
		trackArrow.Target, trackArrow.Text = target, text
		trackPoint.Position = target + Vector3.new(0, 8, 0)
		trackPoint.Parent = workspace
		trackLabel.Text = if trackArrow.IsShown then "🐾 " .. payload.Name else text -- 화살표가 숨을 만큼 가까우면 표식에 모두 보여 줌
		task.wait(0.1)
	end
	if number == trackNumber then
		trackArrow.Target = nil
		trackPoint.Parent = nil
	end
end)
