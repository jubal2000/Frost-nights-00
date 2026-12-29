-- ServerScriptService -> GameRoom (ModuleScript)
-- 로컬 파일: src/server/GameRoom.luau
--
-- 섬에서의 방: 방장, 내보내기(킥)와 밴, 방 목록에 진행 중인 방으로 알리기
--   방장: 로비에서 방을 시작한 방장. 나가 있는 동안은 남은 사람 중 먼저 온 사람이 대신하고, 돌아오면 다시 맡음
--     Workspace 속성 HostId (방장의 UserId) 로 공개. 화면은 클라이언트의 MemberUI
--   클라이언트 → 서버 (LobbyEvent): ("Kick"/"Ban", UserId). 내보낸 사람은 다시 들어올 수 있고, 밴한 사람은 이 판이 끝날 때까지 못 들어옴
--   로비에서 시작된 전용 서버이면 방 목록에 계속 알림: 늦게 온 사람은 중간에 참여하고, 연결이 끊긴 사람은 하던 판으로 돌아올 수 있음
--   방의 최대 인원을 넘어 들어온 사람은 로비로 돌려보냄

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TeleportService = game:GetService("TeleportService")

local Config = require(ServerScriptService:WaitForChild("GameConfig")).Lobby
local RoomBoard = require(ServerScriptService:WaitForChild("RoomBoard"))
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local LobbyEvent = ReplicatedStorage:WaitForChild("LobbyEvent")

local GameRoom = {}

local isGameServer = RoomBoard.IsGameServer() -- 아니면 Studio 에서 바로 시작한 판
local roomId: string? = nil
local entry: RoomBoard.Entry? = nil
local isChanged = true
local hostId = 0 -- 방을 시작한 방장 (0이면 모름)
local banned: { number } = {}
local admitted: { [Player]: boolean } = {} -- 이 방의 멤버로 받아들인 사람
local leaving: { [Player]: string } = {} -- 로비로 돌려보내는 중인 사람과 그 까닭

local function countMembers(): number
	local count = 0
	for _ in admitted do
		count += 1
	end
	return count
end

local function updateHost()
	local host: Player? = nil
	for _, player in Players:GetPlayers() do
		if admitted[player] and (not host or player.UserId == hostId) then
			host = player
		end
	end
	local id = if host then host.UserId else 0
	local last = workspace:GetAttribute("HostId") or 0
	if id == last then
		return
	end
	workspace:SetAttribute("HostId", id)
	if host and last ~= 0 then
		GameEvent:FireClient(host, "Notify", { Message = "👑 이제 이 방의 방장이에요.", Color = "#FDE047" })
	end
end

-- 로비로 돌려보냄. 옮길 수 없으면(Studio 포함) 게임에서 내보냄
local function sendToLobby(player: Player, reason: string)
	leaving[player], admitted[player] = reason, nil
	isChanged = true
	updateHost()
	if isGameServer then
		local options = Instance.new("TeleportOptions")
		options.ForcePublicServer = true
		options:SetTeleportData({ Notice = reason })
		local isOk = pcall(TeleportService.TeleportAsync, TeleportService, game.PlaceId, { player }, options)
		if isOk then
			task.wait(Config.MoveSeconds) -- 옮겨지지 않고 남아 있으면 내보냄
		end
	end
	if player.Parent then
		player:Kick(reason)
	end
end

-- 여러 사람이 함께 들어와 저마다 읽어도 처음 읽은 기록만 씀 (그 뒤의 밴을 잃지 않게)
local function loadEntry(id: string)
	local found = RoomBoard.Get(id)
	if found and not entry then
		entry, hostId, banned = found, found.HostId, found.Banned
	end
end

local function onPlayerAdded(player: Player)
	if isGameServer then
		if not roomId then -- 처음 온 사람이 가져온 방 번호. 이 서버로는 로비 서버만 보낼 수 있음
			local data = player:GetJoinData().TeleportData
			if type(data) ~= "table" or type(data.RoomId) ~= "string" then
				return
			end
			roomId = data.RoomId
			loadEntry(data.RoomId)
		end
		while not entry and player.Parent do -- 다른 사람이 방 정보를 읽는 중이거나, 읽지 못함
			task.wait(2)
			if not entry then
				loadEntry(roomId :: string)
			end
		end
	end
	if not player.Parent then
		return
	elseif table.find(banned, player.UserId) then
		sendToLobby(player, "방장이 밴해서 이 방에는 들어갈 수 없어요.")
		return
	elseif entry and countMembers() >= entry.Max then -- 먼저 온 사람들로 자리가 이미 찼음
		sendToLobby(player, "방의 자리가 모두 찼어요.")
		return
	end
	admitted[player] = true
	isChanged = true
	updateHost()
	if roomId then
		RoomBoard.SetSeat(player.UserId, roomId)
	end
end

-- 이 방의 멤버로 받아들인 사람인지 (자리가 없거나 밴되어 돌려보내는 사람은 아님)
function GameRoom.IsMember(player: Player): boolean
	return admitted[player] == true
end

-- 방장의 내보내기와 밴
local function onRequest(player: Player, action: any, userId: any)
	if action ~= "Kick" and action ~= "Ban" or not admitted[player] or player.UserId ~= workspace:GetAttribute("HostId") then
		return
	end
	for _, other in Players:GetPlayers() do
		if other ~= player and other.UserId == userId and admitted[other] then
			local isBan = action == "Ban"
			if isBan then
				table.insert(banned, other.UserId) -- entry.Banned 와 같은 표이므로 방 목록에도 함께 적힘
			end
			admitted[other] = nil -- 아래에서 기다리는 사이에 두 번 처리하지 않게
			GameEvent:FireAllClients("Notify", {
				Message = string.format(if isBan then "🚫 방장이 %s 님을 밴했어요." else "🚪 방장이 %s 님을 내보냈어요.", other.DisplayName),
				Color = "#FCA5A5",
			})
			if isGameServer then
				RoomBoard.ClearSeat(other.UserId)
			end
			sendToLobby(other, if isBan then "방장이 이 방에서 밴했어요." else "방장이 방에서 내보냈어요.")
			return
		end
	end
end

-- 진행 중인 방으로 방 목록에 계속 알림
local function keepListed()
	workspace:GetAttributeChangedSignal("NightsSurvived"):Connect(function()
		isChanged = true
	end)
	task.spawn(function()
		local lastAt = 0
		while true do
			task.wait(2)
			local count = countMembers()
			if entry and roomId and count > 0 and (isChanged or os.clock() - lastAt >= Config.RefreshSeconds) then
				isChanged, lastAt = false, os.clock()
				local host = Players:GetPlayerByUserId(workspace:GetAttribute("HostId") or 0)
				entry.IsPlaying = true
				entry.Count = count
				entry.Nights = workspace:GetAttribute("NightsSurvived") or 0
				entry.Host = if host then host.DisplayName else entry.Host
				RoomBoard.Set(roomId, entry)
			end
		end
	end)
	game:BindToClose(function()
		if roomId then
			RoomBoard.Remove(roomId)
		end
	end)
end

-- localRoom: Studio 의 로비에서 같은 서버로 시작한 방의 방장과 밴한 사람들
function GameRoom.Start(localRoom: { HostId: number, Banned: { number } }?)
	if localRoom then
		hostId, banned = localRoom.HostId, localRoom.Banned
	end
	LobbyEvent.OnServerEvent:Connect(onRequest)
	TeleportService.TeleportInitFailed:Connect(function(player)
		if leaving[player] then
			player:Kick(leaving[player])
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		admitted[player], leaving[player] = nil, nil
		isChanged = true
		updateHost()
	end)
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	if isGameServer then
		keepListed()
	end
end

return GameRoom
