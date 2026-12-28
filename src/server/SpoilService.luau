-- ServerScriptService -> SpoilService (ModuleScript)
-- 로컬 파일: src/server/SpoilService.luau
--
-- 음식이 상하는 시계와 식중독. 설정은 GameConfig.Spoil, GameConfig.FoodPoison
--   음식의 칸에는 못쓰게 되는 때만 적혀 있고(Inventory), 이 시계가 가면 저절로 내구도가 줄어듦
--   Workspace 속성: FoodClock(시계, 초), FreshMeat·FreshFish·FreshDish(새 음식이 가는 초), FreshDay(하루의 초), PoisonBelow(식중독 위험이 시작되는 비율)
--   플레이어 속성: FoodPoisonUntil(식중독이 낫는 서버 시각, 아니면 0)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")

local SpoilService = {}

local clock = 0

-- 섬에 아이템을 만들기 전에 한 번 부름
function SpoilService.Setup()
	local day = GameConfig.Time.DaySeconds + GameConfig.Time.NightSeconds
	workspace:SetAttribute("FoodClock", 0)
	workspace:SetAttribute("FreshDay", day)
	workspace:SetAttribute("PoisonBelow", GameConfig.Spoil.PoisonBelow)
	for kind, days in GameConfig.Spoil.Days do
		workspace:SetAttribute("Fresh" .. kind, days * day)
	end
end

-- 메인 루프에서 사람이 있을 때만 부름
function SpoilService.Step(dt: number)
	clock += dt
	workspace:SetAttribute("FoodClock", math.floor(clock)) -- 1초에 한 번만 바뀜
end

function SpoilService.IsPoisoned(player: Player): boolean
	return (player:GetAttribute("FoodPoisonUntil") or 0) > 0
end

function SpoilService.Cure(player: Player)
	player:SetAttribute("FoodPoisonUntil", 0)
end

-- 음식을 먹었을 때. expire: 그 음식이 못쓰게 되는 때 (Inventory.Read 의 네 번째 값)
function SpoilService.OnEat(player: Player, food: any, expire: number?)
	if not Inventory.IsRisky(food.Id, expire) then
		return
	end
	local ratio = Inventory.GetFreshness(food.Id, expire) :: number
	local chances = GameConfig.Spoil.PoisonChance
	local chance = chances[2] + (chances[1] - chances[2]) * ratio / GameConfig.Spoil.PoisonBelow
	if math.random() < chance then
		player:SetAttribute("FoodPoisonUntil", workspace:GetServerTimeNow() + GameConfig.FoodPoison.Seconds)
		GameEvent:FireClient(player, "Notify", { Message = string.format("🤢 상한 %s을(를) 먹고 식중독에 걸렸어요! 항생제나 항생버섯으로 치료할 수 있어요.", food.Name), Color = "#FCA5A5" })
	end
end

-- 식중독으로 초당 줄어드는 HP 와 기력. 시간이 다 되면 나음
function SpoilService.GetLoss(player: Player): (number, number)
	local poisonUntil = player:GetAttribute("FoodPoisonUntil") or 0
	if poisonUntil <= 0 then
		return 0, 0
	elseif workspace:GetServerTimeNow() >= poisonUntil then
		SpoilService.Cure(player)
		GameEvent:FireClient(player, "Notify", { Message = "😌 식중독이 나았어요.", Color = "#86EFAC" })
		return 0, 0
	end
	return GameConfig.FoodPoison.HPLoss, GameConfig.FoodPoison.StaminaLoss
end

return SpoilService
