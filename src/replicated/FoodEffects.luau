-- ReplicatedStorage -> FoodEffects (ModuleScript)
-- 로컬 파일: src/replicated/FoodEffects.luau
--
-- 요리를 먹으면 잠시 얻는 특수 효과. 서버의 판정과 클라이언트의 표시가 함께 사용
--   요리마다의 효과는 ItemCatalog 의 Effects = { 종류 = 비율 }, 이어지는 시간은 EffectSeconds (초)
--   지금 걸린 효과는 플레이어 속성 "Buff_종류"(비율)와 "BuffUntil_종류"(끝나는 서버 시각)에 저장. 바꾸는 것(Apply, Clear)은 서버에서만
--   IsLoss: 줄어드는 양을 덜어 주는 효과 (0.1 이면 10% 덜 줄어듦). 아니면 확률에 그대로 더함 (0.1 이면 50% → 60%)

local FoodEffects = {}

type Kind = { Id: string, Name: string, Icon: string, IsLoss: boolean }
FoodEffects.List = {
	{ Id = "Fishing", Name = "낚시 성공률", Icon = "🎣", IsLoss = false },
	{ Id = "Aim", Name = "명중률", Icon = "🎯", IsLoss = false },
	{ Id = "Stamina", Name = "기력 소모", Icon = "⚡", IsLoss = true },
	{ Id = "Warmth", Name = "체온 감소", Icon = "🌡️", IsLoss = true },
	{ Id = "Hunger", Name = "포만감 감소", Icon = "🍗", IsLoss = true },
} :: { Kind }

-- 지금 걸린 효과의 비율. 없거나 끝났으면 0
function FoodEffects.Get(player: Player, id: string): number
	return if (player:GetAttribute("BuffUntil_" .. id) or 0) > workspace:GetServerTimeNow() then player:GetAttribute("Buff_" .. id) or 0 else 0
end

-- 확률에 더함. 닿지 않아서 0인 확률은 그대로 0
function FoodEffects.Boost(player: Player, id: string, chance: number): number
	return if chance <= 0 then chance else math.min(1, chance + FoodEffects.Get(player, id))
end

-- 줄어드는 양에 곱하는 값
function FoodEffects.Ease(player: Player, id: string): number
	return 1 - FoodEffects.Get(player, id)
end

-- 요리의 효과를 검. 같은 종류는 더해지지 않고, 더 센 효과가 남아 있으면 그대로 둠
function FoodEffects.Apply(player: Player, item: any)
	for id, value in item.Effects or {} do
		if value >= FoodEffects.Get(player, id) then
			player:SetAttribute("Buff_" .. id, value)
			player:SetAttribute("BuffUntil_" .. id, workspace:GetServerTimeNow() + item.EffectSeconds)
		end
	end
end

function FoodEffects.Clear(player: Player)
	for _, kind in FoodEffects.List do
		player:SetAttribute("Buff_" .. kind.Id, 0)
		player:SetAttribute("BuffUntil_" .. kind.Id, 0)
	end
end

-- 화면 표시용: "명중률 +12%", "기력 소모 -5%"
function FoodEffects.GetText(kind: Kind, value: number): string
	return string.format("%s %s%d%%", kind.Name, if kind.IsLoss then "-" else "+", math.round(value * 100))
end

-- 화면 표시용: 아이템이 주는 효과를 한 줄씩. 효과가 없으면 빈 목록
function FoodEffects.Describe(item: any): { string }
	local lines = {}
	for _, kind in FoodEffects.List do
		local value = item.Effects and item.Effects[kind.Id]
		if value then
			table.insert(lines, string.format("%s %s", kind.Icon, FoodEffects.GetText(kind, value)))
		end
	end
	return lines
end

return FoodEffects
