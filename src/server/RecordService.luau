-- ServerScriptService -> RecordService (ModuleScript)
-- 로컬 파일: src/server/RecordService.luau
--
-- 버틴 밤의 기록을 DataStore 에 저장하고, 로비와 게임 중에 보는 인원별(4·3·2·1인) 랭킹 보드를 만듦
--   인원: 그 판에 한 번이라도 함께한 사람 수. 도중에 나간 사람도 세므로 여럿이 버틴 판이 1인 기록이 되지 않음
--     가장 큰 인원(Lobby.MaxMembers)을 넘으면 그 인원으로 치고, 오래 버틴 사람부터 팀에 적음
--   아침이 올 때마다 저장하므로 서버가 갑자기 꺼져도 마지막 아침까지의 기록은 남음. 전보다 좋을 때만 바뀜
--   첫 전멸(전원이 기절)까지의 밤만 저장함. 그 뒤에도 판은 이어지지만 새 판이 시작될 때까지 기록하지 않음 (Close)
--   저장하는 곳
--     팀 기록: 인원마다 OrderedDataStore 하나(Nights_4 등). 열쇠는 팀원의 UserId 를 이은 글자(예: "12_345"), 값은 버틴 밤 수
--     내 기록: DataStore(Records). 플레이어 속성 Best_1 ~ Best_4 로도 알려 줌
--   서버 → 클라이언트 (LobbyEvent): ("Ranking", { ["4"] = { { Nights, Names, UserIds }, ... }, ... }). 읽지 못한 인원은 빠져 있음
--   클라이언트 → 서버 (LobbyEvent, 섬에서만): ("Ranking") 랭킹 창을 열었으니 보내 달라는 요청. 로비에서는 요청 없이 가끔 보냄
--   Studio 에서는 게임을 게시하고 API 서비스 접근을 켜야 저장되고, 실제 게임의 기록과 섞이지 않음

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local UserService = game:GetService("UserService")

local GameConfig = require(ServerScriptService:WaitForChild("GameConfig"))
local GameRoom = require(ServerScriptService:WaitForChild("GameRoom"))
local LobbyEvent = ReplicatedStorage:WaitForChild("LobbyEvent")

local Config, MAX_SIZE = GameConfig.Records, GameConfig.Lobby.MaxMembers
local TRIES = 3 -- 저장소가 답하지 않으면 이만큼 다시 함
local CLOSE_SECONDS = 20 -- 서버가 닫힐 때 저장을 기다리는 시간
local ASK_COOLDOWN = 1 -- 한 사람의 랭킹 요청을 이 간격보다 자주 받지 않음 (초)
local SUFFIX = if RunService:IsStudio() then "_Studio" else ""

local RecordService = {}

local survived: { [number]: number } = {} -- 이번 판에 함께한 사람의 UserId → 함께 맞은 아침 수
local isClosed = false -- 이번 판에서 전멸한 적이 있어서 더 기록하지 않는지
local isRecord: { [string]: boolean } = {} -- "UserId_인원" → 이번 판에서 자기 기록을 넘었는지
local saving = 0 -- 저장 중인 일의 수
local boards: { [string]: { any } }? = nil -- 마지막으로 읽은 랭킹
local readAt = -math.huge -- 랭킹을 마지막으로 읽기 시작한 때
local isReading = false
local waiting: { [Player]: boolean } = {} -- 새로 읽은 랭킹을 기다리는 사람
local askedAt: { [Player]: number } = {} -- 랭킹을 마지막으로 요청한 때
local names: { [number]: string } = {} -- UserId → 화면에 보여 줄 이름

local personalStore: DataStore? = nil
local teamStores: { OrderedDataStore } = {}
pcall(function()
	personalStore = DataStoreService:GetDataStore("Records" .. SUFFIX)
	for size = 1, MAX_SIZE do
		teamStores[size] = DataStoreService:GetOrderedDataStore("Nights_" .. size .. SUFFIX)
	end
end)

local function withRetry(run: () -> any): (boolean, any)
	local problem
	for try = 1, TRIES do
		local isOk, result = pcall(run)
		if isOk then
			return true, result
		end
		problem = result
		if try < TRIES then
			task.wait(try)
		end
	end
	warn("[RecordService] 기록을 저장하거나 읽지 못했습니다: " .. tostring(problem))
	return false, nil
end

-- 저장은 따로 돌려서 게임이 멈추지 않게 함
local function save(run: () -> ())
	saving += 1
	task.spawn(function()
		withRetry(run)
		saving -= 1
	end)
end

-- 내 기록 -----------------------------------------------------------------------
-- 속성을 더 좋은 기록으로만 바꿈. 바뀌었으면 true
local function raiseBest(player: Player, size: number, nights: number): boolean
	if nights <= (player:GetAttribute("Best_" .. size) or 0) then
		return false
	end
	player:SetAttribute("Best_" .. size, nights)
	return true
end

local function load(player: Player)
	local store = personalStore
	if not store then
		return
	end
	local isOk, data = withRetry(function()
		return store:GetAsync("Player_" .. player.UserId)
	end)
	if not isOk or type(data) ~= "table" or not player.Parent then
		return
	end
	for size = 1, MAX_SIZE do
		local nights = data[tostring(size)]
		if type(nights) == "number" then
			raiseBest(player, size, nights)
		end
	end
end

-- 이번 판 -----------------------------------------------------------------------
-- 지금 있는 사람들을 이번 판에 함께한 사람으로 적음. 자리가 없거나 밴되어 돌려보내는 사람은 세지 않음
function RecordService.Join(players: { Player })
	for _, player in players do
		if not survived[player.UserId] and GameRoom.IsMember(player) then
			survived[player.UserId] = 0
		end
	end
end

-- 함께한 사람들(작은 UserId 부터)과 인원
local function getTeam(): ({ number }, number)
	local team: { number } = {}
	for userId in survived do
		table.insert(team, userId)
	end
	table.sort(team, function(a, b) -- 자리가 모자라면 오래 함께한 사람부터
		if survived[a] ~= survived[b] then
			return survived[a] > survived[b]
		end
		return a < b
	end)
	for index = #team, MAX_SIZE + 1, -1 do
		team[index] = nil
	end
	table.sort(team)
	return team, #team
end

-- 전멸함: 새 판이 시작될 때까지 더 기록하지 않음. 이번 판의 첫 전멸이면 true
function RecordService.Close(): boolean
	local isFirst = not isClosed
	isClosed = true
	return isFirst
end

-- 아침이 옴: 버틴 밤 수를 저장. 전멸한 뒤에는 저장하지 않음
function RecordService.Survive(nights: number, players: { Player })
	if isClosed then
		return
	end
	RecordService.Join(players)
	for _, player in players do
		if survived[player.UserId] then
			survived[player.UserId] += 1
		end
	end
	local team, size = getTeam()
	if size == 0 then
		return
	end
	local teamStore, store = teamStores[size], personalStore
	if teamStore then
		save(function()
			teamStore:UpdateAsync(table.concat(team, "_"), function(old)
				return if type(old) == "number" and old >= nights then nil else nights -- nil 이면 바꾸지 않음
			end)
			readAt = -math.huge -- 다음에 랭킹을 열면 방금 저장한 기록까지 새로 읽음
		end)
	end
	for _, player in players do
		if not table.find(team, player.UserId) then
			continue
		end
		if raiseBest(player, size, nights) then
			isRecord[player.UserId .. "_" .. size] = true
		end
		if store then
			save(function()
				store:UpdateAsync("Player_" .. player.UserId, function(old)
					local new = if type(old) == "table" then old else {}
					local key = tostring(size) -- 숫자 열쇠는 중간이 비면 저장되지 않으므로 글자로
					if type(new[key]) == "number" and new[key] >= nights then
						return nil
					end
					new[key] = nights
					return new
				end)
			end)
		end
	end
end

-- 판이 끝났을 때 보여 줄 것: 인원, 그 인원에서의 내 최고 기록, 이번 판에 새로 세웠는지
function RecordService.GetResult(player: Player): (number, number, boolean)
	local _, size = getTeam()
	size = math.max(size, 1)
	return size, player:GetAttribute("Best_" .. size) or 0, isRecord[player.UserId .. "_" .. size] == true
end

-- 새 판
function RecordService.Reset()
	table.clear(survived)
	table.clear(isRecord)
	isClosed = false
end

-- 랭킹 보드 ---------------------------------------------------------------------
-- 모르는 이름만 한꺼번에 읽어 둠
local function readNames(list: { [string]: { any } })
	local unknown: { number } = {}
	for _, rows in list do
		for _, row in rows do
			for _, userId in row.UserIds do
				if userId > 0 and not names[userId] and not table.find(unknown, userId) then
					table.insert(unknown, userId)
				end
			end
		end
	end
	for first = 1, #unknown, 50 do
		local part = table.move(unknown, first, math.min(first + 49, #unknown), 1, {})
		local isOk, infos = withRetry(function()
			return UserService:GetUserInfosByUserIdsAsync(part)
		end)
		if isOk then
			for _, info in infos do
				names[info.Id] = info.DisplayName
			end
		end
	end
end

local function readBoards()
	isReading, readAt = true, os.clock()
	local new: { [string]: { any } } = {}
	for size = 1, MAX_SIZE do
		local key, store = tostring(size), teamStores[size]
		local isOk, page = false, nil :: any
		if store then
			isOk, page = withRetry(function()
				return store:GetSortedAsync(false, Config.BoardSize):GetCurrentPage()
			end)
		end
		if not isOk then
			new[key] = if boards then boards[key] else nil -- 읽지 못했으면 지난번 것을 그대로 보여 줌
			continue
		end
		local rows = {}
		for _, entry in page do
			local userIds = {}
			for _, id in string.split(entry.key, "_") do
				table.insert(userIds, tonumber(id) or 0)
			end
			table.insert(rows, { Nights = entry.value, UserIds = userIds, Names = {} })
		end
		new[key] = rows
	end
	readNames(new)
	for _, rows in new do
		for _, row in rows do
			for index, userId in row.UserIds do
				row.Names[index] = names[userId] or "???" -- 이름을 읽지 못했거나 없어진 계정, Studio 의 가짜 플레이어
			end
		end
	end
	boards, isReading = new, false
	for player in waiting do
		LobbyEvent:FireClient(player, "Ranking", boards)
	end
	table.clear(waiting)
end

function RecordService.SendBoards(player: Player)
	if boards then
		LobbyEvent:FireClient(player, "Ranking", boards)
	end
end

-- 섬에서 랭킹 창을 연 사람에게 보냄. 읽은 지 오래됐으면 지난번 것을 먼저 보여 주고 새로 읽음 (한 번 읽은 것을 모두가 함께 씀)
local function onAsk(player: Player, action: any)
	if action ~= "Ranking" or workspace:GetAttribute("LobbyOpen") or os.clock() - (askedAt[player] or -math.huge) < ASK_COOLDOWN then
		return
	end
	askedAt[player] = os.clock()
	RecordService.SendBoards(player)
	if isReading then
		waiting[player] = true
	elseif os.clock() - readAt >= Config.RefreshSeconds then
		waiting[player] = true
		readBoards()
	end
end

-- 로비가 열려 있는 동안 랭킹을 가끔 새로 읽어 모두에게 보냄
function RecordService.StartBoards()
	task.spawn(function()
		while workspace:GetAttribute("LobbyOpen") do
			if #Players:GetPlayers() > 0 then
				readBoards()
				LobbyEvent:FireAllClients("Ranking", boards)
				task.wait(Config.RefreshSeconds)
			else
				task.wait(1)
			end
		end
	end)
end

function RecordService.Setup()
	Players.PlayerAdded:Connect(load)
	LobbyEvent.OnServerEvent:Connect(onAsk)
	Players.PlayerRemoving:Connect(function(player)
		waiting[player], askedAt[player] = nil, nil
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	game:BindToClose(function() -- 서버가 닫히기 전에 저장을 마침
		local start = os.clock()
		while saving > 0 and os.clock() - start < CLOSE_SECONDS do
			task.wait(0.1)
		end
	end)
end

return RecordService
