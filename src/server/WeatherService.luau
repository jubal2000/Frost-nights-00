-- ServerScriptService -> WeatherService (ModuleScript)
-- 로컬 파일: src/server/WeatherService.luau
--
-- 날씨와 바람. 날씨는 게임 속 한 시간마다 바뀔지 정하고, 바뀔 때는 GameConfig.Weather.Order 의 바로 옆 단계로만 바뀜. 그때마다 바람의 방향도 바뀜
--   밤을 많이 버틸수록 험해질 확률이 커져서, 나중에는 극한 눈보라만 이어짐 (GameConfig.Weather.Worsen)
-- 작은 모닥불은 바람이 불어오는 쪽이 가려져 있지 않고 바람이 세면 점점 약해지다가 꺼짐
--   가려 주는 것: 비행기 동체, 산과 언덕, 나무, 지은 집의 벽, 그리고 바람을 막고 서 있는 사람
-- Workspace 속성으로 공개: Weather(Id), WeatherName, WeatherIcon, Wind(불어 가는 방향 x 세기), WindLevel(1~3), SnowAmount(0~1), Blizzard, Sight(보이는 거리, 0 이면 제한 없음), WindSound(바람 소리 크기 0~1), MaxZoom(카메라 최대 거리, 0 이면 제한 없음)

local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ServerScriptService:WaitForChild("GameConfig"))
local Config = GameConfig.Weather

local WeatherService = {}

local RAY_ANGLES = { -12, 0, 12 } -- 바람 쪽으로 쏘는 광선의 방향 (도). 둘 이상 막히면 가려진 것

local current = Config.Kinds[Config.First]
local checkAt = 0 -- 날씨가 바뀔지 다음에 정할 시각
local angle, speed = 0, 0 -- 바람이 불어 가는 방향(라디안)과 평균 세기

-- 지금 날씨의 설정 (GameConfig.Weather.Kinds 의 한 줄)
function WeatherService.Get(): any
	return current
end

-- 바람이 센 날씨인지 (강풍, 눈보라 종류)
function WeatherService.IsStrong(kind: any): boolean
	return kind.Wind[1] > Config.FireSafeWind
end

-- 바람. 조금씩 방향이 흔들리고 세기가 변함
local function getWind(): Vector3
	local now = os.clock()
	local turn = angle + math.sin(now / 7) * math.rad(12)
	return Vector3.new(math.cos(turn), 0, math.sin(turn)) * speed * (1 + 0.12 * math.sin(now / 3))
end

local function publish()
	workspace:SetAttribute("Weather", current.Id)
	workspace:SetAttribute("WeatherName", current.Name)
	workspace:SetAttribute("WeatherIcon", current.Icon)
	workspace:SetAttribute("SnowAmount", current.Snow)
	workspace:SetAttribute("Blizzard", current.IsStorm == true)
	workspace:SetAttribute("Fog", current.Fog)
	workspace:SetAttribute("Sight", current.Sight or 0)
	workspace:SetAttribute("WindSound", current.WindSound or 0)
	workspace:SetAttribute("MaxZoom", current.MaxZoom or 0)
	workspace:SetAttribute("NormalZoom", Config.NormalZoom)
	workspace:SetAttribute("Wind", getWind())
	workspace:SetAttribute("WindLevel", if speed <= Config.LightWind then 1 elseif speed <= Config.FireSafeWind then 2 else 3)
end

local function setWeather(id: string)
	current = Config.Kinds[id]
	angle = math.random() * math.pi * 2
	speed = current.Wind[1] + math.random() * (current.Wind[2] - current.Wind[1])
	publish()
end

-- 새 판: 첫 날씨로
function WeatherService.Reset()
	setWeather(Config.First)
	checkAt = os.clock() + Config.CheckSeconds
end

-- 버틴 밤 수에 따라 날씨가 험해질 확률 (Config.Worsen 의 값 사이를 고르게 이음)
local function getWorsen(nights: number): number
	local last = Config.Worsen[1]
	for _, point in Config.Worsen do
		if nights < point[1] then
			return last[2] + (point[2] - last[2]) * (nights - last[1]) / (point[1] - last[1])
		end
		last = point
	end
	return last[2]
end

-- CheckSeconds 마다 ChangeChance 의 확률로 바로 옆 단계의 날씨로 바꿈. 돌려주는 값: 새 날씨 (바뀌지 않았으면 nil)
--   버틴 밤이 CalmNights 가 될 때까지는 첫 날씨 그대로
function WeatherService.Step(nights: number): any
	if os.clock() < checkAt then
		workspace:SetAttribute("Wind", getWind())
		return nil
	end
	checkAt = os.clock() + Config.CheckSeconds
	if nights < Config.CalmNights or math.random() >= Config.ChangeChance then
		return nil
	end
	local level = table.find(Config.Order, current.Id) or 1
	local isWorse = level == 1 or math.random() < getWorsen(nights) -- 가장 맑을 때는 흐려질 수밖에 없음
	local worse = Config.Kinds[Config.Order[level + 1]]
	if isWorse and worse and nights < (worse.MinNights or 0) then -- 험한 날씨는 MinNights 만큼 버틴 뒤부터
		isWorse = false
	end
	local picked = Config.Order[level + (if isWorse then 1 else -1)]
	if not picked then -- 가장 센 눈보라가 이어짐. 바람의 방향만 바뀜
		setWeather(current.Id)
		return nil
	end
	setWeather(picked)
	return current
end

-- 테스트용: 정해진 순서의 다음 날씨로 바로 바꿈. 돌려주는 값: 새 날씨
function WeatherService.Next(): any
	local index = table.find(Config.Order, current.Id) or 0
	setWeather(Config.Order[index % #Config.Order + 1])
	return current
end

-- 아무도 없어 시간이 멈춘 동안 날씨도 멈춤
function WeatherService.Pause(seconds: number)
	checkAt += seconds
end

-- 불 위치(바닥)에서 바람이 불어오는 쪽이 막혀 있는지. ignore: 불 자신
function WeatherService.IsSheltered(position: Vector3, ignore: { Instance }): boolean
	local wind = getWind()
	if wind.Magnitude < 0.1 then
		return true
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignored = table.clone(ignore)
	local world = workspace:FindFirstChild("FrostWorld")
	local seaWall = world and world:FindFirstChild("SeaWall")
	if seaWall then
		table.insert(ignored, seaWall) -- 바닷가의 보이지 않는 벽은 바람을 막지 못함
	end
	params.FilterDescendantsInstances = ignored
	local origin = position + Vector3.new(0, 2.6, 0)
	local blocked = 0
	for _, degrees in RAY_ANGLES do
		local direction = CFrame.Angles(0, math.rad(degrees), 0):VectorToWorldSpace(-wind.Unit)
		if workspace:Raycast(origin, direction * Config.ShelterDistance, params) then
			blocked += 1
		end
	end
	return blocked >= 2
end

-- 불이 바람에 약해진 정도(risk, 0~1)의 다음 값. 1이 되면 꺼짐. 바람이 약하거나 가려져 있으면 다시 살아남
function WeatherService.UpdateRisk(risk: number, position: Vector3, ignore: { Instance }, dt: number): number
	local excess = getWind().Magnitude - Config.FireSafeWind
	if excess > 0 and not WeatherService.IsSheltered(position, ignore) then
		return math.min(1, risk + excess * Config.FireLossPerWind * dt)
	end
	return math.max(0, risk - dt * 0.1)
end

return WeatherService
