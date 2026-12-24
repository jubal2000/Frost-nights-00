-- ServerScriptService -> SkillService (ModuleScript)
-- 로컬 파일: src/server/SkillService.luau
--
-- 스킬 레벨과 사용 횟수 관리. 나갈 때까지 유지되고, 새 판이 시작돼도 그대로임 (아직 저장은 안 함)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")

local SkillService = {}

function SkillService.Setup(player: Player)
	for _, skill in SkillCatalog.List do
		player:SetAttribute("Skill_" .. skill.Id, 1)
		player:SetAttribute("SkillUses_" .. skill.Id, 0)
	end
end

-- 스킬을 한 번 사용함. 실패한 시도도 횟수에 들어감
function SkillService.Use(player: Player, id: string)
	local level = SkillCatalog.GetLevel(player, id)
	if level >= SkillCatalog.MaxLevel then
		return
	end
	local uses = (player:GetAttribute("SkillUses_" .. id) or 0) + 1
	if uses >= SkillCatalog.GetUsesNeeded(level) then
		uses = 0
		level += 1
		player:SetAttribute("Skill_" .. id, level)
		for _, skill in SkillCatalog.List do
			if skill.Id == id then
				GameEvent:FireClient(player, "Notify", {
					Message = string.format("⭐ %s %s 레벨 %d!", skill.Icon, skill.Name, level),
					Color = "#FDE047",
				})
			end
		end
	end
	player:SetAttribute("SkillUses_" .. id, uses)
end

return SkillService
