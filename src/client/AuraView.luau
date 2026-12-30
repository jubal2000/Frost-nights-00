-- StarterPlayer -> StarterPlayerScripts -> AuraView (ModuleScript)
-- 로컬 파일: src/client/AuraView.luau
--
-- 꾸미기의 오로라(StyleCatalog.Auras)를 그림. Attach: 캐릭터의 둘레 (ClothingView 가 사용), Draw: 창에 나오는 그림 (입자는 ViewportFrame 에 안 나와서 따로 그림)
--   빛나 보이기만 하고 주위를 밝히지는 않음: 어두운 동굴에서 산 사람만 유리해지면 안 되므로 PointLight 를 쓰지 않음

local LowSpec = require(script.Parent:WaitForChild("LowSpec"))
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StyleCatalog = require(ReplicatedStorage:WaitForChild("StyleCatalog"))

local AuraView = {}

local GLOW, SPARK = "rbxasset://textures/particles/smoke_main.dds", "rbxasset://textures/particles/sparkles_main.dds"
local FEET = -2.7 -- HumanoidRootPart 의 가운데에서 발밑까지

local function fade(edge: number, middle: number): NumberSequence -- 나타났다 사라지는 투명도
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(edge, middle), NumberSequenceKeypoint.new(1 - edge, middle), NumberSequenceKeypoint.new(1, 1) })
end

-- 몸 둘레의 보이지 않는 원통에서 나오는 입자
local function addRing(root: BasePart, folder: Instance, width: number, height: number, y: number, isSurface: boolean): ParticleEmitter
	local ring = Instance.new("Part")
	ring.Name = "Aura"
	ring.Size = Vector3.new(width, height, width)
	ring.Transparency = 1
	ring.Massless, ring.Anchored = true, false
	ring.CanCollide, ring.CanQuery, ring.CanTouch, ring.CastShadow = false, false, false, false
	ring.CFrame = root.CFrame * CFrame.new(0, y, 0)
	local weld = Instance.new("Weld")
	weld.Part0, weld.Part1, weld.C0 = root, ring, CFrame.new(0, y, 0)
	weld.Parent = ring
	local emitter = Instance.new("ParticleEmitter")
	emitter.Shape = Enum.ParticleEmitterShape.Cylinder
	emitter.ShapeStyle = if isSurface then Enum.ParticleEmitterShapeStyle.Surface else Enum.ParticleEmitterShapeStyle.Volume
	emitter.Speed = NumberRange.new(0)
	emitter.LightEmission, emitter.LightInfluence = 0.25, 0 -- 빛을 더하기만 하면(1) 하얀 눈밭에서 보이지 않으므로 색을 조금만 더함. 밤에는 LightInfluence 0 이라 빛나 보임
	emitter.LockedToPart = true -- 뛰어도 몸을 따라옴
	emitter.Parent = ring
	ring.Parent = folder
	return emitter
end

function AuraView.Attach(character: Model, folder: Instance, auraId: string)
	local aura = StyleCatalog.Auras[auraId]
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (aura and root and root:IsA("BasePart")) then
		return
	end
	local share = if LowSpec.IsOn() then 0.4 else 1 -- 저사양 모드에서는 입자를 줄임
	local colors = ColorSequence.new({ ColorSequenceKeypoint.new(0, aura.Colors[1]), ColorSequenceKeypoint.new(0.45, aura.Colors[2]), ColorSequenceKeypoint.new(1, aura.Colors[3]) })
	local glow = addRing(root, folder, 3.4, 0.4, FEET + 0.5, true) -- 아래에서 피어오르는 부드러운 빛
	glow.Texture = GLOW
	glow.Color = colors
	glow.ZOffset = -1 -- 얼굴을 가리지 않게 캐릭터의 뒤쪽으로
	if aura.Kind == "Curtain" then -- 세로로 길게 늘인 빛이 둘레에 늘어서 장막처럼 보임
		glow.Squash = NumberSequence.new(2)
		glow.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 1.3) })
		glow.Transparency = fade(0.35, 0.5)
		glow.Lifetime = NumberRange.new(2.2, 3.4)
		glow.Acceleration = Vector3.new(0, 0.9, 0)
		glow.Rate = 26 * share
	else
		glow.Size = NumberSequence.new(1.4, 2.2)
		glow.Transparency = fade(0.4, 0.78)
		glow.Lifetime = NumberRange.new(1.6, 2.4)
		glow.Acceleration = Vector3.new(0, 0.8, 0)
		glow.Rotation = NumberRange.new(0, 360)
		glow.Rate = 9 * share
	end
	local spark = addRing(root, folder, 4, 4.4, FEET + 2.5, false) -- 둘레에 떠다니는 알갱이
	spark.Texture = SPARK
	spark.Color = colors
	spark.Rotation = NumberRange.new(0, 360)
	spark.Transparency = fade(0.3, 0.1)
	spark.Lifetime = NumberRange.new(1.4, 2.6)
	if aura.Kind == "Curtain" then
		spark.Size, spark.Rate, spark.Acceleration = NumberSequence.new(0.16), 9 * share, Vector3.new(0, 0.5, 0)
	elseif aura.Kind == "Snow" then
		spark.Size, spark.Rate, spark.Acceleration = NumberSequence.new(0.2, 0.12), 22 * share, Vector3.new(0, -0.5, 0)
		spark.RotSpeed = NumberRange.new(-90, 90)
	elseif aura.Kind == "Star" then
		spark.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.34), NumberSequenceKeypoint.new(1, 0) }) -- 커졌다 작아지며 반짝임
		spark.Rate, spark.Acceleration = 16 * share, Vector3.new(0, 0.3, 0)
	else
		spark.Size, spark.Rate, spark.Acceleration = NumberSequence.new(0.24, 0.05), 24 * share, Vector3.new(0, 1.8, 0)
	end
end

-- 창에 나오는 그림: 부드러운 빛의 띠와 알갱이. 어떤 GuiObject 에나 그릴 수 있음
local STRIPS = { { 0.16, 0.62, -7 }, { 0.36, 0.86, 4 }, { 0.58, 0.72, -3 }, { 0.80, 0.90, 7 } } -- { 가로 자리, 높이, 기울기 }
local DOTS = { { 0.22, 0.30, 1 }, { 0.70, 0.22, 0.8 }, { 0.50, 0.52, 1.2 }, { 0.82, 0.60, 1 }, { 0.30, 0.74, 0.8 }, { 0.62, 0.82, 0.7 } }
-- isShadow: 빈칸에 보여 줄 검은 그림자
function AuraView.Draw(frame: GuiObject, auraId: string, isShadow: boolean?)
	local aura = StyleCatalog.Auras[auraId]
	if not aura then
		return
	end
	local isCurtain = aura.Kind == "Curtain"
	for _, info in STRIPS do
		-- 한 방향의 색 변화만 되므로, 세로로 사라지는 띠를 조금씩 좁히며 겹쳐 가장자리를 부드럽게 함
		for layer = 1, 3 do
			local strip = Instance.new("Frame")
			strip.AnchorPoint = Vector2.new(0.5, 1)
			strip.Position = UDim2.fromScale(info[1], 0.98)
			strip.Size = UDim2.fromScale(0.30 - layer * 0.08, if isCurtain then info[2] else info[2] * 0.6)
			strip.Rotation = info[3]
			strip.BorderSizePixel = 0
			strip.BackgroundColor3 = if isShadow then Color3.new(0, 0, 0) else Color3.new(1, 1, 1) -- 띠의 색 변화는 이 색에 곱해짐
			strip.ZIndex = frame.ZIndex
			local round = Instance.new("UICorner")
			round.CornerRadius = UDim.new(0.5, 0)
			round.Parent = strip
			local gradient = Instance.new("UIGradient")
			gradient.Rotation = -90 -- 아래에서 위로
			gradient.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, aura.Colors[1]), ColorSequenceKeypoint.new(0.45, aura.Colors[2]), ColorSequenceKeypoint.new(1, aura.Colors[3]) })
			gradient.Transparency = fade(0.4, if isCurtain then 0.72 else 0.88)
			gradient.Parent = strip
			strip.Parent = frame
		end
	end
	for index, info in DOTS do
		if isCurtain and index > 3 then
			break
		end
		local dot = Instance.new("Frame") -- 마름모. 불티와 눈가루는 동그라미 (특수 글자는 글꼴에 없어서 네모로 나옴)
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Position = UDim2.fromScale(info[1], info[2])
		dot.Size = UDim2.fromScale(0.07 * info[3], 0.07 * info[3])
		dot.SizeConstraint = Enum.SizeConstraint.RelativeXX
		dot.Rotation = 45
		dot.BorderSizePixel = 0
		dot.BackgroundColor3 = if isShadow then Color3.new(0, 0, 0) else aura.Colors[if index % 2 == 0 then 2 else 3]
		dot.BackgroundTransparency = if isCurtain then 0.4 else 0.1
		if aura.Kind == "Snow" or aura.Kind == "Ember" then
			local round = Instance.new("UICorner")
			round.CornerRadius = UDim.new(0.5, 0)
			round.Parent = dot
		end
		dot.ZIndex = frame.ZIndex
		dot.Parent = frame
	end
end

return AuraView
