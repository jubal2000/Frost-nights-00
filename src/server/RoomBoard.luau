-- ServerScriptService -> RoomBoard (ModuleScript)
-- 로컬 파일: src/server/RoomBoard.luau
--
-- 모든 서버가 함께 보는 방 목록 (MemoryStore. 서버끼리만 읽으며, 암호와 열쇠가 들어 있으므로 클라이언트에 그대로 보내지 말 것)
--   로비 서버(LobbyService)는 기다리는 방을, 게임 서버(GameRoom)는 진행 중인 방을 적어 둠. 다시 적지 않으면 잠시 뒤 저절로 사라짐
--   Studio 에서는 쓰지 않음 (서버가 하나뿐이라 필요 없음)

local MemoryStoreService = game:GetService("MemoryStoreService")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ServerScriptService:WaitForChild("GameConfig")).Lobby

local RoomBoard = {}

-- 방 하나의 기록
export type Entry = {
	Title: string, Host: string, Count: number, Max: number,
	HostId: number,     -- 방장의 UserId
	Banned: { number }, -- 방장이 밴한 사람들의 UserId. 이 방에 다시 들어올 수 없음
	Password: string,   -- 비어 있으면 암호 없음
	Key: string,        -- 초대받은 사람은 이 열쇠로 암호 없이 들어옴
	IsPlaying: boolean, -- 이미 섬으로 떠났는지
	IsHidden: boolean,  -- 비공개(VIP) 서버에서 만든 방: 목록에 나오지 않음
	Nights: number,     -- 버틴 밤 수
	Server: string,     -- 기다리는 방이 있는 로비 서버의 JobId
	Reserved: string,   -- 진행 중인 방의 전용 서버 번호
	CreatedAt: number,
}

local rooms, seats -- 방 목록, 마지막으로 들어간 방 (UserId → 방 Id)
if not RunService:IsStudio() then
	pcall(function()
		rooms = MemoryStoreService:GetSortedMap("LobbyRooms")
		seats = MemoryStoreService:GetSortedMap("LobbySeats")
	end)
end

-- 저장소를 부르고, 실패하면 경고만 남김
local function try(run: () -> any): (boolean, any)
	if not rooms or not seats then
		return false, nil
	end
	local isOk, result = pcall(run)
	if not isOk then
		warn("[RoomBoard] " .. tostring(result))
	end
	return isOk, if isOk then result else nil
end

function RoomBoard.Set(id: string, entry: Entry): boolean
	return (try(function()
		rooms:SetAsync(id, entry, Config.EntrySeconds, entry.CreatedAt)
	end))
end

function RoomBoard.Get(id: string): Entry?
	local _, entry = try(function()
		return (rooms:GetAsync(id))
	end)
	return entry
end

function RoomBoard.Remove(id: string): boolean
	return (try(function()
		rooms:RemoveAsync(id)
	end))
end

-- 최근에 만든 방부터. 읽지 못했으면 nil
function RoomBoard.List(): { { Id: string, Entry: Entry } }?
	local isOk, items = try(function()
		return rooms:GetRangeAsync(Enum.SortDirection.Descending, Config.ListSize)
	end)
	if not isOk then
		return nil
	end
	local list = {}
	for _, item in items do
		table.insert(list, { Id = item.key, Entry = item.value })
	end
	return list
end

-- 들어간 방을 기억해 두었다가, 연결이 끊긴 사람이 로비에서 하던 판으로 돌아갈 수 있게 함
function RoomBoard.SetSeat(userId: number, id: string)
	try(function()
		seats:SetAsync(tostring(userId), id, Config.SeatSeconds)
	end)
end

-- 방장이 내보낸 사람: "하던 판으로 돌아가기"가 나오지 않게 잊음
function RoomBoard.ClearSeat(userId: number)
	try(function()
		seats:RemoveAsync(tostring(userId))
	end)
end

function RoomBoard.GetSeat(userId: number): string?
	local _, id = try(function()
		return (seats:GetAsync(tostring(userId)))
	end)
	return id
end

-- 방이 시작될 때 열린 전용 서버(섬)인지. 아니면 로비
function RoomBoard.IsGameServer(): boolean
	return game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
end

return RoomBoard
