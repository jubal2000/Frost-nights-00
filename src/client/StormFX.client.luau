-- StarterPlayer -> StarterPlayerScripts -> StormFX (LocalScript)
-- 로컬 파일: src/client/StormFX.client.luau
--
-- 안개. 먼 곳을 하늘빛으로 흐려서, 스트리밍으로 멀리 있는 것이 나타나고 사라지는 모습을 숨김. 내 화면에만 적용됨
--   평소에는 Atmosphere(대기)를 Workspace 속성 Fog(날씨마다 다른 짙기)에 맞춤. 하늘과 자연스럽게 이어짐
--   극한 눈보라에는 속성 Sight(캐릭터에서 보이는 거리, 0 이면 없음)에 맞춰 아주 짙어짐. 직접 지은 막힌 방이나 컨테이너 안에서는 평소 안개로 돌아감
--     Atmosphere 로는 이만큼 짙게 할 수 없어서, 그동안만 빼고 Lighting 의 안개와 카메라 둘레의 벽으로 하늘까지 덮음
--   눈보라가 셀수록 카메라를 멀리 뺄 수 있는 거리도 줄어듦 (속성 MaxZoom, 평소에는 NormalZoom)
--   판을 시작할 때의 추락 장면(OpeningUI)에서는 날씨와 상관없이 플레이어 속성 OpeningStorm(0~1) 만큼 극한 눈보라를 보여 줌
--   눈보라 때의 바람 소리도 냄. 크기는 Workspace 속성 WindSound. 피난처와 실내에서는 벽 너머로 들리듯 작고 먹먹해짐

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local LowSpec = require(script.Parent:WaitForChild("LowSpec"))

local player = Players.LocalPlayer

local CHANGE_SECONDS = 5 -- 서서히 짙어지고 걷히는 시간
local CLEAR_DISTANCE = 700 -- 극한 눈보라가 짙어지기 시작할 때 보이는 거리
local OPENING_SIGHT, OPENING_ZOOM = 14, 11 -- 추락 장면에서 보이는 거리와 카메라 거리 (극한 눈보라와 같음)
local DAY_COLOR, NIGHT_COLOR = Color3.fromRGB(218, 226, 234), Color3.fromRGB(50, 58, 72)

local function makePart(size: Vector3): Part
	local part = Instance.new("Part")
	part.Name = "StormFX"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size
	return part
end

-- 극한 눈보라 때 하늘을 덮는 벽 여섯 장
local walls: { { Part: Part, Turn: CFrame } } = {}
for _, turn in {
	CFrame.new(), CFrame.Angles(0, math.pi / 2, 0), CFrame.Angles(0, math.pi, 0), CFrame.Angles(0, -math.pi / 2, 0),
	CFrame.Angles(math.pi / 2, 0, 0), CFrame.Angles(-math.pi / 2, 0, 0),
} do
	table.insert(walls, { Part = makePart(Vector3.new(1000, 1000, 1)), Turn = turn })
end

-- 바람을 타고 눈앞을 스치는 눈안개와 눈발
local source = makePart(Vector3.new(70, 30, 1))
source.Parent = workspace
local MIST_RATE, FLAKE_RATE = 35, 450 -- 1초에 나오는 수. 저사양 모드에서는 LowSpec 의 Snow 만큼 줄임 (짙은 안개는 그대로)
local function makeEmitter(texture: string, rate: number, size: number, transparency: number): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = texture
	emitter.EmissionDirection = Enum.NormalId.Front
	emitter.Rate = rate
	emitter.Size = NumberSequence.new(size)
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, transparency),
		NumberSequenceKeypoint.new(0.75, transparency),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Speed = NumberRange.new(48, 66)
	emitter.Lifetime = NumberRange.new(0.9, 1.3)
	emitter.SpreadAngle = Vector2.new(9, 9)
	emitter.LightInfluence = 1
	emitter.Enabled = false
	emitter.Parent = source
	return emitter
end
local mist = makeEmitter("rbxasset://textures/particles/smoke_main.dds", MIST_RATE, 11, 0.8)
mist.Rotation = NumberRange.new(0, 360)
local flakes = makeEmitter("rbxasset://textures/particles/sparkles_main.dds", FLAKE_RATE, 0.35, 0.1)

-- 바람 소리: 로블록스에 기본으로 들어 있는 바람 소리를 낮게(우르릉)와 높게(휘이잉) 겹쳐 씀
local WIND_VOLUME = 0.9 -- 바람 소리 크기
local windGroup = Instance.new("SoundGroup")
windGroup.Name = "StormWind"
windGroup.Volume = 0
windGroup.Parent = SoundService
local muffle = Instance.new("EqualizerSoundEffect")
muffle.LowGain, muffle.MidGain, muffle.HighGain = 0, 0, 0
muffle.Parent = windGroup
local function makeWind(speed: number): Sound
	local sound = Instance.new("Sound")
	sound.Name = "Wind"
	sound.SoundId = "rbxasset://sounds/action_falling.ogg"
	sound.Looped = true
	sound.PlaybackSpeed = speed
	sound.SoundGroup = windGroup
	sound.Parent = windGroup
	return sound
end
local rumble, howl = makeWind(0.5), makeWind(0.85)
local loudness, muffled = 0, 0 -- 지금 소리 크기(0~1)와 먹먹한 정도(0~1)

local function updateWind(dt: number)
	local opening = player:GetAttribute("OpeningStorm") or 0
	local goal = math.max(workspace:GetAttribute("WindSound") or 0, opening)
	if opening >= 1 then
		loudness = 1 -- 추락 장면은 처음부터 거센 소리로
	end
	local step = dt / CHANGE_SECONDS
	loudness += math.clamp(goal - loudness, -step, step) -- 날씨에 맞는 크기로 서서히
	if loudness <= 0 then
		if rumble.IsPlaying then
			rumble:Stop()
			howl:Stop()
		end
		return
	end
	if not rumble.IsPlaying then
		rumble:Play()
		howl:Play()
	end
	local target = if player:GetAttribute("Indoors") then 1 elseif player:GetAttribute("Sheltered") then 0.6 else 0
	muffled += (target - muffled) * (1 - math.exp(-dt * 4))
	windGroup.Volume = WIND_VOLUME * loudness * (1 - 0.65 * muffled)
	muffle.MidGain, muffle.HighGain = -14 * muffled, -36 * muffled
	-- 돌풍: 느린 물결 두 개를 겹쳐 소리가 불규칙하게 커졌다 작아짐
	local now = os.clock()
	local gust = 0.5 + 0.3 * math.sin(now * 0.9) + 0.2 * math.sin(now * 2.3 + 1)
	rumble.Volume = 0.6 + 0.3 * gust
	howl.Volume = 0.15 + 0.7 * gust
	howl.PlaybackSpeed = 0.6 + 0.15 * loudness + 0.3 * gust -- 거센 눈보라일수록 날카로운 소리
end

-- 눈보라가 셀수록 카메라를 멀리 뺄 수 없게 함. 멀리 빼 두었으면 서서히 당겨 옴
local function updateZoom(dt: number, camera: Camera)
	local defaultZoom = workspace:GetAttribute("NormalZoom") or 64 -- 평소의 최대 거리
	local limit = workspace:GetAttribute("MaxZoom") or 0
	local opening = player:GetAttribute("OpeningStorm") or 0
	if opening > 0 then
		limit = defaultZoom + (OPENING_ZOOM - defaultZoom) * opening
	end
	if limit <= 0 or limit >= defaultZoom or player:GetAttribute("Indoors") == true then
		if player.CameraMaxZoomDistance ~= defaultZoom then
			player.CameraMaxZoomDistance = defaultZoom
		end
		return
	end
	local zoom = math.min(player.CameraMaxZoomDistance, (camera.Focus.Position - camera.CFrame.Position).Magnitude)
	if zoom > limit then
		limit += (zoom - limit) * math.exp(-dt * 1.5)
	end
	if math.abs(player.CameraMaxZoomDistance - limit) > 0.01 then
		player.CameraMaxZoomDistance = limit
	end
end

-- 평소의 안개
local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
atmosphere.Color = Color3.fromRGB(200, 215, 230)
atmosphere.Offset = 0 -- 먼 산이 윤곽만 또렷하게 남지 않고 하늘빛에 섞이게
atmosphere.Glare = 0
atmosphere.Parent = Lighting
local fog = workspace:GetAttribute("Fog") or 0.42 -- 지금 짙기

local strength = 0 -- 극한 눈보라의 짙은 안개: 0(없음) ~ 1(가장 짙음)
local sight = 30

local function stopStorm()
	strength = 0
	atmosphere.Parent = Lighting
	Lighting.FogEnd = 100000
	for _, wall in walls do
		wall.Part.Parent = nil
	end
	mist.Enabled, flakes.Enabled = false, false
	mist:Clear()
	flakes:Clear()
end

RunService.RenderStepped:Connect(function(dt)
	updateWind(dt)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	updateZoom(dt, camera)

	fog += ((workspace:GetAttribute("Fog") or 0.42) - fog) * (1 - math.exp(-dt * 0.6)) -- 날씨가 바뀌면 서서히
	atmosphere.Density = fog
	atmosphere.Haze = 1 + 8 * math.clamp((fog - 0.42) / 0.43, 0, 1) -- 날씨가 나쁠수록 하늘도 뿌옇게

	local opening = player:GetAttribute("OpeningStorm") or 0
	local limit = if opening > 0 then OPENING_SIGHT else workspace:GetAttribute("Sight") or 0
	if (player:GetAttribute("Indoors") == true and opening <= 0) or (limit <= 0 and strength <= 0) then
		if strength > 0 then
			stopStorm()
		end
		return
	end
	if limit > 0 then
		sight = limit
	end
	strength = if opening > 0 then opening else math.clamp(strength + (if limit > 0 then dt else -dt) / CHANGE_SECONDS, 0, 1)
	if strength <= 0 then
		stopStorm()
		return
	end
	atmosphere.Parent = nil -- 있으면 Lighting 의 안개가 나타나지 않음

	-- 카메라를 멀리 빼도 캐릭터 둘레는 보이고, 캐릭터에서 sight 만큼만 보이게 함
	local eye = camera.CFrame.Position
	local zoom = (camera.Focus.Position - eye).Magnitude
	local far = zoom + sight * (CLEAR_DISTANCE / sight) ^ (1 - strength)
	local hoursFromNoon = math.abs(Lighting.ClockTime - 12)
	Lighting.FogColor = NIGHT_COLOR:Lerp(DAY_COLOR, math.clamp((7 - hoursFromNoon) / 1.5, 0, 1))
	Lighting.FogStart = math.max(0, zoom - 6)
	Lighting.FogEnd = far
	for _, wall in walls do
		wall.Part.Color = Lighting.FogColor
		wall.Part.Transparency = 1 - math.clamp(strength * 1.6, 0, 1)
		wall.Part.CFrame = CFrame.new(eye) * wall.Turn * CFrame.new(0, 0, -math.min(far + 20, 490))
		wall.Part.Parent = workspace
	end

	local isBlowing = strength > 0.35 and (opening > 0 or player:GetAttribute("Sheltered") ~= true) -- 동굴이나 집 안에는 눈발이 들이치지 않음
	mist.Enabled, flakes.Enabled = isBlowing, isBlowing
	local amount = LowSpec.Get("Snow")
	mist.Rate = MIST_RATE * amount
	flakes.Rate = FLAKE_RATE * amount * (1 + opening) -- 추락 장면에서는 두 배까지
	if isBlowing then
		local wind: Vector3 = workspace:GetAttribute("Wind") or Vector3.zero
		local direction = if wind.Magnitude > 0.1 then wind.Unit else Vector3.xAxis
		local middle = camera.Focus.Position - direction * 32 -- 바람이 불어오는 쪽에서 날아옴
		source.CFrame = CFrame.lookAt(middle, middle + direction)
		mist.Color = ColorSequence.new(Lighting.FogColor)
	end
end)
