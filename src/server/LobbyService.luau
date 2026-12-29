-- ServerScriptService -> LobbyService (ModuleScript)
-- 로컬 파일: src/server/LobbyService.luau
--
-- 로비: 방 만들기(방 제목·최대 인원·암호), 방 목록에서 참여, 친구 초대, 방장의 내보내기(킥)와 밴
--   방에 있는 사람이 모두 OK 하면 카운트다운 뒤 저절로 시작. 방장은 그때만 시작하기를 눌러 기다리지 않고 떠날 수 있음
--   플레이스는 하나. 공개 서버는 로비가 되고, 방이 시작되면 그 방만의 전용 서버를 열어 모두 옮김 (그 서버가 섬이 됨)
--   Studio 에서는 서버를 옮길 수 없으므로, 방이 시작되면 같은 서버에서 모두 함께 바로 섬으로 감
--   다른 로비 서버의 방과 진행 중인 방은 RoomBoard 로 함께 봄
--
-- 클라이언트 → 서버 (LobbyEvent): ("Hello"), ("Create", 설정), ("Edit", 설정), ("Join", 방 Id, 암호), ("Return"), ("Leave"), ("Ready", 준비했는지), ("StartNow"), ("Kick"/"Ban", UserId)
--   ("Kick"/"Ban") 은 섬에서도 씀. 섬에서의 처리는 GameRoom
--   설정: { Title, Max, Password }
-- 서버 → 클라이언트: ("State", 상태), ("Notice", 글), ("AskPassword", 방 Id), ("Ranking", 인원별 랭킹. RecordService 가 보냄)

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local TeleportService = game:GetService("TeleportService")
local TextService = game:GetService("TextService")

local Config = require(ServerScriptService:WaitForChild("GameConfig")).Lobby
local RecordService = require(ServerScriptService:WaitForChild("RecordService"))
local RoomBoard = require(ServerScriptService:WaitForChild("RoomBoard"))
local TesterService = require(ServerScriptService:WaitForChild("TesterService"))
local LobbyEvent = ReplicatedStorage:WaitForChild("LobbyEvent")

local LobbyService = {}

type Room = {
	Id: string, Title: string, Max: number, Password: string, Key: string, CreatedAt: number,
	Members: { Player },             -- 첫 번째가 방장
	Ready: { [Player]: boolean },
	Banned: { number },              -- 밴한 사람들의 UserId
	StartAt: number?,                -- 모두 OK 해서 곧 시작할 서버 시각
	IsStarting: boolean,             -- 섬으로 옮기는 중
	Reserved: string,
	IsClosed: boolean,
	IsChanged: boolean, SyncedAt: number, IsSyncing: boolean, NeedsSync: boolean, IsSynced: boolean, -- RoomBoard 에 적기
}

local isStudio = RunService:IsStudio()
local isPrivate = game.PrivateServerId ~= "" -- 비공개(VIP) 서버의 로비: 방 목록에 알리지 않고 이 서버 안에서만 씀
local rooms: { [string]: Room } = {}
local roomOf: { [Player]: Room } = {}
local others: { { Id: string, Entry: RoomBoard.Entry } } = {} -- 다른 로비 서버의 방과 진행 중인 방
local returns: { [Player]: { Id: string, Title: string } } = {} -- 돌아갈 수 있는 판
local busy: { [Player]: boolean } = {} -- 요청을 처리하거나 다른 서버로 옮기는 중
local moving: { [Player]: boolean } = {}
local misses: { [Player]: { Count: number, Until: number } } = {} -- 암호를 틀린 횟수
local isDirty = true -- 화면에 다시 보내야 하는지
local isLocalStart = false -- Studio: 이 서버에서 섬으로 감

-- Studio 에서 이 서버의 방이 시작됐을 때 그 방의 방장과 밴한 사람들 (GameRoom 이 이어받음)
LobbyService.LocalRoom = nil :: { HostId: number, Banned: { number } }?

local function notice(player: Player, message: string)
	LobbyEvent:FireClient(player, "Notice", message)
end

-- 바뀐 방: 화면과 방 목록에 다시 알림
local function touch(room: Room)
	room.IsChanged = true
	isDirty = true
end

-- =========================================================================
-- 화면에 보낼 상태
-- =========================================================================
local function buildList(): { any }
	local list = {}
	for id, room in rooms do
		if not room.IsStarting then
			table.insert(list, {
				Id = id, Title = room.Title, Host = room.Members[1].DisplayName, Count = #room.Members, Max = room.Max,
				IsLocked = room.Password ~= "", IsPlaying = false, Nights = 0, CreatedAt = room.CreatedAt,
			})
		end
	end
	for _, other in others do
		local entry = other.Entry
		if not entry.IsHidden and (not rooms[other.Id] or rooms[other.Id].IsStarting) and (entry.IsPlaying or entry.Server ~= game.JobId) then
			table.insert(list, {
				Id = other.Id, Title = entry.Title, Host = entry.Host, Count = entry.Count, Max = entry.Max,
				IsLocked = entry.Password ~= "", IsPlaying = entry.IsPlaying, Nights = entry.Nights, CreatedAt = entry.CreatedAt,
			})
		end
	end
	table.sort(list, function(a, b) -- 기다리는 방이 먼저, 그다음은 새로 만든 방부터
		if a.IsPlaying ~= b.IsPlaying then
			return b.IsPlaying
		elseif a.CreatedAt ~= b.CreatedAt then
			return a.CreatedAt > b.CreatedAt
		end
		return a.Id < b.Id
	end)
	return list
end

local function push(player: Player, list: { any })
	local room = roomOf[player]
	local state: any = { MaxMembers = Config.MaxMembers, TitleLength = Config.TitleLength, PasswordLength = Config.PasswordLength, IsMoving = moving[player] == true }
	if room then
		local members = {}
		for _, member in room.Members do
			table.insert(members, { UserId = member.UserId, Name = member.DisplayName, IsReady = room.Ready[member] == true })
		end
		local isHost = room.Members[1] == player
		state.Room = {
			Id = room.Id, Title = room.Title, Max = room.Max, IsLocked = room.Password ~= "", Members = members,
			IsHost = isHost, Password = if isHost then room.Password else nil, -- 암호는 방장에게만
			LaunchData = if isPrivate or isStudio then nil else room.Id .. "|" .. room.Key, -- 초대받은 친구가 이 방을 찾아오는 열쇠
			StartAt = room.StartAt, IsStarting = room.IsStarting,
		}
	else
		state.Rooms = list
		state.Return = returns[player]
	end
	LobbyEvent:FireClient(player, "State", state)
end

-- =========================================================================
-- 방 목록(RoomBoard)에 적기
-- =========================================================================
-- 한 방의 기록은 한 번에 하나씩 적음: 늦게 끝난 옛 기록이 새 기록을 덮지 않게. 마지막 기록이 성공했는지를 돌려줌
local function sync(room: Room): boolean
	if isStudio then
		return true
	end
	room.NeedsSync = true
	if room.IsSyncing then
		repeat
			task.wait()
		until not room.IsSyncing
		return room.IsSynced
	end
	room.IsSyncing = true
	while room.NeedsSync do
		room.NeedsSync, room.IsChanged, room.SyncedAt = false, false, os.clock()
		if room.IsClosed or #room.Members == 0 then
			room.IsSynced = RoomBoard.Remove(room.Id)
		else
			room.IsSynced = RoomBoard.Set(room.Id, {
				Title = room.Title, Host = room.Members[1].DisplayName, Count = #room.Members, Max = room.Max,
				HostId = room.Members[1].UserId, Banned = room.Banned,
				Password = room.Password, Key = room.Key, IsPlaying = room.IsStarting, IsHidden = isPrivate, Nights = 0,
				Server = game.JobId, Reserved = room.Reserved, CreatedAt = room.CreatedAt,
			})
		end
	end
	room.IsSyncing = false
	return room.IsSynced
end

-- =========================================================================
-- 들어가기와 나가기
-- =========================================================================
-- 방에 있는 사람이 모두 OK 했으면 카운트다운을 시작. OK 하지 않은 사람이 들어오거나 누가 취소하면 멈춤
local function checkReady(room: Room)
	local isReady = #room.Members > 0
	for _, member in room.Members do
		isReady = isReady and room.Ready[member] == true
	end
	if not isReady then
		room.StartAt = nil
	elseif not room.StartAt then
		room.StartAt = workspace:GetServerTimeNow() + Config.CountdownSeconds
	end
	touch(room)
end

local function leave(player: Player)
	local room = roomOf[player]
	if not room then
		return
	end
	roomOf[player] = nil
	room.Ready[player] = nil
	local index = table.find(room.Members, player)
	if index then
		table.remove(room.Members, index)
	end
	isDirty = true
	if #room.Members == 0 then
		rooms[room.Id] = nil
		if not room.IsStarting then -- 시작한 방의 기록은 게임 서버가 이어받음
			room.IsClosed = true
			task.spawn(sync, room)
		end
	elseif not room.IsStarting then
		checkReady(room)
	end
end

-- 다른 서버로 옮기기. 실패하면 false (도중의 실패는 아래의 TeleportInitFailed)
local function teleport(players: { Player }, options: TeleportOptions): boolean
	for _, player in players do
		moving[player] = true
	end
	isDirty = true
	for try = 1, 3 do
		local present = {}
		for _, player in players do -- 기다리는 사이에 나간 사람은 뺌
			if player.Parent then
				table.insert(present, player)
			end
		end
		if #present == 0 then
			break
		end
		local isOk, message = pcall(TeleportService.TeleportAsync, TeleportService, game.PlaceId, present, options)
		if isOk then
			task.delay(Config.MoveSeconds, function() -- 아무 소식 없이 남아 있으면 다시 고를 수 있게
				for _, player in players do
					moving[player] = nil
				end
				isDirty = true
			end)
			return true
		end
		warn("[LobbyService] 이동 실패: " .. tostring(message))
		task.wait(try)
	end
	for _, player in players do
		moving[player] = nil
	end
	isDirty = true
	return false
end

local function joinReserved(player: Player, id: string, entry: RoomBoard.Entry)
	local options = Instance.new("TeleportOptions")
	options.ReservedServerId = entry.Reserved
	options:SetTeleportData({ RoomId = id })
	if not teleport({ player }, options) then
		notice(player, "이동하지 못했어요. 잠시 뒤 다시 시도해 주세요.")
	end
end

-- 암호가 맞는지. 여러 번 틀리면 잠시 막음
local function checkPassword(player: Player, id: string, answer: string, password: string): boolean
	if password == "" then
		return true
	end
	local miss = misses[player] or { Count = 0, Until = 0 }
	misses[player] = miss
	if os.clock() < miss.Until then
		notice(player, "암호를 여러 번 틀렸어요. 잠시 뒤 다시 시도해 주세요.")
		return false
	elseif answer == password then
		miss.Count = 0
		return true
	elseif answer == "" then
		LobbyEvent:FireClient(player, "AskPassword", id)
		return false
	end
	miss.Count += 1
	if miss.Count >= Config.PasswordTries then
		miss.Count, miss.Until = 0, os.clock() + Config.PasswordLockSeconds
	end
	notice(player, "암호가 달라요.")
	return false
end

-- key: 초대나 다른 서버에서 온 사람이 가진 열쇠. 맞으면 암호를 묻지 않음. isMember: 하던 판으로 돌아가는 사람
local function join(player: Player, id: string, answer: string, key: string?, isMember: boolean?)
	if not player.Parent or roomOf[player] or moving[player] then
		return
	end
	local room = rooms[id]
	if room and not room.IsStarting then
		if table.find(room.Banned, player.UserId) then
			notice(player, "방장이 밴해서 이 방에는 들어갈 수 없어요.")
			return
		elseif key ~= room.Key and not checkPassword(player, id, answer, room.Password) then
			return
		elseif #room.Members >= room.Max then
			notice(player, "방의 자리가 모두 찼어요.")
			return
		end
		table.insert(room.Members, player)
		roomOf[player] = room
		checkReady(room)
		return
	end
	-- 이 서버에 없는 방: 최신 기록을 확인하고 그 서버로 옮김
	local entry = RoomBoard.Get(id)
	if not player.Parent or roomOf[player] or moving[player] then -- 읽는 사이에 나갔거나 다른 방에 들어감
		return
	elseif not entry or (not entry.IsPlaying and entry.Server == game.JobId) then
		notice(player, "이미 없어진 방이에요.")
		if returns[player] and returns[player].Id == id then
			returns[player] = nil
			isDirty = true
		end
		return
	elseif table.find(entry.Banned, player.UserId) then
		notice(player, "방장이 밴해서 이 방에는 들어갈 수 없어요.")
		return
	elseif not isMember and key ~= entry.Key and not checkPassword(player, id, answer, entry.Password) then
		return
	elseif not isMember and entry.Count >= entry.Max then -- 하던 판으로 돌아가는 사람은 게임 서버가 자리를 확인함
		notice(player, "방의 자리가 모두 찼어요.")
		return
	elseif entry.IsPlaying then
		joinReserved(player, id, entry)
		return
	end
	local options = Instance.new("TeleportOptions")
	options.ServerInstanceId = entry.Server
	options:SetTeleportData({ RoomId = id, Key = entry.Key }) -- 암호는 여기서 확인했으므로 열쇠를 가지고 감
	if not teleport({ player }, options) then
		notice(player, "이동하지 못했어요. 잠시 뒤 다시 시도해 주세요.")
	end
end

-- =========================================================================
-- 시작
-- =========================================================================
local function start(room: Room)
	if room.IsStarting or #room.Members == 0 then
		return
	end
	room.IsStarting, room.StartAt = true, nil
	isDirty = true
	if isStudio then
		LobbyService.LocalRoom = { HostId = room.Members[1].UserId, Banned = room.Banned }
		isLocalStart = true -- WaitForStart 가 끝나고 이 서버가 섬이 됨
		return
	end
	room.Reserved = HttpService:GenerateGUID(false)
	local isWritten = false
	for try = 1, 3 do -- 게임 서버가 읽을 수 있게 먼저 적음. 적지 못하면 떠나지 않음
		isWritten = sync(room)
		if isWritten then
			break
		end
		task.wait(try)
	end
	local members = table.clone(room.Members)
	if #members == 0 then -- 적는 사이에 모두 나감
		room.IsClosed = true
		sync(room)
		return
	end
	local options = Instance.new("TeleportOptions")
	options.ReservedServerId = room.Reserved
	options:SetTeleportData({ RoomId = room.Id })
	if isWritten then
		for _, member in members do
			returns[member] = { Id = room.Id, Title = room.Title } -- 이동에 실패한 사람도 다시 갈 수 있게
		end
		if teleport(members, options) then
			task.wait(Config.MoveSeconds) -- 그래도 남아 있는 사람은 로비로 돌려놓음
			for _, member in table.clone(room.Members) do
				moving[member] = nil
				leave(member)
				notice(member, "이동하지 못했어요. '하던 판으로 돌아가기'를 눌러 주세요.")
			end
			return
		end
	end
	-- 시작하지 못함: 다시 기다리는 방으로
	if #room.Members == 0 then
		room.IsClosed = true
		sync(room)
		return
	end
	for _, member in room.Members do
		returns[member] = nil
		notice(member, "시작하지 못했어요. 잠시 뒤 다시 시도해 주세요.")
	end
	room.IsStarting, room.Reserved = false, ""
	table.clear(room.Ready)
	touch(room)
end

local retries: { [Player]: number } = {}
local function onTeleportFailed(player: Player, result: Enum.TeleportResult, message: string, placeId: number, options: any)
	warn("[LobbyService] 이동 실패: " .. result.Name .. " " .. message)
	retries[player] = (retries[player] or 0) + 1
	if retries[player] <= 2 and result ~= Enum.TeleportResult.GameFull and result ~= Enum.TeleportResult.GameEnded then
		task.wait(3)
		if player.Parent and pcall(TeleportService.TeleportAsync, TeleportService, placeId, { player }, options) then
			return
		end
	end
	retries[player], moving[player] = nil, nil
	if player.Parent then
		leave(player)
		isDirty = true
		notice(player, "이동하지 못했어요. 방 목록에서 다시 시도해 주세요.")
	end
end

-- =========================================================================
-- 요청
-- =========================================================================
-- 받은 설정을 확인. 방 제목은 다른 사람에게 보이므로 Roblox 의 글자 검열을 거침 (기다릴 수 있음)
local function readSettings(player: Player, settings: any): (string?, number, string)
	if type(settings) ~= "table" or type(settings.Title) ~= "string" or type(settings.Password) ~= "string" or type(settings.Max) ~= "number" then
		return nil, 0, ""
	end
	local max = settings.Max
	if max ~= math.floor(max) or max < 1 or max > Config.MaxMembers then
		return nil, 0, ""
	end
	local password: string = settings.Password
	local passwordLength = utf8.len(password)
	if not passwordLength or passwordLength > Config.PasswordLength then
		notice(player, string.format("암호는 %d글자까지 쓸 수 있어요.", Config.PasswordLength))
		return nil, 0, ""
	end
	local title = string.match(settings.Title, "^%s*(.-)%s*$") or ""
	local length = utf8.len(title)
	if not length or length > Config.TitleLength then
		notice(player, string.format("방 제목은 %d글자까지 쓸 수 있어요.", Config.TitleLength))
		return nil, 0, ""
	end
	if title ~= "" and not isStudio then -- Studio 의 가짜 플레이어는 검열을 부를 수 없음
		local isOk, filtered = pcall(function()
			return TextService:FilterStringAsync(title, player.UserId):GetNonChatStringForBroadcastAsync()
		end)
		title = if isOk then filtered else "" -- 검열하지 못한 제목은 쓰지 않음
	end
	return if title == "" then player.DisplayName .. "의 방" else title, max, password
end

local handlers: { [string]: (Player, ...any) -> () } = {}

function handlers.Hello(player: Player)
	push(player, buildList())
	RecordService.SendBoards(player)
end

function handlers.Create(player: Player, settings: any)
	local title, max, password = readSettings(player, settings)
	if not title or not player.Parent or roomOf[player] or moving[player] then
		return
	end
	local room: Room = {
		Id = HttpService:GenerateGUID(false), Title = title, Max = max, Password = password, Key = HttpService:GenerateGUID(false), CreatedAt = os.time(),
		Members = { player }, Ready = {}, Banned = {}, StartAt = nil, IsStarting = false, Reserved = "", IsClosed = false,
		IsChanged = true, SyncedAt = 0, IsSyncing = false, NeedsSync = false, IsSynced = false,
	}
	rooms[room.Id], roomOf[player] = room, room
	isDirty = true
end

function handlers.Edit(player: Player, settings: any)
	local title, max, password = readSettings(player, settings)
	local room = roomOf[player]
	if not title or not room or room.Members[1] ~= player or room.IsStarting then
		return
	elseif max < #room.Members then
		notice(player, "지금 있는 사람보다 적게 정할 수 없어요.")
		return
	end
	room.Title, room.Max, room.Password = title, max, password
	checkReady(room)
end

function handlers.Join(player: Player, id: any, answer: any)
	if type(id) == "string" and #id <= 64 and type(answer) == "string" and #answer <= 200 then
		join(player, id, answer, nil)
	end
end

function handlers.Return(player: Player)
	if returns[player] then
		join(player, returns[player].Id, "", nil, true)
	end
end

function handlers.Leave(player: Player)
	local room = roomOf[player]
	if room and not room.IsStarting then
		leave(player)
	end
end

function handlers.Ready(player: Player, isReady: any)
	local room = roomOf[player]
	if room and not room.IsStarting then
		room.Ready[player] = isReady == true or nil
		checkReady(room)
	end
end

-- 방장: 모두 OK 해서 카운트다운이 흐르는 동안에만, 기다리지 않고 시작
function handlers.StartNow(player: Player)
	local room = roomOf[player]
	if room and room.Members[1] == player and room.StartAt then
		task.spawn(start, room)
	end
end

-- 방장: 멤버를 방에서 내보냄. 밴하면 이 방(시작한 뒤의 섬까지)에 다시 들어올 수 없음
local function remove(player: Player, userId: any, isBan: boolean)
	local room = roomOf[player]
	if not room or room.Members[1] ~= player or room.IsStarting then
		return
	end
	for _, member in room.Members do
		if member ~= player and member.UserId == userId then
			if isBan then
				table.insert(room.Banned, member.UserId)
			end
			leave(member)
			notice(member, if isBan then "방장이 이 방에서 밴했어요." else "방장이 방에서 내보냈어요.")
			return
		end
	end
end

function handlers.Kick(player: Player, userId: any)
	remove(player, userId, false)
end

function handlers.Ban(player: Player, userId: any)
	remove(player, userId, true)
end

-- =========================================================================
-- 로비에 들어온 사람: 초대받은 방이나 옮겨 온 방으로 들여보내고, 하던 판이 있으면 알려 줌
-- =========================================================================
local function onPlayerAdded(player: Player)
	isDirty = true
	if isStudio then
		return
	end
	local seat = RoomBoard.GetSeat(player.UserId)
	local entry = if seat then RoomBoard.Get(seat) else nil
	if seat and entry and entry.IsPlaying and player.Parent then
		returns[player] = { Id = seat, Title = entry.Title }
		isDirty = true
	end
	local id: string?, key: string? = nil, nil
	local data = player:GetJoinData().TeleportData
	if type(data) == "table" then
		if type(data.Notice) == "string" then -- 섬에서 돌려보낸 까닭 (GameRoom)
			notice(player, data.Notice)
		elseif type(data.RoomId) == "string" and type(data.Key) == "string" then
			id, key = data.RoomId, data.Key
		end
	else
		for _ = 1, 5 do -- 초대 정보는 조금 늦게 올 수 있음
			local launch = player:GetJoinData().LaunchData
			if type(launch) == "string" and launch ~= "" then
				id, key = string.match(launch, "^([%w%-]+)|([%w%-]+)$")
				break
			end
			task.wait(1)
			if not player.Parent then
				return
			end
		end
	end
	if id and #id <= 64 then
		join(player, id, "", key)
	end
end

-- 이 서버가 로비인지: 공개 서버와 비공개(VIP) 서버. Studio 에서는 설정에 따름
local function isLobby(): boolean
	if isStudio then
		return Config.ShowInStudio or TesterService.IsActive() -- 테스터들은 방에 모여서 함께 시작함
	end
	return not RoomBoard.IsGameServer()
end

-- 로비이면 로비를 열고 기다림. 섬을 시작해도 되면 돌아옴 (실제 게임의 로비 서버에서는 끝까지 돌아오지 않음)
function LobbyService.WaitForStart()
	if not isLobby() then
		return
	end
	Players.CharacterAutoLoads = false -- 로비에서는 캐릭터 없이 화면만 보임
	for _, player in Players:GetPlayers() do
		if player.Character then
			player.Character:Destroy()
			player.Character = nil
		end
	end
	workspace:SetAttribute("LobbyOpen", true)

	local connections = {
		Players.PlayerAdded:Connect(onPlayerAdded),
		Players.PlayerRemoving:Connect(function(player)
			leave(player)
			returns[player], busy[player], moving[player], misses[player], retries[player] = nil, nil, nil, nil, nil
		end),
		TeleportService.TeleportInitFailed:Connect(onTeleportFailed),
		LobbyEvent.OnServerEvent:Connect(function(player, action, ...)
			local handler = if type(action) == "string" then handlers[action] else nil
			if not handler or busy[player] or moving[player] and action ~= "Hello" then
				return
			end
			busy[player] = true
			local isOk, message = pcall(handler, player, ...)
			busy[player] = nil
			if not isOk then
				warn("[LobbyService] " .. tostring(message))
			end
		end),
	}
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	RecordService.StartBoards()
	print("[LobbyService] 로비 시작")

	local listedAt = -math.huge
	while not isLocalStart do
		task.wait(0.2)
		for _, room in rooms do
			if room.StartAt and workspace:GetServerTimeNow() >= room.StartAt then
				task.spawn(start, room)
			elseif not room.IsStarting and not room.IsSyncing then
				local age = os.clock() - room.SyncedAt
				if age >= Config.RefreshSeconds or room.IsChanged and age >= 2 then
					task.spawn(sync, room)
				end
			end
		end
		if not isStudio and not isPrivate and os.clock() - listedAt >= Config.ListSeconds and #Players:GetPlayers() > 0 then
			listedAt = os.clock()
			task.spawn(function()
				local list = RoomBoard.List()
				if list then
					others, isDirty = list, true
				end
			end)
		end
		if isDirty then
			isDirty = false
			local list = buildList()
			for _, player in Players:GetPlayers() do
				push(player, list)
			end
		end
	end

	for _, connection in connections do
		connection:Disconnect()
	end
	workspace:SetAttribute("LobbyOpen", false)
end

-- 로비를 거쳐 이 서버에서 바로 시작했을 때(Studio): 기다리던 사람들의 캐릭터를 만듦. 섬을 만들고 플레이어를 준비한 뒤에 부름
function LobbyService.SpawnMembers()
	if Players.CharacterAutoLoads then
		return
	end
	Players.CharacterAutoLoads = true
	for _, player in Players:GetPlayers() do
		task.spawn(player.LoadCharacter, player)
	end
end

return LobbyService
