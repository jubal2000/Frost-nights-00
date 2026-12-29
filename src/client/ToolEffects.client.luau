-- StarterPlayer -> StarterPlayerScripts -> ToolEffects (LocalScript)
-- 로컬 파일: src/client/ToolEffects.client.luau
--
-- 도구를 쓸 때의 효과 (보여 주기만 함). 서버가 GameEvent "Effect" 로 종류와 위치를 알려 줌
--   (휘두르는 동작과 궤적은 SwingMotion 이 그림)
--   Chop: 나뭇조각 / Fell: 나무가 쓰러지며 눈이 튐 / Hit: 동물을 맞힘 / Shot: 총구 불꽃과 총알, 탄피, 화살
-- "Hurt": 내가 다쳤을 때 화면이 잠깐 붉어지고, 줄어든 HP가 캐릭터 위에 숫자로 떠오름
-- "Dealt": 내가 동물에게 준 피해가 동물 위에 숫자로 떠오르고, 맞은 자리에 명중 표시가 뜸 (잡은 한 방은 초록색)

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local SwingMotions = require(ReplicatedStorage:WaitForChild("SwingMotions"))

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local WOOD = Color3.fromRGB(150, 108, 70)
local SNOW = Color3.fromRGB(240, 246, 255)

local function makePart(size: Vector3, frame: CFrame, color: Color3, material: Enum.Material, seconds: number): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Size = size
	part.CFrame = frame
	part.Color = color
	part.Material = material
	part.Parent = workspace
	Debris:AddItem(part, seconds)
	return part
end

-- 한 점에서 입자가 한꺼번에 퍼짐
local function burst(position: Vector3, texture: string, color: Color3, count: number, size: number, speed: number, seconds: number, falls: boolean)
	local point = makePart(Vector3.one * 0.1, CFrame.new(position), color, Enum.Material.SmoothPlastic, seconds + 0.5)
	point.Transparency = 1
	local emitter = Instance.new("ParticleEmitter")
	emitter.Enabled = false
	emitter.Texture = texture
	emitter.Color = ColorSequence.new(color)
	emitter.Size = NumberSequence.new(size, if texture == SMOKE then size * 2.2 else 0)
	emitter.Transparency = NumberSequence.new(0.2, 1)
	emitter.Lifetime = NumberRange.new(seconds * 0.6, seconds)
	emitter.Speed = NumberRange.new(speed * 0.4, speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = if falls then Vector3.new(0, -30, 0) else Vector3.new(0, 1.5, 0)
	emitter.LightEmission = if texture == SPARK then 0.8 else 0
	emitter.Parent = point
	emitter:Emit(count)
end

-- 작은 조각이 튀었다가 떨어짐
local function scatterChips(position: Vector3, color: Color3, count: number)
	for _ = 1, count do
		local size = Vector3.new(math.random(1, 3), 1, math.random(2, 5)) / 10
		local chip = makePart(size, CFrame.new(position) * CFrame.Angles(math.random() * 6, math.random() * 6, 0), color, Enum.Material.Wood, 1.2)
		chip.Anchored = false
		chip.AssemblyLinearVelocity = Vector3.new(math.random(-14, 14), math.random(8, 22), math.random(-14, 14))
		chip.AssemblyAngularVelocity = Vector3.new(math.random(-20, 20), math.random(-20, 20), math.random(-20, 20))
	end
end

-- 잠깐 나타났다가 커지며 사라지는 빛나는 조각
local function flash(frame: CFrame, from: Vector3, to: Vector3, color: Color3, seconds: number, shape: Enum.PartType?)
	local part = makePart(from, frame, color, Enum.Material.Neon, seconds + 0.1)
	part.Shape = shape or Enum.PartType.Block
	part.Transparency = 0.1
	TweenService:Create(part, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = to, Transparency = 1 }):Play()
end

-- 베인 자국: 때린 사람 쪽에서 봤을 때 degrees 만큼 기울어진 빛줄기
local function showSlash(position: Vector3, from: Vector3, degrees: number, length: number, color: Color3)
	local look = (position - from) * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.1 then look.Unit else Vector3.zAxis
	local front = position - look * 0.8
	flash(CFrame.lookAt(front, front + look) * CFrame.Angles(0, 0, math.rad(degrees)), Vector3.new(length * 0.3, 0.22, 0.1), Vector3.new(length, 0.03, 0.1), color, 0.22)
end

-- 때린 사람의 화면이 살짝 흔들림
local function shake(strength: number)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	for step = 4, 1, -1 do
		local power = strength * step / 4
		humanoid.CameraOffset = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * 2 * power
		task.wait(0.03)
	end
	humanoid.CameraOffset = Vector3.zero
end
local SHAKES = { Hammer = 0.4, Axe = 0.28, Pickaxe = 0.36, Torch = 0.18, Knife = 0.12 }

-- 총알이 박힌 자리: 쏜 사람을 향해 퍼지는 고리, 번쩍임, 튀는 불티. power 가 클수록 큼
local function showBulletHit(position: Vector3, from: Vector3, power: number)
	local look = if (position - from).Magnitude > 0.1 then (position - from).Unit else Vector3.zAxis
	local ring = CFrame.lookAt(position, position + look) * CFrame.Angles(0, math.pi / 2, 0)
	flash(ring, Vector3.new(0.12, 0.6, 0.6), Vector3.new(0.04, 4.5, 4.5) * power, Color3.fromRGB(255, 214, 130), 0.22, Enum.PartType.Cylinder)
	flash(CFrame.new(position), Vector3.one * 0.8 * power, Vector3.one * 1.8 * power, Color3.fromRGB(255, 246, 214), 0.1, Enum.PartType.Ball)
	for _ = 1, 5 do -- 사방으로 뻗는 짧은 빛줄기
		local spray = ring * CFrame.Angles(math.random() * math.pi * 2, 0, 0) * CFrame.new(0, 0.9 * power, 0)
		flash(spray, Vector3.new(0.08, 0.3, 0.08), Vector3.new(0.02, 2.2 * power, 0.02), Color3.fromRGB(255, 230, 150), 0.16)
	end
	burst(position, SPARK, Color3.fromRGB(255, 190, 90), math.round(16 * power), 0.45, 20, 0.35, true)
	burst(position, SPARK, Color3.fromRGB(205, 60, 55), math.round(18 * power), 0.4, 13, 0.45, true)
	burst(position, SMOKE, SNOW, 6, 0.6 * power, 6, 0.5, false)
end
local BULLET_POWER = { Pistol = 0.75, Rifle = 1 }

-- 맞은 동물의 몸 표면. 가운데에 그리면 효과가 몸속에 가려짐
local function getSurface(center: Vector3, from: Vector3): Vector3
	local ignored: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignored, other.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	local hit = workspace:Raycast(from, center - from, params)
	return if hit and (hit.Position - center).Magnitude < 6 then hit.Position else center
end

-- 동물을 맞힘. from: 때리거나 쏜 자리
local function showHit(center: Vector3, toolId: string, from: Vector3)
	local position = getSurface(center, from)
	if BULLET_POWER[toolId] then
		showBulletHit(position, from, BULLET_POWER[toolId])
		return
	elseif toolId == "Bow" then
		-- 화살: 가늘게 꿰뚫는 빛과 흩날리는 깃
		local look = if (position - from).Magnitude > 0.1 then (position - from).Unit else Vector3.zAxis
		flash(CFrame.lookAt(position, position + look), Vector3.new(0.3, 0.3, 1), Vector3.new(0.02, 0.02, 6), Color3.fromRGB(220, 242, 255), 0.2)
		flash(CFrame.lookAt(position, position + look) * CFrame.Angles(0, math.pi / 2, 0), Vector3.new(0.1, 0.4, 0.4), Vector3.new(0.04, 2.8, 2.8), Color3.fromRGB(190, 228, 255), 0.2, Enum.PartType.Cylinder)
		burst(position, SPARK, Color3.fromRGB(240, 246, 255), 12, 0.35, 9, 0.5, true)
		burst(position, SPARK, Color3.fromRGB(205, 60, 55), 14, 0.35, 11, 0.4, true)
		return
	end
	if toolId == "Torch" then
		-- 불꽃이 확 번지고 불티와 연기가 남음
		burst(position, SPARK, Color3.fromRGB(255, 150, 60), 40, 0.6, 18, 0.7, true)
		burst(position, SMOKE, Color3.fromRGB(255, 120, 40), 8, 0.9, 7, 0.35, false)
		burst(position, SMOKE, Color3.fromRGB(70, 66, 64), 5, 0.8, 4, 1, false)
		flash(CFrame.new(position), Vector3.one * 0.6, Vector3.one * 3.4, Color3.fromRGB(255, 170, 70), 0.2, Enum.PartType.Ball)
	elseif toolId == "Hammer" then
		-- 묵직한 충격: 둥근 충격파가 퍼지고 눈먼지가 일어남
		local upright = CFrame.new(position) * CFrame.Angles(0, 0, math.pi / 2)
		flash(upright, Vector3.new(0.3, 1, 1), Vector3.new(0.05, 9, 9), Color3.fromRGB(255, 240, 200), 0.3, Enum.PartType.Cylinder)
		flash(CFrame.new(position), Vector3.one * 1.4, Vector3.one * 2.6, Color3.fromRGB(255, 226, 120), 0.12, Enum.PartType.Ball)
		burst(position, SPARK, Color3.fromRGB(255, 226, 120), 20, 0.7, 18, 0.4, false)
		burst(position, SMOKE, SNOW, 12, 1, 11, 0.6, false)
	elseif toolId == "Axe" then
		-- 크고 비스듬한 베기
		showSlash(position, from, 40, 6, Color3.fromRGB(235, 244, 255))
		burst(position, SPARK, Color3.fromRGB(205, 60, 55), 26, 0.5, 17, 0.5, true)
		burst(position, SMOKE, SNOW, 5, 0.6, 7, 0.4, false)
	elseif toolId == "Knife" then
		-- 가늘고 빠른 베기 두 줄
		showSlash(position, from, -18, 4.4, Color3.fromRGB(190, 232, 255))
		showSlash(position, from, 24, 3.4, Color3.fromRGB(255, 255, 255))
		burst(position, SPARK, Color3.fromRGB(205, 60, 55), 16, 0.35, 15, 0.4, true)
	else
		burst(position, SPARK, Color3.fromRGB(205, 60, 55), 18, 0.4, 13, 0.45, true)
	end
end

-- 탄피: 총 몸통에서 오른쪽 위로 튀어나와 바닥에 떨어짐. 소총은 노리쇠를 당기는 순간, 권총은 쏘자마자
local RELOAD_DELAY = 0.12 -- 쏜 뒤 장전 동작을 시작하기까지 (SwingMotion 과 같은 값)
local function ejectCasing(tool: Tool?, toolId: string)
	local item = Inventory.Items[toolId]
	if not tool or not item or not item.Reload then
		return
	end
	local isBolt = item.Reload == "BoltReload"
	if isBolt then
		task.wait(RELOAD_DELAY + SwingMotions[item.Reload].Strike)
	end
	local handle = tool:FindFirstChild("Handle") :: BasePart?
	if not handle or not tool:IsDescendantOf(workspace) then
		return -- 그사이 다른 장비로 바꿈
	end
	local frame = handle.CFrame
	local length = if isBolt then 0.42 else 0.24
	local casing = makePart(Vector3.new(length, 0.13, 0.13), frame * CFrame.new(0.35, 0.65, 0) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(222, 176, 82), Enum.Material.Metal, 4)
	casing.Shape = Enum.PartType.Cylinder
	casing.CanCollide = true -- 바닥에 떨어져 구름
	casing.Massless = true
	casing.Anchored = false
	casing.AssemblyLinearVelocity = frame.RightVector * math.random(9, 13) + Vector3.new(0, math.random(11, 15), 0) - frame.LookVector * math.random(1, 4)
	casing.AssemblyAngularVelocity = Vector3.new(math.random(-30, 30), math.random(-30, 30), math.random(-30, 30))
	burst(casing.Position, SMOKE, Color3.fromRGB(200, 204, 210), 3, 0.2, 2, 0.5, false)
end

local function showShot(payload: any)
	local tool = payload.Tool
	local muzzle = tool and tool:FindFirstChild("Muzzle", true)
	local from: Vector3 = if muzzle then muzzle.WorldPosition else payload.From
	local to: Vector3 = payload.To
	local length = (to - from).Magnitude
	task.spawn(ejectCasing, tool, payload.ToolId)
	if length < 0.5 then
		return
	end
	local flightSeconds: number = payload.Seconds
	if payload.IsArrow then
		local offset = CFrame.lookAt(from, to)
		local arrow = makePart(Vector3.new(0.12, 0.12, 2.4), offset, WOOD, Enum.Material.Wood, flightSeconds + (if payload.IsHit then 0.4 else 0.05)) -- 빗맞은 화살은 서버가 바닥에 놓아 줌
		TweenService:Create(arrow, TweenInfo.new(flightSeconds, Enum.EasingStyle.Linear), { CFrame = offset - from + to }):Play()
	else
		burst(from, SPARK, Color3.fromRGB(255, 205, 90), 10, 0.8, 9, 0.12, false)
		burst(from, SMOKE, Color3.fromRGB(190, 194, 200), 7, 0.5, 3, 0.9, false)
		local flash = makePart(Vector3.one * 0.6, CFrame.new(from), Color3.fromRGB(255, 220, 130), Enum.Material.Neon, 0.06)
		flash.Shape = Enum.PartType.Ball
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 200, 110)
		light.Range = 18
		light.Brightness = 5
		light.Parent = flash
		local tracer = makePart(Vector3.new(0.08, 0.08, length), CFrame.lookAt((from + to) / 2, to), Color3.fromRGB(255, 226, 150), Enum.Material.Neon, 0.2)
		tracer.Transparency = 0.3
		TweenService:Create(tracer, TweenInfo.new(0.15), { Transparency = 1 }):Play()
	end
	task.wait(flightSeconds)
	if payload.IsHit then
		showHit(to, payload.ToolId, payload.From)
	else
		burst(to, SMOKE, SNOW, 6, 0.5, 6, 0.5, false) -- 눈에 박힘
	end
end

-- 던진 돌: 손을 떠난 뒤 포물선을 그리며 날아감
local function showThrow(payload: any)
	task.wait(SwingMotions.Throw.Strike)
	local from: Vector3, to: Vector3, seconds: number = payload.From, payload.To, payload.Seconds
	local stone = makePart(Vector3.new(0.8, 0.6, 0.7), CFrame.new(from), Color3.fromRGB(128, 132, 140), Enum.Material.Slate, seconds + 0.1)
	local startedAt = os.clock()
	while stone.Parent do
		local t = math.min(1, (os.clock() - startedAt) / seconds)
		local arc = (to - from).Magnitude * 0.12 * 4 * t * (1 - t)
		stone.CFrame = CFrame.new(from:Lerp(to, t) + Vector3.new(0, arc, 0)) * CFrame.Angles(t * 14, t * 9, 0)
		if t >= 1 then
			break
		end
		task.wait()
	end
	stone:Destroy()
	burst(to, SMOKE, SNOW, 6, 0.5, 6, 0.5, false)
	if payload.IsHit then
		burst(to, SPARK, Color3.fromRGB(255, 240, 200), 12, 0.4, 12, 0.35, true)
	end
end

-- 다쳤을 때 붉은 화면
local hurtGui = Instance.new("ScreenGui")
hurtGui.Name = "HurtFlash"
hurtGui.ResetOnSpawn = false
hurtGui.IgnoreGuiInset = true
hurtGui.Parent = player:WaitForChild("PlayerGui")
local hurtFrame = Instance.new("Frame")
hurtFrame.Size = UDim2.fromScale(1, 1)
hurtFrame.BackgroundColor3 = Color3.fromRGB(190, 24, 24)
hurtFrame.BackgroundTransparency = 1
hurtFrame.BorderSizePixel = 0
hurtFrame.Parent = hurtGui

-- 피해 숫자: root 위에서 떠오르며 사라짐
local function showDamage(root: BasePart?, damage: number, color: Color3)
	if not root then
		return
	end
	local board = Instance.new("BillboardGui")
	board.Name = "DamageNumber"
	board.Adornee = root
	board.AlwaysOnTop = true
	board.Size = UDim2.fromOffset(120, 50)
	board.StudsOffsetWorldSpace = Vector3.new(math.random(-15, 15) / 10, 3, 0) -- 연달아 맞아도 겹치지 않게
	board.Parent = hurtGui
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextSize = if damage >= 20 then 40 else 30 -- 큰 피해는 크게
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.2
	label.Text = "-" .. damage
	label.Parent = board
	TweenService:Create(board, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffsetWorldSpace = board.StudsOffsetWorldSpace + Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(0.5, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, 0, false, 0.6), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(board, 1.3)
end

-- 명중 표시: 맞은 자리에 네 갈래 선이 벌어지며 사라짐
local function showHitMarker(position: Vector3, isKill: boolean)
	local camera = workspace.CurrentCamera
	local point = camera:WorldToViewportPoint(position)
	if point.Z <= 0 then
		return -- 화면 뒤쪽
	end
	local reach = if isKill then 24 else 16
	for index = 0, 3 do
		local degrees = 45 + index * 90
		local direction = Vector2.new(math.cos(math.rad(degrees)), math.sin(math.rad(degrees)))
		local function at(distance: number): UDim2
			return UDim2.fromOffset(point.X + direction.X * distance, point.Y + direction.Y * distance)
		end
		local line = Instance.new("Frame")
		line.Name = "HitMarker"
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Size = UDim2.fromOffset(if isKill then 18 else 13, 3)
		line.Rotation = degrees
		line.Position = at(reach * 0.6)
		line.BackgroundColor3 = if isKill then Color3.fromRGB(134, 239, 172) else Color3.new(1, 1, 1)
		line.BorderSizePixel = 0
		line.Parent = hurtGui
		TweenService:Create(line, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = at(reach) }):Play()
		TweenService:Create(line, TweenInfo.new(0.2, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, 0, false, 0.15), { BackgroundTransparency = 1 }):Play()
		Debris:AddItem(line, 0.45)
	end
end

GameEvent.OnClientEvent:Connect(function(eventType, payload)
	if eventType == "Hurt" then
		local character = player.Character
		showDamage(character and character:FindFirstChild("HumanoidRootPart"), payload.Damage, Color3.fromRGB(255, 84, 84))
		hurtFrame.BackgroundTransparency = 0.55
		TweenService:Create(hurtFrame, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
	elseif eventType == "Dealt" then
		-- 동물이 달아나거나 사라져도 숫자는 맞은 자리에 남게 보이지 않는 점에 붙임
		local point = makePart(Vector3.one * 0.1, CFrame.new(payload.Position), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, 1.5)
		point.Transparency = 1
		showHitMarker(payload.Position, payload.IsKill)
		showDamage(point, payload.Damage, if payload.IsKill then Color3.fromRGB(134, 239, 172) else Color3.fromRGB(255, 224, 90))
	elseif eventType == "Effect" then
		if payload.Kind == "Chop" then
			showSlash(payload.Position, payload.From, 30, 4, Color3.fromRGB(255, 240, 214))
			scatterChips(payload.Position, WOOD, 9)
			burst(payload.Position, SMOKE, Color3.fromRGB(196, 164, 128), 4, 0.5, 5, 0.5, false)
		elseif payload.Kind == "Mine" then -- 화강암이나 수정을 침. Color: 튀는 조각의 색 (없으면 화강암)
			scatterChips(payload.Position, payload.Color or Color3.fromRGB(150, 141, 140), if payload.IsLoose then 14 else 6)
			burst(payload.Position, SPARK, Color3.fromRGB(255, 226, 150), 10, 0.3, 14, 0.3, true)
			burst(payload.Position, SMOKE, Color3.fromRGB(176, 170, 168), if payload.IsLoose then 9 else 4, 0.7, 5, 0.6, false)
		elseif payload.Kind == "Fell" then
			for step = 1, 4 do -- 쓰러진 줄기를 따라 눈이 튐
				burst(payload.Position + payload.Direction * step * 4, SMOKE, SNOW, 8, 1.4, 9, 0.9, false)
			end
		elseif payload.Kind == "Build" then -- 짓는 중의 망치질
			scatterChips(payload.Position, if payload.IsStone then Color3.fromRGB(136, 138, 146) else WOOD, 4)
			burst(payload.Position, SMOKE, Color3.fromRGB(190, 184, 176), 3, 0.6, 4, 0.5, false)
		elseif payload.Kind == "Break" then -- 장비가 부서짐
			scatterChips(payload.Position, WOOD, 7)
			burst(payload.Position, SMOKE, Color3.fromRGB(150, 150, 156), 6, 0.6, 6, 0.6, false)
			burst(payload.Position, SPARK, Color3.fromRGB(255, 226, 170), 12, 0.3, 12, 0.4, true)
		elseif payload.Kind == "Hit" then
			showHit(payload.Position, payload.ToolId, payload.From)
		elseif payload.Kind == "Throw" then
			showThrow(payload)
		elseif payload.Kind == "Shot" then
			showShot(payload)
		end
		if payload.Player == player then -- 내가 휘둘러 맞혔을 때 (총과 활은 해당 없음)
			shake(SHAKES[payload.ToolId or "Axe"] or 0)
		end
	end
end)
