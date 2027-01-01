-- ServerScriptService -> AnimalService (ModuleScript)
-- 로컬 파일: src/server/AnimalService.luau
--
-- 동물의 행동을 계산 (모습과 걷는 동작은 클라이언트의 AnimalView 가 그림)
--   도망형(꿩, 토끼, 사슴, 순록): 사람이 다가오면 반대쪽으로 달아남
--   늑대: 다가오면 근처 늑대를 부르고 위협. 거리 안에 10초 머물면 쫓아와 묾
--   곰: 다가오면 위협. 10초 머물면 돌진. 돌진은 곧게 달려서 옆으로 피할 수 있음
--   늑대와 곰은 전투가 끝나면 싸우던 곳에서 멀리 떠남 (GameConfig.Animals.Leave). 떠나는 동안은 맞지 않는 한 사람을 건드리지 않음
--   동물끼리: 늑대(무리)와 곰은 배가 고프면 초식동물을 쫓아가 잡아먹고, 초식동물은 그들을 보면 달아남.
--            사냥하거나 먹는 중에도 사람이 다가오면 위협이 먼저
--   총소리: 넓은 범위의 동물이 모두(늑대와 곰도) 잠깐 반대쪽으로 달아남. 총에 맞은 늑대와 곰은 반격
--   생기는 곳: 곰은 동굴 입구 근처, 늑대는 숲 근처(둘 다 시작 지점에서 먼 곳), 토끼는 마른풀밭 안, 초식동물은 늑대와 곰이 가까이 없는 곳(섬 안쪽에 많고 해변 근처에는 적게). 사슴과 토끼는 절반이 해변에 생김 (GameConfig.Animals.Spawn)
--   전설의 동물(Kinds 의 Legend): 종류마다 한 마리. 거대 예티(온천 둘레에 살며 가끔 온천욕), 거대 백곰, 무지개 늑대(혼자 다님), 루돌프(달아남). 예티 말고는 사람들과 다른 전설의 동물에게서 먼 무작위 자리에 생김
--            잡히면 며칠 뒤 아침에 더 강해져서 다시 생기고(GameConfig.Legends), 다른 동물의 사냥감이 되지 않음
--   비행기 근처(PlaneRadius), 집 주변, 플레이어가 지은 바닥, 동굴 길, 얼음 위로는 오지 못함
-- 동물마다 Workspace.Animals 안의 Model: 보이지 않는 Root 파트, 속성 State(Idle/Walk/Run/Warn/Eat/Bathe/Dead)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ServerScriptService:WaitForChild("GameConfig"))
local BuildService = require(ServerScriptService:WaitForChild("BuildService"))
local FieldService = require(ServerScriptService:WaitForChild("FieldService"))
local LandscapeBuilder = require(ServerScriptService:WaitForChild("LandscapeBuilder"))
local WorldBuilder = require(ServerScriptService:WaitForChild("WorldBuilder"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local AnimalShapes = require(ReplicatedStorage:WaitForChild("AnimalShapes"))
local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))

local AnimalService = {}

local Config = GameConfig.Animals
local Legends = GameConfig.Legends
local STEP = 0.2 -- 행동 계산 주기 (초)

export type Animal = {
	Kind: string,
	Position: Vector3, -- 발밑
	Facing: Vector3,
	Height: number, -- 발밑에서 몸통 가운데까지
	Model: Model,
	Root: Part,
	HP: number,
	MaxHP: number,
	Defense: number, -- 방어력. 1마다 사람에게 받는 피해를 1% 막음
	Power: number, -- 공격력의 배수. 전설의 동물은 잡혔다가 다시 생길 때마다 커짐 (Legends.GrowthPerKill)
	Dead: boolean,
	Mode: string, -- Calm(평소) / Flee(도망) / Warn(위협) / Attack(공격) / Hunt(사냥) / Eat(먹기) / Scared(총소리에 놀라 도망) / Leave(전투를 마치고 떠남) / Bathe(온천욕)
	ModeSince: number,
	Goal: Vector3?, -- 가고 있는 곳
	RestUntil: number, -- 이때까지 멈춰 있음
	FleeUntil: number,
	ScaredFrom: Vector3?, -- 총소리가 난 곳
	FledFrom: Vector3?, -- 피해서 달아난 사람이나 육식동물의 위치. 늑대와 곰은 전투를 마친 곳
	Target: Player?, -- 위협하거나 쫓는 사람
	CalledUntil: number, -- 다른 늑대에게 불려서 멀리서 오는 중
	CalmUntil: number, -- 포기한 뒤 이때까지는 다시 위협하지 않음
	GiveUpRange: number, -- 공격 중 이보다 멀어지면 포기
	NextAttack: number,
	Prey: any, -- 쫓거나 먹고 있는 초식동물 (Animal)
	HungryAt: number, -- 이때부터 사냥에 나섬
	BatheAt: number, -- 이때부터 온천에 들어가려 함 (예티)
	Tracks: { BasePart },
	NextTrack: number,
	LastTrack: Vector3,
	NoticeAt: { [Player]: number }, -- 겨누며 다가온 사람마다, 알아챘는지 다음에 다시 판정할 시각
	Extra: any, -- Config.Extra 로 더 생긴 동물이면 그 설정 (Count 에는 세지 않음)
	AlertRange: number?, -- 사람을 알아채는 거리를 따로 정한 동물 (임무용으로 생긴 온순한 동물)
}

local animals: { Animal } = {}
local legendWait: { [string]: number } = {} -- 잡힌 전설의 동물이 다시 생길 때까지 남은 아침의 수
local legendKills: { [string]: number } = {} -- 이번 판에 전설의 동물이 종류마다 잡힌 횟수. 많을수록 강하게 다시 생김
local onWarn: (Player, string) -> ()
local onAttack: (Player, string, number, string) -> () -- 맞은 사람, 이름, 피해, 종류
local onPreyKilled: (Animal) -> ()

local folder = Instance.new("Folder")
folder.Name = "Animals"
folder.Parent = workspace
local trackFolder = Instance.new("Folder")
trackFolder.Name = "AnimalTracks"
trackFolder.Parent = workspace

local function flat(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
end

local function randomDirection(): Vector3
	local angle = math.random() * math.pi * 2
	return Vector3.new(math.cos(angle), 0, math.sin(angle))
end

-- 동물이 설 수 있는 땅의 위치. 갈 수 없는 곳이면 nil
local function getStandPoint(x: number, z: number): Vector3?
	if Vector3.new(x, 0, z).Magnitude < Config.PlaneRadius then
		return nil
	end
	if not LandscapeBuilder.GetTreeGround(x, z) then
		return nil
	end
	return Vector3.new(x, LandscapeBuilder.GetGround(x, z), z)
end

-- 온천 웅덩이와 그 물가의 위치. 다른 동물은 못 들어가지만 예티는 걸어 들어감. 온천이 아니면 nil
local function getSpringPoint(x: number, z: number): Vector3?
	for _, pool in LandscapeBuilder.SpringPools do
		if Vector3.new(pool.X - x, 0, pool.Z - z).Magnitude < pool.Radius * 1.2 + 12 then -- LandscapeBuilder 가 막는 거리(+9)보다 조금 넓게
			return Vector3.new(x, LandscapeBuilder.GetGround(x, z), z)
		end
	end
	return nil
end

-- 위협하거나 공격할 수 있는 사람의 몸통
local function getRoot(player: Player?): BasePart?
	if not player or not player.Parent or player:GetAttribute("Downed") or player:GetAttribute("Editing") then
		return nil
	end
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function setState(animal: Animal, state: string)
	if animal.Model:GetAttribute("State") ~= state then
		animal.Model:SetAttribute("State", state)
	end
end

local function setMode(animal: Animal, mode: string, now: number)
	animal.Mode = mode
	animal.ModeSince = now
	animal.Goal = nil
	animal.RestUntil = 0
	animal.Prey = nil
end

local function place(animal: Animal)
	local center = animal.Position + Vector3.new(0, animal.Height, 0)
	animal.Root.CFrame = CFrame.lookAt(center, center + animal.Facing)
end

local function face(animal: Animal, point: Vector3)
	local offset = flat(point - animal.Position)
	if offset.Magnitude > 0.5 then
		animal.Facing = offset.Unit
		place(animal)
	end
end

-- 만들기 / 없애기 ----------------------------------------------------------
local function spawnAt(kind: string, position: Vector3): Animal
	local height = AnimalShapes[kind].Height
	local power = 1 + (legendKills[kind] or 0) * Legends.GrowthPerKill -- 보통 동물은 항상 1
	local maxHP = math.round(Config.Kinds[kind].HP * power)
	local defense = math.min(Legends.DefenseMax, math.round((Config.Kinds[kind].Defense or 0) * power))
	local model = Instance.new("Model")
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- 스트리밍: 부품이 따로 나타나지 않고 통째로
	model.Name = kind
	model:SetAttribute("State", "Idle")
	model:SetAttribute("DisplayName", Config.Kinds[kind].Name)
	model:SetAttribute("HP", maxHP) -- 추적 스킬의 정보 표시용
	model:SetAttribute("MaxHP", maxHP)
	model:SetAttribute("Defense", defense)
	model:SetAttribute("Speed", Config.Kinds[kind].RunSpeed) -- 여기부터는 동물을 클릭했을 때의 정보 (AnimalSelect)
	model:SetAttribute("IsAggressive", Config.Kinds[kind].Damage ~= nil) -- 선공: 가까이 온 사람을 먼저 위협하고 공격함
	model:SetAttribute("Attack", math.round((Config.Kinds[kind].Damage or 0) * power))
	model:SetAttribute("Legend", Config.Kinds[kind].Legend)
	model:SetAttribute("NoticeRange", Config.Kinds[kind].Range * Config.Stealth.RangeScale) -- 겨누며 다가온 사람을 알아챌 수 있는 거리 (AnimalView 의 물음표)
	model:SetAttribute("HitSize", Config.Kinds[kind].HitSize) -- 조준경의 판정 (Hunting)
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.one
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = false
	root.Parent = model
	model.PrimaryPart = root
	local animal: Animal = {
		Kind = kind,
		Position = position,
		Facing = randomDirection(),
		Height = height,
		Model = model,
		Root = root,
		HP = maxHP,
		MaxHP = maxHP,
		Defense = defense,
		Power = power,
		Dead = false,
		Mode = "Calm",
		ModeSince = 0,
		Goal = nil,
		RestUntil = os.clock() + math.random() * 4,
		FleeUntil = 0,
		Target = nil,
		CalledUntil = 0,
		CalmUntil = 0,
		GiveUpRange = 0,
		NextAttack = 0,
		Prey = nil,
		HungryAt = os.clock() + math.random(20, Config.Hunt.HungryAfter[1]),
		BatheAt = os.clock() + math.random(Legends.BatheEvery[1], Legends.BatheEvery[2]) / 2,
		Tracks = {},
		NextTrack = 1,
		LastTrack = position,
		NoticeAt = {},
	}
	place(animal)
	model.Parent = folder
	table.insert(animals, animal)
	return animal
end

-- 마른풀밭 하나를 골라 그 안의 무작위 자리. 풀밭이 없으면 nil
local function pickGrassPoint(): Vector3?
	local fields = {}
	for _, field in FieldService.GetAll() do
		if field.Kind == "Grass" then
			table.insert(fields, field)
		end
	end
	if #fields == 0 then
		return nil
	end
	local field = fields[math.random(#fields)]
	local corners = field.Corners
	local count = #corners // 2
	local low, high = Vector2.one * math.huge, Vector2.one * -math.huge
	for i = 1, count do
		local corner = Vector2.new(corners[i * 2 - 1], corners[i * 2])
		low, high = low:Min(corner), high:Max(corner)
	end
	for _ = 1, 20 do
		local x, z = low.X + math.random() * (high.X - low.X), low.Y + math.random() * (high.Y - low.Y)
		local isInside = false
		for i = 1, count do
			local j = i % count + 1
			local x1, z1, x2, z2 = corners[i * 2 - 1], corners[i * 2], corners[j * 2 - 1], corners[j * 2]
			if (z1 > z) ~= (z2 > z) and x < x1 + (z - z1) / (z2 - z1) * (x2 - x1) then
				isInside = not isInside
			end
		end
		if isInside then
			return field.Part.CFrame:PointToWorldSpace(Vector3.new(x, 0, z))
		end
	end
	return nil
end

-- 침엽수림의 나무 한 그루를 골라 그 옆의 자리. 숲에 속하지 않고 홀로 선 나무는 뺌. 찾지 못하면 nil
local function pickConiferPoint(): Vector3?
	local trees = WorldBuilder.GetTrees()
	if #trees == 0 then
		return nil
	end
	for _ = 1, 40 do
		local tree = trees[math.random(#trees)]
		if tree.Kind == "Conifer" and tree.Forest then
			local range = Config.Spawn.Conifer
			return tree.Home.Position + randomDirection() * (range[1] + math.random() * (range[2] - range[1]))
		end
	end
	return nil
end

-- 생길 자리의 후보 하나를 무작위로 고름. 알맞은 자리인지는 isGoodSpawn 이 확인
local function pickSpawnPoint(near: string?): Vector3
	local function around(center: Vector3, range: { number }): Vector3
		return center + randomDirection() * (range[1] + math.random() * (range[2] - range[1]))
	end
	if near == "Cave" then
		local entrances = LandscapeBuilder.GetCaveEntrances()
		if #entrances > 0 then
			return around(entrances[math.random(#entrances)], Config.Spawn.Cave)
		end
	elseif near == "Grass" or near == "Conifer" then
		local point = if near == "Grass" then pickGrassPoint() else pickConiferPoint()
		if point then
			return point
		end
	elseif near == "Spring" then
		return around(Vector3.new(GameConfig.Springs.X, 0, GameConfig.Springs.Z), Legends.Spring)
	elseif near == "Shore" then
		local center, range = GameConfig.World.Center, Config.Spawn.Shore
		for _ = 1, 40 do
			-- 해안선이 들쭉날쭉하므로 바깥쪽 둘레에서 고른 뒤, 해안에서 떨어진 거리가 맞는지 확인
			local distance = GameConfig.World.Coast.Distance + GameConfig.World.Coast.Bay - math.random() * (range[2] + GameConfig.World.Coast.Bay * 2)
			local point = Vector3.new(center.X, 0, center.Z) + randomDirection() * distance
			local inland = LandscapeBuilder.GetInland(point.X, point.Z)
			if inland >= range[1] and inland <= range[2] then
				return point
			end
		end
	elseif near == "Forest" then
		local _, forests = WorldBuilder.GetTrees()
		if #forests > 0 then
			local spots = forests[math.random(#forests)].Spots
			return around(spots[math.random(#spots)], Config.Spawn.Forest)
		end
	end
	-- 섬 전체에서 고르게
	local island = GameConfig.World
	return Vector3.new(island.Center.X, 0, island.Center.Z) + randomDirection() * math.sqrt(math.random()) * island.Coast.Distance
end

-- 예티 말고 전설의 동물이 생길 자리: 모든 사람(기절한 사람도)과 다른 전설의 동물, 예티가 사는 온천에서 모두 먼 곳인지
local function isFarFromAll(point: Vector3): boolean
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and flat(character:GetPivot().Position - point).Magnitude < Legends.PlayerDistance then
			return false
		end
	end
	for _, other in animals do
		if not other.Dead and Config.Kinds[other.Kind].Legend and flat(other.Position - point).Magnitude < Legends.LegendDistance then
			return false
		end
	end
	return flat(Vector3.new(GameConfig.Springs.X, 0, GameConfig.Springs.Z) - point).Magnitude >= Legends.LegendDistance
end

-- isShore: 해변에 생길 차례인지. 해변이라서 드물게 하는 규칙을 쓰지 않음
-- isExtra: 정해진 곳(마른풀밭, 침엽수림)에 더 생기는 동물인지. 해변에서 가까운지는 따지지 않음
local function isGoodSpawn(kind: string, point: Vector3, isShore: boolean, isExtra: boolean?): boolean
	local config = Config.Kinds[kind]
	if flat(point).Magnitude < (config.MinDistance or Config.MinDistance) or not getStandPoint(point.X, point.Z) then
		return false
	end
	for _, player in Players:GetPlayers() do
		local root = getRoot(player)
		if root and flat(root.Position - point).Magnitude < Config.Spawn.PlayerDistance then
			return false
		end
	end
	if config.Legend and not config.Bathes and not isFarFromAll(point) then
		return false
	end
	if config.Damage or config.Legend then -- 늑대와 곰, 전설의 동물은 시작 지점에서 먼 곳에만
		return flat(WorldBuilder.GetStart().Position - point).Magnitude >= (config.StartDistance or Config.Spawn.StartDistance)
	end
	-- 초식동물: 늑대와 곰이 가까이 없는 곳. 해변 근처는 후보의 일부만 받아들여서 섬 안쪽보다 드물게 생김
	local inland, beach = LandscapeBuilder.GetInland(point.X, point.Z), Config.Spawn.Beach
	if isShore then
		if inland > Config.Spawn.Shore[2] then -- 해변 자리를 찾지 못해 섬 전체에서 고른 후보
			return false
		end
	elseif not isExtra and (inland < beach.Inland or (inland < Config.Spawn.Inland and math.random() >= beach.Chance)) then
		return false
	end
	for _, other in animals do
		if not other.Dead and Config.Kinds[other.Kind].Damage and flat(other.Position - point).Magnitude < Config.Spawn.PredatorDistance then
			return false
		end
	end
	return true
end

-- 무리를 짓는 동물은 가까이에 함께 생김. 돌려주는 값: 만든 수
local function spawnGroup(kind: string): number
	local config = Config.Kinds[kind]
	local isShore = math.random() < (config.ShoreChance or 0)
	for _ = 1, if config.Legend then 300 else 60 do -- 전설의 동물은 조건이 까다로워서 더 많이 찾아봄
		local point = pickSpawnPoint(if isShore then "Shore" else config.Near)
		if isGoodSpawn(kind, point, isShore) then
			local count = if config.Pack then math.random(config.Pack[1], config.Pack[2]) else 1
			local made = 0
			for index = 1, count do
				local spot = if index == 1 then point else point + randomDirection() * math.random(6, 14)
				local position = getStandPoint(spot.X, spot.Z)
				if position then
					spawnAt(kind, position)
					made += 1
				end
			end
			return made
		end
	end
	return 0
end

-- 정해진 곳에 더 생기는 동물 한 마리 (Config.Extra). 그런 곳이 없거나 알맞은 자리가 없으면 false
local function spawnExtra(extra: any): boolean
	for _ = 1, 60 do
		local point = if extra.Near == "Grass" then pickGrassPoint() else pickConiferPoint()
		if point and isGoodSpawn(extra.Kind, point, false, true) then
			local position = getStandPoint(point.X, point.Z)
			if position then
				spawnAt(extra.Kind, position).Extra = extra
				return true
			end
		end
	end
	return false
end

local function pickKind(): string
	local total = 0
	for _, kind in Config.Kinds do
		total += kind.Weight
	end
	local roll = math.random() * total
	local picked = "Rabbit"
	for id, kind in Config.Kinds do
		if kind.Legend then
			continue -- 따로 한 마리씩 생김 (Refill)
		end
		picked = id
		roll -= kind.Weight
		if roll <= 0 then
			break
		end
	end
	return picked
end

local function removeAnimal(animal: Animal)
	local index = table.find(animals, animal)
	if index then
		table.remove(animals, index)
	end
	animal.Model:Destroy()
	for _, track in animal.Tracks do
		track:Destroy()
	end
end

-- 움직임 -------------------------------------------------------------------

-- 발자국: 정해진 수만큼만 만들고, 다 차면 가장 오래된 것을 옮겨 씀
local function leaveTrack(animal: Animal)
	animal.LastTrack = animal.Position
	local track = animal.Tracks[animal.NextTrack]
	if not track then
		track = Instance.new("Part")
		track.Name = "Track"
		track.Anchored = true
		track.CanCollide = false
		track.CanTouch = false
		track.CanQuery = false
		track.CastShadow = false
		local size = Config.Kinds[animal.Kind].TrackSize
		track.Size = Vector3.new(size * 0.6, 0.1, size)
		track.Color = Color3.fromRGB(120, 140, 165)
		track.Material = Enum.Material.SmoothPlastic
		track.Parent = trackFolder
		animal.Tracks[animal.NextTrack] = track
	end
	local spot = animal.Position + Vector3.new(0, 0.08, 0)
	track.CFrame = CFrame.lookAt(spot, spot + animal.Facing)
	animal.NextTrack = animal.NextTrack % Config.TrackCount + 1
end

local MAX_STRIDE = 6 -- 갈 수 있는 땅인지 확인하는 간격 (스터드)
-- goal 쪽으로 한 걸음. 돌려주는 값: "Moving"(가는 중) / "Arrived"(도착) / "Blocked"(막힘)
local function stepToward(animal: Animal, goal: Vector3, speed: number): string
	local offset = flat(goal - animal.Position)
	if offset.Magnitude < 1 then
		return "Arrived"
	end
	local direction = offset.Unit
	local config = Config.Kinds[animal.Kind]
	local length = math.min(speed * STEP, offset.Magnitude)
	local isInside = BuildService.GetFloorTop(animal.Position.X, animal.Position.Z) > -math.huge
	-- 빠른 동물(루돌프)이 벽이나 물을 건너뛰지 않게 MAX_STRIDE 마다 나눠서 확인하고, 막히면 그 앞까지만 감
	local count = math.max(1, math.ceil(length / MAX_STRIDE))
	local ground: Vector3? = nil
	for index = 1, count do
		local target = animal.Position + direction * length * index / count
		local spot = getStandPoint(target.X, target.Z) or (if config.Bathes then getSpringPoint(target.X, target.Z) else nil)
		if not spot or (not isInside and BuildService.GetFloorTop(target.X, target.Z) > -math.huge) then
			break -- 지은 집에는 들어가지 못함 (이미 들어와 있던 동물은 나갈 수 있음)
		end
		ground = spot
	end
	if not ground then
		return "Blocked"
	end
	animal.Position = ground
	animal.Facing = direction
	place(animal)
	setState(animal, if speed > math.max(9, config.WalkSpeed) then "Run" else "Walk")
	if (ground - animal.LastTrack).Magnitude >= Config.TrackSpacing then
		leaveTrack(animal)
	end
	return "Moving"
end

-- 평소: 조금 걷고, 잠깐 쉼
-- 배회할 다음 자리. 토끼(NearPlane) 말고는 비행기 근처(WanderRadius)로 가지 않고, 쫓거나 도망치다 들어와 있으면 바깥으로 돌아감
local function pickWanderGoal(animal: Animal): Vector3
	if Config.Kinds[animal.Kind].Bathes then -- 예티: 온천에서 멀어졌으면 돌아감. 길이 막히면 방향을 점점 크게 바꿈
		local home = flat(Vector3.new(GameConfig.Springs.X, 0, GameConfig.Springs.Z) - animal.Position)
		if home.Magnitude > Legends.HomeRadius then
			for try = 0, 8 do
				local spread = try * 20
				local goal = animal.Position + CFrame.Angles(0, math.rad(math.random(-spread, spread)), 0) * home.Unit * 40
				if getStandPoint(goal.X, goal.Z) or getSpringPoint(goal.X, goal.Z) then
					return goal
				end
			end
		end
	end
	local goal = animal.Position + randomDirection() * math.random(15, 45)
	if not Config.Kinds[animal.Kind].NearPlane and flat(goal).Magnitude < Config.WanderRadius then
		local outward = flat(animal.Position) -- 비행기가 (0, 0)
		outward = if outward.Magnitude > 0.1 then outward.Unit else randomDirection()
		-- 바다처럼 갈 수 없는 쪽이면 방향을 점점 크게 바꿔 다른 길을 찾음 (비행기가 해변 근처라 바깥쪽이 바다일 수 있음)
		for try = 0, 6 do
			local spread = 60 + try * 20
			goal = animal.Position + CFrame.Angles(0, math.rad(math.random(-spread, spread)), 0) * outward * 45
			if getStandPoint(goal.X, goal.Z) then
				break
			end
		end
	end
	return goal
end

local function wander(animal: Animal, now: number)
	if now < animal.RestUntil then
		setState(animal, "Idle")
		return
	end
	local goal = animal.Goal or pickWanderGoal(animal)
	animal.Goal = goal
	if stepToward(animal, goal, Config.Kinds[animal.Kind].WalkSpeed) ~= "Moving" then
		animal.Goal = nil
		animal.RestUntil = now + math.random(2, 6)
	end
end

-- 다쳐서 더 멀리 달아나는 초식동물인지. 임무용으로 생긴 온순한 동물은 다시 쫓을 수 있게 뺌
local function isWounded(animal: Animal): boolean
	return animal.HP < animal.MaxHP and not animal.AlertRange
end

local FLEE_SECONDS = 4 -- 한 번 달아나는 시간. 이만큼 지나도 위협이 가까우면 방향을 새로 정함
local function flee(animal: Animal, threat: Vector3, now: number)
	local away = flat(animal.Position - threat)
	away = if away.Magnitude > 0.1 then away.Unit else randomDirection()
	local config = Config.Kinds[animal.Kind]
	local scale = config.FleeScale or 1
	setMode(animal, "Flee", now)
	animal.Goal = animal.Position + CFrame.Angles(0, math.rad(math.random(-30, 30)), 0) * away * 70 * scale
	animal.FledFrom = threat
	animal.FleeUntil = now + (if isWounded(animal) then Config.WoundedFlee * scale / config.RunSpeed else FLEE_SECONDS)
end

-- 총이나 활을 겨누며 다가오는 사람을 알아챘는지 (Config.Stealth). 줄어든 거리 밖이면 모르고, 안에서는 정해진 시간마다 확률로 판정
local function isNoticed(animal: Animal, player: Player, distance: number, range: number): boolean
	local config, now = Config.Stealth, os.clock()
	if distance > range * config.RangeScale or now < (animal.NoticeAt[player] or 0) then
		return false
	end
	animal.NoticeAt[player] = now + config.Seconds
	return math.random() < SkillCatalog.GetNoticeChance(SkillCatalog.GetLevel(player, "Track")) -- 동물추적 레벨이 높을수록 덜 들킴
end

-- 알아챈 사람 가운데 가장 가까운 사람. 이미 달아나는 중이면 겨누고 있어도 바로 알아챔
local function findPlayer(animal: Animal, range: number): (Player?, BasePart?)
	local nearest, nearestRoot, nearestDistance = nil, nil, range
	for _, player in Players:GetPlayers() do
		local root = getRoot(player)
		if root then
			local distance = (root.Position - animal.Position).Magnitude
			local isHidden = player:GetAttribute("Aiming") == true and animal.Mode ~= "Flee"
			if distance <= nearestDistance and (not isHidden or isNoticed(animal, player, distance, range)) then
				nearest, nearestRoot, nearestDistance = player, root, distance
			end
		end
	end
	return nearest, nearestRoot
end

-- 가까운 늑대나 곰의 위치. 사냥 중이면 멀리서도 알아채고, 어슬렁거릴 때는 절반 거리에서 알아챔
local function findHunter(prey: Animal, range: number): Vector3?
	local nearest, nearestDistance = nil, range
	for _, other in animals do
		if not other.Dead and Config.Kinds[other.Kind].Damage and other.Mode ~= "Eat" then
			local distance = (other.Position - prey.Position).Magnitude * (if other.Mode == "Hunt" then 1 else 2)
			if distance <= nearestDistance then
				nearest, nearestDistance = other.Position, distance
			end
		end
	end
	return nearest
end

local function updatePrey(animal: Animal, now: number)
	local config = Config.Kinds[animal.Kind]
	local _, root = findPlayer(animal, animal.AlertRange or config.Range)
	local threat = if root then root.Position else findHunter(animal, config.Range)
	if threat and (animal.Mode ~= "Flee" or now - animal.ModeSince >= FLEE_SECONDS) then
		flee(animal, threat, now)
	end
	if animal.Mode ~= "Flee" then
		wander(animal, now)
		return
	end
	local result = stepToward(animal, animal.Goal or animal.Position, config.RunSpeed)
	if result ~= "Moving" and now < animal.FleeUntil and isWounded(animal) then
		-- 다쳤으면 멈추지 않고 정해진 거리만큼 계속 멀어짐. 막힌 곳이면 옆으로 비켜 감
		local away = flat(animal.Position - (animal.FledFrom or animal.Position))
		away = if away.Magnitude > 0.1 then away.Unit else randomDirection()
		local turn = if result == "Blocked" then (if math.random() < 0.5 then -1 else 1) * math.random(45, 100) else math.random(-30, 30)
		animal.Goal = animal.Position + CFrame.Angles(0, math.rad(turn), 0) * away * 60
	elseif result == "Blocked" then
		animal.Goal = animal.Position + randomDirection() * 40 -- 막힌 곳이면 다른 방향으로
	elseif result == "Arrived" or (now >= animal.FleeUntil and not threat) then
		setMode(animal, "Calm", now)
	end
end

local function giveUp(animal: Animal, now: number, calmSeconds: number)
	setMode(animal, "Calm", now)
	animal.Target = nil
	animal.CalledUntil = 0
	animal.CalmUntil = now + calmSeconds
end

-- 전투가 끝남: 상대가 있던 곳의 반대쪽으로 멀리 떠남
local function leave(animal: Animal, now: number)
	local character = animal.Target and animal.Target.Character
	local body = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	giveUp(animal, now, 0)
	setMode(animal, "Leave", now)
	-- 거리는 싸우던 자리(동물이 있던 곳)부터 잼. 상대 쪽으로 1 스터드 옮긴 점에서 멀어지게 해서 상대의 반대쪽으로 떠남
	local toward = if body then flat(body.Position - animal.Position) else Vector3.zero
	animal.FledFrom = animal.Position + (if toward.Magnitude > 0.1 then toward.Unit else Vector3.zero)
	animal.FleeUntil = now + Config.Leave.Seconds
end

local function updateLeave(animal: Animal, now: number)
	local offset = flat(animal.Position - (animal.FledFrom or animal.Position))
	if offset.Magnitude >= Config.Leave.Distance or now >= animal.FleeUntil then
		giveUp(animal, now, 0)
		return
	end
	local away = if offset.Magnitude > 0.1 then offset.Unit else randomDirection()
	local goal = animal.Goal or animal.Position + CFrame.Angles(0, math.rad(math.random(-15, 15)), 0) * away * 60
	animal.Goal = goal
	local result = stepToward(animal, goal, Config.Kinds[animal.Kind].RunSpeed * Config.Leave.Speed)
	if result == "Blocked" then
		-- 바다나 집에 막히면 옆으로 비켜서 계속 멀어짐
		local side = if math.random() < 0.5 then -1 else 1
		animal.Goal = animal.Position + CFrame.Angles(0, math.rad(side * math.random(45, 100)), 0) * away * 60
	elseif result == "Arrived" then
		animal.Goal = nil
	end
end

local function startWarn(animal: Animal, player: Player, now: number)
	setMode(animal, "Warn", now)
	animal.Target = player
	animal.CalledUntil = 0
end

-- 사람을 상대하고 있지 않은지
local function isRelaxed(animal: Animal): boolean
	return animal.Mode == "Calm" or animal.Mode == "Hunt" or animal.Mode == "Eat"
end

-- 늑대: 근처의 다른 늑대를 불러 같은 사람을 노리게 함
local function callPack(leader: Animal, mode: string, now: number)
	local range = Config.Kinds[leader.Kind].CallRange
	if not range then
		return
	end
	for _, other in animals do
		if other ~= leader and other.Kind == leader.Kind and not other.Dead and isRelaxed(other) and (other.Position - leader.Position).Magnitude <= range then
			setMode(other, mode, now)
			other.Target = leader.Target
			other.CalledUntil = now + 12
			other.GiveUpRange = math.max(leader.GiveUpRange, range)
		end
	end
end

local function startAttack(animal: Animal, player: Player, now: number, distance: number)
	setMode(animal, "Attack", now)
	animal.Target = player
	-- 멀리서 총을 맞았으면 그 거리까지는 쫓아감
	animal.GiveUpRange = math.max(Config.Kinds[animal.Kind].Range * 1.8, distance + 30)
end

local function tryHit(animal: Animal, root: BasePart, now: number): boolean
	local config = Config.Kinds[animal.Kind]
	local offset = root.Position - animal.Position
	if now < animal.NextAttack or flat(offset).Magnitude > config.Reach or math.abs(offset.Y) > 9 then
		return false
	end
	if BuildService.IsWallBetween(animal.Position + Vector3.new(0, animal.Height, 0), root.Position) then
		return false -- 지은 벽 너머의 사람은 물지 못함
	end
	animal.NextAttack = now + config.AttackCooldown
	onAttack(animal.Target :: Player, config.Name, math.round(config.Damage * animal.Power), animal.Kind)
	return true
end

-- 쓰러뜨림: 옆으로 눕히고, 시간이 지나면 치움
local function kill(animal: Animal)
	animal.Dead = true
	if Config.Kinds[animal.Kind].Legend then
		legendWait[animal.Kind] = Legends.RespawnDays
		legendKills[animal.Kind] = (legendKills[animal.Kind] or 0) + 1
	end
	setState(animal, "Dead")
	-- 누운 몸이 땅에 닿는 높이로 (몸통 너비의 절반)
	local lying = animal.Position + Vector3.new(0, AnimalShapes[animal.Kind].Parts[1].Size.X / 2, 0)
	animal.Root.CFrame = CFrame.lookAt(lying, lying + animal.Facing)
	task.delay(Config.CarcassSeconds, function()
		if animal.Model.Parent then
			removeAnimal(animal)
		end
	end)
end

local function startHunt(animal: Animal, now: number)
	local prey, nearestDistance = nil, Config.Hunt.Range
	for _, other in animals do
		local distance = (other.Position - animal.Position).Magnitude
		if not other.Dead and not Config.Kinds[other.Kind].Damage and not Config.Kinds[other.Kind].Legend and distance <= nearestDistance then
			prey, nearestDistance = other, distance
		end
	end
	if not prey then
		animal.HungryAt = now + 3 -- 주변에 없으면 돌아다니다가 다시 찾음
		return
	end
	-- 늑대는 무리가 함께 사냥
	for _, other in animals do
		local isPack = other == animal or (Config.Kinds[animal.Kind].Pack and other.Kind == animal.Kind and other.Mode == "Calm")
		if isPack and not other.Dead and (other.Position - animal.Position).Magnitude <= Config.Hunt.Range then
			setMode(other, "Hunt", now)
			other.Prey = prey
		end
	end
end

local function stopHunt(animal: Animal, now: number, hungryAfter: number)
	setMode(animal, "Calm", now)
	animal.HungryAt = now + hungryAfter
end

local function updateHunt(animal: Animal, now: number)
	local config = Config.Kinds[animal.Kind]
	local prey: Animal? = animal.Prey
	if not prey or not prey.Model.Parent then
		-- 먹이가 사라짐: 먹던 중이면 무리가 다 먹은 것, 쫓던 중이면 놓친 것
		local wasEating = animal.Mode == "Eat"
		stopHunt(animal, now, if wasEating then math.random(Config.Hunt.HungryAfter[1], Config.Hunt.HungryAfter[2]) else Config.Hunt.RetryAfter)
		return
	end
	local distance = flat(prey.Position - animal.Position).Magnitude

	if animal.Mode == "Eat" then
		if now - animal.ModeSince >= Config.Hunt.EatSeconds then
			stopHunt(animal, now, math.random(Config.Hunt.HungryAfter[1], Config.Hunt.HungryAfter[2]))
			removeAnimal(prey) -- 다 먹음
		elseif distance <= config.Reach or stepToward(animal, prey.Position, config.WalkSpeed) ~= "Moving" then
			face(animal, prey.Position)
			setState(animal, "Eat")
		end
		return
	end

	if prey.Dead then
		-- 무리의 다른 늑대가 잡았으면 함께 먹음
		setMode(animal, "Eat", now)
		animal.Prey = prey
		return
	end
	if now - animal.ModeSince >= (config.ChaseSeconds or Config.Hunt.ChaseSeconds) then
		stopHunt(animal, now, Config.Hunt.RetryAfter)
		return
	end
	if distance > config.Reach * 0.6 and stepToward(animal, prey.Position, config.HuntSpeed) == "Blocked" then
		stopHunt(animal, now, Config.Hunt.RetryAfter)
		return
	end
	if distance <= config.Reach and now >= animal.NextAttack then
		animal.NextAttack = now + config.AttackCooldown
		prey.HP -= config.HuntDamage * animal.Power
		prey.Model:SetAttribute("HP", math.max(0, prey.HP))
		if prey.HP <= 0 then
			kill(prey)
			onPreyKilled(prey)
		end
	end
end

-- 온천욕 (예티): 웅덩이로 걸어 들어가 앉아 있다가 일어남. 이동과 목욕을 하는 동안은 맞지 않는 한 사람을 건드리지 않음
local function startBathe(animal: Animal, now: number)
	local pools = LandscapeBuilder.SpringPools
	local pool = pools[math.random(#pools)]
	setMode(animal, "Bathe", now)
	animal.Goal = Vector3.new(pool.X, 0, pool.Z) + randomDirection() * math.random() * pool.Radius * 0.35
end

local function updateBathe(animal: Animal, now: number)
	local function finish(nextSeconds: number)
		giveUp(animal, now, 0)
		animal.BatheAt = now + nextSeconds
	end
	if animal.Goal then
		local result = stepToward(animal, animal.Goal, Config.Kinds[animal.Kind].WalkSpeed)
		if result == "Arrived" then
			animal.Goal = nil
			animal.RestUntil = now + math.random(Legends.BatheSeconds[1], Legends.BatheSeconds[2])
			setState(animal, "Bathe")
		elseif result == "Blocked" then
			finish(20) -- 길이 막힘. 조금 돌아다니다가 다시
		end
	elseif now >= animal.RestUntil then
		finish(math.random(Legends.BatheEvery[1], Legends.BatheEvery[2]))
	end
end

local function updatePredator(animal: Animal, now: number)
	local config = Config.Kinds[animal.Kind]
	if animal.Mode == "Bathe" then
		updateBathe(animal, now)
		return
	end
	if isRelaxed(animal) then
		local player = if now >= animal.CalmUntil then findPlayer(animal, config.Range) else nil
		if player then
			startWarn(animal, player, now)
			callPack(animal, "Warn", now)
			onWarn(player, animal.Kind)
		elseif animal.Mode ~= "Calm" then
			updateHunt(animal, now)
		else
			if config.HuntDamage and now >= animal.HungryAt then
				startHunt(animal, now)
			elseif config.Bathes and now >= animal.BatheAt then
				startBathe(animal, now)
			end
			if animal.Mode == "Calm" then
				wander(animal, now)
			end
		end
		return
	end

	if animal.Mode == "Leave" then
		updateLeave(animal, now)
		return
	end

	local target = animal.Target
	local root = getRoot(target)
	if not target or not root then
		leave(animal, now) -- 상대가 기절함. 함께 위협하던 늑대도 같이 떠남
		return
	end
	local distance = (root.Position - animal.Position).Magnitude

	if animal.Mode == "Warn" then
		if distance <= config.Range then
			animal.CalledUntil = 0 -- 불려 온 늑대도 도착한 뒤에는 거리 규칙을 따름
		elseif now >= animal.CalledUntil then
			giveUp(animal, now, 0) -- 물러났으니 위협을 멈춤. 다시 들어오면 처음부터 10초
			return
		end
		if now - animal.ModeSince >= Config.WarnSeconds and distance <= config.Range then
			startAttack(animal, target, now, distance)
			return
		end
		-- 너무 멀면 다가가고, 아니면 바라보며 으르렁거림
		if distance > config.WarnDistance and stepToward(animal, root.Position, config.WalkSpeed * (if now < animal.CalledUntil then 2.5 else 1)) == "Moving" then
			return
		end
		face(animal, root.Position)
		setState(animal, "Warn")
		return
	end

	-- Attack
	if distance > animal.GiveUpRange then
		leave(animal, now) -- 상대가 달아남
		return
	end
	if now < animal.RestUntil then
		face(animal, root.Position)
		setState(animal, "Warn") -- 돌진을 마치고 숨을 고름. 이때가 달아날 틈
		return
	end
	if config.Charge then
		-- 곰: 시작할 때 정한 곳까지 곧게 돌진
		if not animal.Goal then
			local direction = flat(root.Position - animal.Position)
			direction = if direction.Magnitude > 0.1 then direction.Unit else animal.Facing
			animal.Goal = root.Position + direction * config.Charge.Overrun
		end
		local result = stepToward(animal, animal.Goal :: Vector3, config.RunSpeed)
		if tryHit(animal, root, now) or result ~= "Moving" then
			animal.Goal = nil
			animal.RestUntil = now + config.Charge.Rest
			if result == "Blocked" then
				leave(animal, now)
			end
		end
	else
		if flat(root.Position - animal.Position).Magnitude > config.Reach * 0.7 then
			if stepToward(animal, root.Position, config.RunSpeed) == "Blocked" then
				leave(animal, now) -- 비행기나 집 근처로 피한 사람은 쫓지 못함
				return
			end
		else
			face(animal, root.Position)
			setState(animal, "Idle")
		end
		tryHit(animal, root, now)
	end
end

-- 총소리에 놀란 동물: 정해진 시간 동안 소리가 난 곳의 반대쪽으로 달림
local function updateScared(animal: Animal, now: number)
	if now >= animal.FleeUntil then
		giveUp(animal, now, 3)
		return
	end
	local away = flat(animal.Position - (animal.ScaredFrom or animal.Position))
	away = if away.Magnitude > 0.1 then away.Unit else randomDirection()
	local goal = animal.Goal or animal.Position + CFrame.Angles(0, math.rad(math.random(-25, 25)), 0) * away * 200
	animal.Goal = goal
	if stepToward(animal, goal, Config.Kinds[animal.Kind].RunSpeed) ~= "Moving" then
		-- 막힌 곳이면 옆으로 비켜서 계속 멀어짐
		local side = if math.random() < 0.5 then -1 else 1
		animal.Goal = animal.Position + CFrame.Angles(0, math.rad(side * math.random(45, 100)), 0) * away * 60
	end
end

-- 총소리: position 주위의 동물을 놀라게 함. except: 총에 맞은 동물 (따로 반응함)
function AnimalService.Scare(position: Vector3, except: Animal?)
	local now = os.clock()
	for _, animal in animals do
		if animal ~= except and not animal.Dead and not Config.Kinds[animal.Kind].IsFearless and (animal.Position - position).Magnitude <= Config.Gunshot.Range then
			setMode(animal, "Scared", now)
			animal.Target = nil
			animal.CalledUntil = 0
			animal.ScaredFrom = position
			animal.FleeUntil = now + Config.Gunshot.Seconds * (0.8 + 0.4 * math.random()) -- 한꺼번에 멈추지 않게
		end
	end
end

function AnimalService.IsAlive(kind: string): boolean
	for _, animal in animals do
		if animal.Kind == kind and not animal.Dead then
			return true
		end
	end
	return false
end

-- 모자란 수만큼 채움 (매일 아침). 초식동물이 피해서 생길 수 있게 늑대와 곰부터 자리를 정함
function AnimalService.Refill()
	-- 전설의 동물: 없는 종류를 한 마리씩. 잡힌 것은 RespawnDays 만큼 아침이 지난 뒤. 자리를 못 찾으면 다음 날 아침에 다시
	for kind, config in Config.Kinds do
		if not config.Legend or AnimalService.IsAlive(kind) then
			continue
		end
		legendWait[kind] = (legendWait[kind] or 0) - 1
		if legendWait[kind] <= 0 then
			print(string.format("[AnimalService] %s %s", config.Name, if spawnGroup(kind) > 0 then "나타남" else "놓을 자리를 못 찾음"))
		end
	end
	local missing = Config.Count
	for _, animal in animals do
		missing -= if animal.Dead or animal.Extra or Config.Kinds[animal.Kind].Legend then 0 else 1
	end
	local predators, preys = {}, {}
	for _ = 1, missing do
		local kind = pickKind()
		table.insert(if Config.Kinds[kind].Damage then predators else preys, kind)
	end
	for _, kinds in { predators, preys } do
		for _, kind in kinds do
			if missing <= 0 then
				break
			end
			missing -= spawnGroup(kind)
		end
	end
	-- 마른풀밭의 토끼와 침엽수림의 사슴은 따로 세어서 더 채움
	for _, extra in Config.Extra do
		local alive = 0
		for _, animal in animals do
			alive += if animal.Extra == extra and not animal.Dead then 1 else 0
		end
		local made = 0
		for _ = alive + 1, extra.Count do
			made += if spawnExtra(extra) then 1 else 0
		end
		print(string.format("[AnimalService] %s에 %s %d마리 추가 (모두 %d마리)", if extra.Near == "Grass" then "마른풀밭" else "침엽수림", Config.Kinds[extra.Kind].Name, made, alive + made))
	end
end

-- 새 판: 모두 치움 (다시 채우는 것은 Refill)
function AnimalService.Clear()
	table.clear(legendWait)
	table.clear(legendKills)
	for index = #animals, 1, -1 do
		removeAnimal(animals[index])
	end
end

-- 한 번만 부름. warn(player, 종류 Id): 위협 시작, attack(player, 이름, 피해): 물거나 들이받음,
-- preyKilled(동물): 늑대나 곰이 초식동물을 잡음
function AnimalService.Start(warn: (Player, string) -> (), attack: (Player, string, number) -> (), preyKilled: (Animal) -> ())
	onWarn, onAttack, onPreyKilled = warn, attack, preyKilled
	task.spawn(function()
		while true do
			task.wait(STEP)
			local now = os.clock()
			for _, animal in table.clone(animals) do -- 도는 동안 목록이 바뀌어도 안전하게
				if animal.Dead or not animal.Model.Parent then
					continue
				elseif animal.Mode == "Scared" then
					updateScared(animal, now)
				elseif Config.Kinds[animal.Kind].Damage then
					updatePredator(animal, now)
				else
					updatePrey(animal, now)
				end
			end
		end
	end)
end

-- 사냥 ---------------------------------------------------------------------
local function getCenter(animal: Animal): Vector3
	return animal.Position + Vector3.new(0, animal.Height, 0)
end

-- 쏘기: origin 에서 aim 쪽으로 겨눈 동물. 사이에 나무나 언덕이 있으면 맞힐 수 없음
function AnimalService.FindTarget(origin: Vector3, aim: Vector3, range: number): (Animal?, number)
	local offset = aim - origin
	if offset.Magnitude < 0.1 then
		return nil, 0
	end
	local direction = offset.Unit
	local best, bestAngle, bestDistance = nil, math.huge, 0
	for _, animal in animals do
		local toAnimal = getCenter(animal) - origin
		local distance = toAnimal.Magnitude
		if animal.Dead or distance > range or distance < 0.1 then
			continue
		end
		local angle = math.acos(math.clamp(direction:Dot(toAnimal.Unit), -1, 1))
		local allowed = math.max(math.rad(3), math.atan((Config.Kinds[animal.Kind].HitSize or 3) / distance)) -- 조금 빗나가게 겨눠도 인정
		if angle <= allowed and angle < bestAngle then
			best, bestAngle, bestDistance = animal, angle, distance
		end
	end
	if not best then
		return nil, 0
	end
	local ignored: { Instance } = { folder, trackFolder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignored, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	if workspace:Raycast(origin, getCenter(best) - origin, params) then
		return nil, 0
	end
	return best, bestDistance
end

-- 때리기: 가까이에 있는 동물. 앞쪽을 먼저 고르고, 옆이나 뒤에 있으면 몸을 돌려서 때림
function AnimalService.FindNear(from: CFrame, range: number): Animal?
	local nearest, nearestScore = nil, math.huge
	for _, animal in animals do
		local offset = animal.Position - from.Position
		local distance = math.max(0, flat(offset).Magnitude - (Config.Kinds[animal.Kind].Size or 0)) -- 몸이 큰 동물은 가운데에서 멀어도 닿음
		local isAhead = distance < 2 or from.LookVector:Dot(flat(offset).Unit) > 0.2
		local score = distance + (if isAhead then 0 else range)
		if not animal.Dead and distance <= range and math.abs(offset.Y) < 10 and score < nearestScore then
			nearest, nearestScore = animal, score
		end
	end
	return nearest
end

function AnimalService.GetName(animal: Animal): string
	return Config.Kinds[animal.Kind].Name
end

-- 전설의 동물의 상자를 놓을 땅: 쓰러진 몸에서 toward 쪽으로 조금 떨어진 곳. 온천 안이면 물 밖까지 나감
function AnimalService.GetDropSpot(animal: Animal, toward: Vector3): Vector3
	local way = flat(toward - animal.Position)
	way = if way.Magnitude > 0.1 then way.Unit else animal.Facing
	for step = 0, 20 do
		local spot = animal.Position + way * (6 + (Config.Kinds[animal.Kind].Size or 0) + step * 3)
		local ground = getStandPoint(spot.X, spot.Z)
		if ground and BuildService.GetFloorTop(spot.X, spot.Z) == -math.huge then
			return ground
		end
	end
	return animal.Position
end

-- 맞거나 총알이 스쳤을 때: 도망형은 달아나고, 늑대와 곰은 바로 공격
function AnimalService.Provoke(animal: Animal, player: Player, from: Vector3)
	if animal.Dead then
		return
	end
	local now = os.clock()
	if not Config.Kinds[animal.Kind].Damage then
		flee(animal, from, now)
	elseif animal.Mode ~= "Attack" then
		startAttack(animal, player, now, (from - animal.Position).Magnitude)
		callPack(animal, "Attack", now)
	end
end

-- 피해 주기. 돌려주는 값: 이번에 쓰러졌는지
function AnimalService.Damage(animal: Animal, amount: number, player: Player, from: Vector3): boolean
	if animal.Dead then
		return false
	end
	animal.HP -= amount
	animal.Model:SetAttribute("HP", math.max(0, animal.HP))
	if animal.HP > 0 then
		AnimalService.Provoke(animal, player, from)
		return false
	end
	kill(animal)
	return true
end

function AnimalService.Remove(animal: Animal)
	if animal.Model.Parent then
		removeAnimal(animal)
	end
end

-- 모델(클라이언트가 고른 것)에 해당하는, range 안의 살아 있는 동물 (추적 스킬). 아니면 nil
function AnimalService.FindByModel(model: any, position: Vector3, range: number): Animal?
	for _, animal in animals do
		if animal.Model == model and not animal.Dead and (animal.Position - position).Magnitude <= range then
			return animal
		end
	end
	return nil
end

-- range 안의 살아 있는 동물 가운데 가장 가까운 것 (추적 스킬)
function AnimalService.FindNearest(position: Vector3, range: number): Animal?
	local nearest, nearestDistance = nil, range
	for _, animal in animals do
		local distance = (animal.Position - position).Magnitude
		if not animal.Dead and distance <= nearestDistance then
			nearest, nearestDistance = animal, distance
		end
	end
	return nearest
end

-- 임무 (TutorialService) -----------------------------------------------------
-- 앞이 나무나 언덕에 가리지 않았는지
local function canSee(from: Vector3, to: Vector3): boolean
	local ignored: { Instance } = { folder, trackFolder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignored, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignored
	return workspace:Raycast(from, to - from, params) == nil
end

-- center 에서 range { 최소, 최대 } 만큼 떨어진 곳에 한 마리를 만듦. 될 수 있으면 center 에서 보이는 곳에
-- alertRange: 사람을 알아채는 거리 (생략하면 원래대로). 놓을 곳이 없으면 nil
function AnimalService.SpawnNear(kind: string, center: Vector3, range: { number }, alertRange: number?): Animal?
	local hidden: Vector3? = nil
	for _ = 1, 60 do
		local spot = center + randomDirection() * (range[1] + math.random() * (range[2] - range[1]))
		local ground = getStandPoint(spot.X, spot.Z)
		if not ground or BuildService.GetFloorTop(spot.X, spot.Z) > -math.huge then
			continue
		end
		local isCrowded = false
		for _, player in Players:GetPlayers() do -- 다른 사람 바로 옆에는 만들지 않음
			local root = getRoot(player)
			isCrowded = isCrowded or (root ~= nil and flat(root.Position - ground).Magnitude < range[1] * 0.8)
		end
		if isCrowded then
			continue
		end
		if canSee(center + Vector3.new(0, 2, 0), ground + Vector3.new(0, AnimalShapes[kind].Height, 0)) then
			hidden = ground
			break
		end
		hidden = hidden or ground
	end
	if not hidden then
		return nil
	end
	local animal = spawnAt(kind, hidden)
	animal.AlertRange = alertRange
	if alertRange then
		animal.Model:SetAttribute("NoticeRange", alertRange * Config.Stealth.RangeScale)
	end
	return animal
end

-- range 안에서 가장 가까운 kind. isEasy: 온순한 것만, canLoot: 아직 꺼낼 것이 남은 잡은 동물이 있으면 그것부터
function AnimalService.FindKind(kind: string, position: Vector3, range: number, isEasy: boolean, canLoot: boolean): Animal?
	local best, bestDistance = nil, range
	for _, animal in animals do
		if animal.Kind ~= kind or not animal.Model.Parent then
			continue
		end
		local distance = flat(animal.Position - position).Magnitude
		if animal.Dead then
			if canLoot and distance < 80 and Inventory.CountAll(animal.Model) > 0 then
				return animal
			end
		elseif distance < bestDistance and (not isEasy or animal.AlertRange) then
			best, bestDistance = animal, distance
		end
	end
	return best
end

return AnimalService
