-- ServerScriptService -> ScurvyService (ModuleScript)
-- 로컬 파일: src/server/ScurvyService.luau
--
-- 비타민과 괴혈병. 설정은 GameConfig.Scurvy
--   구운 고기나 고기 요리(ItemCatalog 의 IsMeat)를 먹을 때마다 비타민이 줄고, 날생선·말린 생선·육포·해초·괴혈초·비타민캡슐(ItemCatalog 의 Vitamin)로 회복함. 굽거나 요리한 생선에는 비타민이 없음
--   비타민이 RiskBelow 이하면 "괴혈병 위험", 0 이 되면 "괴혈병". 괴혈병은 비타민을 CuredAt 이상으로 올려야 나음
-- 플레이어 속성: Vitamin(비타민 수치. 화면에는 보여 주지 않음), ScurvyRisk(괴혈병 위험), Scurvy(괴혈병)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(script.Parent:WaitForChild("GameConfig")).Scurvy
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")

local ScurvyService = {}

local function notify(player: Player, message: string, color: string)
	GameEvent:FireClient(player, "Notify", { Message = message, Color = color })
end

-- 비타민을 바꾸고, 그에 맞춰 디버프를 걸거나 없앰
local function change(player: Player, amount: number)
	local vitamin = math.clamp((player:GetAttribute("Vitamin") or Config.Max) + amount, 0, Config.Max)
	local hadScurvy, hadRisk = player:GetAttribute("Scurvy") == true, player:GetAttribute("ScurvyRisk") == true
	-- 한 번 걸리면 CuredAt 까지 올려야 나음
	local hasScurvy = vitamin <= 0 or (hadScurvy and vitamin < Config.CuredAt)
	local hasRisk = not hasScurvy and vitamin <= Config.RiskBelow
	player:SetAttribute("Vitamin", vitamin)
	player:SetAttribute("Scurvy", hasScurvy)
	player:SetAttribute("ScurvyRisk", hasRisk)
	if hasScurvy and not hadScurvy then
		notify(player, "🦷 괴혈병에 걸렸어요! HP와 기력이 조금씩 줄어요. 괴혈초, 비타민캡슐, 말린 생선으로 비타민을 채우세요.", "#FCA5A5")
	elseif hadScurvy and not hasScurvy then
		notify(player, "🍊 비타민을 충분히 채워서 괴혈병이 나았어요!", "#86EFAC")
	elseif hasRisk and not hadRisk then
		notify(player, "🍋 고기만 먹어서 비타민이 부족해요! 말린 생선, 해초, 괴혈초를 먹지 않으면 괴혈병에 걸려요.", "#FDBA74")
	end
end

-- 새 판: 가득 찬 비타민으로 시작
function ScurvyService.Reset(player: Player)
	player:SetAttribute("Vitamin", Config.Max)
	player:SetAttribute("Scurvy", false)
	player:SetAttribute("ScurvyRisk", false)
end

-- 음식을 한 번 먹었을 때. 나눠 먹는 음식(Uses)은 다 먹어야 하나를 먹은 것이 되게 나눔
function ScurvyService.Eat(player: Player, food: any)
	local share = if food.Uses then 1 / food.Durability else 1
	if food.IsMeat then
		change(player, -math.random(Config.MeatLoss[1], Config.MeatLoss[2]) * share)
	elseif food.Vitamin then
		change(player, food.Vitamin * share)
	end
end

-- 괴혈초나 비타민캡슐을 씀. 비타민이 이미 가득하면 false
function ScurvyService.Use(player: Player, item: any): boolean
	if (player:GetAttribute("Vitamin") or Config.Max) >= Config.Max then
		return false
	end
	notify(player, string.format("%s %s(으)로 비타민을 %d 회복했어요!", item.Icon, item.Name, item.Vitamin), "#86EFAC")
	change(player, item.Vitamin) -- 병이 나으면 그 알림이 이어서 나옴
	return true
end

-- 괴혈병 때문에 초당 줄어드는 HP 와 기력. 괴혈병이 아니면 0, 0
function ScurvyService.GetLoss(player: Player): (number, number)
	if player:GetAttribute("Scurvy") then
		return Config.HPLoss, Config.StaminaLoss
	end
	return 0, 0
end

return ScurvyService
