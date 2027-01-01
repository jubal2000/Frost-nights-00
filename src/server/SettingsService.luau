-- ServerScriptService -> SettingsService (ModuleScript)
-- 로컬 파일: src/server/SettingsService.luau
--
-- 설정 창(클라이언트의 SettingsUI)에서 고른 값을 DataStore 에 저장하고, 다시 들어오면 돌려줌
--   같은 사람이 PC 와 태블릿을 번갈아 써도 섞이지 않게 기기 종류(Desktop, Touch)마다 따로 저장함
--   값은 "저사양 모드:오브젝트 수" 글자 (예: "1:25"). 읽은 값은 플레이어 속성 Settings_Desktop, Settings_Touch 로 알려 줌
--   고른 적이 없거나 읽지 못했으면 속성이 없고, 클라이언트는 기기에 맞는 처음 값을 씀
--   스킬 단축 버튼(속성 Shortcuts, "Fire,Track")도 여기에 함께 저장함. 기기와 상관없이 하나. 별표를 바꾼 적이 없으면 속성이 없고 SkillCatalog.DefaultShortcuts 를 씀
--   Studio 에서는 게임을 게시하고 API 서비스 접근을 켜야 저장됨

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))

local SAVE_DELAY = 7 -- 바꾼 뒤 이만큼 모아서 한 번에 저장 (초). 같은 자리에는 6초에 한 번쯤만 쓸 수 있음
local TRIES = 3 -- 저장소가 답하지 않으면 이만큼 다시 함
local CLOSE_SECONDS = 20 -- 서버가 닫힐 때 저장을 기다리는 시간
local MIN_AMOUNT, MAX_AMOUNT = 10, 100 -- 오브젝트 수의 범위 (클라이언트의 LowSpec 과 같게)
local DEVICES = { "Desktop", "Touch" }
local SHORTCUTS_KEY = "StarredSkills" -- 스킬 단축 버튼을 저장하는 자리

local SettingsService = {}

local pending: { [number]: { [string]: string } } = {} -- UserId → 아직 저장하지 않은 값 (기기 종류나 SHORTCUTS_KEY → 값)
local isSaving: { [number]: boolean } = {}
local isScheduled: { [number]: boolean } = {}

-- 저장소. Studio 에서 시험한 것이 실제 게임의 저장과 섞이지 않게 이름을 나눔
local store: DataStore? = nil
pcall(function()
	store = DataStoreService:GetDataStore(if RunService:IsStudio() then "Settings_Studio" else "Settings")
end)

local function withRetry(run: (DataStore) -> any): (boolean, any)
	if not store then
		return false, nil
	end
	local problem
	for try = 1, TRIES do
		local isOk, result = pcall(run, store :: DataStore)
		if isOk then
			return true, result
		end
		problem = result
		if try < TRIES then
			task.wait(try)
		end
	end
	warn("[SettingsService] 설정을 저장하거나 읽지 못했습니다: " .. tostring(problem))
	return false, nil
end

-- "1:25" 모양의 올바른 값인지
local function isValid(value: any): boolean
	if type(value) ~= "string" then
		return false
	end
	local amount = tonumber(string.match(value, "^[01]:(%d+)$"))
	return amount ~= nil and amount >= MIN_AMOUNT and amount <= MAX_AMOUNT
end

-- 단축 버튼으로 둘 수 있는 스킬인지
local function hasShortcut(id: string): boolean
	for _, skill in SkillCatalog.List do
		if skill.Id == id then
			return skill.IsUsable == true
		end
	end
	return false
end

-- 저장된 단축 버튼 가운데 지금도 쓸 수 있는 것만
local function readShortcuts(value: any): { string }
	local ids: { string } = {}
	for _, id in if type(value) == "string" then string.split(value, ",") else {} do
		if hasShortcut(id) and not table.find(ids, id) then
			table.insert(ids, id)
		end
	end
	return ids
end

local function load(player: Player)
	local isOk, data = withRetry(function(target)
		return target:GetAsync("Player_" .. player.UserId)
	end)
	if not isOk or type(data) ~= "table" or not player.Parent then
		return
	end
	for _, device in DEVICES do
		local name = "Settings_" .. device
		if isValid(data[device]) and player:GetAttribute(name) == nil then -- 읽는 사이에 새로 골랐으면 그것이 우선
			player:SetAttribute(name, data[device])
		end
	end
	if data[SHORTCUTS_KEY] and player:GetAttribute("Shortcuts") == nil then
		player:SetAttribute("Shortcuts", table.concat(readShortcuts(data[SHORTCUTS_KEY]), ","))
	end
end

-- 밀린 값을 저장. 바꾼 기기의 값만 고치고 나머지는 그대로 둠
local function save(userId: number)
	if isSaving[userId] then
		return -- 저장 중인 쪽이 새로 밀린 것까지 이어서 저장함
	end
	isSaving[userId] = true
	while pending[userId] do
		local changes = pending[userId]
		pending[userId] = nil
		withRetry(function(target)
			target:UpdateAsync("Player_" .. userId, function(old)
				local new = if type(old) == "table" then old else {}
				for device, value in changes do
					new[device] = value
				end
				return new
			end)
		end)
	end
	isSaving[userId] = nil
end

-- 바뀐 값을 모아 두었다가 저장
local function queue(userId: number, key: string, value: string)
	pending[userId] = pending[userId] or {}
	pending[userId][key] = value
	if not isScheduled[userId] then
		isScheduled[userId] = true
		task.delay(SAVE_DELAY, function()
			isScheduled[userId] = nil
			save(userId)
		end)
	end
end

-- 스킬 단축 버튼을 켜거나 끔
function SettingsService.ToggleShortcut(player: Player, id: any)
	if type(id) ~= "string" or not hasShortcut(id) then
		return
	end
	local ids = readShortcuts(player:GetAttribute("Shortcuts") or SkillCatalog.DefaultShortcuts)
	local index = table.find(ids, id)
	if index then
		table.remove(ids, index)
	else
		table.insert(ids, id)
	end
	local value = table.concat(ids, ",")
	player:SetAttribute("Shortcuts", value)
	queue(player.UserId, SHORTCUTS_KEY, value)
end

-- 클라이언트가 고른 값. 올바르지 않으면 무시함
function SettingsService.Set(player: Player, device: any, isLow: any, amount: any)
	if not table.find(DEVICES, device) or type(isLow) ~= "boolean" or type(amount) ~= "number" or amount ~= amount then
		return
	end
	local value = string.format("%d:%d", if isLow then 1 else 0, math.round(math.clamp(amount, MIN_AMOUNT, MAX_AMOUNT)))
	local name = "Settings_" .. device
	if player:GetAttribute(name) == value then
		return
	end
	player:SetAttribute(name, value)
	queue(player.UserId, device, value)
end

function SettingsService.Setup()
	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		save(player.UserId) -- 모으던 것을 기다리지 않고 바로
	end)
	game:BindToClose(function() -- 서버가 닫히기 전에 저장을 마침
		for userId in table.clone(pending) do
			task.spawn(save, userId)
		end
		local start = os.clock()
		while next(isSaving) and os.clock() - start < CLOSE_SECONDS do
			task.wait(0.1)
		end
	end)
end

return SettingsService
