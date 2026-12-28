--!native
-- ServerScriptService -> LandscapeBuilder (ModuleScript)
-- 로컬 파일: src/server/LandscapeBuilder.luau
--
-- 산·언덕·얼어붙은 강과 호수·분지·동굴을 Terrain(지형)으로 만듭니다.
--   1) 땅의 높이를 계산하는 함수(getSurface)를 정하고
--   2) 그 높이대로 지형을 조각(chunk)별로 채운 다음
--   동굴은 맵 에디터로 놓은 입구(CaveMouth)와 다각형 동굴(Cave)만 있음. 지형을 채울 때(fillChunk) 함께 파내므로, 둘레의 땅을 다시 채워도 메워지지 않음
-- 맵은 바다로 둘러싸인 섬. 바닷가에는 보이지 않는 벽(SeaWall)이 있어 바다로 나갈 수 없음
-- 비행기는 (0, 0), 섬의 가운데는 GameConfig.World.Center. 땅은 바닷가가 y = 0 이고 해안부터 완만하게 올라가다 가운데에 분지가 있음(getBase). WorldBuilder 의 SnowField 는 그 아래 깔린 안전 바닥

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local MapLayout = require(script.Parent:WaitForChild("MapLayout"))
local Config = GameConfig.Landscape
local TerrainConfig = GameConfig.Terrain -- 맵 에디터로 바꾸는 바닥 재질·물·절벽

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
local SHORE_RISE = math.tan(math.rad(GameConfig.Landscape.ShoreAngle)) -- 물가의 비탈이 1 스터드 나아갈 때 올라가는 높이
local GRASS = Enum.Material.Grass -- 마른풀밭과 부들밭의 땅. Terrain 의 Decoration 을 켜면 엔진이 짧은 풀을 심고 바람(GlobalWind)에 흔듦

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

-- 산기슭의 해안 쪽(내리막 쪽)에 있는 평평한 자리. 전에 자동으로 만들던 동굴의 입구 앞이었음
--   동굴은 없앴지만, 저장된 집과 나무의 높이가 달라지지 않게 땅의 모양은 그대로 둠
local clearings: { Vector3 } = {}
for _, mountain in Config.Mountains do
	local out = Vector3.new(mountain.X - CENTER.X, 0, mountain.Z - CENTER.Z).Unit -- 섬 가운데에서 바깥쪽
	local x, z = mountain.X + out.X * mountain.Radius * 1.02, mountain.Z + out.Z * mountain.Radius * 1.02
	table.insert(clearings, Vector3.new(x, getBase(x, z), z))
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

-- 맵 에디터로 옮기거나 새로 놓은 건물이 서는 평평한 땅. 건물 Id("H3", "C1") → 자리
type Pad = { X: number, Y: number, Z: number, Radius: number }
local pads: { [string]: Pad } = {}
local PAD_EDGE = GameConfig.MapEditor.PadEdge
local function loadPads(prefix: string, list: { any }?, radius: number)
	for index, building in list or {} do
		if building[6] == 1 then
			pads[prefix .. index] = { X = building[1], Y = building[2], Z = building[3], Radius = radius }
		end
	end
end
loadPads("H", MapLayout.Houses, GameConfig.MapEditor.PadRadius.House)
loadPads("C", MapLayout.Homes, GameConfig.MapEditor.PadRadius.Home)

local SOIL = Enum.Material.Ground -- 작물 밭의 흙
-- 밭의 종류마다 땅에 칠하는 재질. 지형이라서 작물이 그려지지 않는 먼 곳에서도 보임
local FIELD_GROUNDS: { [string]: Enum.Material } = { Grass = GRASS, Reed = GRASS, Corn = SOIL, Potato = SOIL, Carrot = SOIL }
-- 밭의 땅: 밭의 Id("F1") → 재질, 꼭짓점들과 그 둘레의 네모
type GroundArea = { Material: Enum.Material, Corners: { Vector2 }, Low: Vector2, High: Vector2 }
local groundAreas: { [string]: GroundArea } = {}
local function addGroundArea(id: string, kind: string, x: number, z: number, turn: number, corners: { number }): GroundArea
	local frame = CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(turn), 0)
	local area = { Material = FIELD_GROUNDS[kind], Corners = {}, Low = Vector2.one * math.huge, High = Vector2.one * -math.huge }
	for i = 1, #corners - 1, 2 do
		local point = frame * Vector3.new(corners[i], 0, corners[i + 1])
		local corner = Vector2.new(point.X, point.Z)
		table.insert(area.Corners, corner)
		area.Low, area.High = area.Low:Min(corner), area.High:Max(corner)
	end
	groundAreas[id] = area
	return area
end
for index, field in MapLayout.Fields or {} do -- 저장된 밭은 지형을 처음 만들 때 함께 칠함. 번호는 FieldService 가 놓는 순서와 같음
	addGroundArea("F" .. index, field[1], field[2], field[3], field[4], field[5])
end

-- 눈 대신 칠할 밭의 재질. 밭이 아니면 눈. 건물 자리는 풀이 바닥을 뚫고 나오지 않게 뺌
local function getCover(x: number, z: number): Enum.Material
	for _, area in groundAreas do
		if x < area.Low.X or x > area.High.X or z < area.Low.Y or z > area.High.Y then
			continue
		end
		local isInside = false
		for i, from in area.Corners do
			local to = area.Corners[i % #area.Corners + 1]
			if (from.Y > z) ~= (to.Y > z) and x < from.X + (z - from.Y) / (to.Y - from.Y) * (to.X - from.X) then
				isInside = not isInside
			end
		end
		if isInside then
			for _, pad in pads do
				if (x - pad.X) ^ 2 + (z - pad.Z) ^ 2 < pad.Radius ^ 2 then
					return SNOW
				end
			end
			return area.Material
		end
	end
	return SNOW
end

-- 맵 에디터의 지형 영역: 바닥 재질(Material 이 있음), 물(Water), 절벽(Cliff), 바위산(RockMountain). 목록의 뒤에 있을수록 위에 덮임
--   Values: 가운데에서 잰 꼭짓점 (저장하는 값), Corners: 실제 자리, Edge: 물가나 절벽 면의 너비, Inner: 안에 들어가는 원의 반지름, Level: 수면 높이
-- 절벽의 모양. IsUpper: 테두리의 변마다 위쪽(섬 가운데 쪽)인지, Points: 테두리를 따라 잰 점들, Reach: 절벽 뒤의 땅이 함께 올라오는 거리
--   Points 의 Y: 위쪽 점에서 절벽 윗면의 높이 (아래쪽 점이면 nil), Raise: 거기서 땅이 올라오는 높이
type CliffPoint = { X: number, Z: number, Y: number?, Raise: number }
type CliffPlan = { IsUpper: { boolean }, Points: { CliffPoint }, Reach: number }
export type TerrainArea = {
	Id: string, Kind: string, X: number, Z: number, Turn: number, Values: { number },
	Material: Enum.Material?, Corners: { Vector2 }, Low: Vector2, High: Vector2, Edge: number, Inner: number, Level: number?,
	Plan: CliffPlan?, -- 절벽만. 처음 쓸 때 getPlan 이 채움
}
local terrainAreas: { TerrainArea } = {}
local terrainCount = 0

-- 영역의 테두리까지의 거리. 안쪽이면 양수, 바깥이면 음수
local function getDepth(area: TerrainArea, x: number, z: number): number
	local isInside, nearest = false, math.huge
	for i, from in area.Corners do
		local to = area.Corners[i % #area.Corners + 1]
		local sideX, sideZ = to.X - from.X, to.Y - from.Y
		if (from.Y > z) ~= (to.Y > z) and x < from.X + (z - from.Y) / sideZ * sideX then
			isInside = not isInside
		end
		local length = sideX * sideX + sideZ * sideZ
		local t = if length > 0 then math.clamp(((x - from.X) * sideX + (z - from.Y) * sideZ) / length, 0, 1) else 0
		nearest = math.min(nearest, (from.X + sideX * t - x) ^ 2 + (from.Y + sideZ * t - z) ^ 2)
	end
	return if isInside then math.sqrt(nearest) else -math.sqrt(nearest)
end

local function isInBox(area: TerrainArea, x: number, z: number): boolean
	return x >= area.Low.X and x <= area.High.X and z >= area.Low.Y and z <= area.High.Y
end

local function createTerrainArea(id: string, kind: string, x: number, z: number, turn: number, values: { number }): TerrainArea
	local floor = TerrainConfig.Floors[kind]
	local area: TerrainArea = {
		Id = id, Kind = kind, X = x, Z = z, Turn = turn, Values = values,
		Material = if floor then floor.Material else nil,
		Corners = {}, Low = Vector2.one * math.huge, High = Vector2.one * -math.huge, Edge = 0, Inner = 0, Level = nil,
	}
	local frame = CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(turn), 0)
	for i = 1, #values - 1, 2 do
		local point = frame * Vector3.new(values[i], 0, values[i + 1])
		local corner = Vector2.new(point.X, point.Z)
		table.insert(area.Corners, corner)
		area.Low, area.High = area.Low:Min(corner), area.High:Max(corner)
	end
	if not floor then
		local enough = math.max(TerrainConfig[kind].Edge / 0.7, TerrainConfig[kind].MinInner) -- 이보다 넓은지는 알 필요가 없음 (넓은 영역에서 빨리 끝나게)
		for px = area.Low.X, area.High.X, VOXEL do
			for pz = area.Low.Y, area.High.Y, VOXEL do
				area.Inner = math.max(area.Inner, getDepth(area, px, pz))
				if area.Inner >= enough then
					break
				end
			end
			if area.Inner >= enough then
				break
			end
		end
		area.Edge = math.max(1, math.min(TerrainConfig[kind].Edge, area.Inner * 0.7)) -- 좁은 영역에서도 가운데는 다 내려가거나 솟게
	end
	return area
end
for _, saved in MapLayout.Terrains or {} do -- 저장된 것은 지형을 처음 만들 때 함께 만듦
	terrainCount += 1
	local area = createTerrainArea("G" .. terrainCount, saved[1], saved[2], saved[3], saved[4], saved[5])
	area.Level = saved[6]
	table.insert(terrainAreas, area)
end

-- 에디터로 칠한 바닥 재질. 칠하지 않은 곳이면 nil
local function getPaint(x: number, z: number): Enum.Material?
	for i = #terrainAreas, 1, -1 do
		local area = terrainAreas[i]
		if area.Material and isInBox(area, x, z) and getDepth(area, x, z) > 0 then
			return area.Material
		end
	end
	return nil
end

-- 바위지대의 재질. 풀과 부들이 자라지 않음 (클라이언트의 FieldView 의 ROCKY 와 같게)
local ROCKY: { [Enum.Material]: boolean } = { [ROCK] = true, [Enum.Material.Cobblestone] = true }

-- 에디터로 만든 바위산 위인지 (눈 덮인 꼭대기까지 모두)
local function isOnRockMountain(x: number, z: number): boolean
	for _, area in terrainAreas do
		if area.Kind == "RockMountain" and isInBox(area, x, z) and getDepth(area, x, z) > 0 then
			return true
		end
	end
	return false
end

-- 땅의 겉에 칠할 재질. steep: 옆 칸과의 경사
local function getTop(x: number, z: number, steep: number, isIce: boolean, inland: number, isRock: boolean): Enum.Material
	local paint = getPaint(x, z)
	if isIce then
		return paint or ICE
	elseif inland < 0 then
		return ROCK -- 바다의 바닥
	elseif steep > 0.95 or inland < 12 or isRock then
		return paint or ROCK -- 가파른 곳과 물가는 눈이 쌓이지 않음
	end
	local cover = getCover(x, z)
	if cover == GRASS and isOnRockMountain(x, z) then
		return paint or SNOW -- 바위산은 꼭대기에도 풀이 나지 않음
	end
	if paint and (cover == SNOW or (cover == GRASS and ROCKY[paint])) then
		return paint -- 칠한 바위에는 풀이 나지 않음
	end
	return cover -- 밭은 칠한 바닥보다 위
end

-- 에디터로 만든 물의 수면 높이. 물이 없는 곳이면 nil. height: 그 자리의 땅 높이
local function getWaterLevel(x: number, z: number, height: number): number?
	for _, area in terrainAreas do
		if area.Level and height < area.Level and isInBox(area, x, z) and getDepth(area, x, z) > 0 then
			return area.Level
		end
	end
	return nil
end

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
local PLANT = Vector3.new(-62, 4, -47) -- 발전소 건물(46 x 32)의 자리 (Frame 기준. Y 는 하류 얼음에서 잰 높이)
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
	for _, clearing in clearings do -- 산기슭의 평평한 자리를 막지 않게
		local clearX, clearZ = x - clearing.X, z - clearing.Z
		if math.abs(clearX) < 230 and math.abs(clearZ) < 230 then
			scale *= smooth(90, 230, math.sqrt(clearX * clearX + clearZ * clearZ))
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
-- 절벽의 모양을 정함. 섬 가운데에서 방사형으로 보아 가운데 쪽 테두리가 위, 바깥쪽이 아래
--   윗면은 위쪽 테두리의 땅을 그대로 잇되, 아래쪽 땅보다 Cliff.Height 만큼도 높지 않은 곳은 그만큼 올림
--   올린 곳은 절벽 뒤(섬 가운데 쪽)의 땅도 함께 올라와 완만하게 이어지고, 절벽의 양 끝으로 갈수록 덜 올림
local getSurface: (x: number, z: number, skip: any?) -> (number, boolean, number, boolean)
local function planCliff(area: TerrainArea): CliffPlan
	local config, corners, count = TerrainConfig.Cliff, area.Corners, #area.Corners
	local center = Vector2.new(CENTER.X, CENTER.Z)
	local turn, around = 0, 0
	local lengths, isUpper = {}, {}
	for i, from in corners do
		local to = corners[i % count + 1]
		turn += (from - corners[1]):Cross(to - corners[1])
		lengths[i] = (to - from).Magnitude
		around += lengths[i]
	end
	for i, from in corners do
		local side = corners[i % count + 1] - from
		local outward = Vector2.new(side.Y, -side.X) * (if turn > 0 then 1 else -1)
		local toCenter = center - (from + side / 2)
		isUpper[i] = outward:Dot(toCenter) > -0.15 * outward.Magnitude * toCenter.Magnitude
	end

	local spacing = math.max(8, around / 200)
	local points: { CliffPoint } = {}
	local highest = 0
	for i, from in corners do
		local side = corners[i % count + 1] - from
		if lengths[i] < 0.01 then
			continue
		end
		-- 이어진 위쪽 테두리에서 이 변의 앞과 뒤로 남은 길이 (양 끝으로 갈수록 덜 올리려고)
		local before, after = 0, 0
		if isUpper[i] then
			for back = 1, count - 1 do
				local j = (i - 1 - back) % count + 1
				if not isUpper[j] then
					break
				end
				before += lengths[j]
			end
			for ahead = 1, count - 1 do
				local j = (i - 1 + ahead) % count + 1
				if not isUpper[j] then
					break
				end
				after += lengths[j]
			end
		end
		local fade = math.min(config.Fade, (before + lengths[i] + after) * 0.35)
		local steps = math.ceil(lengths[i] / spacing)
		for step = 1, steps do
			local t = (step - 0.5) / steps
			local point = from + side * t
			if not isUpper[i] then
				table.insert(points, { X = point.X, Z = point.Y, Y = nil, Raise = 0 })
				continue
			end
			-- 섬 바깥쪽으로 곧장 나아가 영역을 벗어나는 곳이 절벽 아래
			local away = point - center
			away = if away.Magnitude > 0.01 then away.Unit else Vector2.xAxis
			local across = math.huge
			for j, start in corners do
				local other = corners[j % count + 1] - start
				local cross = away:Cross(other)
				if j ~= i and math.abs(cross) > 1e-6 then
					local distance, along = (start - point):Cross(other) / cross, (start - point):Cross(away) / cross
					if distance > 0 and along >= 0 and along <= 1 then
						across = math.min(across, distance)
					end
				end
			end
			local height = (getSurface(point.X, point.Y, "Base"))
			local raise = 0
			if across < math.huge then
				local below = point + away * across
				raise = math.max(0, (getSurface(below.X, below.Y, "Base")) + config.Height - height)
					* smooth(0, fade, math.min(before + lengths[i] * t, after + lengths[i] * (1 - t)))
			end
			highest = math.max(highest, raise)
			table.insert(points, { X = point.X, Z = point.Y, Y = height + raise, Raise = raise })
		end
	end
	return { IsUpper = isUpper, Points = points, Reach = if highest > 0.5 then highest * config.BackSlope else 0 }
end

local function getPlan(area: TerrainArea): CliffPlan
	local plan = area.Plan
	if not plan then
		plan = planCliff(area)
		area.Plan = plan
	end
	return plan :: CliffPlan
end

-- 영역 바깥으로 땅이 바뀌는 거리
local function getReach(area: TerrainArea): number
	return if area.Kind == "Cliff" then getPlan(area).Reach else 0
end

-- 절벽 윗면의 높이: 위쪽 테두리의 높이를 가까운 곳일수록 크게 쳐서 이어 붙임
local function getCliffTop(plan: CliffPlan, x: number, z: number): number
	local total, sum = 0, 0
	for _, point in plan.Points do
		if point.Y then
			local weight = 1 / ((point.X - x) ^ 2 + (point.Z - z) ^ 2 + 1) ^ 1.5
			total += weight
			sum += weight * point.Y
		end
	end
	return if total > 0 then sum / total else -math.huge
end

-- 절벽 바깥의 땅이 절벽을 따라 올라오는 높이. 위쪽 테두리에 가까운 곳만 올라옴. depth: getDepth 의 값 (0 이하)
local function getRaise(area: TerrainArea, x: number, z: number, depth: number): number
	local reach = getReach(area)
	if -depth >= reach then
		return 0
	end
	local total, sum = 0, 0
	for _, point in getPlan(area).Points do
		local weight = 1 / ((point.X - x) ^ 2 + (point.Z - z) ^ 2 + 16) ^ 4
		total += weight
		sum += weight * point.Raise
	end
	return sum / total * (1 - smooth(0, reach, -depth))
end

-- 절벽의 아래쪽 테두리까지의 거리 (여기서 뚝 떨어짐)
local function getFaceDistance(area: TerrainArea, x: number, z: number): number
	local isUpper, nearest, spot = getPlan(area).IsUpper, math.huge, Vector2.new(x, z)
	for i, from in area.Corners do
		if not isUpper[i] then
			local side = area.Corners[i % #area.Corners + 1] - from
			local t = math.clamp((spot - from):Dot(side) / math.max(side:Dot(side), 1e-6), 0, 1)
			nearest = math.min(nearest, (from + side * t - spot).Magnitude)
		end
	end
	return nearest
end

-- skip: 이 지형 영역은 없는 것으로 치고 계산 (true 면 모두, "Base" 면 에디터로 놓은 건물 자리까지 모두)
function getSurface(x: number, z: number, skip: any?): (number, boolean, number, boolean)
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
			hillScale = math.min(hillScale, smooth(1.05, 1.5, distance)) -- 산기슭의 평평한 자리를 언덕이 막지 않게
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

	-- 눈밭의 완만한 굴곡 (큰 물결 + 작은 물결). 비행기 잔해와 산기슭만 평평하게
	local drift = math.noise(x / 120, z / 120, SEED + 60) * Config.Drift.Large + math.noise(x / 38, z / 38, SEED + 80) * Config.Drift.Small
	local wreckZ = z - math.clamp(z, -45, 50)
	height += drift * hillScale * smooth(40, 80, math.sqrt(x * x + wreckZ * wreckZ))
	height += base

	-- 산기슭의 평평한 자리
	for _, clearing in clearings do
		local dx, dz = x - clearing.X, z - clearing.Z
		if math.abs(dx) < 120 and math.abs(dz) < 120 then
			height = clearing.Y + (height - clearing.Y) * smooth(35, 120, math.sqrt(dx * dx + dz * dz))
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
				local fallen = if step.Kind == "Dam" then smooth(0, 10, along) else smooth(3.5, 8, along) -- 폭포는 얼음 기둥(RiverBuilder) 바로 뒤에서 떨어짐
				ice = math.min(ice, top - step.Drop * fallen)
			end
			if step.Kind == "Dam" then
				dam, damSide, damAlong = step, side, along
			end
		end
	end
	local bank = 40 + math.max(0, base + ICE_LEVEL - ice) * 3 -- 땅을 깊이 깎은 곳일수록 물가의 비탈을 넓게
	local shoreline = Config.Bank
	bank = math.max(bank, math.min(shoreline.MaxWidth, (height - ice) * shoreline.Slope)) -- 물가의 땅이 높을수록 비탈을 넓게 해서 완만하게
	height += math.max(0, ice + shoreline.Drop - height) * (1 - smooth(bank, bank + 80, water)) -- 물가의 땅이 얼음보다 낮아지지 않게
	local isIce = water < 0
	if isIce then
		height = ice
	elseif water < bank then
		local lip = math.min(shoreline.Lip, height - ice) -- 얼음과 만나는 곳은 일정한 각도의 둑이고, 그 위부터 완만하게 올라감
		local lipWidth = lip / SHORE_RISE
		height = if water < lipWidth then ice + water * SHORE_RISE else ice + lip + (height - ice - lip) * smooth(lipWidth, bank, water)
	end

	-- 댐 둘레: 발전소가 설 평평한 자리와, 댐 윗길의 양 끝이 닿는 둑
	if dam and not isIce then
		local plant = dam.Frame.Y - dam.Drop + PLANT.Y
		local away = math.sqrt((damSide + PLANT.X) ^ 2 + (damAlong + PLANT.Z) ^ 2)
		height += (plant - height) * (1 - smooth(31, 60, away)) * smooth(0, 8, water)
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

	-- 맵 에디터로 만든 물과 절벽
	if skip ~= true and skip ~= "Base" then
		local ground = height -- 물과 절벽이 없을 때의 땅
		for _, area in terrainAreas do
			if area.Material or area == skip then
				continue
			end
			local reach = getReach(area)
			if x < area.Low.X - reach or x > area.High.X + reach or z < area.Low.Y - reach or z > area.High.Y + reach then
				continue
			end
			local depth = getDepth(area, x, z)
			if depth <= 0 then -- 절벽 뒤에서 함께 올라오는 땅. 강과 호수, 바다 가까이에서는 덜 올라옴
				if -depth < reach and not isIce then
					height = math.max(height, ground + getRaise(area, x, z, depth) * smooth(0, 40, water) * smooth(20, 60, inland))
				end
				continue
			end
			if area.Level then -- 물: 수면보다 아래로 파냄
				local bed = math.max(area.Level - TerrainConfig.Water.Depth, BOTTOM + 2)
				local steep = math.max(SHORE_RISE, (height - area.Level + 3) / area.Edge) -- 일정한 각도로 내려감. 좁은 영역은 가운데에 물이 차도록 더 가파르게
				height = math.min(height, math.max(bed, height - depth * steep))
			elseif area.Kind == "Cliff" then
				local rise = smooth(0, area.Edge * (1 + 0.5 * math.noise(x / 14, z / 14, SEED + 260)), getFaceDistance(area, x, z))
				local lift = math.max(0, getCliffTop(getPlan(area), x, z) - ground)
				height = math.max(height, ground + lift * rise)
				isRock = isRock or (lift > 3 and rise > 0.02 and rise < 0.98)
			elseif area.Kind == "RockMountain" then -- 바위산: 그린 모양 전체가 솟음
				local rise = smooth(0, area.Edge * (1 + 0.5 * math.noise(x / 14, z / 14, SEED + 260)), depth)
				height += TerrainConfig.RockMountain.Height * rise
				isRock = isRock or (rise > 0.02 and rise < 0.98)
			end
		end
	end

	-- 맵 에디터로 놓은 건물 자리. 여러 자리가 겹치면 가까운 쪽을 훨씬 크게 쳐서 섞음 (자기 자리 안에서는 거의 자기 높이)
	local strongest, total, sum = 0, 0, 0
	for _, pad in if skip == "Base" then {} else pads do
		local dx, dz = x - pad.X, z - pad.Z
		local reach = pad.Radius + PAD_EDGE
		if math.abs(dx) < reach and math.abs(dz) < reach then
			local near = 1 - smooth(pad.Radius, reach, math.sqrt(dx * dx + dz * dz))
			local weight = near / (1.001 - near)
			strongest = math.max(strongest, near)
			total += weight
			sum += weight * pad.Y
		end
	end
	if total > 0 then
		height += (sum / total - height) * strongest
	end
	return height, isIce, inland, isRock
end

-- =========================================================================
-- 동굴 (맵 에디터로 놓은 것만 있음)
-- =========================================================================
-- 입구(CaveMouth): 비탈이나 절벽을 조금 파낸 자리. 동굴(Cave): 다각형으로 그린 방. 둘은 가까운 것끼리 길로 저절로 이어짐 (rebuildCaves)
--   동굴의 바닥은 이어진 입구의 높이와 같음. 이어진 입구가 없는 동굴은 파지 않고 기다림
local CaveConfig = TerrainConfig.Cave
export type CaveMouth = {
	Id: string, X: number, Y: number, Z: number, Turn: number, -- 앞(-Z)이 바깥쪽
	Face: number, -- 입구에서 안쪽으로 이만큼 들어가면 머리 위가 땅으로 덮임
	IsLinked: boolean, Problem: string?,
}
type CaveSpot = { X: number, Z: number, Ground: number } -- 동굴 안의 자리와 그 위의 땅 높이
export type Cave = {
	Id: string, X: number, Z: number, Turn: number, Values: { number }, Area: TerrainArea,
	Floor: number?, -- 바닥 높이. 이어진 입구가 없으면 nil
	Spots: { CaveSpot }, Problem: string?,
}
local mouths: { CaveMouth } = {}
local caves: { Cave } = {}
local mouthCount, caveCount = 0, 0
local caveLinks: { { number } } = {} -- 이어진 길의 양 끝 { x1, z1, x2, z2 } (지도에 그림)

-- 땅속에서 파낼 모양. Room 은 Area 의 다각형, Mouth 와 Tunnel 은 From → To 를 잇는 둥근 길
type Hollow = { Kind: string, Low: Vector2, High: Vector2, From: Vector3, To: Vector3, Sway: number, Area: TerrainArea? }
local hollows: { [string]: Hollow } = {} -- 모양을 적은 글자 → 모양 (무엇이 바뀌었는지 비교하려고)
local HOLLOW_EDGE = 6 -- 파낸 곳의 벽에서 얼음을 입히는 두께

-- 입구에서 안쪽으로 들어가는 방향
local function getInward(turn: number): Vector3
	return Vector3.new(math.sin(math.rad(turn)), 0, math.cos(math.rad(turn)))
end

-- 벽까지의 거리(안쪽이면 양수), 바닥 높이, 천장까지의 높이
local function measureHollow(hollow: Hollow, x: number, z: number): (number, number, number)
	if hollow.Area then
		local wobble = math.noise(x / 11, z / 11, SEED + 300)
		local edge = getDepth(hollow.Area, x, z) + wobble * 2 -- 벽을 자연스럽게 들쭉날쭉하게
		local rise = math.sqrt(math.clamp(edge / hollow.Area.Edge, 0, 1)) -- 벽에서 가운데로 갈수록 둥글게 높아짐
		return edge, hollow.From.Y, CaveConfig.RoomHeight * rise * (0.92 + 0.16 * wobble)
	end
	local pathX, pathZ = hollow.To.X - hollow.From.X, hollow.To.Z - hollow.From.Z
	local length = math.max(0.01, math.sqrt(pathX * pathX + pathZ * pathZ))
	local t = math.clamp(((x - hollow.From.X) * pathX + (z - hollow.From.Z) * pathZ) / (length * length), 0, 1)
	local sway = math.sin(t * math.pi * 2) * hollow.Sway -- 살짝 구불구불하게
	local dx = x - hollow.From.X - pathX * t + pathZ / length * sway
	local dz = z - hollow.From.Z - pathZ * t - pathX / length * sway
	local radius, distance = CaveConfig.TunnelRadius, math.sqrt(dx * dx + dz * dz)
	local height = if distance < radius then CaveConfig.TunnelHeight * math.sqrt(1 - (distance / radius) ^ 2) else 0
	return radius - distance, hollow.From.Y + (hollow.To.Y - hollow.From.Y) * t, height
end

-- 네모(lowX ~ highX, lowZ ~ highZ)에 닿을 수 있는 모양들
local function findHollows(lowX: number, lowZ: number, highX: number, highZ: number): { Hollow }
	local found = {}
	for _, hollow in hollows do
		if highX > hollow.Low.X and lowX < hollow.High.X and highZ > hollow.Low.Y and lowZ < hollow.High.Y then
			table.insert(found, hollow)
		end
	end
	return found
end

-- (x, z)에서 파낸 곳의 바닥과 천장 높이 (파내지 않은 곳이면 nil). ground: 그 자리의 땅 높이, list: 확인할 모양들
--   셋째 값: 위가 덮이지 않고 하늘까지 뚫린 입구 앞의 길인지. 나머지: 얼음벽을 입힐 높이의 범위 (없으면 nil)
local function getHollow(x: number, z: number, ground: number, list: { Hollow }): (number?, number?, boolean, number?, number?)
	local floor: number?, ceiling = nil, -math.huge
	local isMouth = false
	local iceLow: number?, iceHigh = nil, -math.huge
	for _, hollow in list do
		if x < hollow.Low.X or x > hollow.High.X or z < hollow.Low.Y or z > hollow.High.Y then
			continue
		end
		local edge, y, height = measureHollow(hollow, x, z)
		if edge > 0 and height > 1 then
			floor, ceiling = math.min(floor or math.huge, y), math.max(ceiling, y + height)
			isMouth = isMouth or hollow.Kind == "Mouth"
		end
		if hollow.Area and edge > -HOLLOW_EDGE then
			iceLow = math.min(iceLow or math.huge, y)
			iceHigh = math.max(iceHigh, y + (if edge > 0 then height + HOLLOW_EDGE else CaveConfig.RoomHeight))
		end
	end
	local iceTop = if iceLow then math.min(iceHigh, ground - 3) else nil -- 땅의 겉은 눈 그대로
	if not floor or ground <= floor + 0.5 then
		return nil, nil, false, iceLow, iceTop
	end
	local limit = ground - CaveConfig.Roof -- 천장 위에 남겨 둘 땅
	if isMouth and limit - floor < CaveConfig.MinHeight then
		return floor, math.huge, true, nil, nil
	end
	ceiling = math.min(ceiling, limit)
	if ceiling - floor < 2 then
		return nil, nil, false, iceLow, iceTop
	end
	return floor, ceiling, false, iceLow, iceTop
end

-- 위가 뚫린 입구 앞의 길인지
local function isCaveOpening(x: number, z: number): boolean
	local list = findHollows(x, z, x, z)
	if #list == 0 then
		return false
	end
	local _, _, isOpening = getHollow(x, z, (getSurface(x, z)), list)
	return isOpening
end
LandscapeBuilder.IsCaveOpening = isCaveOpening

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

-- 빛나는 얼음 수정: 길에는 양옆에 번갈아, 방에는 서로 떨어뜨려 흩어 놓음. 부를 때마다 모두 새로 만듦
local crystalFolder: Folder? = nil
local crystalSpots: { Vector3 } = {}
local function buildCrystals(parent: Instance?)
	if not crystalFolder then
		if not parent then
			return -- 섬을 아직 만드는 중. 다 만들면 Build 가 부름
		end
		local folder = Instance.new("Folder")
		folder.Name = "CaveCrystals"
		folder.Parent = parent
		crystalFolder = folder
	end
	local folder = crystalFolder :: Folder
	folder:ClearAllChildren()
	table.clear(crystalSpots)
	local function place(position: Vector3)
		table.insert(crystalSpots, position)
		makeCrystal(position, folder)
	end
	for _, hollow in hollows do
		if hollow.Kind == "Tunnel" then
			local path = hollow.To - hollow.From
			local flat = path * Vector3.new(1, 0, 1)
			local count = math.floor(flat.Magnitude / CaveConfig.CrystalSpacing)
			for i = 1, count do
				local t = i / (count + 1)
				local across = Vector3.new(-flat.Unit.Z, 0, flat.Unit.X)
				place(hollow.From + path * t + across * (math.sin(t * math.pi * 2) * hollow.Sway + (if i % 2 == 0 then 1 else -1) * CaveConfig.TunnelRadius * 0.6))
			end
		end
	end
	for _, cave in caves do
		local floor, count = cave.Floor, 0
		if not floor then
			continue
		end
		local spots = table.clone(cave.Spots)
		Random.new(#spots):Shuffle(spots)
		for _, spot in spots do
			local position = Vector3.new(spot.X, floor, spot.Z)
			local isGood = spot.Ground - floor >= CaveConfig.MinHeight + CaveConfig.Roof
			for _, other in crystalSpots do
				isGood = isGood and ((other - position) * Vector3.new(1, 0, 1)).Magnitude > CaveConfig.CrystalSpacing * 0.6
			end
			if isGood then
				place(position)
				count += 1
				if count >= CaveConfig.MaxCrystals then
					break
				end
			end
		end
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
-- cells: 한 변의 칸 수
local function fillChunk(x0: number, z0: number, cells: number)
	-- 높이를 먼저 계산 (옆 칸과의 경사를 보려고 한 줄 더)
	local heights, ices, inlands, rocks, levels = {}, {}, {}, {}, {} -- levels: 에디터로 만든 물의 수면 (없으면 false)
	local highest, lowest = 0, math.huge
	for ix = 1, cells + 1 do
		local row, iceRow, inlandRow = table.create(cells + 1, 0), table.create(cells + 1, false), table.create(cells + 1, 0)
		local rockRow, levelRow = table.create(cells + 1, false), table.create(cells + 1, false :: any)
		for iz = 1, cells + 1 do
			local x, z = x0 + (ix - 0.5) * VOXEL, z0 + (iz - 0.5) * VOXEL
			local height, isIce, inland, isRock = getSurface(x, z)
			local level = getWaterLevel(x, z, height)
			if level then
				levelRow[iz] = level
				highest = math.max(highest, level)
			end
			row[iz], iceRow[iz], inlandRow[iz], rockRow[iz] = height, isIce, inland, isRock
			highest, lowest = math.max(highest, height), math.min(lowest, height)
		end
		heights[ix], ices[ix], inlands[ix], rocks[ix], levels[ix] = row, iceRow, inlandRow, rockRow, levelRow
	end

	-- 이 조각에 닿는 동굴. 바닥까지 한 칸씩 따지도록 lowest 에 넣음
	local near = findHollows(x0, z0, x0 + cells * VOXEL, z0 + cells * VOXEL)
	for _, hollow in near do
		lowest = math.min(lowest, hollow.From.Y, hollow.To.Y)
	end

	-- 깊은 속은 모두 바위라서 한 번에 채우고(빠름), 칸마다 따지는 것은 그 위(bottom)부터
	local deep = math.max(0, math.floor((lowest - surfaceLift - 16 - BOTTOM) / VOXEL))
	local bottom = BOTTOM + deep * VOXEL
	if deep > 0 then
		local size = Vector3.new(cells, deep, cells) * VOXEL
		workspace.Terrain:FillBlock(CFrame.new(Vector3.new(x0, BOTTOM, z0) + size / 2), size, ROCK)
	end
	local layers = math.ceil((highest - surfaceLift - bottom) / VOXEL) + 1
	local materials, occupancy = table.create(cells), table.create(cells)
	for ix = 1, cells do
		local materialX, occupancyX = table.create(layers), table.create(layers)
		for iy = 1, layers do
			materialX[iy], occupancyX[iy] = table.create(cells, AIR), table.create(cells, 0)
		end
		for iz = 1, cells do
			local height = heights[ix][iz]
			local filled = height - surfaceLift -- 실제로 채우는 높이
			local steep = math.max(math.abs(heights[ix + 1][iz] - height), math.abs(heights[ix][iz + 1] - height)) / VOXEL
			local top = getTop(x0 + (ix - 0.5) * VOXEL, z0 + (iz - 0.5) * VOXEL, steep, ices[ix][iz], inlands[ix][iz], rocks[ix][iz])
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
			local level = levels[ix][iz]
			if level then -- 에디터로 만든 물 (수면은 항상 칸의 경계)
				for iy = 1, (level - bottom) / VOXEL do
					if occupancyX[iy][iz] < 0.5 then
						materialX[iy][iz], occupancyX[iy][iz] = WATER, 1
					end
				end
			end
			if #near > 0 then -- 동굴 파내기
				local floor, ceiling, _, iceLow, iceHigh = getHollow(x0 + (ix - 0.5) * VOXEL, z0 + (iz - 0.5) * VOXEL, height, near)
				if iceLow and iceHigh then -- 방의 벽과 천장은 얼음
					for iy = 1, layers do
						local y = bottom + (iy - 1) * VOXEL
						if occupancyX[iy][iz] > 0 and materialX[iy][iz] ~= WATER and y + VOXEL > iceLow and y + VOXEL <= iceHigh then
							materialX[iy][iz] = Enum.Material.Glacier
						end
					end
				end
				if floor and ceiling then
					local low, high = floor - surfaceLift, ceiling + surfaceLift
					for iy = 1, layers do
						local y = bottom + (iy - 1) * VOXEL
						local gap = math.clamp(math.min(high, y + VOXEL) - math.max(low, y), 0, VOXEL) / VOXEL
						if gap > 0 then
							occupancyX[iy][iz] = math.min(occupancyX[iy][iz], 1 - gap)
						end
						if occupancyX[iy][iz] <= 0.01 then
							materialX[iy][iz], occupancyX[iy][iz] = AIR, 0
						elseif y < low and y >= low - VOXEL * 2 then
							materialX[iy][iz] = SNOW -- 바닥
						end
					end
				end
			end
		end
		materials[ix], occupancy[ix] = materialX, occupancyX
	end
	local from = Vector3.new(x0, bottom, z0)
	local region = Region3.new(from, from + Vector3.new(cells, layers, cells) * VOXEL)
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

-- 실제로 만들어진 땅(바다면 밑바닥)의 자리와 물의 깊이. 물이 없으면 깊이는 0, 지형이 아직 없으면 nil
local function probeShore(x: number, z: number): (Vector3?, number)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local from, down = Vector3.new(x, 400, z), Vector3.new(0, -600, 0)
	local top = workspace:Raycast(from, down, params)
	if not top or top.Material ~= WATER then
		return if top then top.Position else nil, 0
	end
	params.IgnoreWater = true
	local bed = workspace:Raycast(from, down, params)
	return if bed then bed.Position else nil, if bed then top.Position.Y - bed.Position.Y else math.huge
end

-- 섬 가운데에서 angle 방향의 해안. offset: 해안선에서 바다 쪽으로 떨어진 거리 (음수면 육지 쪽). 돌려주는 값은 probeShore 와 같음
function LandscapeBuilder.GetShore(angle: number, offset: number): (Vector3?, number)
	local point = getCoastPoint(angle, offset)
	return probeShore(point.X, point.Z)
end

-- 바닷가를 따라 두르는 보이지 않는 벽. 사람은 발목이 잠기는 곳까지만 갈 수 있음
-- 처음에는 해안선을 계산해서 세우고, 지형을 다 만든 뒤 fitSeaWall 이 실제 물의 깊이에 맞춰 옮김
local WALL_COUNT, WALL_THICK = 800, 4
local seaWalls: { Part } = {}
local function placeSeaWalls(points: { Vector3 }) -- points: 벽의 안쪽 면이 지나는 자리
	for i, wall in seaWalls do
		local from, to = points[i], points[i % WALL_COUNT + 1]
		local frame = CFrame.lookAt((from + to) / 2, to)
		local outward = if frame.RightVector:Dot(frame.Position - Vector3.new(CENTER.X, 0, CENTER.Z)) > 0 then 1 else -1
		wall.Size = Vector3.new(WALL_THICK, 260, (to - from).Magnitude + 1)
		wall.CFrame = frame * CFrame.new(outward * WALL_THICK / 2, 110, 0)
	end
end

local function buildSeaWall(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "SeaWall"
	local points = table.create(WALL_COUNT)
	for i = 1, WALL_COUNT do
		points[i] = getCoastPoint(i / WALL_COUNT * math.pi * 2, 1)
		local wall = Instance.new("Part")
		wall.Name = "SeaWall"
		wall.Anchored = true
		wall.Transparency = 1
		wall.CanTouch = false
		wall.CastShadow = false
		wall.Parent = folder
		seaWalls[i] = wall
	end
	placeSeaWalls(points)
	folder.Parent = parent
end

-- 벽을 물이 발목(World.Coast.Ankle)보다 깊어지기 바로 앞으로 옮김
local function fitSeaWall(rest: () -> ())
	local points = table.create(WALL_COUNT)
	for i = 1, WALL_COUNT do
		local angle = i / WALL_COUNT * math.pi * 2
		local direction = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local start = getCoastPoint(angle, -4) -- 육지에서 시작해 바다 쪽으로 조금씩 나아감
		local last = start
		for step = 0, 28 do
			local point = start + direction * step * 0.5
			local ground, depth = probeShore(point.X, point.Z)
			if not ground or depth > GameConfig.World.Coast.Ankle then
				break
			end
			last = point
		end
		points[i] = last
		rest()
	end
	placeSeaWalls(points)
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

-- 돌이 많은 자리: 벼랑이나 가파른 비탈의 바로 아래(Foot)와 바위가 드러난 땅(Rock). 지형을 다 만든 뒤 한 번 찾아 둠
--   맵 에디터로 지형을 바꾸면 다음에 게임을 시작할 때 새로 찾음
type RockSpots = { Foot: { Vector2 }, Rock: { Vector2 } }
local rockSpots: RockSpots? = nil
local function findRockSpots(rest: () -> ()): RockSpots
	local STEP = 16 -- 이 간격으로 섬 전체를 살핌 (스터드)
	local rise = GameConfig.Stones.Island.FootRise
	local spots: RockSpots = { Foot = {}, Rock = {} }
	local count = math.ceil(GameConfig.World.Size / STEP)
	local x0, z0 = CENTER.X - GameConfig.World.Size / 2, CENTER.Z - GameConfig.World.Size / 2
	local heights = table.create(count)
	local isGround = table.create(count) -- 바다와 얼음이 아닌 땅
	for ix = 1, count do
		heights[ix], isGround[ix] = table.create(count, 0), table.create(count, false)
		for iz = 1, count do
			local x, z = x0 + ix * STEP, z0 + iz * STEP
			local height, isIce, inland, isRock = getSurface(x, z)
			heights[ix][iz] = height
			isGround[ix][iz] = not isIce and inland > 7
			if isGround[ix][iz] and (isRock or inland < 12) then -- getTop 이 바위로 칠하는 곳
				table.insert(spots.Rock, Vector2.new(x, z))
			end
			rest()
		end
	end
	for ix = 2, count - 1 do
		for iz = 2, count - 1 do
			if isGround[ix][iz] then
				local highest, lowest = -math.huge, math.huge
				for _, height in { heights[ix - 1][iz], heights[ix + 1][iz], heights[ix][iz - 1], heights[ix][iz + 1] } do
					highest, lowest = math.max(highest, height), math.min(lowest, height)
				end
				local own = heights[ix][iz]
				if highest - own > rise and own - lowest < rise / 2 then -- 한쪽은 가파르게 높고, 더 굴러 내려갈 곳은 없음
					table.insert(spots.Foot, Vector2.new(x0 + ix * STEP, z0 + iz * STEP))
				end
			end
		end
		rest()
	end
	for _, area in terrainAreas do -- 맵 에디터로 칠한 돌바닥과 바위 (좁을 수 있어서 촘촘하게)
		if area.Material == ROCK or area.Material == Enum.Material.Cobblestone then
			for x = area.Low.X, area.High.X, STEP / 2 do
				for z = area.Low.Y, area.High.Y, STEP / 2 do
					if getDepth(area, x, z) > 0 then
						table.insert(spots.Rock, Vector2.new(x, z))
					end
				end
				rest()
			end
		end
	end
	return spots
end

-- 돌이 많은 자리들. 아직 지형을 만드는 중이면 nil
function LandscapeBuilder.GetRockSpots(): RockSpots?
	return rockSpots
end

-- 지형 전체 만들기. 비행기 근처는 바로 만들고, 나머지는 오래 걸리므로 뒤에서 여러 프레임에 나눠 채움
-- alsoNear: 여기 둘레도 비행기 근처처럼 바로 만듦 (시작 지점을 옮겼을 때)
local rebuildCaves: () -> { Hollow } -- 아래(동굴 잇기)에서 채움
function LandscapeBuilder.Build(parent: Instance, alsoNear: Vector3?)
	local startedAt = os.clock()
	local terrain = workspace.Terrain
	terrain:SetMaterialColor(SNOW, Color3.fromRGB(232, 240, 248))
	terrain:SetMaterialColor(ROCK, Color3.fromRGB(98, 106, 118))
	terrain:SetMaterialColor(ICE, Color3.fromRGB(150, 200, 230))
	terrain:SetMaterialColor(GRASS, Color3.fromRGB(190, 160, 98)) -- 마른풀
	terrain:SetMaterialColor(SOIL, Color3.fromRGB(92, 68, 50)) -- 밭의 흙
	for _, floor in TerrainConfig.Floors do
		if floor.Color then
			terrain:SetMaterialColor(floor.Material, floor.Color)
		end
	end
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
	rebuildCaves() -- 저장된 동굴은 땅을 채울 때 함께 파냄
	local nextChunk = 1
	while chunks[nextChunk] and getDistance(chunks[nextChunk]) < NEAR do
		fillChunk(chunks[nextChunk].X, chunks[nextChunk].Z, CHUNK)
		nextChunk += 1
	end
	settle()
	task.spawn(function()
		for i = nextChunk, #chunks do
			fillChunk(chunks[i].X, chunks[i].Z, CHUNK)
			rest()
		end
		buildCrystals(parent)
		buildCliffRocks(rest)
		buildSpringRocks()
		fillOuterSea(rest)
		fitSeaWall(rest)
		print(string.format("[LandscapeBuilder] 지형 완성: 산 %d개, 동굴 %d개, 동굴 입구 %d개 (%.1f초)", #Config.Mountains, #caves, #mouths, os.clock() - startedAt))
		local spots = findRockSpots(rest)
		rockSpots = spots
		print(string.format("[LandscapeBuilder] 돌이 많은 자리: 벼랑 아래 %d곳, 바위 땅 %d곳", #spots.Foot, #spots.Rock))
	end)
end

-- 동굴 안의 무작위 바닥 자리. index 를 1씩 늘려 부르면 동굴마다 고르게 나뉨. 입구와 이어진 동굴이 없으면 nil
-- 동굴 바닥의 높이(Y)는 정해져 있어서, 아직 파는 중이어도 자리를 정할 수 있음
function LandscapeBuilder.GetCaveSpot(index: number): Vector3?
	local dug = {}
	for _, cave in caves do
		if cave.Floor then
			table.insert(dug, cave)
		end
	end
	if #dug == 0 then
		return nil
	end
	local cave = dug[(index - 1) % #dug + 1]
	local floor = cave.Floor :: number
	for _ = 1, 30 do -- 천장이 낮은 곳과 수정 바로 옆은 피함
		local spot = cave.Spots[math.random(#cave.Spots)]
		local position = Vector3.new(spot.X, floor, spot.Z)
		local isGood = spot.Ground - floor >= CaveConfig.MinHeight + CaveConfig.Roof
		for _, crystal in crystalSpots do
			isGood = isGood and (crystal - position).Magnitude > 3
		end
		if isGood then
			return position
		end
	end
	return nil
end

-- (x, z)가 파 놓은 동굴 안이고 설 만한 높이가 있으면 그 바닥의 높이, 아니면 nil (입구와 길은 포함하지 않음)
function LandscapeBuilder.GetCaveFloor(x: number, z: number): number?
	for _, cave in caves do
		if cave.Floor and getDepth(cave.Area, x, z) > 3 then
			local floor, ceiling, isOpening = getHollow(x, z, (getSurface(x, z)), findHollows(x, z, x, z))
			return if floor and ceiling and not isOpening and ceiling - floor >= 6 then floor else nil
		end
	end
	return nil
end

-- 동굴 안(피난처)인지. 입구 앞의 지붕 없는 길은 포함하지 않음
function LandscapeBuilder.IsInCave(position: Vector3): boolean
	local list = findHollows(position.X, position.Z, position.X, position.Z)
	if #list == 0 then
		return false
	end
	local floor, ceiling, isOpening = getHollow(position.X, position.Z, (getSurface(position.X, position.Z)), list)
	return floor ~= nil and ceiling ~= nil and not isOpening and position.Y > floor - 1 and position.Y < ceiling + 2
end

-- 동굴 입구의 자리들 (곰이 생기는 자리)
function LandscapeBuilder.GetCaveEntrances(): { Vector3 }
	local entrances = {}
	for _, mouth in mouths do
		table.insert(entrances, Vector3.new(mouth.X, mouth.Y, mouth.Z))
	end
	return entrances
end

-- 해안에서 안쪽으로 들어온 거리 (음수면 바다, 섬 안쪽 깊은 곳은 모두 1000)
function LandscapeBuilder.GetInland(x: number, z: number): number
	return getInland(x, z)
end

-- 나무가 자라지 않는 해안 가까운 곳인지
function LandscapeBuilder.IsNearShore(x: number, z: number): boolean
	return getInland(x, z) < GameConfig.World.TreelessShore
end

-- 계산한 땅 높이 (아직 지형을 채우지 않은 곳도 알 수 있음)
LandscapeBuilder.SeaLevel = SEA_LEVEL
function LandscapeBuilder.GetHeight(x: number, z: number): number
	return (getSurface(x, z))
end

-- 호수·강의 얼음이나 맵 에디터로 그린 물의 높이. 땅이나 바다면 nil
function LandscapeBuilder.GetLakeLevel(x: number, z: number): number?
	local height, isIce, inland = getSurface(x, z)
	return getWaterLevel(x, z, height) or (if isIce and inland > 0 then height else nil)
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

-- 맵 에디터 ------------------------------------------------------------------
-- 건물 자리의 둘레 지형을 다시 채움
local function refill(pad: Pad)
	local half = pad.Radius + PAD_EDGE + VOXEL
	local x0, z0 = math.floor((pad.X - half) / VOXEL) * VOXEL, math.floor((pad.Z - half) / VOXEL) * VOXEL
	local cells = math.ceil(half * 2 / VOXEL) + 1
	local size = Vector3.new(cells * VOXEL, 400, cells * VOXEL)
	workspace.Terrain:FillBlock(CFrame.new(Vector3.new(x0, BOTTOM, z0) + size / 2), size, AIR) -- 땅이 낮아질 수도 있으므로 먼저 비움
	fillChunk(x0, z0, cells)
end

-- 이미 만든 땅에서 이 영역 안의 겉만 지금의 재질(getTop)로 다시 칠함. 땅의 모양은 그대로 둠
-- 오래 걸리는 일을 여러 프레임에 나눔: 돌려준 함수를 틈틈이 부르면, WORK_SECONDS 넘게 일했을 때만 한 프레임 쉼
local function newRest(): () -> ()
	local startedAt = os.clock()
	return function()
		if os.clock() - startedAt > WORK_SECONDS then
			task.wait()
			startedAt = os.clock()
		end
	end
end

local function repaintGround(area: any) -- GroundArea 또는 TerrainArea
	local rest = newRest()
	local x0, z0 = math.floor(area.Low.X / VOXEL), math.floor(area.Low.Y / VOXEL) -- 칸 단위
	local x1, z1 = math.ceil(area.High.X / VOXEL), math.ceil(area.High.Y / VOXEL)
	local reach = GameConfig.World.Size / 2 -- 지형을 만든 곳 바깥은 바다뿐이라 볼 필요가 없음
	x0, z0 = math.max(x0, math.floor((CENTER.X - reach) / VOXEL)), math.max(z0, math.floor((CENTER.Z - reach) / VOXEL))
	x1, z1 = math.min(x1, math.ceil((CENTER.X + reach) / VOXEL)), math.min(z1, math.ceil((CENTER.Z + reach) / VOXEL))
	for tileX = x0, x1 - 1, CHUNK do
		for tileZ = z0, z1 - 1, CHUNK do
			local cellsX, cellsZ = math.min(CHUNK, x1 - tileX), math.min(CHUNK, z1 - tileZ)
			local halfX, halfZ = cellsX * VOXEL / 2, cellsZ * VOXEL / 2
			if getDepth(area, tileX * VOXEL + halfX, tileZ * VOXEL + halfZ) < -math.sqrt(halfX * halfX + halfZ * halfZ) then
				continue -- 영역에 닿지 않는 조각
			end
			rest()
			local low, high = math.huge, -math.huge
			local heights, ices, inlands, rocks = {}, {}, {}, {}
			for ix = 1, cellsX + 1 do -- 옆 칸과의 경사를 보려고 한 줄 더
				heights[ix], ices[ix], inlands[ix], rocks[ix] = {}, {}, {}, {}
				for iz = 1, cellsZ + 1 do
					local height, isIce, inland, isRock = getSurface((tileX + ix - 0.5) * VOXEL, (tileZ + iz - 0.5) * VOXEL)
					heights[ix][iz], ices[ix][iz], inlands[ix][iz], rocks[ix][iz] = height, isIce, inland, isRock
					low, high = math.min(low, height), math.max(high, height)
				end
			end
			local bottom, top = math.max(BOTTOM, math.floor((low - 20) / VOXEL) * VOXEL), math.ceil((high + 8) / VOXEL) * VOXEL
			local region = Region3.new(Vector3.new(tileX * VOXEL, bottom, tileZ * VOXEL), Vector3.new((tileX + cellsX) * VOXEL, top, (tileZ + cellsZ) * VOXEL))
			local materials, occupancy = workspace.Terrain:ReadVoxels(region, VOXEL)
			for ix = 1, cellsX do
				for iz = 1, cellsZ do
					local x, z = (tileX + ix - 0.5) * VOXEL, (tileZ + iz - 0.5) * VOXEL
					if getDepth(area, x, z) <= 0 then
						continue
					end
					local height = heights[ix][iz]
					local steep = math.max(math.abs(heights[ix + 1][iz] - height), math.abs(heights[ix][iz + 1] - height)) / VOXEL
					local material = getTop(x, z, steep, ices[ix][iz], inlands[ix][iz], rocks[ix][iz])
					for iy = 1, #materials[ix] do
						local now, floor = materials[ix][iy][iz], bottom + (iy - 1) * VOXEL
						if now ~= AIR and now ~= WATER and height - floor <= 12 and floor < height + VOXEL then -- 깊은 속과 땅 위에 얹힌 바윗덩이는 그대로
							materials[ix][iy][iz] = material
						end
					end
				end
			end
			workspace.Terrain:WriteVoxels(region, VOXEL, materials, occupancy)
		end
	end
end

-- 맵 에디터로 밭을 놓거나 옮김. 저장된 밭처럼 처음부터 있던 것이면 이미 칠해져 있으므로 HasGround 로 확인하고 부름
function LandscapeBuilder.HasGround(id: string): boolean
	return groundAreas[id] ~= nil
end

function LandscapeBuilder.RemoveGround(id: string)
	local old = groundAreas[id]
	if old then
		groundAreas[id] = nil
		repaintGround(old)
	end
end

function LandscapeBuilder.SetGround(id: string, kind: string, x: number, z: number, turn: number, corners: { number })
	LandscapeBuilder.RemoveGround(id)
	repaintGround(addGroundArea(id, kind, x, z, turn, corners))
end

-- 지형 영역 (바닥 재질, 물, 절벽) ---------------------------------------------
function LandscapeBuilder.IsTerrainKind(kind: string): boolean
	return kind == "Water" or kind == "Cliff" or kind == "RockMountain" or TerrainConfig.Floors[kind] ~= nil
end

function LandscapeBuilder.GetTerrainAreas(): { TerrainArea }
	return terrainAreas
end

function LandscapeBuilder.GetTerrainArea(id: string): TerrainArea?
	for _, area in terrainAreas do
		if area.Id == id then
			return area
		end
	end
	return nil
end

-- 아직 놓지 않은 영역의 모양만 계산 (건물과 겹치는지 미리 확인할 때)
function LandscapeBuilder.PlanTerrain(kind: string, x: number, z: number, turn: number, values: { number }): TerrainArea
	return createTerrainArea("", kind, x, z, turn, values)
end

-- 영역의 테두리까지의 거리 (안쪽이면 양수, 바깥이면 음수)
function LandscapeBuilder.GetTerrainDepth(area: TerrainArea, x: number, z: number): number
	return getDepth(area, x, z)
end

-- 절벽을 따라 바깥의 땅이 올라오는 거리와, 그 자리에서 올라오는 높이 (절벽이 아니면 0)
function LandscapeBuilder.GetTerrainReach(area: TerrainArea): number
	return getReach(area)
end
function LandscapeBuilder.GetTerrainRaise(area: TerrainArea, x: number, z: number): number
	local depth = getDepth(area, x, z)
	return if depth > 0 then 0 else getRaise(area, x, z, depth)
end

-- 에디터로 만든 물 속인지
function LandscapeBuilder.IsWater(x: number, z: number): boolean
	return getWaterLevel(x, z, (getSurface(x, z))) ~= nil
end

-- 물가의 가장 낮은 땅과 가장 높은 땅. skip: 없는 것으로 칠 영역 (옮기기 전의 자기 자신)
local function getRim(area: TerrainArea, skip: TerrainArea?): (number, number)
	local low, high = math.huge, -math.huge
	for i, from in area.Corners do
		local to = area.Corners[i % #area.Corners + 1]
		local steps = math.max(1, math.ceil((to - from).Magnitude / VOXEL))
		for step = 1, steps do
			local point = from:Lerp(to, step / steps)
			local height = (getSurface(point.X, point.Y, skip))
			low, high = math.min(low, height), math.max(high, height)
		end
	end
	return low, high
end

-- 수면은 가장 낮은 물가보다 조금 아래. 물이 지형 칸의 경계까지만 차므로 칸에 맞춤
local function getLevel(low: number): number
	return math.floor((low - TerrainConfig.Water.Drop) / VOXEL) * VOXEL
end

-- 땅의 모양을 바꾼 영역의 둘레를 다시 채움. 영역에 닿는 작은 조각만 채워서, 움푹 들어간 곳의 온천 등은 건드리지 않음
local REFILL_CELLS = 8 -- 한 조각의 칸 수 (가로·세로)
local REFILL_REACH = REFILL_CELLS * VOXEL * math.sqrt(2) + VOXEL * 2 -- 채우는 땅이 영역에서 가장 멀리 벗어나는 거리
-- (x, z)가 가운데인 네모 조각의 땅이 이 영역 때문에 바뀌는지. half: 조각의 반 변
local function isTouched(area: TerrainArea, x: number, z: number, half: number): boolean
	local depth, far = getDepth(area, x, z), half * math.sqrt(2) + VOXEL * 2
	if depth >= -far then
		return true
	elseif -depth >= getReach(area) + far then
		return false
	end
	for ix = -1, 1 do
		for iz = -1, 1 do
			local px, pz = x + ix * half, z + iz * half
			if getRaise(area, px, pz, getDepth(area, px, pz)) > 0.05 then
				return true
			end
		end
	end
	return false
end

-- 네모(low ~ high) 안에서 isNeeded(조각의 가운데 x, z, 반 변) 인 조각만 비우고 다시 채움
local function refillTiles(low: Vector2, high: Vector2, isNeeded: (number, number, number) -> boolean)
	local rest = newRest()
	local x0, z0 = math.floor(low.X / VOXEL) - 1, math.floor(low.Y / VOXEL) - 1 -- 칸 단위
	local cellsX, cellsZ = math.ceil(high.X / VOXEL) + 1 - x0, math.ceil(high.Y / VOXEL) + 1 - z0
	local cells = math.min(REFILL_CELLS, cellsX, cellsZ)
	local size = Vector3.new(cells * VOXEL, 400, cells * VOXEL)
	for tileX = 0, cellsX - 1, cells do
		for tileZ = 0, cellsZ - 1, cells do
			-- 끝 조각은 안쪽으로 당겨서, 바깥(온천 등)을 건드리지 않게 함
			local from = Vector3.new((x0 + math.min(tileX, cellsX - cells)) * VOXEL, BOTTOM, (z0 + math.min(tileZ, cellsZ - cells)) * VOXEL)
			local half = cells * VOXEL / 2
			rest()
			if not isNeeded(from.X + half, from.Z + half, half) then
				continue
			end
			rest() -- 비우고 채우는 사이에는 쉬지 않음
			workspace.Terrain:FillBlock(CFrame.new(from + size / 2), size, AIR) -- 땅이 낮아질 수도 있으므로 먼저 비움
			fillChunk(from.X, from.Z, cells)
		end
	end
end

local function refillArea(area: TerrainArea)
	local reach = Vector2.one * getReach(area) -- 절벽 뒤에서 함께 올라오는 땅까지
	refillTiles(area.Low - reach, area.High + reach, function(x, z, half)
		return isTouched(area, x, z, half)
	end)
	settle()
end

-- 새로 파거나 없앤 동굴의 둘레를 다시 채움
local function refillHollows(changed: { Hollow })
	if #changed == 0 then
		return
	end
	for _, hollow in changed do
		refillTiles(hollow.Low, hollow.High, function(x, z, half)
			return (measureHollow(hollow, x, z)) > -(half * math.sqrt(2) + HOLLOW_EDGE + VOXEL)
		end)
	end
	buildCrystals()
	settle()
end

local function applyArea(area: TerrainArea)
	if area.Material then
		repaintGround(area)
	else
		refillArea(area)
	end
end

-- 새로 놓거나(id 가 nil) 옮김. 겹치는 순서는 그대로 둠
function LandscapeBuilder.SetTerrain(id: string?, kind: string, x: number, z: number, turn: number, values: { number }): TerrainArea
	local old = if id then LandscapeBuilder.GetTerrainArea(id) else nil
	if not old then
		terrainCount += 1
	end
	local area = createTerrainArea(if old then old.Id else "G" .. terrainCount, kind, x, z, turn, values)
	if kind == "Water" then
		area.Level = getLevel((getRim(area, old)))
	end
	if old then
		terrainAreas[table.find(terrainAreas, old) :: number] = area
		applyArea(old)
	else
		table.insert(terrainAreas, area)
	end
	local changed = if area.Material then {} else rebuildCaves() -- 위의 땅이 바뀌어 동굴 길이 이어지거나 끊길 수 있음
	applyArea(area)
	refillHollows(changed)
	return area
end

function LandscapeBuilder.RemoveTerrain(id: string)
	local old = LandscapeBuilder.GetTerrainArea(id)
	if old then
		table.remove(terrainAreas, table.find(terrainAreas, old) :: number)
		local changed = if old.Material then {} else rebuildCaves()
		applyArea(old)
		refillHollows(changed)
	end
end

-- 건물 자리의 땅을 원래대로 되돌림
function LandscapeBuilder.RemovePad(id: string)
	local old = pads[id]
	pads[id] = nil
	if old then
		refill(old)
	end
end

-- 건물이 설 땅을 평평하게 고름. 전에 있던 자리는 원래대로 되돌림. 돌려주는 값: 고른 땅의 높이
function LandscapeBuilder.MovePad(id: string, x: number, z: number, radius: number): number
	LandscapeBuilder.RemovePad(id)
	local pad = { X = x, Y = (getSurface(x, z)), Z = z, Radius = radius }
	pads[id] = pad
	refill(pad)
	return pad.Y
end

-- 이미 서 있는 건물의 땅을 지금 높이로 붙잡아 둠 (바로 옆에 다른 건물 자리를 고를 때 함께 깎이지 않게)
function LandscapeBuilder.KeepPad(id: string, position: Vector3, radius: number)
	local pad = { X = position.X, Y = position.Y, Z = position.Z, Radius = radius }
	pads[id] = pad
	refill(pad)
end

function LandscapeBuilder.HasPad(id: string): boolean
	return pads[id] ~= nil
end

-- 나무나 가구를 놓을 수 있는 땅인지 (바다와 얼음 위, 동굴 입구를 파낸 자리가 아님)
-- allowsIce: 얼어붙은 강과 호수 위도 되는지
function LandscapeBuilder.IsLand(x: number, z: number, allowsIce: boolean?): boolean
	local height, isIce, inland = getSurface(x, z)
	return (allowsIce or not isIce) and inland > 20 and not getWaterLevel(x, z, height) and not isCaveOpening(x, z)
end

-- 바위지대인지 (바위 땅, 가파른 비탈, 물가, 에디터로 칠한 바위와 돌바닥, 바위산 전체). 지형을 칠하는 것과 똑같이 칸마다 판정함
function LandscapeBuilder.IsRocky(x: number, z: number): boolean
	if isOnRockMountain(x, z) then
		return true
	end
	local cellX, cellZ = (math.floor(x / VOXEL) + 0.5) * VOXEL, (math.floor(z / VOXEL) + 0.5) * VOXEL
	local height, isIce, inland, isRock = getSurface(cellX, cellZ)
	local steep = math.max(math.abs(getSurface(cellX + VOXEL, cellZ) - height), math.abs(getSurface(cellX, cellZ + VOXEL) - height)) / VOXEL
	return ROCKY[getTop(cellX, cellZ, steep, isIce, inland, isRock)] == true
end

-- 지형을 따로 깎거나 쌓은 곳(등대 절벽, 온천, 댐과 폭포)에서 reach 안인지. 거기는 땅을 다시 채우면 망가짐
local function getCarvedProblem(point: Vector3, reach: number): string?
	local function isNear(position: Vector3, distance: number): boolean
		return ((position - point) * Vector3.new(1, 0, 1)).Magnitude < distance + reach
	end
	for _, site in coastSites do
		if site.Frame.Y > 0 and isNear(site.Frame.Position, 108) then
			return "등대 절벽과 너무 가까워요."
		end
	end
	for _, pool in springPools do
		if isNear(Vector3.new(pool.X, 0, pool.Z), pool.Radius * 1.2 + 12) then
			return "온천과 너무 가까워요."
		end
	end
	for _, step in riverSteps do
		if isNear(step.Frame.Position, if step.Kind == "Dam" then 110 else 30) then
			return "댐이나 폭포와 너무 가까워요."
		end
	end
	return nil
end

-- 비행기, 송신탑, 해변 시설, 다리에서 reach 안인지
local bridgeEnds: { Vector3 }? = nil -- 한 번만 계산 (다리는 옮길 수 없음)
local function getFacilityProblem(point: Vector3, reach: number): string?
	local flat = Vector3.new(1, 0, 1)
	if point.Magnitude < 60 + reach then
		return "비행기 자리는 바꿀 수 없어요. 바닥 재질만 칠할 수 있어요."
	elseif ((towerGround - point) * flat).Magnitude < tower.Flat + reach then
		return "송신탑과 너무 가까워요."
	end
	for _, site in coastSites do
		if ((site.Frame.Position - point) * flat).Magnitude < GameConfig.Coast.Radius + reach then
			return "해변 시설과 너무 가까워요."
		end
	end
	local ends = bridgeEnds
	if not ends then
		ends = {}
		for _, bridge in LandscapeBuilder.GetBridges() do
			table.insert(ends, bridge.From)
			table.insert(ends, bridge.To)
		end
		bridgeEnds = ends
	end
	for _, bridgeEnd in ends do
		if ((bridgeEnd - point) * flat).Magnitude < 20 + reach then
			return "다리와 너무 가까워요."
		end
	end
	return nil
end

-- 지형 영역을 놓을 수 없으면 까닭을 돌려줌. id: 옮기는 중인 것 (건물과 겹치는지는 MapEditService 가 확인)
function LandscapeBuilder.GetTerrainProblem(id: string?, kind: string, x: number, z: number, turn: number, values: { number }): string?
	local area = createTerrainArea("", kind, x, z, turn, values)
	local isOnLand = getInland(x, z) >= 0
	for _, corner in area.Corners do -- 움푹 들어간 모양은 가운데가 영역 밖일 수 있어서 꼭짓점도 봄
		isOnLand = isOnLand or getInland(corner.X, corner.Y) >= 0
	end
	if not isOnLand then
		return "바다에는 놓을 수 없어요."
	elseif TerrainConfig.Floors[kind] then
		return nil -- 재질만 바꾸는 것은 땅 어디에나
	end
	local old = if id then LandscapeBuilder.GetTerrainArea(id) else nil
	if area.Inner < TerrainConfig[kind].MinInner then
		return "영역이 너무 좁아요. 더 넓게 그려 주세요."
	end
	local reach = getReach(area)
	for _, other in terrainAreas do -- 물 옆의 땅이 나중에 낮아지면 물이 허공에 뜨므로, 물은 다른 물이나 절벽과 겹치지 않게
		local gap = VOXEL + reach + getReach(other)
		if other ~= old and not other.Material and (kind == "Water" or other.Kind == "Water")
			and area.Low.X < other.High.X + gap and other.Low.X < area.High.X + gap and area.Low.Y < other.High.Y + gap and other.Low.Y < area.High.Y + gap then
			return "물은 다른 물이나 절벽, 바위산과 떨어뜨려 주세요."
		end
	end
	local STEP = 8
	local rest = newRest()
	for px = area.Low.X - reach - STEP, area.High.X + reach + STEP, STEP do
		for pz = area.Low.Y - reach - STEP, area.High.Y + reach + STEP, STEP do
			rest()
			local point, depth = Vector3.new(px, 0, pz), getDepth(area, px, pz)
			local isRaised = depth <= 0 and getRaise(area, px, pz, depth) > 0.05 -- 절벽 뒤에서 함께 올라오는 땅
			if depth < -(REFILL_REACH + STEP) and not isRaised then
				continue
			end
			local problem = getCarvedProblem(point, if isRaised then REFILL_REACH else STEP) -- 다시 채우는 땅 전체를 확인
			if problem then
				return problem
			elseif depth < -STEP and not isRaised then
				continue
			end
			local _, isIce, inland = getSurface(px, pz, old)
			if depth < -STEP and (isIce or inland <= 20) then
				continue -- 강과 바다 가까이는 올라오지 않음
			elseif isIce or inland <= 20 then
				return "바다나 얼음과 겹치지 않게 그려 주세요."
			end
			local facility = getFacilityProblem(point, 0)
			if facility then
				return facility
			end
		end
	end
	if kind == "Water" then
		local low, high = getRim(area, old)
		if high - low > TerrainConfig.Water.MaxSlope then
			return "경사가 너무 심해서 물이 고이지 않아요. 더 평평한 곳에 그려 주세요."
		elseif getLevel(low) < SEA_LEVEL then
			return "땅이 너무 낮아서 물을 놓을 수 없어요."
		end
	end
	return nil
end

-- 동굴 잇기 (맵 에디터) ----------------------------------------------------------
local COVER = CaveConfig.MinHeight + CaveConfig.Roof -- 동굴 바닥 위에 있어야 하는 땅의 높이

-- 입구에서 안쪽으로 땅이 충분히 높아지는 곳까지의 거리. 그런 곳이 없으면 nil
local function getFace(x: number, y: number, z: number, inward: Vector3): number?
	for distance = 0, CaveConfig.MouthReach, 2 do
		if (getSurface(x + inward.X * distance, z + inward.Z * distance)) - y >= COVER then
			return distance
		end
	end
	return nil
end

-- 입구의 방향을 저절로 정함: 땅이 가장 빨리 높아지는 쪽이 안쪽. 둘레가 모두 평평하면 nil
local function pickMouthTurn(x: number, y: number, z: number): number?
	local COUNT = 36
	local faces: { [number]: number } = {}
	local nearest = math.huge
	for i = 1, COUNT do
		local face = getFace(x, y, z, getInward(i / COUNT * 360))
		if face then
			faces[i], nearest = face, math.min(nearest, face)
		end
	end
	if nearest == math.huge then
		return nil
	end
	local sum, first = Vector3.zero, 0
	for i = 1, COUNT do -- 거의 똑같이 가까운 방향들의 가운데
		if faces[i] and faces[i] <= nearest + 4 then
			first = i
			sum += getInward(i / COUNT * 360)
		end
	end
	local turn = if sum.Magnitude > 0.5 then math.deg(math.atan2(sum.X, sum.Z)) else first / COUNT * 360
	turn = math.round(turn) % 360
	return if getFace(x, y, z, getInward(turn)) then turn else first / COUNT * 360
end

-- 입구로 파낼 길의 양 끝
local function getMouthPath(x: number, y: number, z: number, turn: number, face: number): (Vector3, Vector3)
	local inward, position = getInward(turn), Vector3.new(x, y, z)
	return position - inward * 4, position + inward * (face + CaveConfig.MouthDepth)
end

local function createHollow(kind: string, from: Vector3, to: Vector3, sway: number): Hollow
	local a, b = Vector2.new(from.X, from.Z), Vector2.new(to.X, to.Z)
	local margin = Vector2.one * (CaveConfig.TunnelRadius + sway + VOXEL)
	return { Kind = kind, Low = a:Min(b) - margin, High = a:Max(b) + margin, From = from, To = to, Sway = sway, Area = nil }
end

-- 입구와 동굴을 잇는 길. 이을 수 없으면 nil 과 까닭. 돌려주는 거리: 가까운 것부터 고를 때 씀
local function planLink(mouth: CaveMouth, cave: Cave): (Hollow?, string?)
	local from = Vector3.new(mouth.X, mouth.Y, mouth.Z) + getInward(mouth.Turn) * (mouth.Face + 2)
	local floor = cave.Floor or mouth.Y
	local to: Vector3?, nearest, covered = nil, math.huge, 0
	for _, spot in cave.Spots do -- 동굴에서 입구에 가장 가까운, 땅으로 잘 덮인 자리
		if spot.Ground - floor >= COVER then
			covered += 1
			local distance = math.sqrt((spot.X - from.X) ^ 2 + (spot.Z - from.Z) ^ 2)
			if distance < nearest then
				to, nearest = Vector3.new(spot.X, floor, spot.Z), distance
			end
		end
	end
	if not to or covered < #cave.Spots * 0.5 then
		return nil, string.format("입구의 높이에서 보면 동굴 위를 덮을 땅이 %d 스터드보다 낮아서 팔 수 없어요. 절벽이나 산의 더 안쪽에 그려 주세요.", COVER)
	elseif nearest > CaveConfig.LinkDistance then
		return nil, string.format("입구와 %d 스터드 넘게 떨어져서 이어지지 않았어요.", CaveConfig.LinkDistance)
	elseif math.abs(to.Y - from.Y) > math.max(2, nearest * CaveConfig.MaxSlope) then
		return nil, "입구와 동굴의 높이 차이가 너무 커서 이어지지 않았어요."
	end
	local sway = math.min(6, nearest * 0.05)
	local link = createHollow("Tunnel", from, to, sway)
	local steps = math.ceil(nearest / VOXEL)
	for i = 0, steps do
		local point = from:Lerp(to, if steps > 0 then i / steps else 0)
		if (getSurface(point.X, point.Z)) - point.Y < COVER - 1.5 then -- 울퉁불퉁한 땅이라 조금은 봐줌
			return nil, "입구와 동굴 사이의 땅이 낮아서 길을 이을 수 없어요. 입구를 동굴에 더 가깝게 놓아 주세요."
		end
		local flat = Vector3.new(point.X, 0, point.Z)
		local problem = getCarvedProblem(flat, REFILL_REACH) or getFacilityProblem(flat, CaveConfig.TunnelRadius)
		if problem then
			return nil, "입구와 동굴을 잇는 길이 막혔어요: " .. problem
		end
	end
	return link, nil
end

-- 동굴 안의 자리들과 그 위의 땅 높이
local function measureCave(cave: Cave)
	local area = cave.Area
	local size = area.High - area.Low
	local least = math.min(area.Inner, CaveConfig.MinInner) * 0.6 -- 벽에서 이만큼은 떨어진 자리
	cave.Spots = {}
	for _, step in { math.max(VOXEL, math.max(size.X, size.Y) / 60), VOXEL } do -- 넓은 동굴은 성기게. 좁고 길어서 하나도 못 찾으면 촘촘히
		for x = area.Low.X, area.High.X, step do
			for z = area.Low.Y, area.High.Y, step do
				if getDepth(area, x, z) >= least then
					table.insert(cave.Spots, { X = x, Z = z, Ground = (getSurface(x, z)) })
				end
			end
		end
		if #cave.Spots > 0 then
			return
		end
	end
end

-- 입구와 동굴을 처음부터 다시 이음: 동굴마다 가장 가까운 입구와 잇고, 남은 입구는 가장 가까운 동굴과 이음
-- 돌려주는 값: 전과 달라진 모양들 (새로 생긴 것과 없어진 것). 그 둘레를 다시 채워야 함
function rebuildCaves(): { Hollow }
	local old: { [string]: Hollow } = hollows
	hollows = {}
	caveLinks = {}
	local function add(hollow: Hollow, extra: string)
		local from, to = hollow.From, hollow.To
		hollows[string.format("%s %.1f %.1f %.1f %.1f %.1f %.1f %s", hollow.Kind, from.X, from.Y, from.Z, to.X, to.Y, to.Z, extra)] = hollow
	end
	local usable: { CaveMouth } = {}
	for _, mouth in mouths do
		local face = getFace(mouth.X, mouth.Y, mouth.Z, getInward(mouth.Turn))
		mouth.IsLinked, mouth.Face = false, face or 0
		mouth.Problem = if face then "입구만 파 두었어요. 가까이에 동굴을 그리면 저절로 이어져요." else "입구 뒤쪽의 땅이 낮아져서 입구를 팔 수 없어요. 다른 자리로 옮겨 주세요."
		if face then
			local from, to = getMouthPath(mouth.X, mouth.Y, mouth.Z, mouth.Turn, face)
			add(createHollow("Mouth", from, to, 0), "")
			table.insert(usable, mouth)
		end
	end
	local function connect(mouth: CaveMouth, cave: Cave): string?
		local link, problem = planLink(mouth, cave)
		if not link then
			return problem
		end
		cave.Floor = link.To.Y
		mouth.IsLinked, mouth.Problem, cave.Problem = true, nil, nil
		add(link, "")
		table.insert(caveLinks, { mouth.X, mouth.Z, link.To.X, link.To.Z })
		return nil
	end
	local function getDistance(mouth: CaveMouth, cave: Cave): number
		return math.max(0, -getDepth(cave.Area, mouth.X, mouth.Z))
	end
	for _, cave in caves do
		measureCave(cave)
		cave.Floor = nil
		cave.Problem = string.format("아직 파지 않았어요. %d 스터드 안에 동굴 입구를 놓으면 저절로 이어져요.", CaveConfig.LinkDistance)
		local sorted = table.clone(usable)
		table.sort(sorted, function(a, b)
			return getDistance(a, cave) < getDistance(b, cave)
		end)
		for index, mouth in sorted do
			if getDistance(mouth, cave) > CaveConfig.LinkDistance then
				break
			end
			local problem = connect(mouth, cave)
			if not problem then
				break
			elseif index == 1 then
				cave.Problem = problem -- 가장 가까운 입구와 이어지지 않은 까닭
			end
		end
		if cave.Floor then
			local from = Vector3.new(cave.X, cave.Floor, cave.Z)
			local margin = Vector2.one * (HOLLOW_EDGE + VOXEL)
			add({ Kind = "Room", Low = cave.Area.Low - margin, High = cave.Area.High + margin, From = from, To = from, Sway = 0, Area = cave.Area }, table.concat(cave.Values, " ") .. " " .. cave.Turn)
		end
	end
	for _, mouth in usable do
		if mouth.IsLinked then
			continue
		end
		local sorted = {}
		for _, cave in caves do
			if cave.Floor and getDistance(mouth, cave) <= CaveConfig.LinkDistance then
				table.insert(sorted, cave)
			end
		end
		table.sort(sorted, function(a, b)
			return getDistance(mouth, a) < getDistance(mouth, b)
		end)
		for index, cave in sorted do
			local problem = connect(mouth, cave)
			if not problem then
				break
			elseif index == 1 then
				mouth.Problem = problem
			end
		end
	end

	local changed = {}
	for key, hollow in old do
		if not hollows[key] then
			table.insert(changed, hollow)
		end
	end
	for key, hollow in hollows do
		if not old[key] then
			table.insert(changed, hollow)
		end
	end
	return changed
end

local function createCave(id: string, x: number, z: number, turn: number, values: { number }): Cave
	return { Id = id, X = x, Z = z, Turn = turn, Values = values, Area = createTerrainArea(id, "Cave", x, z, turn, values), Floor = nil, Spots = {}, Problem = nil }
end
local function findById(list: { any }, id: string?): (number?, any)
	for index, item in list do
		if item.Id == id then
			return index, item
		end
	end
	return nil, nil
end
for _, saved in MapLayout.CaveMouths or {} do -- 저장된 것. Build 가 땅을 채우기 전에 rebuildCaves 를 부름
	mouthCount += 1
	table.insert(mouths, { Id = "E" .. mouthCount, X = saved[1], Y = saved[2], Z = saved[3], Turn = saved[4], Face = 0, IsLinked = false, Problem = nil })
end
for _, saved in MapLayout.Caves or {} do
	caveCount += 1
	table.insert(caves, createCave("V" .. caveCount, saved[1], saved[2], saved[3], saved[4]))
end

function LandscapeBuilder.GetCaves(): { Cave }
	return caves
end
function LandscapeBuilder.GetCaveMouths(): { CaveMouth }
	return mouths
end
function LandscapeBuilder.GetCave(id: string): Cave?
	local _, cave = findById(caves, id)
	return cave
end
function LandscapeBuilder.GetCaveMouth(id: string): CaveMouth?
	local _, mouth = findById(mouths, id)
	return mouth
end
-- 입구와 동굴을 이은 길들 { x1, z1, x2, z2 }
function LandscapeBuilder.GetCaveLinks(): { { number } }
	return caveLinks
end

-- 동굴을 그릴 수 없으면 까닭을 돌려줌. id: 옮기는 중인 것
function LandscapeBuilder.GetCaveProblem(id: string?, x: number, z: number, turn: number, values: { number }): string?
	local cave = createCave("", x, z, turn, values)
	if cave.Area.Inner < CaveConfig.MinInner then
		return "영역이 너무 좁아요. 더 넓게 그려 주세요."
	end
	measureCave(cave)
	local rest = newRest()
	local function check(px: number, pz: number): string?
		if getInland(px, pz) <= 20 then
			return "바다와 겹치지 않게 그려 주세요."
		end
		for _, other in caves do
			if other.Id ~= id and getDepth(other.Area, px, pz) > -HOLLOW_EDGE * 2 then
				return "다른 동굴과 너무 가까워요."
			end
		end
		local point = Vector3.new(px, 0, pz)
		return getCarvedProblem(point, REFILL_REACH) or getFacilityProblem(point, HOLLOW_EDGE)
	end
	for i, corner in cave.Area.Corners do -- 테두리를 따라, 그다음 안쪽
		local to = cave.Area.Corners[i % #cave.Area.Corners + 1]
		local steps = math.max(1, math.ceil((to - corner).Magnitude / 12))
		for step = 1, steps do
			rest()
			local point = corner:Lerp(to, step / steps)
			local problem = check(point.X, point.Y)
			if problem then
				return problem
			end
		end
	end
	for _, spot in cave.Spots do
		rest()
		local problem = check(spot.X, spot.Z)
		if problem then
			return problem
		end
	end
	return nil
end

-- 입구를 놓을 자리를 계산함. turn 이 nil 이면 방향을 저절로 정함. 놓을 수 없으면 nil 과 까닭
function LandscapeBuilder.PlanCaveMouth(id: string?, x: number, z: number, turn: number?): ({ Y: number, Turn: number, From: Vector3, To: Vector3 }?, string?)
	local y, isIce, inland = getSurface(x, z)
	if inland <= 20 or isIce or getWaterLevel(x, z, y) then
		return nil, "바다나 얼음, 물 위에는 입구를 놓을 수 없어요."
	end
	for _, other in mouths do
		if other.Id ~= id and math.sqrt((other.X - x) ^ 2 + (other.Z - z) ^ 2) < CaveConfig.MouthSpacing then
			return nil, "다른 동굴 입구와 너무 가까워요."
		end
	end
	local newTurn = turn or pickMouthTurn(x, y, z)
	local face = if newTurn then getFace(x, y, z, getInward(newTurn)) else nil
	if not newTurn or not face then
		return nil, if turn then "그 방향으로는 땅이 높아지지 않아서 입구를 팔 수 없어요." else string.format("뒤쪽에 %d 스터드 넘게 높아지는 땅이 있어야 해요. 절벽이나 가파른 비탈 바로 앞에 놓아 주세요.", COVER)
	end
	local from, to = getMouthPath(x, y, z, newTurn, face)
	local steps = math.ceil((to - from).Magnitude / 8)
	for i = 0, steps do
		local point = from:Lerp(to, i / steps) * Vector3.new(1, 0, 1)
		local problem = getCarvedProblem(point, REFILL_REACH) or getFacilityProblem(point, CaveConfig.TunnelRadius)
		if problem then
			return nil, problem
		end
	end
	return { Y = y, Turn = newTurn, From = from, To = to }, nil
end

-- 새로 놓거나(id 가 nil) 옮기고, 다시 이은 다음 땅을 고침
function LandscapeBuilder.SetCave(id: string?, x: number, z: number, turn: number, values: { number }): Cave
	local index = findById(caves, id)
	if not index then
		caveCount += 1
	end
	local cave = createCave(if index then id :: string else "V" .. caveCount, x, z, turn, values)
	caves[index or #caves + 1] = cave
	refillHollows(rebuildCaves())
	return cave
end
function LandscapeBuilder.SetCaveMouth(id: string?, x: number, y: number, z: number, turn: number): CaveMouth
	local index = findById(mouths, id)
	if not index then
		mouthCount += 1
	end
	local mouth: CaveMouth = { Id = if index then id :: string else "E" .. mouthCount, X = x, Y = y, Z = z, Turn = turn, Face = 0, IsLinked = false, Problem = nil }
	mouths[index or #mouths + 1] = mouth
	refillHollows(rebuildCaves())
	return mouth
end
-- 동굴이나 입구를 없앰
function LandscapeBuilder.RemoveCave(id: string)
	for _, list in { caves :: { any }, mouths :: { any } } do
		local index = findById(list, id)
		if index then
			table.remove(list, index)
			refillHollows(rebuildCaves())
			return
		end
	end
end

-- 물·절벽·바위산이 동굴 입구에 걸쳐 있는지. 입구 앞뒤의 땅이 바뀌면 입구가 막히거나 허공에 뜸
function LandscapeBuilder.HasMouthOn(area: TerrainArea): boolean
	if area.Material then
		return false
	end
	for _, mouth in mouths do
		local from, to = getMouthPath(mouth.X, mouth.Y, mouth.Z, mouth.Turn, mouth.Face)
		local steps = math.ceil((to - from).Magnitude / 6)
		for i = 0, steps do
			local point = from:Lerp(to, i / steps)
			local depth = getDepth(area, point.X, point.Z)
			if depth > -CaveConfig.TunnelRadius or getRaise(area, point.X, point.Z, depth) > 0.5 then
				return true
			end
		end
	end
	return false
end


-- 건물을 놓을 수 있는 자리인지. 둘레의 땅을 다시 채우므로, 지형을 따로 깎거나 쌓은 곳(절벽, 온천, 폭포)과 동굴 입구는 피함. 놓을 수 없으면 까닭을 돌려줌
function LandscapeBuilder.GetPadProblem(x: number, z: number, radius: number): string?
	for i = 0, 8 do
		local angle, away = i / 8 * math.pi * 2, if i == 0 then 0 else radius
		if not LandscapeBuilder.IsLand(x + math.cos(angle) * away, z + math.sin(angle) * away) then
			return "바다나 얼음 위에는 건물을 놓을 수 없어요."
		end
	end
	for _, area in terrainAreas do
		if area.Level and getDepth(area, x, z) > -(radius + PAD_EDGE + VOXEL) then
			return "물과 너무 가까워요."
		end
	end
	for _, hollow in hollows do -- 입구 앞뒤의 땅이 바뀌면 입구가 막히거나 무너짐
		if hollow.Kind == "Mouth" and (measureHollow(hollow, x, z)) > -(radius + PAD_EDGE) then
			return "동굴 입구와 너무 가까워요."
		end
	end
	return getCarvedProblem(Vector3.new(x, 0, z), (radius + PAD_EDGE + VOXEL) * 1.42)
end

-- 지도 그림에 쓰는 땅의 높이. 한 칸에 3바이트: 높이((y + 50) x 100, 2바이트), 종류(0 눈, 1 얼음, 2 바다, 3 바위)
local mapData: buffer? = nil
function LandscapeBuilder.GetMap(count: number): buffer
	if mapData then
		return mapData
	end
	local data = buffer.create(count * count * 3)
	local step, frameStart = GameConfig.World.Size / count, os.clock()
	local x0, z0 = CENTER.X - GameConfig.World.Size / 2, CENTER.Z - GameConfig.World.Size / 2
	for row = 0, count - 1 do
		for column = 0, count - 1 do
			local height, isIce, inland, isRock = getSurface(x0 + (column + 0.5) * step, z0 + (row + 0.5) * step, true) -- 지형 영역은 에디터가 따로 그림
			local at = (row * count + column) * 3
			buffer.writeu16(data, at, math.clamp(math.round((height + 50) * 100), 0, 65535))
			buffer.writeu8(data, at + 2, if inland < 0 then 2 elseif isIce then 1 elseif isRock then 3 else 0)
		end
		if os.clock() - frameStart > 0.012 then -- 게임이 멈추지 않게 나눠서
			task.wait()
			frameStart = os.clock()
		end
	end
	mapData = data
	return data
end

-- 나무가 자라지 않는 온천 지대인지
function LandscapeBuilder.IsInSprings(x: number, z: number): boolean
	return (x - springs.X) ^ 2 + (z - springs.Z) ^ 2 < (springs.Radius + 5) ^ 2
end

-- 물건을 흩뿌려도 되는 빈 땅인지: 에디터로 만든 물과 절벽, 마을, 송신탑, 댐과 폭포, 온천 웅덩이, 해변 시설, 동굴 입구가 아닌 곳
local isOpenGround: (x: number, z: number) -> boolean

-- 자원과 동물을 놓을 수 있는 땅 높이 (나무는 IsNearShore 와 IsInSprings 도 함께 확인). 얼음 위·온천 웅덩이·송신탑 자리·댐과 폭포·높은 산·동굴 입구·마을 자리·바닷가와 그 시설 자리면 nil
function LandscapeBuilder.GetTreeGround(x: number, z: number): number?
	local height, isIce, inland = getSurface(x, z)
	if isIce or height - getBase(x, z) > Config.TreeLine or inland < 45 or not isOpenGround(x, z) then
		return nil
	end
	return height
end

-- 돌을 놓을 수 있는 땅인지. 나무와 달리 바닷가의 바위와 높은 산에도 놓임. 건물 자리와 밭은 뺌
function LandscapeBuilder.IsStoneGround(x: number, z: number): boolean
	local _, isIce, inland = getSurface(x, z)
	if isIce or inland < 7 or getCover(x, z) ~= SNOW or not isOpenGround(x, z) then
		return false
	end
	for _, pad in pads do
		if (x - pad.X) ^ 2 + (z - pad.Z) ^ 2 < (pad.Radius + 2) ^ 2 then
			return false
		end
	end
	return true
end

function isOpenGround(x: number, z: number): boolean
	for _, area in terrainAreas do -- 에디터로 만든 물과 절벽
		if not area.Material and isInBox(area, x, z) and getDepth(area, x, z) > 0 then
			return false
		end
	end
	local point = Vector3.new(x, 0, z)
	for _, village in villages do
		if (Vector3.new(village.X, 0, village.Z) - point).Magnitude < village.Ring + 24 then
			return false
		end
	end
	if ((towerGround - point) * Vector3.new(1, 0, 1)).Magnitude < tower.Flat + 6 then
		return false
	end
	for _, step in riverSteps do
		if ((step.Frame.Position - point) * Vector3.new(1, 0, 1)).Magnitude < (if step.Kind == "Dam" then 120 else 40) then
			return false
		end
	end
	for _, pool in springPools do
		if (Vector3.new(pool.X, 0, pool.Z) - point).Magnitude < pool.Radius * 1.2 + 9 then
			return false
		end
	end
	for _, site in coastSites do
		if ((site.Frame.Position - point) * Vector3.new(1, 0, 1)).Magnitude < GameConfig.Coast.Radius + 8 then
			return false
		end
	end
	for _, hollow in hollows do -- 동굴 입구
		if hollow.Kind == "Mouth" and (measureHollow(hollow, x, z)) > -4 then
			return false
		end
	end
	return true
end

return LandscapeBuilder
