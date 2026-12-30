-- ServerScriptService -> StyleService (ModuleScript)
-- 로컬 파일: src/server/StyleService.luau
--
-- 유료 꾸미기 옷의 판매와 입기. 목록은 StyleCatalog, 그리는 것은 클라이언트의 ClothingView
--   세트마다 게임패스 하나(GameConfig.Styles.Passes). 한 번 사면 계속 가지고, 누가 샀는지는 Roblox 가 기억함
--   입은 것과 꾸미기를 켰는지는 DataStore(Styles)에 저장해서 다음에 들어와도 그대로임
--   GameConfig.Styles.IsFree 가 켜져 있는 동안은 모두 무료: 받은 세트를 DataStore 에 함께 적어 두고, 끄면 인정하지 않음 (적어 둔 것은 남음)
--   산 세트인지는 항상 서버가 Roblox 에 물어서 확인함 (결제 창이 닫혔다는 신호는 꾸며 낼 수 있어서 믿지 않음)

local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local GearMeshes = require(ReplicatedStorage:WaitForChild("GearMeshes"))
local StyleCatalog = require(ReplicatedStorage:WaitForChild("StyleCatalog"))
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")

local Config = GameConfig.Styles
local TRIES = 3

local StyleService = {}

-- Owned: 산 세트, Free: 무료로 받은 세트(IsFree 인 동안만 인정), Slots: 칸마다 입은 것(아직 확인되지 않은 세트도 기억), On: 꾸미기를 켰는지, Gender: 얼굴의 성별("M"/"F"), Face·Mouth·Hair: 고른 눈·입·무료 헤어의 Id("" 는 기본)
-- IsLoaded: 저장된 것을 읽었는지 (못 읽었으면 덮어쓰지 않게 저장하지 않음), IsDirty: 저장할 것이 있는지
type State = { Owned: { [string]: boolean }, Free: { [string]: boolean }, Slots: { [string]: string }, On: boolean, Gender: string, Face: string, Mouth: string, Hair: string, IsLoaded: boolean, IsDirty: boolean, IsSaving: boolean, IsChecking: boolean, CheckedAt: number }
local states: { [Player]: State } = {}

local store: DataStore? = nil
pcall(function() -- Studio 에서 시험한 것이 실제 게임의 저장과 섞이지 않게 이름을 나눔
	store = DataStoreService:GetDataStore(if RunService:IsStudio() then "Styles_Studio" else "Styles")
end)

local function notify(player: Player, message: string, color: string)
	if player.Parent then
		GameEvent:FireClient(player, "Notify", { Message = message, Color = color })
	end
end

local function withRetry(run: () -> any): (boolean, any)
	local isOk, result = false, nil
	for try = 1, TRIES do
		isOk, result = pcall(run)
		if isOk then
			break
		elseif try < TRIES then
			task.wait(try)
		end
	end
	return isOk, result
end

local function getPass(setId: string): number
	return Config.Passes[setId] or 0
end

-- 지금 입을 수 있는 세트인지
local function hasSet(state: State, setId: string): boolean
	local set = StyleCatalog.ById[setId]
	return (set ~= nil and set.IsFree == true) or state.Owned[setId] == true or (Config.IsFree and state.Free[setId] == true)
end

-- 서버가 아는 것을 속성으로 공개. 산 것이 확인되지 않은 옷은 보이지 않음
local function publish(player: Player)
	local state = states[player]
	if not state then
		return
	end
	local owned = {}
	for _, set in StyleCatalog.Sets do
		if hasSet(state, set.Id) then
			table.insert(owned, set.Id)
		end
	end
	player:SetAttribute("StyleOwned", table.concat(owned, ","))
	for _, slot in StyleCatalog.Slots do
		local id = state.Slots[slot.Id] or ""
		player:SetAttribute("Style_" .. slot.Id, if id == "Hide" or hasSet(state, id) then id else "")
	end
	player:SetAttribute("StyleOn", state.On)
	player:SetAttribute("Gender", state.Gender)
	local face = StyleCatalog.FaceById[state.Face]
	player:SetAttribute("StyleFace", if face and (not face.SetId or hasSet(state, face.SetId)) then face.Id else "")
	player:SetAttribute("StyleMouth", state.Mouth)
	player:SetAttribute("StyleHair", state.Hair)
end

local function save(player: Player)
	local state = states[player]
	if not (state and store and state.IsLoaded and state.IsDirty) or state.IsSaving then
		return
	end
	state.IsSaving = true
	while state.IsDirty do
		state.IsDirty = false
		local free = {}
		for id in state.Free do
			table.insert(free, id)
		end
		local data = { Slots = table.clone(state.Slots), On = state.On, Free = free, Gender = state.Gender, Face = state.Face, Mouth = state.Mouth, Hair = state.Hair }
		local isOk, problem = withRetry(function()
			(store :: DataStore):SetAsync("Player_" .. player.UserId, data)
		end)
		if not isOk then
			warn("[StyleService] 입은 꾸미기를 저장하지 못했습니다: " .. tostring(problem))
		end
	end
	state.IsSaving = false
end

local function markChanged(player: Player)
	local state = states[player]
	publish(player)
	if not state.IsDirty then
		state.IsDirty = true
		task.delay(Config.SaveDelay, save, player) -- 여러 번 갈아입어도 한 번에 모아서 저장
	end
end

-- 산 세트를 Roblox 에 물어봄. 이미 확인한 것은 다시 묻지 않음
local function checkOwned(player: Player)
	local state = states[player]
	if not state or state.IsChecking then
		return
	end
	state.IsChecking = true
	state.CheckedAt = os.clock()
	for _, set in StyleCatalog.Sets do
		local pass = getPass(set.Id)
		if pass > 0 and not set.IsFree and not state.Owned[set.Id] then
			local isOk, isOwned = withRetry(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass)
			end)
			if isOk and isOwned then
				state.Owned[set.Id] = true
			end
		end
	end
	state.IsChecking = false
	publish(player)
end

local function load(player: Player)
	-- 성별을 고르기 전에는 계정 번호로 나눔 (팀 안에 두 모습이 섞이게)
	local state: State = { Owned = {}, Free = {}, Slots = {}, On = true, Gender = if player.UserId % 2 == 0 then "M" else "F", Face = "", Mouth = "", Hair = "", IsLoaded = false, IsDirty = false, IsSaving = false, IsChecking = false, CheckedAt = 0 }
	states[player] = state
	publish(player)
	if store then
		local isOk, data = withRetry(function()
			return (store :: DataStore):GetAsync("Player_" .. player.UserId)
		end)
		state.IsLoaded = isOk
		if isOk and type(data) == "table" then
			for _, slot in StyleCatalog.Slots do
				local id = type(data.Slots) == "table" and data.Slots[slot.Id]
				if state.Slots[slot.Id] == nil and (id == "Hide" or (type(id) == "string" and StyleCatalog.Has(id, slot.Id))) then -- 읽는 사이에 새로 입었으면 그것이 우선
					state.Slots[slot.Id] = id
				end
			end
			for _, id in if type(data.Free) == "table" then data.Free else {} do
				if StyleCatalog.ById[id] then
					state.Free[id] = true
				end
			end
			if not state.IsDirty then
				state.On = data.On ~= false
				if data.Gender == "M" or data.Gender == "F" then
					state.Gender = data.Gender
				end
				if type(data.Face) == "string" and StyleCatalog.FaceById[data.Face] then
					state.Face = data.Face
				end
				if type(data.Mouth) == "string" and StyleCatalog.MouthById[data.Mouth] then
					state.Mouth = data.Mouth
				end
				if type(data.Hair) == "string" and StyleCatalog.ReadFreeHair(data.Hair) then
					state.Hair = data.Hair
				end
			end
		end
	end
	checkOwned(player)
end

-- 산 것이 확인되면 바로 한 벌을 입혀 줌. 날개와 오로라는 그 칸만 바뀌고, 옷 세트는 날개와 오로라를 그대로 둠
local function wearSet(player: Player, setId: string)
	local state = states[player]
	for _, slotId in StyleCatalog.GetSetSlots(setId) do
		state.Slots[slotId] = if StyleCatalog.Has(setId, slotId) then setId else "Hide" -- 세트에 없는 칸은 일반 장비를 감춤
	end
	state.On = true
	markChanged(player)
end

local function onBought(player: Player, setId: string, isFree: boolean?)
	local state = states[player]
	if not state then
		return
	end
	if isFree then
		state.Free[setId] = true
	else
		state.Owned[setId] = true
	end
	wearSet(player, setId)
	notify(player, string.format("👗 '%s' 세트를 %s! 장비 창의 꾸미기 탭에서 언제든 갈아입을 수 있어요.", StyleCatalog.ById[setId].Name, if isFree then "받았어요" else "샀어요"), "#F9A8D4")
end

-- 상점을 엶: 세트마다의 가격(Robux)과 살 수 있는지를 보냄
local prices: { [string]: number } = {}
function StyleService.Open(player: Player)
	local state = states[player]
	if not state then
		return
	end
	if os.clock() - state.CheckedAt > Config.RecheckSeconds then -- 게임 밖(웹사이트)에서 산 것
		task.spawn(checkOwned, player)
	end
	local items = {}
	local isReady = GearMeshes.IsReady("Style")
	for _, set in StyleCatalog.Sets do
		local pass = getPass(set.Id)
		if not Config.IsFree and pass > 0 and not prices[set.Id] then
			local isOk, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, pass, Enum.InfoType.GamePass)
			if isOk and type(info) == "table" and info.IsForSale and info.PriceInRobux then
				prices[set.Id] = info.PriceInRobux
			end
		end
		-- Price 0: 무료. IsFree 를 꺼도 게임패스가 없는 세트는 Studio 에서만 공짜 테스트
		local isTest = Config.IsFree or set.IsFree == true or (pass <= 0 and RunService:IsStudio())
		items[set.Id] = { Price = if isTest then 0 else prices[set.Id], CanBuy = isTest or (isReady and prices[set.Id] ~= nil) }
	end
	if player.Parent then
		GameEvent:FireClient(player, "StyleShop", { Items = items })
	end
end

function StyleService.Buy(player: Player, setId: any)
	local state = states[player]
	if not state or type(setId) ~= "string" or not StyleCatalog.ById[setId] or hasSet(state, setId) then
		return
	end
	local pass = getPass(setId)
	if Config.IsFree then
		onBought(player, setId, true)
	elseif not GearMeshes.IsReady("Style") then -- 모델이 없으면 사도 보이지 않음
		notify(player, "👗 꾸미기 옷이 아직 준비되지 않았어요.", "#CBD5E1")
	elseif pass > 0 then
		MarketplaceService:PromptGamePassPurchase(player, pass) -- 가격과 확인 창은 Roblox 가 보여 줌
	elseif RunService:IsStudio() then -- 게임패스를 만들기 전의 테스트: 공짜로 받음 (Play 를 멈추면 사라짐)
		onBought(player, setId)
	else
		notify(player, "👗 이 세트는 아직 판매하지 않아요.", "#CBD5E1")
	end
end

-- 한 칸에 입기. value: 산 세트의 Id, "Hide"(일반 장비를 감춤), ""(벗음)
function StyleService.Wear(player: Player, slotId: any, value: any)
	local state = states[player]
	if not state or type(slotId) ~= "string" or type(value) ~= "string" or not StyleCatalog.SlotById[slotId] then
		return
	end
	if value ~= "" and value ~= "Hide" and not (hasSet(state, value) and StyleCatalog.Has(value, slotId)) then
		return
	end
	state.Slots[slotId] = value
	if value ~= "" then
		state.On = true -- 입었는데 꺼져 있어서 안 보이는 일이 없게
	end
	markChanged(player)
end

function StyleService.WearSet(player: Player, setId: any)
	local state = states[player]
	if state and type(setId) == "string" and hasSet(state, setId) then
		wearSet(player, setId)
	end
end

function StyleService.Clear(player: Player)
	local state = states[player]
	if state then
		for _, slot in StyleCatalog.Slots do
			state.Slots[slot.Id] = ""
		end
		markChanged(player)
	end
end

function StyleService.SetOn(player: Player, isOn: any)
	local state = states[player]
	if state and type(isOn) == "boolean" and state.On ~= isOn then
		state.On = isOn
		markChanged(player)
	end
end

-- 얼굴과 기본 헤어의 성별
function StyleService.SetGender(player: Player, gender: any)
	local state = states[player]
	if state and (gender == "M" or gender == "F") and state.Gender ~= gender then
		state.Gender = gender
		markChanged(player)
	end
end

-- 얼굴(눈의 모양과 눈동자 색). 무료이고, 세트에 든 얼굴은 그 세트를 가진 사람만
function StyleService.SetFace(player: Player, faceId: any)
	local state = states[player]
	local face = if type(faceId) == "string" then StyleCatalog.FaceById[faceId] else nil
	if state and face and state.Face ~= face.Id and (not face.SetId or hasSet(state, face.SetId)) then
		state.Face = face.Id
		markChanged(player)
	end
end

-- 입 모양 (무료)
function StyleService.SetMouth(player: Player, mouthId: any)
	local state = states[player]
	if state and type(mouthId) == "string" and StyleCatalog.MouthById[mouthId] and state.Mouth ~= mouthId then
		state.Mouth = mouthId
		markChanged(player)
	end
end

-- 무료 헤어의 모양과 색. 고르면 입고 있던 세트의 헤어는 벗음 (세트의 헤어를 고르는 것은 Wear)
function StyleService.SetHair(player: Player, hairId: any)
	local state = states[player]
	if state and type(hairId) == "string" and #hairId < 20 and StyleCatalog.ReadFreeHair(hairId) then
		state.Hair = hairId
		state.Slots.Hair = ""
		markChanged(player)
	end
end

function StyleService.Setup()
	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		save(player)
		states[player] = nil
	end)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, pass, wasPurchased)
		if not wasPurchased then
			return
		end
		for _, set in StyleCatalog.Sets do
			local state = states[player]
			if getPass(set.Id) == pass and state and not state.Owned[set.Id] then
				for _ = 1, Config.VerifyTries do -- 결제한 직후에는 조금 늦게 확인되기도 함
					local isOk, isOwned = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass)
					if isOk and isOwned then
						onBought(player, set.Id)
						return
					end
					task.wait(2)
				end
				notify(player, "👗 결제를 확인하는 중이에요. 잠시 뒤 상점을 다시 열거나 게임에 다시 들어오면 받을 수 있어요.", "#FDE047")
			end
		end
	end)
	game:BindToClose(function()
		local waiting = 0
		for _, player in Players:GetPlayers() do
			waiting += 1
			task.spawn(function()
				save(player)
				waiting -= 1
			end)
		end
		local start = os.clock()
		while waiting > 0 and os.clock() - start < 20 do
			task.wait(0.1)
		end
	end)
end

return StyleService
