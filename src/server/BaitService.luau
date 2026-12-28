-- ServerScriptService -> BaitService (ModuleScript)
-- 로컬 파일: src/server/BaitService.luau
--
-- 화려한 미끼: Robux 로 사는 미끼. 달고 낚으면 화려한 상자가 나옴 (FishingService)
--   산 물건이 새 판이나 가방 비우기로 사라지지 않게, 가방이 아니라 플레이어마다 따로 세고 DataStore 에 저장함
--   남은 개수는 플레이어 속성 FancyBait, 쓸지는 BaitChoice 가 "FancyBait" 인지로 정함 (고르는 것은 FishingService 의 ChooseBait)
--   유료 무작위 아이템이라서 구입하기 전에 확률을 보여 주고, 제한되는 플레이어(PolicyService)에게는 팔지 않음
--   민물에서 고급 새우를 낚아도 1개씩 늘어남 (GameConfig.Fishing.FancyShrimpChance)
--   설정은 GameConfig.FancyBait

local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local ChestLoot = require(script.Parent:WaitForChild("ChestLoot"))
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")

local Config = GameConfig.FancyBait
local MAX_RECEIPTS = 50 -- 이미 지급한 영수증을 이만큼 기억함 (같은 구입을 두 번 지급하지 않게)

local BaitService = {}

-- Count: 저장된 개수, Pending: 아직 저장하지 못한 변화, IsLoaded: 저장된 값을 읽었는지, IsBusy: 저장소와 통신 중
type Wallet = { Count: number, Pending: number, IsLoaded: boolean, IsBusy: boolean }
local wallets: { [number]: Wallet } = {} -- UserId → 지갑

-- 저장소. Studio 에서 시험한 것이 실제 게임의 저장과 섞이지 않게 이름을 나눔
local store: DataStore? = nil
pcall(function()
	store = DataStoreService:GetDataStore(if RunService:IsStudio() then "FancyBait_Studio" else "FancyBait")
end)
local isMemoryOnly = false -- Studio 에서 저장소를 쓸 수 없을 때: 저장하지 않고 이번 Play 동안만 셈

local function notify(player: Player, message: string, color: string)
	GameEvent:FireClient(player, "Notify", { Message = message, Color = color })
end

local function getWallet(userId: number): Wallet
	local wallet = wallets[userId]
	if not wallet then
		wallet = { Count = 0, Pending = 0, IsLoaded = false, IsBusy = false }
		wallets[userId] = wallet
	end
	return wallet
end

local function publish(userId: number)
	local player = Players:GetPlayerByUserId(userId)
	if player then
		local wallet = getWallet(userId)
		player:SetAttribute("FancyBait", math.max(0, wallet.Count + wallet.Pending))
	end
end

-- 한 사람의 저장소 작업은 한 번에 하나씩
local function withLock(wallet: Wallet, run: () -> boolean): boolean
	while wallet.IsBusy do
		task.wait()
	end
	wallet.IsBusy = true
	local isOk, result = pcall(run)
	wallet.IsBusy = false
	if not isOk then
		warn("[BaitService] " .. tostring(result))
	end
	return isOk and result
end

local function load(userId: number): boolean
	local wallet = getWallet(userId)
	local isLoaded = withLock(wallet, function()
		if isMemoryOnly then
			return true
		end
		if not store then
			return false
		end
		local data = (store :: DataStore):GetAsync("Player_" .. userId)
		wallet.Count = if type(data) == "table" then data.Count or 0 else 0
		return true
	end)
	if not isLoaded and RunService:IsStudio() then
		isMemoryOnly, isLoaded = true, true
		warn("[BaitService] Studio 에서 저장소를 쓸 수 없어 화려한 미끼를 저장하지 않습니다. 게임을 Roblox 에 게시하고, 게임 설정의 보안에서 Studio 의 API 서비스 접근을 켜면 저장됩니다.")
	end
	wallet.IsLoaded = wallet.IsLoaded or isLoaded
	publish(userId)
	return wallet.IsLoaded
end

-- 밀린 변화를 저장. purchase 가 있으면 산 개수도 함께 더함 (이미 지급한 영수증이면 더하지 않음)
local function save(userId: number, purchase: { Id: string, Amount: number }?): boolean
	local wallet = getWallet(userId)
	local isSaved = withLock(wallet, function()
		local change = wallet.Pending
		if isMemoryOnly then
			wallet.Count = math.max(0, wallet.Count + change + (if purchase then purchase.Amount else 0))
		else
			local data = (store :: DataStore):UpdateAsync("Player_" .. userId, function(old)
				local new = if type(old) == "table" then old else { Count = 0 }
				new.Receipts = new.Receipts or {}
				new.Count = math.max(0, (new.Count or 0) + change)
				if purchase and not table.find(new.Receipts, purchase.Id) then
					new.Count += purchase.Amount
					table.insert(new.Receipts, purchase.Id)
					if #new.Receipts > MAX_RECEIPTS then
						table.remove(new.Receipts, 1)
					end
				end
				return new
			end)
			wallet.Count = data.Count
			wallet.IsLoaded = true
		end
		wallet.Pending -= change -- 저장하는 사이에 더 쓴 것은 남음
		return true
	end)
	publish(userId)
	return isSaved
end

function BaitService.Count(player: Player): number
	return player:GetAttribute("FancyBait") or 0
end

local function change(player: Player, amount: number)
	getWallet(player.UserId).Pending += amount
	publish(player.UserId)
	task.spawn(save, player.UserId)
end

-- 하나를 씀. 없으면 false
function BaitService.Spend(player: Player): boolean
	if BaitService.Count(player) <= 0 then
		return false
	end
	change(player, -1)
	return true
end

-- 낚시로 얻음 (고급 새우)
function BaitService.Give(player: Player, amount: number)
	change(player, amount)
end

-- 썼는데 상자를 받지 못했을 때 돌려줌
function BaitService.Refund(player: Player)
	change(player, 1)
end

-- =========================================================================
-- 구입 창과 구입
-- =========================================================================
-- 유료 무작위 아이템을 살 수 있는 플레이어인지. 확인하지 못하면 팔지 않음
local policies: { [Player]: boolean } = {}
local function canBuyRandomItems(player: Player): boolean
	if policies[player] == nil then
		local isOk, policy = pcall(PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, player)
		if not isOk or type(policy) ~= "table" then
			return false
		end
		policies[player] = policy.ArePaidRandomItemsRestricted == false
	end
	return policies[player]
end

-- 구입 창을 엶: 확률표와, 살 수 있는지를 보냄
function BaitService.Open(player: Player)
	GameEvent:FireClient(player, "BaitShop", {
		Amount = Config.Amount,
		CanBuy = canBuyRandomItems(player),
		VanishSeconds = GameConfig.Fishing.Chest.VanishSeconds,
		RecipeChance = GameConfig.Fishing.Chest.FancyRecipeChance,
		Odds = ChestLoot.GetFancyOdds(),
	})
end

function BaitService.Buy(player: Player)
	if not canBuyRandomItems(player) then
		notify(player, "✨ 이 계정에서는 화려한 미끼를 살 수 없어요.", "#FCA5A5")
		return
	end
	if not getWallet(player.UserId).IsLoaded and not load(player.UserId) then
		notify(player, "✨ 저장된 정보를 읽지 못해서 지금은 살 수 없어요. 잠시 뒤 다시 해 주세요.", "#FCA5A5")
		return
	end
	if Config.ProductId > 0 then
		MarketplaceService:PromptProductPurchase(player, Config.ProductId) -- 가격과 확인 창은 Roblox 가 보여 줌
	elseif RunService:IsStudio() then -- 상품을 만들기 전의 테스트: 공짜로 받음
		getWallet(player.UserId).Pending += Config.Amount
		save(player.UserId)
		notify(player, string.format("✨ 테스트: 화려한 미끼 %d개를 받았어요!%s", Config.Amount, if isMemoryOnly then " ⚠️ Studio 가 저장소에 연결되지 않아 Play 를 멈추면 사라져요." else ""), "#FDE047")
	else
		notify(player, "✨ 화려한 미끼는 아직 판매하지 않아요.", "#CBD5E1")
	end
end

-- Roblox 가 결제를 마친 뒤 부름. 저장까지 끝나야 지급했다고 답하고, 아니면 Roblox 가 나중에 다시 부름
local function onReceipt(receipt: any): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if Config.ProductId <= 0 or receipt.ProductId ~= Config.ProductId or not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if not getWallet(receipt.PlayerId).IsLoaded and not load(receipt.PlayerId) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if not save(receipt.PlayerId, { Id = receipt.PurchaseId, Amount = Config.Amount }) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	notify(player, string.format("✨ 화려한 미끼 %d개를 샀어요! 낚싯대를 들고 장비 칸 오른쪽의 미끼 버튼에서 고르세요.", Config.Amount), "#FDE047")
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

local function saveAll()
	for userId, wallet in wallets do
		if wallet.Pending ~= 0 then
			save(userId)
		end
	end
end

function BaitService.Setup()
	MarketplaceService.ProcessReceipt = onReceipt
	local function onPlayerAdded(player: Player)
		player:SetAttribute("FancyBait", 0)
		load(player.UserId)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		policies[player] = nil
	end)
	game:BindToClose(saveAll)
	task.spawn(function()
		while true do -- 저장에 실패해서 밀린 것을 다시 저장
			task.wait(60)
			saveAll()
			for _, player in Players:GetPlayers() do -- 들어올 때 읽지 못한 개수를 다시 읽음
				if not getWallet(player.UserId).IsLoaded then
					load(player.UserId)
				end
			end
		end
	end)
end

return BaitService
