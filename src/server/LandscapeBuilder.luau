--!native
-- ServerScriptService -> LandscapeBuilder (ModuleScript)
-- 로컬 파일: src/server/LandscapeBuilder.luau
--
-- 산·언덕·얼어붙은 강과 호수·분지·동굴을 Terrain(지형)으로 만듭니다.
--   1) 땅의 높이를 계산하는 함수(getSurface)를 정하고
--   2) 그 높이대로 지형을 조각(chunk)별로 채운 다음
--   3) 산속을 공 모양으로 파내 동굴을 만듦
-- 맵은 바다로 둘러싸인 섬. 바닷가에는 보이지 않는 벽(SeaWall)이 있어 바다로 나갈 수 없음
-- 비행기는 (0, 0), 섬의 가운데는 GameConfig.World.Center. 땅은 바닷가가 y = 0 이고 해안부터 완만하게 올라가다 가운데에 분지가 있음(getBase). WorldBuilder 의 SnowField 는 그 아래 깔린 안전 바닥

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local Config = GameConfig.Landscape

local LandscapeBuilder = {}

local VOXEL = 4             -- 지형 한 칸 크기 (Roblox 고정값)
local CHUNK = 32            -- 한 번에 채우는 칸 수 (가로·세로)
local BOTTOM = -12          -- 지형을 채우기 시작하는 높이
local NEAR = 320            -- 비행기에서 이 거리 안의 지형은 게임 시작 전에 바로 만듦
local ICE_LEVEL = -4        -- 강과 호수의 얼음이 둘레의 땅보다 낮은 정도
local SEA_LEVEL = -4        -- 바닷물 높이 (지형 칸의 경계에 맞아야 함)
local WORK_SECONDS = 0.008  -- 한 프레임에 지형 작업에 쓰는 시간 (게임이 멈추지 않게)
local SEED = 7.3            -- 바꾸면 언덕과 능선 모양이 달라짐

local AIR, SNOW, ROCK, ICE = Enum.Material.Air, Enum.Material.Snow, Enum.Material.Rock, Enum.Material.Ice
local WATER = Enum.Material.Water

-- 실제 지형 표면은 채운 높이와 조금 어긋남. 그 차이(surfaceLift)만큼 낮춰 채워서 표면을 계산한 높이에 맞춤
local surfaceLift = 0

local CENTER = GameConfig.World.Center -- 섬의 가운데 (비행기는 (0, 0))

-- from → to 사이에서 0 → 1 로 부드럽게 변하는 값
local function smooth(from: number, to: number, value: number): number
	local t = math.clamp((value - from) / (to - from), 0, 1)
	return t * t * (3 - 2 * t)
end

-- 섬의 바탕 높이: 해안부터 완만하게 올라가 가운데가 높고, 그 안쪽은 움푹한 분지
local function getBase(x: number, z: number): number
	local slope = Config.Slope
	local dx, dz = math.abs(x - CENTER.X), math.abs(z - CENTER.Z)
	local circle = math.sqrt(dx * dx + dz * dz)
	local rounded = (dx ^ 3 + dz ^ 3) ^ (1 / 3) -- 해안선과 같은, 원과 네모의 중간 모양
	local distance = circle + (rounded - circle) * smooth(700, 1700, circle) -- 가운데는 둥글고 바깥으로 갈수록 해안선을 닮음
	distance += math.noise(x / 420, z / 420, SEED + 140) * 160 * math.max(0, 1 - distance / slope.OuterRadius) -- 테두리를 자연스럽게 들쭉날쭉하게
	local climb = math.clamp((slope.OuterRadius - distance) / (slope.OuterRadius - slope.RimRadius), 0, 1)
	local height = slope.Height * climb ^ 1.2 - slope.BasinDepth * (1 - smooth(slope.BasinRadius, slope.RimRadius, distance))
	return height * smooth(Config.PlaneFlat[1], Config.PlaneFlat[2], math.sqrt(x * x + z * z)) -- 비행기 자리는 평평하게
end
local lakeLevel = getBase(Config.Lake.X, Config.Lake.Z) -- 호수가 있는 분지 바닥의 높이

-- 동굴: 산기슭의 해안 쪽(내리막 쪽)에서 산속 넓은 방까지. 바닥은 입구의 땅 높이로 평평함
type Cave = { Start: Vector3, Chamber: Vector3, Side: Vector3 }
local caves: { Cave } = {}
for _, mountain in Config.Mountains do
	local out = Vector3.new(mountain.X - CENTER.X, 0, mountain.Z - CENTER.Z).Unit -- 섬 가운데에서 바깥쪽
	local function at(ratio: number): (number, number)
		return mountain.X + out.X * mountain.Radius * ratio, mountain.Z + out.Z * mountain.Radius * ratio
	end
	local startX, startZ = at(1.02)
	local chamberX, chamberZ = at(0.35)
	local floor = getBase(startX, startZ)
	table.insert(caves, {
		Start = Vector3.new(startX, floor, startZ),
		Chamber = Vector3.new(chamberX, floor, chamberZ),
		Side = Vector3.new(-out.Z, 0, out.X), -- 동굴 길의 옆 방향
	})
end

-- 마을마다 땅 높이(Y)와 집들이 서는 원의 반지름(Ring). 집이 많을수록 넓고, 한 채면 0
export type Village = { X: number, Y: number, Z: number, Houses: number, Ring: number }
local villages: { Village } = {}
for _, village in GameConfig.Villages do
	local count = village.Houses
	table.insert(villages, {
		X = village.X,
		Y = getBase(village.X, village.Z),
		Z = village.Z,
		Houses = village.Houses,
		Ring = if count > 1 then 26 / math.sin(math.pi / count) else 0,
	})
end
LandscapeBuilder.Villages = villages

-- 전파 송신탑과 관제건물의 자리. 앞쪽(-Z)이 섬 가운데
local tower = GameConfig.Tower
local towerGround = Vector3.new(tower.X, getBase(tower.X, tower.Z) + tower.Raise, tower.Z)
LandscapeBuilder.TowerFrame = CFrame.lookAt(towerGround, Vector3.new(CENTER.X, towerGround.Y, CENTER.Z))

-- 온천 웅덩이마다의 자리. Y 는 둘레 땅의 높이 (물과 김은 SpringService 가 만듦)
local springs = GameConfig.Springs
local springY = getBase(springs.X, springs.Z)
export type SpringPool = { X: number, Y: number, Z: number, Radius: number }
local springPools: { SpringPool } = {}
for _, pool in springs.Pools do
	table.insert(springPools, { X = springs.X + pool.X, Y = springY, Z = springs.Z + pool.Z, Radius = pool.Radius })
end
LandscapeBuilder.SpringPools = springPools

-- 해변의 시설 자리. Frame: 땅 가운데(높이는 Sites 의 Height), 앞쪽(-Z)이 섬 안쪽. 해안선을 계산할 수 있는 아래쪽에서 채움
export type CoastSite = { Kind: string, Frame: CFrame }
local coastSites: { CoastSite } = {}
LandscapeBuilder.CoastSites = coastSites

-- 강의 중심선: 호수(Lake.Z)에서 시작해 River.X 쪽으로 옮겨 가며 구불구불 남쪽 바다까지
local function riverX(z: number): number
	local river, lake = Config.River, Config.Lake
	return lake.X + (river.X + river.Bend * math.sin(z / river.BendLength) - lake.X) * smooth(lake.Z, lake.Z + river.TurnLength, z)
end

-- 두 번째 강의 중심선: 첫째 강을 따라가다 갈라져 비행기 동쪽으로
local function branchX(z: number): number
	local branch, main = Config.Branch, riverX(z)
	return main + (branch.X + branch.Bend * math.sin(z / branch.BendLength) - main) * smooth(branch.From, branch.To, z)
end
local RIVERS = { { GetX = riverX, Width = Config.River.Width }, { GetX = branchX, Width = Config.Branch.Width } }

-- 강이 뚝 떨어지는 곳(댐과 폭포). Frame: 위쪽 얼음의 가운데, 앞(-Z)이 하류
export type RiverStep = { Kind: string, Frame: CFrame, Drop: number, Width: number }
local riverSteps: { RiverStep } = {}
for _, step in Config.RiverSteps do
	local river = RIVERS[step.River]
	local x = river.GetX(step.Z)
	local place = Vector3.new(x, math.min(getBase(x, step.Z), lakeLevel) + ICE_LEVEL, step.Z)
	local flow = Vector3.new((river.GetX(step.Z + 4) - river.GetX(step.Z - 4)) / 8, 0, 1)
	table.insert(riverSteps, { Kind = step.Kind, Frame = CFrame.lookAt(place, place + flow), Drop = step.Drop, Width = river.Width })
end
LandscapeBuilder.RiverSteps = riverSteps
local DAM_CREST = 5 -- 댐 윗길이 위쪽 얼음보다 높은 정도
local PLANT = Vector3.new(-50, 4, -40) -- 발전소 건물의 자리 (Frame 기준. Y 는 하류 얼음에서 잰 높이)
LandscapeBuilder.DamCrest = DAM_CREST
LandscapeBuilder.PlantOffset = PLANT

-- 해안선의 만과 곶: { 한 바퀴에 나오는 수, 크기, 시작 각도 } 의 물결을 겹침. 산이 바다에 잠기지 않게 고른 값
local COAST_WAVES = { { 2, 0.35, 5.8 }, { 3, 0.3, 0.3 }, { 5, 0.4, 0.4 }, { 8, 0.3, 5.5 }, { 13, 0.17, 4.3 }, { 21, 0.09, 1.7 } }

-- 해안선에서 안쪽으로 얼마나 들어왔는지 (음수면 바다)
local function getInland(x: number, z: number): number
	local coast = GameConfig.World.Coast
	local dx, dz = x - CENTER.X, z - CENTER.Z -- 섬 가운데에서 잰 위치
	if math.max(math.abs(dx), math.abs(dz)) < coast.Distance * 0.6 then
		return 1000 -- 섬 안쪽은 자세히 계산할 필요가 없음
	end
	local angle = math.atan2(dz, dx)
	local wobble = 0
	for _, wave in COAST_WAVES do
		wobble += wave[2] * math.sin(wave[1] * angle + wave[3])
	end
	local distance = (math.abs(dx) ^ 3 + math.abs(dz) ^ 3) ^ (1 / 3) -- 원과 네모의 중간 모양
	return coast.Distance - distance - wobble * coast.Bay - math.noise(x / 100, z / 100, SEED + 120) * 14
end

-- 해변과 분지 사이의 높은 언덕이 땅 위로 솟은 높이 (0 이면 언덕이 없는 곳이나 골짜기)
local function getTallHill(x: number, z: number, inland: number): number
	local hills = Config.TallHills
	local dx, dz = x - CENTER.X, z - CENTER.Z
	local scale = smooth(hills.Shore[1], hills.Shore[2], inland)
		* smooth(hills.Center[1], hills.Center[2], math.sqrt(dx * dx + dz * dz))
		* smooth(hills.Plane[1], hills.Plane[2], math.sqrt(x * x + z * z))
	if scale <= 0 then
		return 0
	end
	for _, cave in caves do -- 동굴 입구를 막지 않게
		local caveX, caveZ = x - cave.Start.X, z - cave.Start.Z
		if math.abs(caveX) < 230 and math.abs(caveZ) < 230 then
			scale *= smooth(90, 230, math.sqrt(caveX * caveX + caveZ * caveZ))
		end
	end
	if z > Config.Lake.Z then -- 강가도 비워 둠
		scale *= smooth(50, 230, math.abs(x - riverX(z))) * smooth(40, 200, math.abs(x - branchX(z)))
	end
	return hills.Height * scale * smooth(-0.05, 0.5, math.noise(x / hills.Spacing, z / hills.Spacing, SEED + 200))
end

-- 골짜기의 깊이: 둘레 여덟 방향의 언덕이 이 자리보다 평균 얼마나 높은지. 언덕 비탈이면 0
function LandscapeBuilder.GetValleyDepth(x: number, z: number): number
	local own = getTallHill(x, z, getInland(x, z))
	if own > 8 then
		return 0
	end
	local total = 0
	for i = 1, 8 do
		local angle = i / 8 * math.pi * 2
		local sideX, sideZ = x + math.cos(angle) * 130, z + math.sin(angle) * 130
		total += getTallHill(sideX, sideZ, getInland(sideX, sideZ))
	end
	return total / 8 - own
end

-- =========================================================================
-- 높이 계산. 돌려주는 값: 땅 높이, 얼음인지, 해안에서 안쪽으로 들어온 거리, 바위 해변인지
-- =========================================================================
local function getSurface(x: number, z: number): (number, boolean, number, boolean)
	local inland = getInland(x, z)
	if inland < 0 then
		return SEA_LEVEL + math.max(inland * 0.45, -10), false, inland, true -- 바닷속으로 내려가는 바닥
	end
	local lake, hills = Config.Lake, Config.Hills
	-- 능선의 울퉁불퉁함 (0.8 ~ 1.2)
	local rough = 0.8 + 0.4 * (1 - math.min(1, math.abs(math.noise(x / 95, z / 95, SEED)) * 2))

	-- 산
	local height, hillScale = 0, 1 -- height 는 바탕 높이(base) 위로 솟은 만큼
	local base = getBase(x, z)
	for _, mountain in Config.Mountains do
		local dx, dz = x - mountain.X, z - mountain.Z
		local distance = math.sqrt(dx * dx + dz * dz) / mountain.Radius
		if distance < 1.5 then
			hillScale = math.min(hillScale, smooth(1.05, 1.5, distance)) -- 산기슭의 동굴 입구를 언덕이 막지 않게
			if distance < 1 then
				height = math.max(height, mountain.Height * (1 - distance * distance) ^ 1.5 * rough)
			end
		end
	end

	-- 언덕
	local bump = math.noise(x / hills.Spacing, z / hills.Spacing, SEED + 20) - 0.05
	height = math.max(height, math.max(0, bump) * 2 * hills.Height * hillScale)
	height = math.max(height, getTallHill(x, z, inland))

	-- 가까운 강의 물가까지의 거리 (음수면 강 위). 호수보다 북쪽에는 강이 없음
	local riverDistance = math.huge
	if z > lake.Z then
		for _, river in RIVERS do
			local slope = (river.GetX(z + 4) - river.GetX(z - 4)) / 8
			riverDistance = math.min(riverDistance, math.abs(x - river.GetX(z)) / math.sqrt(1 + slope * slope) - river.Width / 2)
		end
	end

	-- 비행기 주변(자원이 생기는 곳)에는 산과 언덕이 없음
	height *= smooth(Config.FlatRadius, Config.FlatRadius + 120, math.sqrt(x * x + z * z))

	-- 눈밭의 완만한 굴곡 (큰 물결 + 작은 물결). 비행기 잔해와 동굴 입구만 평평하게
	local drift = math.noise(x / 120, z / 120, SEED + 60) * Config.Drift.Large + math.noise(x / 38, z / 38, SEED + 80) * Config.Drift.Small
	local wreckZ = z - math.clamp(z, -45, 50)
	height += drift * hillScale * smooth(40, 80, math.sqrt(x * x + wreckZ * wreckZ))
	height += base

	-- 동굴 입구 앞은 동굴 바닥 높이로 평평하게
	for _, cave in caves do
		local dx, dz = x - cave.Start.X, z - cave.Start.Z
		if math.abs(dx) < 120 and math.abs(dz) < 120 then
			height = cave.Start.Y + (height - cave.Start.Y) * smooth(35, 120, math.sqrt(dx * dx + dz * dz))
		end
	end

	-- 마을 자리는 평평하게
	for _, village in villages do
		local dx, dz = x - village.X, z - village.Z
		height = village.Y + (height - village.Y) * smooth(village.Ring + 30, village.Ring + 85, math.sqrt(dx * dx + dz * dz))
	end

	-- 송신탑 자리: 꼭대기가 평평한 언덕
	local towerX, towerZ = x - tower.X, z - tower.Z
	if math.abs(towerX) < tower.Slope and math.abs(towerZ) < tower.Slope then
		height = towerGround.Y + (height - towerGround.Y) * smooth(tower.Flat, tower.Slope, math.sqrt(towerX * towerX + towerZ * towerZ))
	end

	-- 강과 호수: 물가까지의 거리(음수면 얼음 위)
	local lakeX, lakeZ = x - lake.X, z - lake.Z
	local shore = lake.Radius * (1 + 0.3 * math.noise(x / 130, z / 130, SEED + 40))
	local water = math.min(riverDistance, math.sqrt(lakeX * lakeX + lakeZ * lakeZ) - shore)
	local ice = math.min(base, lakeLevel) + ICE_LEVEL -- 얼음 높이. 분지 테두리에서는 호수 높이로 땅을 깎고 지나가고, 그다음은 비탈을 따라 내려감
	local dam: RiverStep?, damSide, damAlong = nil, 0, 0
	for _, step in riverSteps do -- 댐과 폭포: 바로 위쪽은 평평하고, 거기서 Drop 만큼 떨어진 뒤 원래 비탈과 다시 만날 때까지 평평함
		local dx, dz = x - step.Frame.X, z - step.Frame.Z
		if math.abs(dx) > 340 or math.abs(dz) > 340 then
			continue
		end
		local flow = step.Frame.LookVector
		local along, side = dx * flow.X + dz * flow.Z, dx * flow.Z - dz * flow.X -- 하류로 나아간 거리, 왼쪽(동쪽)으로 벗어난 거리
		if math.abs(along) < 260 and math.abs(side) < 200 then
			local top = step.Frame.Y
			if along < 0 then
				ice = top + (ice - top) * smooth(70, 150, -along)
			else
				ice = math.min(ice, top - step.Drop * smooth(0, if step.Kind == "Dam" then 10 else 6, along))
			end
			if step.Kind == "Dam" then
				dam, damSide, damAlong = step, side, along
			end
		end
	end
	local bank = 40 + math.max(0, base + ICE_LEVEL - ice) * 3 -- 땅을 깊이 깎은 곳일수록 물가의 비탈을 넓게
	local isIce = water < 0
	if isIce then
		height = ice
	elseif water < bank then
		height = ice + (height - ice) * smooth(0, bank, water) -- 물가로 갈수록 낮아짐
	end

	-- 댐 둘레: 발전소가 설 평평한 자리와, 댐 윗길의 양 끝이 닿는 둑
	if dam and not isIce then
		local plant = dam.Frame.Y - dam.Drop + PLANT.Y
		local away = math.sqrt((damSide + PLANT.X) ^ 2 + (damAlong + PLANT.Z) ^ 2)
		height += (plant - height) * (1 - smooth(20, 46, away)) * smooth(0, 8, water)
		local berm = (1 - smooth(10, 22, math.abs(damAlong - 4))) * smooth(6, 22, water) * (1 - smooth(45, 85, water))
		height += (dam.Frame.Y + DAM_CREST - height) * berm
	end

	-- 바닷가로 갈수록 바다 높이까지 낮아짐
	height = SEA_LEVEL + (height - SEA_LEVEL) * smooth(0, GameConfig.World.Coast.Shore, inland)

	local isRock = false

	-- 온천 지대: 눈이 녹아 바위가 드러난 평평한 땅과, 그 안의 둥근 웅덩이
	local springX, springZ = x - springs.X, z - springs.Z
	local springDistance = math.sqrt(springX * springX + springZ * springZ)
	if springDistance < springs.Radius + 70 then
		height = springY + (height - springY) * smooth(springs.Radius, springs.Radius + 70, springDistance)
		isRock = springDistance < springs.Radius * (0.85 + 0.4 * math.noise(x / 24, z / 24, SEED + 220)) -- 가장자리는 들쭉날쭉하게
		for _, pool in springPools do
			local dx, dz = x - pool.X, z - pool.Z
			local edge = pool.Radius * (1 + 0.2 * math.noise(x / 13, z / 13, SEED + 240))
			height -= springs.Depth * (1 - smooth(edge - 6, edge + 2, math.sqrt(dx * dx + dz * dz)))
		end
	end

	-- 해변의 시설 자리는 평평하게
	for _, site in coastSites do
		local dx, dz = x - site.Frame.X, z - site.Frame.Z
		local radius, top = GameConfig.Coast.Radius, site.Frame.Y
		if math.abs(dx) > 150 or math.abs(dz) > 150 then
			continue
		end
		local distance = math.sqrt(dx * dx + dz * dz)
		if top <= 0 then
			height += (top - height) * (1 - smooth(radius, 150, distance)) * smooth(0, 22, inland) -- 둘레의 비탈과 완만하게 이어짐
			continue
		end
		-- 높은 자리(등대): 섬 쪽은 들쭉날쭉한 언덕, 바다 쪽은 가파른 바위 절벽과 그 아래의 울퉁불퉁한 바위 해변
		local away = math.max(distance, 1)
		local toSea = -site.Frame.LookVector
		local sea = smooth(0, 0.45, (dx * toSea.X + dz * toSea.Z) / away) -- 0 = 섬 쪽이나 옆, 1 = 바다 쪽
		local wobble = math.noise(dx / away * 1.7 + x / 60, dz / away * 1.7 + z / 60, SEED + 160) -- 방향마다 다른 들쭉날쭉함
		local edge = 37 + 13 * sea + wobble * 14 -- 평평한 꼭대기의 끝. 등대와 사무실이 선 자리(반지름 26)는 항상 평평함
		local slopeWidth = 75 + wobble * 24
		slopeWidth += (11 - slopeWidth) * sea -- 바다 쪽은 좁아서 절벽이 됨
		height += (top - height) * (1 - smooth(edge, edge + slopeWidth, distance)) * smooth(0, 8, inland)
		local rock = sea * smooth(0, 8, distance - edge) * (1 - smooth(105, 150, distance))
		local ridge = math.max(0, 1 - math.abs(math.noise(x / 17, z / 17, SEED + 180)) * 3.2)
		height += rock * ridge * 9 * smooth(-2, 10, inland)
		isRock = rock > 0.3
	end
	return height, isIce, inland, isRock
end

-- =========================================================================
-- 동굴 파기
-- =========================================================================
-- 동굴 길 위의 점 (t: 0 입구 → 1 방). 살짝 구불구불함
local function getCavePoint(cave: Cave, t: number): Vector3
	return cave.Start + (cave.Chamber - cave.Start) * t + cave.Side * math.sin(t * math.pi * 2) * 14
end

local function makeCrystal(position: Vector3, parent: Instance)
	local height = math.random(4, 7)
	local crystal = Instance.new("Part")
	crystal.Name = "IceCrystal"
	crystal.Anchored = true
	crystal.Size = Vector3.new(1.4, height, 1.4)
	crystal.CFrame = CFrame.new(position + Vector3.new(0, height / 2 - 0.7, 0))
		* CFrame.Angles(math.rad(math.random(-14, 14)), math.random() * math.pi, math.rad(math.random(-14, 14)))
	crystal.Color = Color3.fromRGB(120, 210, 255)
	crystal.Material = Enum.Material.Neon
	local light = Instance.new("PointLight")
	light.Color = crystal.Color
	light.Range = 34
	light.Brightness = 1.5
	light.Parent = crystal
	crystal.Parent = parent
end

local function digCave(cave: Cave, parent: Instance)
	local terrain = workspace.Terrain
	local settings = Config.Cave
	local path = cave.Chamber - cave.Start

	-- 방: 얼음으로 감싼 뒤 속을 파냄
	local roomCenter = cave.Chamber + Vector3.new(0, settings.RoomRadius * 0.4, 0)
	terrain:FillBall(roomCenter, settings.RoomRadius + 6, Enum.Material.Glacier)
	terrain:FillBall(roomCenter, settings.RoomRadius, AIR)

	-- 길: 공 모양을 촘촘히 이어서 파냄
	local steps = math.ceil(path.Magnitude / 5)
	for i = 0, steps do
		terrain:FillBall(getCavePoint(cave, i / steps) + Vector3.new(0, settings.TunnelRadius * 0.45, 0), settings.TunnelRadius, AIR)
	end

	-- 파인 바닥을 산기슭 높이까지 다시 채워 평평하게
	local floorHeight = cave.Start.Y - surfaceLift - BOTTOM
	local floorCenter = Vector3.new(0, BOTTOM + floorHeight / 2 - cave.Start.Y, 0) -- 동굴 길 위의 점에 더하는 값
	terrain:FillCylinder(CFrame.new(cave.Chamber + floorCenter), floorHeight, settings.RoomRadius + 2, SNOW)
	for i = 0, steps do
		terrain:FillCylinder(CFrame.new(getCavePoint(cave, i / steps) + floorCenter), floorHeight, settings.TunnelRadius + 2, SNOW)
	end

	-- 빛나는 얼음 수정: 길 양옆에 번갈아, 방에는 둥글게
	local lights = math.ceil(path.Magnitude / 45)
	for i = 1, lights - 1 do
		local side = if i % 2 == 0 then 1 else -1
		makeCrystal(getCavePoint(cave, i / lights) + cave.Side * side * settings.TunnelRadius * 0.65, parent)
	end
	for i = 1, 6 do
		local angle = i / 6 * math.pi * 2 + 0.5
		makeCrystal(cave.Chamber + Vector3.new(math.cos(angle), 0, math.sin(angle)) * settings.RoomRadius * 0.7, parent)
	end
end

-- 실제로 만들어진 땅의 높이 (자원을 땅 위에 놓을 때 사용)
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { workspace.Terrain }
function LandscapeBuilder.GetGround(x: number, z: number): number
	local hit = workspace:Raycast(Vector3.new(x, 400, z), Vector3.new(0, -600, 0), groundParams)
	if hit then
		return hit.Position.Y
	end
	return (getSurface(x, z))
end

-- =========================================================================
-- 지형 채우기
-- =========================================================================

-- 지형을 바꾼 뒤 레이캐스트로 확인할 수 있을 때까지 잠깐 기다림
local function settle()
	task.wait()
	task.wait()
end

-- 원점에 작은 평지를 만들어 표면 높이를 재고, 0 이 되도록 surfaceLift 를 맞춤
local function calibrate()
	local cells, layers = 8, 5
	local from = Vector3.new(-cells / 2 * VOXEL, BOTTOM, -cells / 2 * VOXEL)
	local region = Region3.new(from, from + Vector3.new(cells, layers, cells) * VOXEL)
	for _ = 1, 5 do
		local materials, occupancy = {}, {}
		for ix = 1, cells do
			materials[ix], occupancy[ix] = {}, {}
			for iy = 1, layers do
				local fill = math.clamp((-surfaceLift - (BOTTOM + (iy - 1) * VOXEL)) / VOXEL, 0, 1)
				materials[ix][iy] = table.create(cells, if fill > 0 then SNOW else AIR)
				occupancy[ix][iy] = table.create(cells, fill)
			end
		end
		workspace.Terrain:WriteVoxels(region, VOXEL, materials, occupancy)
		settle()
		local hit = workspace:Raycast(Vector3.new(1, 50, 1), Vector3.new(0, -100, 0), groundParams)
		if not hit then
			warn("[LandscapeBuilder] 지형 표면을 재지 못해 보정하지 않음")
			surfaceLift = 0
			return
		end
		local error = hit.Position.Y
		print(string.format("[LandscapeBuilder] 표면 보정: 낮춘 값 %.2f → 표면 높이 %.2f", surfaceLift, error))
		if math.abs(error) < 0.05 then
			return
		end
		surfaceLift = math.clamp(surfaceLift + error, -4, 4)
	end
end

-- 한 조각 채우기. (x0, z0)은 조각의 모서리
local function fillChunk(x0: number, z0: number)
	-- 높이를 먼저 계산 (옆 칸과의 경사를 보려고 한 줄 더)
	local heights, ices, inlands, rocks = {}, {}, {}, {}
	local highest, lowest = 0, math.huge
	for ix = 1, CHUNK + 1 do
		local row, iceRow, inlandRow = table.create(CHUNK + 1, 0), table.create(CHUNK + 1, false), table.create(CHUNK + 1, 0)
		local rockRow = table.create(CHUNK + 1, false)
		for iz = 1, CHUNK + 1 do
			local height, isIce, inland, isRock = getSurface(x0 + (ix - 0.5) * VOXEL, z0 + (iz - 0.5) * VOXEL)
			row[iz], iceRow[iz], inlandRow[iz], rockRow[iz] = height, isIce, inland, isRock
			highest, lowest = math.max(highest, height), math.min(lowest, height)
		end
		heights[ix], ices[ix], inlands[ix], rocks[ix] = row, iceRow, inlandRow, rockRow
	end

	-- 깊은 속은 모두 바위라서 한 번에 채우고(빠름), 칸마다 따지는 것은 그 위(bottom)부터
	local deep = math.max(0, math.floor((lowest - surfaceLift - 16 - BOTTOM) / VOXEL))
	local bottom = BOTTOM + deep * VOXEL
	if deep > 0 then
		local size = Vector3.new(CHUNK, deep, CHUNK) * VOXEL
		workspace.Terrain:FillBlock(CFrame.new(Vector3.new(x0, BOTTOM, z0) + size / 2), size, ROCK)
	end
	local layers = math.ceil((highest - surfaceLift - bottom) / VOXEL) + 1
	local materials, occupancy = table.create(CHUNK), table.create(CHUNK)
	for ix = 1, CHUNK do
		local materialX, occupancyX = table.create(layers), table.create(layers)
		for iy = 1, layers do
			materialX[iy], occupancyX[iy] = table.create(CHUNK, AIR), table.create(CHUNK, 0)
		end
		for iz = 1, CHUNK do
			local height = heights[ix][iz]
			local filled = height - surfaceLift -- 실제로 채우는 높이
			local steep = math.max(math.abs(heights[ix + 1][iz] - height), math.abs(heights[ix][iz + 1] - height)) / VOXEL
			local top = if ices[ix][iz] then ICE elseif steep > 0.95 or inlands[ix][iz] < 12 or rocks[ix][iz] then ROCK else SNOW -- 가파른 곳과 물가는 눈이 쌓이지 않음
			for iy = 1, math.min(layers, math.ceil((filled - bottom) / VOXEL)) do
				local floor = bottom + (iy - 1) * VOXEL
				materialX[iy][iz] = if height - floor > 12 then ROCK else top -- 속은 바위
				occupancyX[iy][iz] = math.clamp((filled - floor) / VOXEL, 0, 1)
			end
			if inlands[ix][iz] < 0 then -- 바다: 바닥 위를 물로 채움 (바다가 있는 조각은 deep 이 항상 0)
				for iy = 1, (SEA_LEVEL - BOTTOM) / VOXEL do
					if occupancyX[iy][iz] < 0.5 then
						materialX[iy][iz], occupancyX[iy][iz] = WATER, 1
					end
				end
			end
		end
		materials[ix], occupancy[ix] = materialX, occupancyX
	end
	local from = Vector3.new(x0, bottom, z0)
	local region = Region3.new(from, from + Vector3.new(CHUNK, layers, CHUNK) * VOXEL)
	workspace.Terrain:WriteVoxels(region, VOXEL, materials, occupancy)
end

-- 지형을 만드는 범위 바깥으로 수평선까지 펼쳐지는 바다
local function fillOuterSea(rest: () -> ())
	local TILE = 512
	local inner = math.ceil(GameConfig.World.Size / 2 / (CHUNK * VOXEL)) * CHUNK * VOXEL
	local outer = inner + GameConfig.World.SeaWidth
	local depth = SEA_LEVEL - BOTTOM
	local function fill(x0: number, x1: number, z0: number, z1: number)
		for x = x0, x1 - 1, TILE do
			for z = z0, z1 - 1, TILE do
				local size = Vector3.new(math.min(TILE, x1 - x), depth, math.min(TILE, z1 - z))
				workspace.Terrain:FillBlock(CFrame.new(CENTER.X + x + size.X / 2, BOTTOM + depth / 2, CENTER.Z + z + size.Z / 2), size, WATER)
				rest()
			end
		end
	end
	fill(-outer, outer, -outer, -inner)
	fill(-outer, outer, inner, outer)
	fill(-outer, -inner, -inner, inner)
	fill(inner, outer, -inner, inner)
end

-- 섬 가운데에서 angle 방향으로 나아갈 때 해안에서 offset 만큼 바다 쪽인 자리
local function getCoastPoint(angle: number, offset: number): Vector3
	local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local center = Vector3.new(CENTER.X, 0, CENTER.Z)
	local near, far = GameConfig.World.Coast.Distance * 0.6, GameConfig.World.Size
	for _ = 1, 20 do
		local middle = (near + far) / 2
		if getInland(center.X + direction.X * middle, center.Z + direction.Z * middle) > -offset then
			near = middle
		else
			far = middle
		end
	end
	return center + direction * near
end

-- 해변 시설의 자리와 방향: 바다가 가장 빨리 가까워지는 쪽이 뒤(+Z)
for _, site in GameConfig.Coast.Sites do
	local shore = getCoastPoint(math.rad(site.Angle), 0)
	local toSea = Vector3.new(
		getInland(shore.X - 60, shore.Z) - getInland(shore.X + 60, shore.Z),
		0,
		getInland(shore.X, shore.Z - 60) - getInland(shore.X, shore.Z + 60)
	).Unit
	local center = shore - toSea * GameConfig.Coast.Inland + Vector3.new(0, site.Height or 0, 0)
	table.insert(coastSites, { Kind = site.Kind, Frame = CFrame.lookAt(center, center - toSea) })
end

-- 바닷가를 따라 두르는 보이지 않는 벽. 사람은 발목이 잠기는 곳까지만 갈 수 있음
local function buildSeaWall(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "SeaWall"
	local count = 400
	local from = getCoastPoint(0, 3)
	for i = 1, count do
		local to = getCoastPoint(i / count * math.pi * 2, 3)
		local wall = Instance.new("Part")
		wall.Name = "SeaWall"
		wall.Anchored = true
		wall.Transparency = 1
		wall.CanTouch = false
		wall.CastShadow = false
		wall.Size = Vector3.new(4, 260, (to - from).Magnitude + 5)
		wall.CFrame = CFrame.lookAt((from + to) / 2, to) * CFrame.new(0, 110, 0)
		wall.Parent = folder
		from = to
	end
	folder.Parent = parent
end

-- 바다에 떠 있는 얼음판과 빙산 (장식)
local function buildSeaIce(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "SeaIce"
	local function add(size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material)
		local ice = Instance.new("Part")
		ice.Name = "SeaIce"
		ice.Anchored = true
		ice.CanCollide = false
		ice.CanQuery = false
		ice.CanTouch = false
		ice.Size = size
		ice.CFrame = cframe
		ice.Color = color
		ice.Material = material
		ice.Parent = folder
	end
	for i = 1, 130 do
		local point = getCoastPoint(i / 130 * math.pi * 2 + math.random() * 0.04, math.random(22, 190))
		local width, length = math.random(8, 28), math.random(8, 24)
		local place = CFrame.new(point + Vector3.new(0, SEA_LEVEL + 0.3, 0)) * CFrame.Angles(0, math.random() * math.pi, 0)
		add(Vector3.new(width, 2, length), place, Color3.fromRGB(176, 212, 232), Enum.Material.Ice)
		add(Vector3.new(width * 0.9, 0.6, length * 0.9), place * CFrame.new(0, 1.2, 0), Color3.fromRGB(236, 243, 250), Enum.Material.Snow)
	end
	for i = 1, 14 do
		local point = getCoastPoint(i / 14 * math.pi * 2 + math.random() * 0.3, math.random(150, 420))
		local base = CFrame.new(point + Vector3.new(0, SEA_LEVEL, 0)) * CFrame.Angles(0, math.random() * math.pi, 0)
		for _ = 1, 4 do -- 기울어진 얼음 덩어리 몇 개를 겹침
			local size = Vector3.new(math.random(24, 48), math.random(26, 70), math.random(24, 48))
			local lean = CFrame.Angles(math.rad(math.random(-16, 16)), math.random() * math.pi, math.rad(math.random(-16, 16)))
			add(size, base * CFrame.new(math.random(-18, 18), size.Y * 0.2, math.random(-18, 18)) * lean, Color3.fromRGB(math.random(196, 222), 230, 244), Enum.Material.Glacier)
		end
	end
	folder.Parent = parent
end

-- 높은 해변 시설(등대)의 절벽 아래와 물가에 커다란 바윗덩이를 놓음
local function buildCliffRocks(rest: () -> ())
	for _, site in coastSites do
		if site.Frame.Y <= 0 then
			continue
		end
		for degrees = -70, 70, 7 do
			local angle = math.rad(degrees + math.random(-3, 3))
			local spot = site.Frame * CFrame.new(math.sin(angle), 0, math.cos(angle)) -- +Z 가 바다 쪽
			local point = site.Frame.Position + (spot.Position - site.Frame.Position) * math.random(66, 98)
			local size = Vector3.new(math.random(7, 15), math.random(8, 18), math.random(7, 15))
			local turn = CFrame.Angles(math.rad(math.random(-22, 22)), math.random() * math.pi, math.rad(math.random(-22, 22)))
			workspace.Terrain:FillBlock(CFrame.new(point.X, (getSurface(point.X, point.Z)) + size.Y * 0.15, point.Z) * turn, size, ROCK)
			rest()
		end
	end
end

-- 온천 웅덩이 둘레의 바윗덩이. 사이사이로 드나들 수 있음
local function buildSpringRocks()
	for index, pool in springPools do
		for i = 1, 7 do
			local angle = (i + index * 0.4) / 7 * math.pi * 2 + (math.random() - 0.5) * 0.3
			local away = pool.Radius * 1.2 + 4
			local size = Vector3.new(math.random(5, 8), math.random(4, 7), math.random(5, 8))
			local turn = CFrame.Angles(math.rad(math.random(-20, 20)), math.random() * math.pi, math.rad(math.random(-20, 20)))
			workspace.Terrain:FillBlock(CFrame.new(pool.X + math.cos(angle) * away, pool.Y + size.Y * 0.15, pool.Z + math.sin(angle) * away) * turn, size, ROCK)
		end
	end
end

-- 지형 전체 만들기. 비행기 근처는 바로 만들고, 나머지는 오래 걸리므로 뒤에서 여러 프레임에 나눠 채움
-- alsoNear: 여기 둘레도 비행기 근처처럼 바로 만듦 (시작 지점을 옮겼을 때)
function LandscapeBuilder.Build(parent: Instance, alsoNear: Vector3?)
	local startedAt = os.clock()
	local terrain = workspace.Terrain
	terrain:SetMaterialColor(SNOW, Color3.fromRGB(232, 240, 248))
	terrain:SetMaterialColor(ROCK, Color3.fromRGB(98, 106, 118))
	terrain:SetMaterialColor(ICE, Color3.fromRGB(150, 200, 230))
	terrain.WaterColor = Color3.fromRGB(22, 52, 74) -- 차갑고 어두운 바다
	terrain.WaterTransparency = 0.1
	terrain.WaterReflectance = 0.35
	terrain.WaterWaveSize = 0.3
	terrain.WaterWaveSpeed = 12
	buildSeaWall(parent)
	buildSeaIce(parent)

	local chunkSize = CHUNK * VOXEL
	local count = math.ceil(GameConfig.World.Size / 2 / chunkSize)
	local chunks = {}
	for cx = -count, count - 1 do
		for cz = -count, count - 1 do
			table.insert(chunks, Vector3.new(CENTER.X + cx * chunkSize, 0, CENTER.Z + cz * chunkSize))
		end
	end
	local half = Vector3.new(chunkSize / 2, 0, chunkSize / 2)
	local function getDistance(chunk: Vector3): number -- 비행기나 alsoNear 가운데 가까운 쪽까지의 거리
		local middle = chunk + half
		local distance = middle.Magnitude
		return if alsoNear then math.min(distance, ((middle - alsoNear) * Vector3.new(1, 0, 1)).Magnitude) else distance
	end
	table.sort(chunks, function(a, b)
		return getDistance(a) < getDistance(b)
	end)

	local frameStart = os.clock()
	local function rest()
		if os.clock() - frameStart > WORK_SECONDS then
			task.wait()
			frameStart = os.clock()
		end
	end
	calibrate()
	local nextChunk = 1
	while chunks[nextChunk] and getDistance(chunks[nextChunk]) < NEAR do
		fillChunk(chunks[nextChunk].X, chunks[nextChunk].Z)
		nextChunk += 1
	end
	settle()
	task.spawn(function()
		for i = nextChunk, #chunks do
			fillChunk(chunks[i].X, chunks[i].Z)
			rest()
		end
		for _, cave in caves do
			digCave(cave, parent)
			rest()
		end
		buildCliffRocks(rest)
		buildSpringRocks()
		fillOuterSea(rest)
		print(string.format("[LandscapeBuilder] 지형 완성: 산 %d개, 동굴 %d개 (%.1f초)", #Config.Mountains, #caves, os.clock() - startedAt))
	end)
end

-- 동굴 안의 무작위 바닥 자리. index 를 1씩 늘려 부르면 동굴마다 고르게 나뉨. 동굴이 없으면 nil
-- 동굴 바닥의 높이(Y)는 정해져 있어서, 아직 파는 중이어도 자리를 정할 수 있음
function LandscapeBuilder.GetCaveSpot(index: number): Vector3?
	if #caves == 0 then
		return nil
	end
	local cave = caves[(index - 1) % #caves + 1]
	if math.random() < 0.3 then -- 안쪽 길의 가장자리
		local side = if math.random() < 0.5 then 1 else -1
		return getCavePoint(cave, 0.35 + math.random() * 0.4) + cave.Side * side * (3 + math.random() * 2)
	end
	-- 방: 둥글게 놓인 수정(여섯 개) 사이의 각도로
	local angle = (math.random(1, 6) + 0.5) / 6 * math.pi * 2 + 0.5 + (math.random() - 0.5) * 0.6
	return cave.Chamber + Vector3.new(math.cos(angle), 0, math.sin(angle)) * Config.Cave.RoomRadius * (0.25 + math.random() * 0.5)
end

-- 동굴 안(피난처)인지. 입구 앞의 지붕 없는 길은 포함하지 않음
function LandscapeBuilder.IsInCave(position: Vector3): boolean
	local settings = Config.Cave
	for _, cave in caves do
		local floor = cave.Start.Y
		local flat = Vector3.new(position.X, floor, position.Z)
		-- 방
		local roomCenter = cave.Chamber + Vector3.new(0, settings.RoomRadius * 0.4, 0)
		if position.Y > floor and (position - roomCenter).Magnitude < settings.RoomRadius + 2 then
			return true
		end
		-- 길: 가장 가까운 길 위의 점과 비교하고, 머리 위에 산이 덮여 있는지 확인
		local path = cave.Chamber - cave.Start
		local t = math.clamp((flat - cave.Start):Dot(path) / path:Dot(path), 0, 1)
		local ceiling = settings.TunnelRadius * 1.45
		if position.Y > floor and position.Y < floor + ceiling and (flat - getCavePoint(cave, t)).Magnitude < settings.TunnelRadius + 2 then
			return (getSurface(position.X, position.Z)) > floor + ceiling
		end
	end
	return false
end

-- 나무가 자라지 않는 해안 가까운 곳인지
function LandscapeBuilder.IsNearShore(x: number, z: number): boolean
	return getInland(x, z) < GameConfig.World.TreelessShore
end

-- 계산한 땅 높이 (아직 지형을 채우지 않은 곳도 알 수 있음)
function LandscapeBuilder.GetHeight(x: number, z: number): number
	return (getSurface(x, z))
end

-- 다리마다 양 끝이 닿는 땅의 위치
function LandscapeBuilder.GetBridges(): { { From: Vector3, To: Vector3 } }
	local bridges = {}
	for _, bridge in Config.Bridges do
		local river, z = RIVERS[bridge.River], bridge.Z
		local across = Vector3.new(1, 0, -(river.GetX(z + 4) - river.GetX(z - 4)) / 8).Unit
		local function getEnd(side: number): Vector3
			local point = Vector3.new(river.GetX(z), 0, z) + across * side * (river.Width / 2 + 26)
			return Vector3.new(point.X, (getSurface(point.X, point.Z)), point.Z)
		end
		table.insert(bridges, { From = getEnd(-1), To = getEnd(1) })
	end
	return bridges
end

-- 나무가 자라지 않는 온천 지대인지
function LandscapeBuilder.IsInSprings(x: number, z: number): boolean
	return (x - springs.X) ^ 2 + (z - springs.Z) ^ 2 < (springs.Radius + 5) ^ 2
end

-- 자원과 동물을 놓을 수 있는 땅 높이 (나무는 IsNearShore 와 IsInSprings 도 함께 확인). 얼음 위·온천 웅덩이·송신탑 자리·댐과 폭포·높은 산·동굴 길·마을 자리·바닷가와 그 시설 자리면 nil
function LandscapeBuilder.GetTreeGround(x: number, z: number): number?
	local height, isIce, inland = getSurface(x, z)
	if isIce or height - getBase(x, z) > Config.TreeLine or inland < 45 then
		return nil
	end
	local point = Vector3.new(x, 0, z)
	for _, village in villages do
		if (Vector3.new(village.X, 0, village.Z) - point).Magnitude < village.Ring + 24 then
			return nil
		end
	end
	if ((towerGround - point) * Vector3.new(1, 0, 1)).Magnitude < tower.Flat + 6 then
		return nil
	end
	for _, step in riverSteps do
		if ((step.Frame.Position - point) * Vector3.new(1, 0, 1)).Magnitude < (if step.Kind == "Dam" then 95 else 40) then
			return nil
		end
	end
	for _, pool in springPools do
		if (Vector3.new(pool.X, 0, pool.Z) - point).Magnitude < pool.Radius * 1.2 + 9 then
			return nil
		end
	end
	for _, site in coastSites do
		if ((site.Frame.Position - point) * Vector3.new(1, 0, 1)).Magnitude < GameConfig.Coast.Radius + 8 then
			return nil
		end
	end
	for _, cave in caves do
		local path = cave.Chamber - cave.Start
		local t = math.clamp((point - cave.Start):Dot(path) / path:Dot(path), 0, 1)
		if ((cave.Start + path * t - point) * Vector3.new(1, 0, 1)).Magnitude < 40 then
			return nil
		end
	end
	return height
end

return LandscapeBuilder
