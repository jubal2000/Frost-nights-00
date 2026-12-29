-- StarterPlayer -> StarterPlayerScripts -> SnowFX (LocalScript)
-- 로컬 파일: src/client/SnowFX.client.luau
--
-- 카메라 주위에 내리는 눈. 양은 Workspace 속성 SnowAmount, 날리는 방향은 Wind 를 따름. 직접 지은 막힌 방(속성 Indoors)과 동굴(InCave) 안에서는 끔
-- 추락 장면(OpeningUI)에서는 플레이어 속성 OpeningStorm(0~1) 만큼 거세게 몰아침

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local LowSpec = require(script.Parent:WaitForChild("LowSpec"))

local player = Players.LocalPlayer

local cloud = Instance.new("Part")
cloud.Name = "SnowCloud"
cloud.Anchored = true
cloud.CanCollide = false
cloud.CanQuery = false
cloud.CanTouch = false
cloud.Transparency = 1
cloud.Size = Vector3.new(90, 1, 90)
cloud.Parent = workspace

local snow = Instance.new("ParticleEmitter")
snow.Texture = "rbxasset://textures/particles/sparkles_main.dds"
snow.EmissionDirection = Enum.NormalId.Bottom
snow.Size = NumberSequence.new(0.25)
snow.LightInfluence = 1
snow.SpreadAngle = Vector2.new(12, 12)
snow.Parent = cloud

local OPENING_WIND = 28 -- 추락 장면의 바람 (m/s)
local drift = Vector3.zero -- 눈이 떨어지는 동안 바람에 밀리는 거리

local function refresh()
	local amount = workspace:GetAttribute("SnowAmount") or 0
	local wind: Vector3 = workspace:GetAttribute("Wind") or Vector3.zero
	local opening = player:GetAttribute("OpeningStorm") or 0
	if opening > 0 then
		amount = math.max(amount, opening)
		wind = (if wind.Magnitude > 0.1 then wind.Unit else Vector3.xAxis) * math.max(wind.Magnitude, OPENING_WIND * opening)
	end
	local isCovered = player:GetAttribute("Indoors") == true or player:GetAttribute("InCave") == true -- 하늘이 가려진 곳
	snow.Enabled = amount > 0 and not isCovered
	if isCovered then
		snow:Clear() -- 이미 떨어지고 있던 눈송이도 지움
	end
	local isFast = wind.Magnitude > 8 -- 센 바람에는 빠르게 떨어지며 옆으로 날림
	snow.Rate = 600 * amount * LowSpec.Get("Snow") -- 저사양 모드에서는 적게
	snow.Speed = if isFast then NumberRange.new(26, 34) else NumberRange.new(8, 12)
	snow.Lifetime = if isFast then NumberRange.new(1.5, 2) else NumberRange.new(4, 5)
	snow.Acceleration = wind * (if isFast then 2.2 else 0.3)
	local fallSeconds = if isFast then 0.9 else 2.8 -- 카메라 높이까지 떨어지는 시간
	drift = snow.Acceleration * fallSeconds * fallSeconds / 2
end
workspace:GetAttributeChangedSignal("SnowAmount"):Connect(refresh)
workspace:GetAttributeChangedSignal("Wind"):Connect(refresh)
player:GetAttributeChangedSignal("Indoors"):Connect(refresh)
player:GetAttributeChangedSignal("InCave"):Connect(refresh)
player:GetAttributeChangedSignal("OpeningStorm"):Connect(refresh)
LowSpec.OnChange(refresh)
refresh()

RunService.RenderStepped:Connect(function()
	local camera = workspace.CurrentCamera
	if camera then
		cloud.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, 28, 0) - drift)
	end
end)
