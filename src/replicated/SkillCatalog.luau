-- ReplicatedStorage -> SkillCatalog (ModuleScript)
-- 로컬 파일: src/replicated/SkillCatalog.luau
--
-- 스킬 12종과 레벨별 효과 (서버는 계산에, 클라이언트는 설명에 같은 식을 사용)
--   레벨은 플레이어 속성 "Skill_스킬Id", 다음 레벨까지 쌓은 사용 횟수는 "SkillUses_스킬Id"
--   IsUsable: 장비 칸 왼쪽의 단축 버튼(클라이언트의 SkillShortcuts)을 눌러서 할 일이 있는 스킬. 이것만 별표를 켤 수 있음 (제작과 재봉은 오른쪽 아래 메뉴에 있어서 뺌). ShortcutKey 는 다른 곳에서 처리하는 키의 표시, ShortcutName 은 버튼에 적을 짧은 이름
--   DescribeNext: 레벨이 오르면 다음에 더해질 것 (없으면 nil)
--   Action 이 있는 스킬은 스킬 창의 버튼이나 Key 로 직접 사용. 나머지는 관련 행동을 하면 오름

local SkillCatalog = {}

SkillCatalog.MaxLevel = 10
SkillCatalog.UsesPerLevel = 10 -- 1→2레벨 10번, 2→3레벨 20번, ... 9→10레벨 90번

function SkillCatalog.GetUsesNeeded(level: number): number
	return level * SkillCatalog.UsesPerLevel
end

function SkillCatalog.GetLevel(player: Player, id: string): number
	return player:GetAttribute("Skill_" .. id) or 1
end

-- 레벨별 효과 -------------------------------------------------------------
-- 기본 40%에 레벨당 5% (1레벨 45% ~ 10레벨 90%): 불피우기, 총 명중률, 추적, 베리와 버섯 찾기
function SkillCatalog.GetChance(level: number): number
	return 0.4 + 0.05 * level
end

function SkillCatalog.GetBowChance(level: number): number
	return 0.35 + 0.05 * level
end

-- 활의 사거리 비율: 레벨이 하나 오를 때마다 10%씩 늘어남 (1레벨 100% ~ 10레벨 190%)
function SkillCatalog.GetBowRangeScale(level: number): number
	return 1 + 0.1 * (level - 1)
end

-- player 가 쏠 때의 실제 사거리 (스터드). 활만 활사격 레벨에 따라 늘어나고 총은 그대로. 서버의 판정과 클라이언트의 표시가 함께 씀
function SkillCatalog.GetRange(player: Player, item: any): number
	local scale = if item.Skill == "Bow" then SkillCatalog.GetBowRangeScale(SkillCatalog.GetLevel(player, "Bow")) else 1
	return math.round(item.Range * scale)
end

-- 쏜 화살이 부러질 확률. 맞은 것과 빗맞은 것 모두 (1레벨 50% ~ 10레벨 5%)
function SkillCatalog.GetArrowBreakChance(level: number): number
	return 0.55 - 0.05 * level
end

-- 총과 활의 명중률. reach: 사거리에서 얼마나 먼지 (0~1, 멀수록 최대 30% 낮아짐), missReduction: 조준해서 빗나갈 확률이 줄어드는 비율 (0~1)
-- 서버의 판정과 조준경(Hunting)의 표시가 함께 씀
function SkillCatalog.GetShotChance(skillId: string, level: number, reach: number, missReduction: number): number
	local chance = if skillId == "Bow" then SkillCatalog.GetBowChance(level) else SkillCatalog.GetChance(level)
	chance *= 1 - 0.3 * reach
	return 1 - (1 - chance) * (1 - missReduction)
end

-- 돌 던지기 (1레벨 55% ~ 10레벨 100%). reach: 닿는 거리에서 얼마나 먼지 (0~1). 멀수록 최대 30% 낮아짐
function SkillCatalog.GetThrowChance(level: number, reach: number): number
	return (0.5 + 0.05 * level) * (1 - 0.3 * math.clamp(reach, 0, 1))
end

function SkillCatalog.GetChopHits(base: number, level: number): number
	return math.max(1, base - level // 3)
end

function SkillCatalog.GetChopWood(base: number, level: number): number
	return base + level // 3
end

-- 건축에 드는 재료와 시간의 비율 (10레벨: 재료 55%, 시간 37%)
function SkillCatalog.GetBuildCostScale(level: number): number
	return 1 - 0.05 * (level - 1)
end

function SkillCatalog.GetBuildTimeScale(level: number): number
	return 1 - 0.07 * (level - 1)
end

function SkillCatalog.GetDamageScale(level: number): number
	return 1 + 0.05 * level
end

function SkillCatalog.GetExtraMeat(level: number): number
	return level // 3
end

-- 추적하면 화살표에 함께 나오는 정보. 동물의 이름과 방향은 1레벨부터, 나머지는 레벨이 오르면 하나씩 더해짐
SkillCatalog.TrackInfo = {
	{ Id = "Distance", Level = 3, Name = "거리" },
	{ Id = "State", Level = 5, Name = "행동" },
	{ Id = "HP", Level = 7, Name = "HP" },
	{ Id = "Notice", Level = 9, Name = "들킬 거리" },
}

-- 동물을 오른쪽 클릭하면 이름과 함께 나오는 정보 (AnimalSelect). Id 는 동물 모델의 속성 이름. 동물지식 레벨이 오르면 하나씩 더해지고 HP 막대는 최고 레벨에서
SkillCatalog.AnimalInfo = {
	{ Id = "Speed", Level = 3, Name = "속도" },
	{ Id = "Attack", Level = 5, Name = "공격력" },
	{ Id = "Defense", Level = 7, Name = "방어력" },
	{ Id = "HP", Level = SkillCatalog.MaxLevel, Name = "HP" },
}

function SkillCatalog.GetAnimalInfoLevel(id: string): number
	for _, info in SkillCatalog.AnimalInfo do
		if info.Id == id then
			return info.Level
		end
	end
	return math.huge
end

-- 추적으로 동물을 찾을 수 있는 거리 (스터드, 1레벨 130 ~ 10레벨 400)
function SkillCatalog.GetTrackRange(level: number): number
	return 100 + 30 * level
end

-- 추적을 다시 쓸 수 있을 때까지의 시간 (초, 1레벨 60 ~ 10레벨 10)
function SkillCatalog.GetTrackCooldown(level: number): number
	return math.round(60 - 50 * (level - 1) / (SkillCatalog.MaxLevel - 1))
end

-- 추적으로 표시되는 위치가 실제와 어긋날 수 있는 거리 (스터드)
function SkillCatalog.GetTrackError(level: number): number
	return 44 - 4 * level
end

-- 총이나 활을 겨누며 다가갈 때 동물이 한 번의 판정에서 알아챌 확률 (1레벨 20% ~ 10레벨 2%). 거리와 판정 간격은 GameConfig.Animals.Stealth
function SkillCatalog.GetNoticeChance(level: number): number
	return 0.22 - 0.02 * level
end

function SkillCatalog.GetBerryEffect(level: number): number
	return 1 + 0.1 * level
end

-- 제작·재봉 성공률. need: 그 아이템에 필요한 레벨
function SkillCatalog.GetCraftChance(level: number, need: number): number
	return math.clamp(0.5 + 0.05 * (level - need + 1), 0, 0.95)
end

-- 수선 한 번에 회복하는 옷의 내구도 비율 (1레벨 20% ~ 10레벨 30%)
function SkillCatalog.GetRepairRatio(level: number): number
	return 0.2 + 0.1 * (level - 1) / (SkillCatalog.MaxLevel - 1)
end

-- 수선 한 번에 바느질도구가 닳는 비율 (1레벨 10% ~ 10레벨 5%)
function SkillCatalog.GetSewToolWear(level: number): number
	return 0.1 - 0.05 * (level - 1) / (SkillCatalog.MaxLevel - 1)
end

-- 낚시: 입질까지 기다리는 시간의 비율 (10레벨: 55%), 제때 당겼을 때 놓치지 않을 확률 (1레벨 20% ~ 10레벨 95%), 큰 물고기일 확률 (24% ~ 60%)
function SkillCatalog.GetBiteScale(level: number): number
	return 1 - 0.05 * (level - 1)
end

function SkillCatalog.GetFishChance(level: number): number
	return math.min(1, 0.2 + 0.75 * (level - 1) / (SkillCatalog.MaxLevel - 1)) -- 화려한 미끼로 10레벨을 넘을 수 있음
end

function SkillCatalog.GetBigFishChance(level: number): number
	return 0.2 + 0.04 * level
end

-- 낚시로 상자를 건질 확률. 9레벨부터
function SkillCatalog.GetFishingChestChance(level: number): number
	return if level >= 9 then 0.08 + 0.04 * (level - 9) else 0
end

local function percent(value: number): number
	return math.round(value * 100)
end

SkillCatalog.List = {
	{
		Id = "Fire", Name = "불피우기", Icon = "🔥", Action = "불 피우기", Key = "Y", IsUsable = true,
		Describe = function(level: number): string
			return string.format("나무토막 2개로 바닥에 모닥불을 피움 · 성공률 %d%%", percent(SkillCatalog.GetChance(level)))
		end,
	},
	{
		Id = "Chop", Name = "나무하기", Icon = "🪓",
		Describe = function(level: number): string
			return string.format("도끼질 횟수 -%d번, 나무마다 나무토막 +%d개", level // 3, level // 3)
		end,
	},
	{
		Id = "Build", Name = "건축기술", Icon = "🏗️", Action = "건축하기", Key = "X", IsUsable = true, ShortcutName = "건설", -- 건축 모드를 켜고 끔 (클라이언트의 BuildUI)
		Describe = function(level: number): string
			return string.format("나무와 돌, 화강암으로 집을 지음 · 재료 -%d%%, 짓는 시간 -%d%%", percent(1 - SkillCatalog.GetBuildCostScale(level)), percent(1 - SkillCatalog.GetBuildTimeScale(level)))
		end,
	},
	{
		Id = "Gun", Name = "총사격", Icon = "🔫",
		Describe = function(level: number): string
			return string.format("소총과 권총의 명중률 %d%% (멀수록 낮아짐)", percent(SkillCatalog.GetChance(level)))
		end,
	},
	{
		Id = "Bow", Name = "활사격", Icon = "🏹",
		Describe = function(level: number): string
			return string.format("활의 명중률 %d%%, 사거리 %d%%, 화살이 부러질 확률 %d%%", percent(SkillCatalog.GetBowChance(level)), percent(SkillCatalog.GetBowRangeScale(level)), percent(SkillCatalog.GetArrowBreakChance(level)))
		end,
	},
	{
		Id = "Throw", Name = "던지기", Icon = "🪨", IsUsable = true, ShortcutKey = "H", -- 겨누고 던지는 것은 클라이언트의 ThrowAim
		Describe = function(level: number): string
			return string.format("돌의 명중률 %d%% (멀수록 낮아짐)", percent(SkillCatalog.GetThrowChance(level, 0)))
		end,
	},
	{
		Id = "Animal", Name = "동물지식", Icon = "🦌",
		Describe = function(level: number): string
			return string.format("동물에게 주는 피해 +%d%%, 고기 +%d개", percent(SkillCatalog.GetDamageScale(level) - 1), SkillCatalog.GetExtraMeat(level))
		end,
		DescribeNext = function(level: number): string?
			for _, info in SkillCatalog.AnimalInfo do
				if level < info.Level then
					return string.format("Lv.%d: 동물을 오른쪽 클릭하면 %s 표시", info.Level, info.Name)
				end
			end
			return nil
		end,
	},
	{
		Id = "Track", Name = "동물추적", Icon = "🐾", Action = "추적하기", Key = "T", IsUsable = true,
		Describe = function(level: number): string
			return string.format("대기 %d초, 범위 %dm, 성공률 %d%%, 오차 %d · 조준 중 들킬 확률 %d%%", SkillCatalog.GetTrackCooldown(level), SkillCatalog.GetTrackRange(level), percent(SkillCatalog.GetChance(level)), SkillCatalog.GetTrackError(level), percent(SkillCatalog.GetNoticeChance(level)))
		end,
		DescribeNext = function(level: number): string?
			for _, info in SkillCatalog.TrackInfo do
				if level < info.Level then
					return string.format("Lv.%d: 추적할 때 %s 표시", info.Level, info.Name)
				end
			end
			return nil
		end,
	},
	{
		Id = "Craft", Name = "제작기술", Icon = "🛠️", Action = "제작하기", Key = "N", -- 제작 탭을 엶 (클라이언트의 SkillUI)
		Describe = function(level: number): string
			return string.format("도구 제작 · %d레벨 아이템 성공률 %d%%", 1, percent(SkillCatalog.GetCraftChance(level, 1)))
		end,
	},
	{
		Id = "Nature", Name = "자연지식", Icon = "🫐",
		Describe = function(level: number): string
			return string.format("베리와 항생버섯을 찾을 확률 %d%%, 베리 효과 +%d%%", percent(SkillCatalog.GetChance(level)), percent(SkillCatalog.GetBerryEffect(level) - 1))
		end,
	},
	{
		Id = "Fishing", Name = "낚시기술", Icon = "🎣",
		Describe = function(level: number): string
			local chest = SkillCatalog.GetFishingChestChance(level)
			return string.format("낚을 확률 %d%%, 큰 물고기 %d%%, 입질 시간 -%d%%", percent(SkillCatalog.GetFishChance(level)), percent(SkillCatalog.GetBigFishChance(level)), percent(1 - SkillCatalog.GetBiteScale(level)))
				.. (if chest > 0 then string.format(", 상자 %d%%", percent(chest)) else "")
		end,
	},
	{
		Id = "Sew", Name = "재봉기술", Icon = "🧵",
		Describe = function(level: number): string
			return string.format("옷 제작과 수선 · 수선할 때 내구도 +%d%%, 바느질도구 -%d%%", percent(SkillCatalog.GetRepairRatio(level)), percent(SkillCatalog.GetSewToolWear(level)))
		end,
	},
}

-- 별표를 바꾼 적이 없는 사람의 단축 버튼: 눌러서 할 일이 있는 스킬(IsUsable) 모두. 건설이 맨 앞
local defaults = { "Build" }
for _, skill in SkillCatalog.List do
	if skill.IsUsable and not table.find(defaults, skill.Id) then
		table.insert(defaults, skill.Id)
	end
end
SkillCatalog.DefaultShortcuts = table.concat(defaults, ",")

return SkillCatalog
