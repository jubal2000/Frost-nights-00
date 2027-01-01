-- StarterPlayer -> StarterPlayerScripts -> Tester (LocalScript)
-- 로컬 파일: src/client/Tester.client.luau
--
-- 로컬 LLM 테스터의 몸 (Studio 에서만). 서버의 TesterService 가 속성 Tester 를 붙인 가짜 플레이어에서만 움직임
--   로비: 1번이 방을 만들고 나머지가 들어온 뒤 모두 OK. 섬: 주변을 살펴 보내고(observe) → LLM 이 고른 행동을 그대로 함(perform) → 결과를 다음에 알려 줌
--   사람과 같은 길로 요청함: 걸어가서 안내가 나오면 누르고, 나머지는 화면의 버튼과 같은 PlayerAction 을 보냄. 할 수 있는지는 서버가 판단
--   행동을 더하면 ACTIONS 와 tools/testers.py 의 ACTIONS 를 함께 고칠 것

local CollectionService = game:GetService("CollectionService")
local LogService = game:GetService("LogService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if not RunService:IsStudio() then
	return
end

local player = Players.LocalPlayer
while not player:GetAttribute("Tester") do
	player:GetAttributeChangedSignal("Tester"):Wait()
end

local TesterAsk = ReplicatedStorage:WaitForChild("TesterAsk") :: RemoteFunction
local LobbyEvent = ReplicatedStorage:WaitForChild("LobbyEvent")
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local BuildCatalog = require(ReplicatedStorage:WaitForChild("BuildCatalog"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local RecipeCatalog = require(ReplicatedStorage:WaitForChild("RecipeCatalog"))
local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))
local TutorialSteps = require(ReplicatedStorage:WaitForChild("TutorialSteps"))

local index: number = player:GetAttribute("Tester")
local ROOM_TITLE = "로컬 LLM 테스트"
local GATHER_SECONDS = 60 -- 이만큼 기다려도 모두 모이지 않으면 있는 사람끼리 시작
local SEE_RANGE = 120 -- 이 거리 안의 것을 LLM 에게 알려 줌 (스터드)
local FLAT = Vector3.new(1, 0, 1)
local GEAR_SLOTS = { "Gear1", "Gear2", "Gear3", "Gear4" }

-- 기록 -------------------------------------------------------------------------
local function log(level: string, message: string)
	task.spawn(function()
		pcall(TesterAsk.InvokeServer, TesterAsk, "Log", { Level = level, Message = message })
	end)
end

local logged: { [string]: number } = {} -- 같은 오류를 계속 보내지 않게
LogService.MessageOut:Connect(function(message, kind)
	local isError = kind == Enum.MessageType.MessageError
	if string.find(message, "Infinite yield possible") and workspace:GetAttribute("LobbyOpen") then
		return -- 섬은 로비가 끝난 뒤에 만들어지므로 기다리는 것이 정상
	end
	if (isError or kind == Enum.MessageType.MessageWarning) and os.clock() - (logged[message] or -math.huge) > 10 then
		logged[message] = os.clock()
		log(if isError then "Error" else "Warning", message)
	end
end)

-- 로비: 같은 방에 모여 시작 ------------------------------------------------------
local function playLobby()
	while workspace:GetAttribute("LobbyOpen") == nil do
		task.wait(0.2)
	end
	local state: any = nil
	local connection = LobbyEvent.OnClientEvent:Connect(function(kind, value)
		if kind == "State" then
			state = value
		elseif kind == "Notice" then
			log("Info", "로비 알림: " .. tostring(value))
		end
	end)
	LobbyEvent:FireServer("Hello")
	local startedAt = os.clock()
	while workspace:GetAttribute("LobbyOpen") do
		task.wait(1)
		local room = state and state.Room
		if not state then
			LobbyEvent:FireServer("Hello")
		elseif not room and index == 1 then
			LobbyEvent:FireServer("Create", { Title = ROOM_TITLE, Max = state.MaxMembers, Password = "" })
		elseif not room then
			for _, entry in state.Rooms or {} do
				if entry.Title == ROOM_TITLE and not entry.IsPlaying then
					LobbyEvent:FireServer("Join", entry.Id, "")
					break
				end
			end
		else
			local isFull = #room.Members >= (workspace:GetAttribute("TesterCount") or 1)
			local isReady = false
			for _, member in room.Members do
				isReady = isReady or member.UserId == player.UserId and member.IsReady
			end
			if not isReady and (isFull or os.clock() - startedAt > GATHER_SECONDS) then
				LobbyEvent:FireServer("Ready", true)
			end
		end
	end
	connection:Disconnect()
end

-- 내 상태 ----------------------------------------------------------------------
local function getBody(): (BasePart?, Humanoid?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 then
		return root, humanoid
	end
	return nil, nil
end

local function flatDistance(a: Vector3, b: Vector3): number
	return ((a - b) * FLAT).Magnitude
end

local notices: { string } = {} -- 마지막 판단 뒤에 화면에 나온 알림
local hurtAt = 0 -- 마지막으로 다친 시각. 하던 일을 멈추고 다시 판단함
local openedContainer: Instance? = nil
GameEvent.OnClientEvent:Connect(function(kind, payload)
	if kind == "Notify" then
		table.insert(notices, payload.Message)
		if #notices > 6 then
			table.remove(notices, 1)
		end
	elseif kind == "Hurt" then
		hurtAt = os.clock()
	elseif kind == "OpenContainer" then
		openedContainer = payload.Container
	end
end)

-- 걷기 -------------------------------------------------------------------------
local ON_THE_WAY = "아직 가는 중"
local actionStartedAt = 0
local function isInterrupted(): boolean
	return player:GetAttribute("Downed") == true or hurtAt > actionStartedAt
end

local function getUp()
	if (player:GetAttribute("Resting") or "") ~= "" then
		PlayerAction:FireServer("StopRest")
		task.wait(0.5)
	end
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
local function findGround(position: Vector3): Vector3
	groundParams.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(Vector3.new(position.X, position.Y + 200, position.Z), Vector3.new(0, -500, 0), groundParams)
	return if hit then hit.Position else position
end

-- 가는 쪽 바로 앞이 다칠 만큼 깊은지 (추락 피해는 키의 3배부터. GameConfig.Fall)
local cliffParams = RaycastParams.new()
cliffParams.FilterType = Enum.RaycastFilterType.Exclude
cliffParams.RespectCanCollide = true
local function isCliff(root: BasePart, to: Vector3): boolean
	local offset = (to - root.Position) * FLAT
	if offset.Magnitude < 1 then
		return false
	end
	cliffParams.FilterDescendantsInstances = { player.Character :: Model }
	local floor = workspace:Raycast(root.Position, Vector3.new(0, -6, 0), cliffParams)
	if floor and not floor.Instance:IsA("Terrain") then
		return false -- 지붕이나 나무처럼 땅이 아닌 곳에 올라섰으면 사람처럼 뛰어내림 (아니면 갇힘)
	end
	return workspace:Raycast(root.Position + offset.Unit * 5 + Vector3.new(0, 3, 0), Vector3.new(0, -20, 0), cliffParams) == nil
end

local FAR = 250 -- 길찾기가 한 번에 찾기 어려운 거리. 이보다 멀면 나눠서 감
local function findPath(from: Vector3, goal: Vector3): { any }
	local offset = (goal - from) * FLAT
	if offset.Magnitude > FAR then
		goal = findGround(from + offset.Unit * FAR * 0.8)
	end
	local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 8 })
	local isOk = pcall(path.ComputeAsync, path, from, goal)
	if isOk and path.Status == Enum.PathStatus.Success then
		return path:GetWaypoints()
	end
	return { { Position = goal, Action = Enum.PathWaypointAction.Walk } } -- 길을 못 찾으면 곧장
end

-- goal 에서 stopAt 안까지 걸어감. 돌려주는 값: 도착했는지, 못 했으면 까닭
local function walkTo(goal: Vector3, stopAt: number, seconds: number): (boolean, string)
	getUp()
	local endsAt = os.clock() + seconds
	for _ = 1, 3 do -- 막히면 길을 다시 찾음
		local root, humanoid = getBody()
		if not root or not humanoid then
			return false, "몸이 없음"
		end
		local isStuck = false
		for _, point in findPath(root.Position, goal) do
			local movedAt, best = os.clock(), math.huge
			while true do
				local left = flatDistance(root.Position, goal)
				if left <= stopAt then
					humanoid:MoveTo(root.Position)
					return true, "도착"
				elseif not root.Parent or humanoid.Health <= 0 then
					return false, "몸이 없음"
				elseif isInterrupted() then
					humanoid:MoveTo(root.Position)
					return false, "다치거나 쓰러져서 멈춤"
				elseif os.clock() > endsAt then
					humanoid:MoveTo(root.Position)
					return false, string.format("%s (남은 거리 %d)", ON_THE_WAY, left)
				end
				local distance = flatDistance(root.Position, point.Position)
				if distance < 2.5 then
					break
				end
				if humanoid.FloorMaterial ~= Enum.Material.Air and isCliff(root, point.Position) then
					humanoid:MoveTo(root.Position)
					isStuck = true
					break
				end
				if distance < best - 0.5 then
					best, movedAt = distance, os.clock()
				elseif os.clock() - movedAt > 3 then
					isStuck = true
					break
				elseif os.clock() - movedAt > 1.2 then
					humanoid.Jump = true
				end
				if point.Action == Enum.PathWaypointAction.Jump and distance < 6 then
					humanoid.Jump = true
				end
				humanoid:MoveTo(point.Position)
				task.wait(0.1)
			end
			if isStuck then
				break
			end
		end
		if not isStuck and flatDistance(root.Position, goal) <= stopAt + 1.5 then
			return true, "도착"
		end
	end
	local root = getBody()
	if root then
		log("Stuck", string.format("길이 막힘: (%d, %d, %d) 에서 (%d, %d, %d) 로 가지 못함", root.Position.X, root.Position.Y, root.Position.Z, goal.X, goal.Y, goal.Z))
	end
	return false, "벼랑이나 장애물에 막혀서 가지 못함"
end

local function lookAt(position: Vector3)
	local root = getBody()
	if root and flatDistance(root.Position, position) > 0.5 then
		root.CFrame = CFrame.lookAt(root.Position, Vector3.new(position.X, root.Position.Y, position.Z))
	end
end

-- 살펴보기 ----------------------------------------------------------------------
local prompts: { [ProximityPrompt]: boolean } = {}
local shown: { [ProximityPrompt]: boolean } = {}
local function addPrompt(instance: Instance)
	if instance:IsA("ProximityPrompt") then
		prompts[instance] = true
	end
end
workspace.DescendantAdded:Connect(addPrompt)
workspace.DescendantRemoving:Connect(function(instance)
	if instance:IsA("ProximityPrompt") then
		prompts[instance], shown[instance] = nil, nil
	end
end)
for _, instance in workspace:GetDescendants() do
	addPrompt(instance)
end
ProximityPromptService.PromptShown:Connect(function(prompt)
	shown[prompt] = true
end)
ProximityPromptService.PromptHidden:Connect(function(prompt)
	shown[prompt] = nil
end)

-- 이번에 알려 준 것들: LLM 이 고른 번호 → 실제 사물
local targets: { [string]: { Kind: string, Instance: Instance?, Position: Vector3, Name: string } } = {}

local DIRECTIONS = { "동", "남동", "남", "남서", "서", "북서", "북", "북동" } -- +X 동, +Z 남
local function getDirection(from: Vector3, to: Vector3): string
	local angle = math.atan2(to.Z - from.Z, to.X - from.X)
	return DIRECTIONS[math.round(angle / (math.pi / 4)) % 8 + 1]
end

type Found = { Instance: Instance, Position: Vector3, Name: string, Note: string?, Distance: number }

-- 가까운 것부터 limit 개. 이름이 같은 것은 perName 개까지만
local function pick(list: { Found }, prefix: string, kind: string, limit: number, perName: number, from: Vector3): { any }
	table.sort(list, function(a, b)
		return a.Distance < b.Distance
	end)
	local result, counts = {}, {}
	for _, found in list do
		counts[found.Name] = (counts[found.Name] or 0) + 1
		if #result < limit and counts[found.Name] <= perName then
			local id = prefix .. (#result + 1)
			targets[id] = { Kind = kind, Instance = found.Instance, Position = found.Position, Name = found.Name }
			table.insert(result, { Id = id, Name = found.Name, Note = found.Note, Distance = math.round(found.Distance), Direction = getDirection(from, found.Position) })
		end
	end
	return result
end

local function add(list: { Found }, from: Vector3, instance: Instance, position: Vector3, name: string, note: string?, range: number?)
	local distance = (position - from).Magnitude
	if distance <= (range or SEE_RANGE) then
		table.insert(list, { Instance = instance, Position = position, Name = name, Note = note, Distance = distance })
	end
end

local function getBag(): { any }
	local bag = {}
	for slot = 1, Inventory.GetCapacity(player) do
		local id, count, _, expire = Inventory.Read(player, slot)
		local item = Inventory.Items[id]
		if item and not Inventory.IsSpoiled(id, expire) then -- 못쓰게 된 음식은 쓸 수 없음
			table.insert(bag, {
				Id = id, Name = item.Name, Count = count,
				Use = if item.Hunger then "먹기" elseif item.Slots then "장착" elseif item.UseText then item.UseText else nil,
				CanCook = item.CooksTo ~= nil,
			})
		end
	end
	return bag
end

local function getGear(): { any }
	local gear = {}
	for _, slotId in GEAR_SLOTS do
		local id, durability = Inventory.GetEquipped(player, slotId)
		if id ~= "" then
			table.insert(gear, { Id = id, Name = Inventory.Items[id].Name, Durability = durability, IsHeld = player:GetAttribute("HeldSlot") == slotId })
		end
	end
	return gear
end

-- 지금 재료와 레벨로 만들 수 있는 것
local function getRecipes(): { any }
	local list = {}
	for _, recipe in RecipeCatalog.List do
		local canMake = RecipeCatalog.IsKnown(player, recipe) and (recipe.Skill == "Cook" or SkillCatalog.GetLevel(player, recipe.Skill) >= recipe.Level)
		for _, cost in recipe.Cost do
			canMake = canMake and Inventory.Count(player, cost[1]) >= cost[2]
		end
		if canMake and (not recipe.Tool or Inventory.Count(player, recipe.Tool) > 0) and #list < 10 then
			table.insert(list, { Id = recipe.Id, Name = recipe.Name, NeedsFire = recipe.NeedsFire == true })
		end
	end
	return list
end

local function getMission(root: BasePart): any
	local mission = player:GetAttribute("TutorialMission") or 0
	local info = TutorialSteps[mission]
	local step = info and info.Steps[player:GetAttribute("TutorialStep") or 1]
	if not step then
		return nil
	end
	local target = player:GetAttribute("TutorialTarget")
	if typeof(target) == "Vector3" then
		targets.mission = { Kind = "Place", Instance = nil, Position = target, Name = player:GetAttribute("TutorialTargetName") or "" }
	end
	return {
		Number = mission, Step = player:GetAttribute("TutorialStep"), Title = info.Title, Text = step.Text, Hint = step.Hint,
		Detail = player:GetAttribute("TutorialDetail"), TargetName = if targets.mission then targets.mission.Name else nil,
		TargetDistance = if targets.mission then math.round((targets.mission.Position - root.Position).Magnitude) else nil,
	}
end

local INJURIES = { Fracture = "골절", Bleeding = "출혈", SevereWound = "심각한 상처", Parasite = "감염(기생충)", Scurvy = "괴혈병", ScurvyRisk = "괴혈병 위험", Starving = "배고픔 상태", SpringDizzy = "어지러움" }

local function getMateNote(other: Player): string
	if not other:GetAttribute("Downed") then
		return "HP " .. math.round(other:GetAttribute("HP") or 0)
	end
	local left = (other:GetAttribute("DownUntil") or 0) - workspace:GetServerTimeNow()
	return if left > 0 then string.format("기절함! %d초 안에 interact 로 심폐소생술", left) else "기절함. 늦어서 심폐소생술은 못 하고, 곧 마지막으로 잔 곳에서 깨어남"
end

-- 가장 가까운 물과 얼음. 지형을 위에서 내려다보며 여러 방향과 거리를 살핌 (낚시할 수 있는 자리인지는 서버가 판단)
local WATER, ICE = "물가 (바로 낚시할 수 있음)", "언 호수나 강 (얼음 구멍을 뚫고 낚시)"
local WATER_RINGS = { 8, 14, 22, 32, 44, 60, 80, 105, 135, 170, 210, 250 }
local function findWaters(from: Vector3): { Found }
	groundParams.FilterDescendantsInstances = { workspace.Terrain }
	local list: { Found } = {}
	local isFound: { [string]: boolean } = {}
	for _, distance in WATER_RINGS do
		for turn = 0, 23 do
			local angle = turn * math.pi / 12
			local above = from + Vector3.new(math.cos(angle) * distance, 60, math.sin(angle) * distance)
			local hit = workspace:Raycast(above, Vector3.new(0, -200, 0), groundParams)
			local name = if not hit then nil
				elseif hit.Material == Enum.Material.Water then WATER
				elseif hit.Material == Enum.Material.Ice and hit.Normal.Y > 0.9 then ICE
				else nil
			if hit and name and not isFound[name] then
				isFound[name] = true
				add(list, from, workspace.Terrain, hit.Position, name, nil, 300)
			end
		end
	end
	return list
end

local function observe(root: BasePart, last: any): any
	table.clear(targets)
	local from = root.Position
	local things, animals, fires, trees, mates = {}, {}, {}, {}, {}
	for prompt in prompts do
		local part = prompt.Parent
		if prompt.Enabled and part and part:IsA("BasePart") and not (player.Character and part:IsDescendantOf(player.Character)) then
			add(things, from, prompt, part.Position, string.format("%s: %s", prompt.ActionText, prompt.ObjectText))
		end
	end
	local folder = workspace:FindFirstChild("Animals")
	for _, model in if folder then folder:GetChildren() else {} do
		local body = model:FindFirstChild("Root")
		if body and model:GetAttribute("State") ~= "Dead" then
			add(animals, from, model, body.Position, model:GetAttribute("DisplayName") or model.Name, model:GetAttribute("State"), 160)
		end
	end
	for _, source in CollectionService:GetTagged("FireSource") do
		if source:IsDescendantOf(workspace) then
			add(fires, from, source, source:GetPivot().Position, source:GetAttribute("FireName") or "난로", if source:GetAttribute("Lit") then "타는 중" else "꺼짐")
		end
	end
	local world = workspace:FindFirstChild("FrostWorld")
	for _, part in if world then world:GetChildren() else {} do
		if (part.Name == "DeadTree" or part.Name == "Conifer") and part:IsA("BasePart") and part.CanCollide then
			add(trees, from, part, part.Position, "나무", nil)
		end
	end
	for _, other in Players:GetPlayers() do
		local body = other ~= player and other.Character and other.Character:FindFirstChild("HumanoidRootPart")
		if body then
			add(mates, from, body, body.Position, other.DisplayName, getMateNote(other), 5000)
		end
	end
	local injuries = {}
	for name, text in INJURIES do
		if player:GetAttribute(name) == true then
			table.insert(injuries, text)
		end
	end
	if (player:GetAttribute("FoodPoisonUntil") or 0) > 0 then
		table.insert(injuries, "식중독")
	end
	if (player:GetAttribute("InfectedUntil") or 0) > 0 then
		table.insert(injuries, "상처 감염")
	end
	local messages = notices
	notices = {}
	local carried = Inventory.Items[player:GetAttribute("Carrying") or ""] -- 두 손에 든 창문이나 가구
	return {
		HP = player:GetAttribute("HP"), Warmth = player:GetAttribute("Warmth"), WarmthChange = player:GetAttribute("WarmthChange"), FeelsLike = player:GetAttribute("FeelsLike"),
		Hunger = player:GetAttribute("Hunger"), Stamina = player:GetAttribute("Stamina"), Resting = player:GetAttribute("Resting"),
		Carrying = if carried then carried.Name else nil,
		Injuries = injuries,
		Phase = workspace:GetAttribute("Phase"), PhaseLeft = math.max(0, math.round((workspace:GetAttribute("PhaseEndsAt") or 0) - workspace:GetServerTimeNow())),
		Nights = workspace:GetAttribute("NightsSurvived"), Weather = workspace:GetAttribute("WeatherName"),
		Position = { math.round(from.X), math.round(from.Y), math.round(from.Z) },
		Mission = getMission(root), Bag = getBag(), Gear = getGear(), Recipes = getRecipes(),
		Things = pick(things, "p", "Prompt", 14, 2, from), Animals = pick(animals, "a", "Animal", 5, 2, from),
		Fires = pick(fires, "f", "Fire", 3, 2, from), Trees = pick(trees, "t", "Tree", 2, 2, from), Mates = pick(mates, "m", "Mate", 3, 3, from),
		Waters = pick(findWaters(from), "w", "Water", 2, 1, from),
		Notices = messages, Last = last,
	}
end

-- 행동 -------------------------------------------------------------------------
type Choice = { Action: string, Target: string?, Item: string? }
type Action = (Choice) -> (boolean, string)

local function findSlot(id: string): (number?, any)
	if not Inventory.Items[id] then
		return nil, nil -- LLM 이 아이템을 비워서 답함. 빈칸도 Id 가 "" 라서 찾으면 안 됨
	end
	for slot = 1, Inventory.GetCapacity(player) do
		if Inventory.Read(player, slot) == id then
			return slot, Inventory.Items[id]
		end
	end
	return nil, nil
end

-- 조건에 맞는 장비를 손에 듦
local function hold(isWanted: (any) -> boolean): any
	local held = Inventory.Items[(Inventory.GetEquipped(player, player:GetAttribute("HeldSlot") or ""))]
	if held and isWanted(held) then
		return held
	end
	for _, slotId in GEAR_SLOTS do
		local item = Inventory.Items[(Inventory.GetEquipped(player, slotId))]
		if item and isWanted(item) then
			PlayerAction:FireServer("Hold", slotId)
			task.wait(0.6)
			return if player:GetAttribute("HeldSlot") == slotId then item else nil
		end
	end
	return nil
end

-- 서버가 시간이 걸리는 일(제작, 불 피우기)을 시작했으면 끝날 때까지 기다림
local function waitCraft(): boolean
	local startedAt = os.clock()
	while (player:GetAttribute("CraftName") or "") == "" do
		if os.clock() - startedAt > 1.2 then
			return false
		end
		task.wait(0.1)
	end
	while (player:GetAttribute("CraftName") or "") ~= "" and os.clock() - startedAt < 40 do
		task.wait(0.1)
	end
	task.wait(0.3)
	return true
end

-- 화면에 나온 알림을 결과로 돌려줌
local function getNotice(default: string): string
	return notices[#notices] or default
end

local function getTarget(choice: Choice, kind: string?): any
	local target = targets[choice.Target or ""]
	return if target and (not kind or target.Kind == kind) then target else nil
end

-- 손에 든 근접 도구를 한 번 휘두름 (사람의 클릭과 같은 길)
local function swing(position: Vector3): boolean
	local character = player.Character
	local tool = character and character:FindFirstChildOfClass("Tool")
	if not tool then
		return false
	end
	player:SetAttribute("TesterAim", position)
	lookAt(position)
	tool:Activate()
	return true
end

local ACTIONS: { [string]: Action } = {}

-- 두 손에 든 창문이나 가구를 바닥에 내려놓음 (사람의 G 키)
function ACTIONS.put_down()
	local item = Inventory.Items[player:GetAttribute("Carrying") or ""]
	if not item then
		return false, "두 손에 든 것이 없음"
	end
	PlayerAction:FireServer("PutDown")
	local waitUntil = os.clock() + 2
	while (player:GetAttribute("Carrying") or "") ~= "" and os.clock() < waitUntil do
		task.wait(0.1)
	end
	local isDone = (player:GetAttribute("Carrying") or "") == ""
	return isDone, item.Name .. if isDone then "을(를) 내려놓음" else "을(를) 내려놓지 못함: " .. getNotice("알림 없음")
end

function ACTIONS.wait()
	task.wait(4)
	return true, "잠깐 기다림"
end

function ACTIONS.explore(choice)
	local root = getBody()
	local turn = table.find(DIRECTIONS, choice.Target or "") or math.random(8)
	if not root then
		return false, "몸이 없음"
	end
	local angle = (turn - 1) * math.pi / 4
	local goal = root.Position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * 80
	local isThere, reason = walkTo(findGround(goal), 6, 20)
	return isThere or string.find(reason, ON_THE_WAY) ~= nil, DIRECTIONS[turn] .. "쪽 탐색: " .. reason
end

ACTIONS["goto"] = function(choice)
	local target = getTarget(choice)
	if not target then
		return false, "그런 번호의 대상이 없음"
	end
	local isThere, reason = walkTo(target.Position, 6, 25)
	return isThere or string.find(reason, ON_THE_WAY) ~= nil, target.Name .. ": " .. reason -- 먼 곳은 여러 번에 나눠 감
end

function ACTIONS.interact(choice)
	local target = getTarget(choice)
	local prompt: any = target and target.Instance
	if target and target.Kind == "Mate" then -- 기절한 동료: 몸에 붙은 심폐소생술 안내
		prompt = prompt and prompt:FindFirstChild("CprPrompt")
		if not prompt or not prompt.Enabled then
			return false, target.Name .. ": 지금은 심폐소생술을 할 수 없음 (깨어 있거나 이미 늦음)"
		end
	elseif not target or target.Kind ~= "Prompt" then
		return false, "p 번호나 기절한 동료의 m 번호를 골라야 함"
	end
	local isThere, reason = walkTo(target.Position, 4, 25)
	if not isThere then
		return false, target.Name .. ": " .. reason
	elseif not prompt:IsDescendantOf(workspace) then
		return false, target.Name .. ": 이미 없어짐"
	end
	local isShown = false
	for try = 1, 2 do -- 사람처럼 바라봐야 안내가 나옴 (PromptFacing)
		local waitUntil = os.clock() + 1.5
		repeat
			lookAt(target.Position)
			task.wait(0.1)
			isShown = shown[prompt] == true
		until isShown or os.clock() > waitUntil
		if isShown then
			break
		elseif try == 1 then
			walkTo(target.Position, 1.5, 3)
		end
	end
	if not isShown then
		local others = {}
		for other in shown do
			table.insert(others, other.ActionText .. ": " .. other.ObjectText)
		end
		local text = target.Name .. ": 가까이 가서 바라봐도 안내가 나오지 않음" .. (if #others > 0 then " (대신 나온 것: " .. table.concat(others, ", ") .. ")" else "")
		log("Prompt", text)
		return false, text
	end
	openedContainer = nil
	local isDone = false
	local connection = prompt.Triggered:Connect(function()
		isDone = true
	end)
	local before = Inventory.CountAll(player)
	prompt:InputHoldBegin()
	local waitUntil = os.clock() + prompt.HoldDuration + 1.5
	while not isDone and os.clock() < waitUntil and not isInterrupted() do
		task.wait(0.05)
	end
	prompt:InputHoldEnd()
	connection:Disconnect()
	task.wait(0.8)
	local searchUntil = os.clock() + 15
	while (player:GetAttribute("CraftName") or "") ~= "" and os.clock() < searchUntil and not isInterrupted() do
		task.wait(0.2) -- 잡은 동물은 처음 확인할 때 시간이 걸림
	end
	if isDone and not openedContainer then
		task.wait(0.3)
	end
	if not isDone then
		return false, target.Name .. ": 끝까지 누르지 못함"
	end
	local container = openedContainer
	if container then
		PlayerAction:FireServer("TakeAll", container)
		task.wait(0.6)
	end
	return true, string.format("%s: 성공 (가방 %+d개)", target.Name, Inventory.CountAll(player) - before)
end

function ACTIONS.use(choice)
	local slot, item = findSlot(choice.Item or "")
	if not slot then
		return false, "가방에 없는 아이템"
	end
	if item.Hunger then
		slot = Inventory.FindFood(player, item.Id) or slot -- 상하지 않은 것부터
		PlayerAction:FireServer("EatSlot", slot, item.Id)
	elseif item.Slots then
		PlayerAction:FireServer("Equip", slot)
	elseif item.UseText then
		PlayerAction:FireServer("UseSlot", slot, item.Id)
	else
		return false, item.Name .. "은(는) 쓸 수 없는 아이템"
	end
	task.wait(0.8)
	while player:GetAttribute("Using" .. slot) do
		task.wait(0.2)
	end
	local notice = getNotice("알림 없음")
	local isUseless = string.find(notice, "지금은 치료할") or string.find(notice, "지금은 비타민이 충분") -- 쓸 필요가 없어서 쓰이지 않음
	return not isUseless, item.Name .. " 사용: " .. notice
end

function ACTIONS.craft(choice)
	local recipe = RecipeCatalog.ById[choice.Item or ""]
	if not recipe then
		return false, "그런 제작법이 없음"
	end
	if recipe.NeedsFire then
		for _, target in targets do
			if target.Kind == "Fire" and target.Instance and target.Instance:GetAttribute("Lit") then
				walkTo(target.Position, 6, 20)
				break
			end
		end
	end
	getUp()
	PlayerAction:FireServer("Craft", recipe.Id)
	local isStarted = waitCraft()
	return isStarted, recipe.Name .. " 만들기: " .. getNotice(if isStarted then "끝남" else "시작되지 않음")
end

function ACTIONS.make_fire()
	getUp()
	PlayerAction:FireServer("UseSkill", "Fire")
	local isStarted = waitCraft()
	return isStarted, "불 피우기: " .. getNotice("알림 없음")
end

local function useFire(name: string): Action
	return function(choice)
		local target = getTarget(choice, "Fire")
		if not target then
			return false, "f 로 시작하는 번호를 골라야 함"
		end
		local isThere, reason = walkTo(target.Position, 7, 25)
		if not isThere then
			return false, target.Name .. ": " .. reason
		end
		lookAt(target.Position)
		PlayerAction:FireServer("Fire", target.Instance, name)
		task.wait(1)
		if name == "Rest" then
			local isResting = (player:GetAttribute("Resting") or "") ~= ""
			local endsAt = os.clock() + 15
			while isResting and os.clock() < endsAt and not isInterrupted() and (player:GetAttribute("Resting") or "") ~= "" do
				task.wait(0.3)
			end
			return isResting, if isResting then "불 앞에서 쉼" else "앉지 못함: " .. getNotice("알림 없음")
		end
		return true, target.Name .. ": " .. getNotice("알림 없음")
	end
end
ACTIONS.add_wood = useFire("Wood")
ACTIONS.rest = useFire("Rest")

-- 가방에 있는 날것의 수
local function countRaw(): number
	local count = 0
	for _, entry in getBag() do
		count += if entry.CanCook then entry.Count else 0
	end
	return count
end

-- 굽기: 요청을 보낸 것이 아니라 날것이 정말 구워졌을 때만 성공
local askCook = useFire("Cook")
function ACTIONS.cook(choice)
	local target = getTarget(choice, "Fire")
	local before = countRaw()
	if not target then
		return false, "f 로 시작하는 번호를 골라야 함"
	elseif before == 0 then
		return false, "가방에 구울 수 있는 것이 없음"
	elseif not (target.Instance and target.Instance:GetAttribute("Lit")) then
		return false, target.Name .. ": 불이 꺼져 있어서 구울 수 없음"
	end
	local isAsked, text = askCook(choice)
	if not isAsked then
		return false, text
	end
	local waitUntil = os.clock() + 8 -- 굽는 시간(GameConfig.Cooking.Seconds)보다 넉넉히
	while countRaw() >= before and os.clock() < waitUntil and not isInterrupted() do
		task.wait(0.2)
	end
	task.wait(0.3)
	local cooked = before - countRaw()
	return cooked > 0, string.format("%s: %s", target.Name, if cooked > 0 then string.format("%d개를 구움", cooked) else "굽지 못함. " .. getNotice("알림 없음"))
end

function ACTIONS.chop(choice)
	local target = getTarget(choice, "Tree")
	if not target then
		return false, "t 로 시작하는 번호를 골라야 함"
	elseif not hold(function(item) return item.ChopsTrees == true end) then
		return false, "장착한 도끼가 없음"
	end
	local isThere, reason = walkTo(target.Position, 4.5, 25)
	if not isThere then
		return false, "나무: " .. reason
	end
	local part = target.Instance :: BasePart
	for count = 1, 25 do
		if not part:IsDescendantOf(workspace) or not part.CanCollide then
			task.wait(2.5) -- 쓰러져서 나무토막이 떨어질 때까지
			return true, string.format("나무를 %d번 쳐서 쓰러뜨림", count - 1)
		elseif isInterrupted() or not swing(part.Position) then
			return false, "나무를 베다가 멈춤"
		end
		task.wait(1.1)
	end
	return false, "25번 쳐도 나무가 쓰러지지 않음"
end

-- 조건에 맞는 장비를 손에 듦. 장비 칸에 없으면 가방에 있는 것을 장착함
local function ready(isWanted: (any) -> boolean): any
	local item = hold(isWanted)
	if item then
		return item
	end
	for slot = 1, Inventory.GetCapacity(player) do
		local found = Inventory.Items[(Inventory.Read(player, slot))]
		if found and found.IsGear and isWanted(found) then
			PlayerAction:FireServer("Equip", slot)
			task.wait(0.8)
			return hold(isWanted)
		end
	end
	return nil
end

-- position 에서 range 안에 있는 뚫린 얼음 구멍. 다 뚫린 구멍만 가운데의 어두운 물이 보임 (FishingService 의 drawHole)
local function findHole(position: Vector3, range: number): Vector3?
	local folder = workspace:FindFirstChild("FishingHoles")
	local best, nearest = nil, range
	for _, part in if folder then folder:GetDescendants() else {} do
		if part:IsA("BasePart") and part.Material == Enum.Material.SmoothPlastic and part.Transparency < 0.5 then
			local distance = (part.Position - position).Magnitude
			if distance < nearest then
				best, nearest = part.Position, distance
			end
		end
	end
	return best
end

-- 도끼나 망치로 앞의 얼음을 쳐서 구멍을 뚫음
local function openHole(target: Vector3): (Vector3?, string)
	if not ready(function(item) return item.BreaksIce == true end) then
		return nil, "얼음을 뚫을 도끼나 망치가 없음"
	end
	local isThere, reason = walkTo(target, 4.5, 30)
	if not isThere then
		return nil, reason
	end
	for _ = 1, 12 do
		if isInterrupted() or not swing(target) then
			return nil, "얼음을 뚫다가 멈춤"
		end
		task.wait(1.1)
		local root = getBody()
		local hole = root and findHole(root.Position, 12)
		if hole then
			return hole, "뚫음"
		end
	end
	return nil, "12번 쳐도 얼음 구멍이 뚫리지 않음"
end

-- 미끼를 고르지 않았거나 다 썼으면 가방에 있는 것으로 고름. 민물새우는 바다에서만 쓰이므로 다른 미끼가 먼저
local function chooseBait()
	local choice = player:GetAttribute("BaitChoice") or ""
	if choice ~= "" and Inventory.Count(player, choice) > 0 then
		return
	end
	for _, id in { "Bait", "Shrimp" } do
		if Inventory.Count(player, id) > 0 then
			PlayerAction:FireServer("ChooseBait", 0, id)
			task.wait(0.3)
			return
		end
	end
end

-- 줄을 던지고 입질이 오면 사람만큼 늦게 챔. 물고기나 상자를 건졌을 때만 성공
local FISHING_SECONDS = 75 -- 미끼가 없으면 입질까지 30초가 넘게 걸리기도 함
local isRod = function(item: any): boolean
	return item.IsRod == true
end
local function fishAt(spot: Vector3): (boolean, string)
	local heard: { string } = {}
	local connection = GameEvent.OnClientEvent:Connect(function(kind, payload)
		if kind == "Notify" then
			table.insert(heard, payload.Message)
		end
	end)
	local function finish(isDone: boolean, text: string): (boolean, string)
		connection:Disconnect()
		return isDone, "낚시: " .. text
	end
	local function getState(): string
		return player:GetAttribute("Fishing") or ""
	end
	lookAt(spot)
	PlayerAction:FireServer("Fish", spot)
	local waitUntil = os.clock() + 2
	while getState() == "" and os.clock() < waitUntil do
		task.wait(0.1)
	end
	if getState() == "" then
		return finish(false, "던지지 못함. " .. (heard[#heard] or "알림 없음"))
	end
	waitUntil = os.clock() + FISHING_SECONDS
	while os.clock() < waitUntil and not isInterrupted() do
		local state = getState()
		if state == "" then
			return finish(false, "줄을 거둠. " .. (heard[#heard] or "알림 없음"))
		elseif state == "Bite" then
			task.wait(0.3 + math.random() * 0.5)
			if getState() == "Bite" then
				table.clear(heard)
				PlayerAction:FireServer("Fish", spot)
				task.wait(1.5)
				for _, message in heard do
					if string.find(message, "낚았어요") or string.find(message, "건져 올렸어요") then
						return finish(true, message)
					end
				end
				return finish(false, "놓침. " .. (heard[1] or "알림 없음"))
			end
		end
		task.wait(0.05)
	end
	if getState() == "Wait" then
		PlayerAction:FireServer("Fish", spot) -- 줄을 거둠
	end
	return finish(false, if isInterrupted() then "다치거나 쓰러져서 멈춤" else "오래 기다려도 낚지 못함")
end

function ACTIONS.fish(choice)
	local target = getTarget(choice, "Water")
	if not target then
		return false, "w 로 시작하는 번호를 골라야 함"
	elseif (player:GetAttribute("Carrying") or "") ~= "" then
		return false, "두 손에 든 것을 먼저 내려놓아야 함"
	end
	local spot: Vector3 = target.Position
	if target.Name == ICE then
		local hole = findHole(spot, 60) -- 동료가 뚫어 둔 구멍이 가까우면 함께 씀
		if not hole then
			local opened, reason = openHole(spot)
			if not opened then
				return false, "낚시: " .. reason
			end
			hole = opened
		end
		spot = hole :: Vector3
	end
	if not ready(isRod) then
		return false, "낚싯대가 없음"
	end
	-- 얼음은 둑 위에서 던지면 너무 높아서(GameConfig.Fishing.IceDrop) 구멍 바로 옆까지 내려감
	local isThere, reason = walkTo(spot, if target.Name == ICE then 5.5 else 18, 30)
	local root = getBody()
	if not isThere and (target.Name == ICE or not root or isInterrupted() or flatDistance(root.Position, spot) > 30) then
		return string.find(reason, ON_THE_WAY) ~= nil, "낚시하러 가는 길: " .. reason -- 먼 곳은 여러 번에 나눠 감
	end
	task.wait(0.5) -- 멈춰 선 뒤에 던짐 (움직이면 줄을 거둠)
	chooseBait()
	return fishAt(spot)
end

-- 동물에게 다가감. 도망가는 동물은 자리가 계속 바뀌므로 조금씩 따라감
local function approach(model: Instance, range: number, seconds: number): (BasePart?, string)
	local endsAt = os.clock() + seconds
	while os.clock() < endsAt do
		local body = model:FindFirstChild("Root") :: BasePart?
		local root = getBody()
		if not body or not root or not model:IsDescendantOf(workspace) or model:GetAttribute("State") == "Dead" then
			return nil, "동물이 없어졌거나 이미 잡힘"
		elseif (body.Position - root.Position).Magnitude <= range then
			return body, "닿음"
		end
		local isThere, reason = walkTo(body.Position, range * 0.8, 3)
		if not isThere and not string.find(reason, ON_THE_WAY) then
			return nil, reason
		end
	end
	return nil, "따라가지 못함"
end

function ACTIONS.attack(choice)
	local target = getTarget(choice, "Animal")
	if not target then
		return false, "a 로 시작하는 번호를 골라야 함"
	end
	local model = target.Instance :: Instance
	local item = hold(function(gear)
		return gear.Range ~= nil and (not gear.Ammo or Inventory.Count(player, gear.Ammo) > 0)
	end) or hold(function(gear)
		return not gear.Range and not gear.IsRod and (gear.Attack or 0) > 0
	end)
	if not item then
		return false, "쓸 수 있는 무기가 없음"
	end
	local count = 0
	for _ = 1, if item.Range then 4 else 10 do
		local body, reason = approach(model, if item.Range then math.min(60, item.Range * 0.6) else 6, 12)
		if not body then
			local isDead = model:GetAttribute("State") == "Dead"
			return isDead, string.format("%s 공격 %d번: %s", target.Name, count, if isDead then "잡음" else reason)
		elseif isInterrupted() and item.Range then
			break
		end
		if item.Range then
			lookAt(body.Position)
			PlayerAction:FireServer("Aim", true)
			task.wait(1.2)
			PlayerAction:FireServer("Shoot", body.Position)
			PlayerAction:FireServer("Aim", false)
		else
			swing(body.Position)
		end
		count += 1
		task.wait((item.Cooldown or 0.8) + 0.2)
	end
	local isDead = model:GetAttribute("State") == "Dead"
	return isDead, string.format("%s 공격 %d번: %s", target.Name, count, if isDead then "잡음" else getNotice("아직 살아 있음"))
end

function ACTIONS.throw(choice)
	local target = getTarget(choice, "Animal")
	if not target then
		return false, "a 로 시작하는 번호를 골라야 함"
	elseif Inventory.Count(player, "Stone") <= 0 then
		return false, "돌이 없음"
	end
	local model = target.Instance :: Instance
	local body, reason = approach(model, 40, 12)
	if not body then
		return false, target.Name .. ": " .. reason
	end
	lookAt(body.Position)
	PlayerAction:FireServer("Throw", body.Position)
	task.wait(2)
	local isDead = model:GetAttribute("State") == "Dead" or not model:IsDescendantOf(workspace)
	return true, "돌 던지기: " .. (if isDead then target.Name .. "을(를) 잡음" else getNotice("맞았지만 아직 살아 있음"))
end

function ACTIONS.build_floor()
	local root = getBody()
	if not root or not hold(function(item) return item.Kind == BuildCatalog.Tool end) then
		return false, "장착한 망치가 없음"
	end
	getUp()
	local x, z = BuildCatalog.GetCellAt(root.Position + root.CFrame.LookVector * FLAT * 12)
	PlayerAction:FireServer("Build", "Floor", x, z, 1, 0)
	task.wait(0.6)
	local isStarted = (player:GetAttribute("BuildEndsAt") or 0) > 0
	local waitUntil = os.clock() + 20
	while (player:GetAttribute("BuildEndsAt") or 0) > 0 and os.clock() < waitUntil do
		task.wait(0.2)
	end
	return isStarted, "바닥 놓기: " .. getNotice(if isStarted then "끝남" else "시작되지 않음")
end

function ACTIONS.demolish_floor()
	local root = getBody()
	local folder = workspace:FindFirstChild("Buildings")
	if not root or not folder or not hold(function(item) return item.Kind == BuildCatalog.Tool end) then
		return false, "장착한 망치나 지은 것이 없음"
	end
	local best, bestDistance = nil, 120
	for _, model in folder:GetChildren() do
		local distance = if model:GetAttribute("Kind") == "Floor" then (model:GetPivot().Position - root.Position).Magnitude else math.huge
		if distance < bestDistance then
			best, bestDistance = model, distance
		end
	end
	if not best then
		return false, "가까이에 지은 바닥이 없음"
	end
	walkTo(best:GetPivot().Position, 10, 20)
	lookAt(best:GetPivot().Position)
	PlayerAction:FireServer("Demolish", best)
	task.wait(4)
	return not best:IsDescendantOf(workspace), "바닥 부수기: " .. getNotice("알림 없음")
end

-- 임무 1과 3: 가방 창을 열고, 장비 창을 확인하고 닫는 일
function ACTIONS.open_bag()
	PlayerAction:FireServer("OpenBag")
	task.wait(1)
	return true, "가방을 열어 봄"
end

function ACTIONS.check_gear()
	PlayerAction:FireServer("CheckGear")
	task.wait(1)
	return true, "장비 창을 확인함"
end

-- 시작 -------------------------------------------------------------------------
playLobby()
while not getBody() or not player:GetAttribute("HP") do
	task.wait(0.5)
end
task.wait(2)
while player:GetAttribute("OpeningOn") do -- 추락 장면
	task.wait(0.5)
end
local start = player:GetAttribute("TesterStart") or 0
if (player:GetAttribute("TutorialMission") or 0) > 0 then
	if start == 0 then
		PlayerAction:FireServer("SkipTutorial")
	elseif start > 1 then
		PlayerAction:FireServer("StartMission", start)
	end
	task.wait(1.5)
end
log("Info", "섬에서 시작")

local last: any = nil
while true do
	local root = getBody()
	if not root or player:GetAttribute("Downed") or workspace:GetAttribute("Phase") == "Over" then
		task.wait(2) -- 쓰러져 있거나 다음 판을 기다리는 동안에는 할 수 있는 일이 없음
		continue
	end
	local isAsked, choice = pcall(function()
		return TesterAsk:InvokeServer("Decide", observe(root, last))
	end)
	if not isAsked or type(choice) ~= "table" then
		if not isAsked then
			log("Error", "테스터 판단 요청 실패: " .. tostring(choice))
		end
		task.wait(5) -- tools/testers.py 가 꺼졌거나 답하지 못함
		continue
	end
	local perform = ACTIONS[choice.Action] or ACTIONS.wait
	actionStartedAt = os.clock()
	local isOk, isDone, text = xpcall(perform, debug.traceback, choice)
	player:SetAttribute("TesterAim", nil)
	if not isOk then
		log("Error", "테스터 코드 오류: " .. tostring(isDone))
		isDone, text = false, "테스터 코드 오류"
	end
	last = { Action = choice.Action, Target = choice.Target, Item = choice.Item, IsOk = isDone, Text = text, Seconds = math.round(os.clock() - actionStartedAt) }
	task.wait(0.3)
end
