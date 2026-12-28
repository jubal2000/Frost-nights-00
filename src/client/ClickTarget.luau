-- StarterPlayer -> StarterPlayerScripts -> ClickTarget (ModuleScript)
-- 로컬 파일: src/client/ClickTarget.luau
--
-- 오른쪽 클릭 메뉴(TargetMenu)를 연 사물. 메뉴가 떠 있거나 고른 일을 하는 동안 PromptFacing 이 이 사물의 안내를 정면의 것보다 먼저 보여 줌
--   사물: 상호작용 안내(ProximityPrompt)가 붙은 파트를 품은 모델. 모델이 없으면(바닥의 아이템) 그 파트

local Reach = require(script.Parent:WaitForChild("Reach"))

local ClickTarget = {}

ClickTarget.Ranges = {} :: { [ProximityPrompt]: number } -- 안내 → 서버가 정한 원래 거리 (PromptFacing 이 채움)

local target: Instance? = nil

function ClickTarget.Get(): Instance?
	return target
end

function ClickTarget.Set(new: Instance?)
	target = new
end

-- 안내를 붙인 파트와 그 사물
function ClickTarget.GetObject(prompt: ProximityPrompt): (BasePart?, Instance?)
	local part = prompt.Parent
	if not part or not part:IsA("BasePart") then
		return nil, nil
	end
	return part, part:FindFirstAncestorOfClass("Model") or part
end

-- 사물에서 지금 할 수 있는 일 (켜져 있는 안내)
function ClickTarget.GetPrompts(object: Instance): { ProximityPrompt }
	local list = {}
	for prompt in ClickTarget.Ranges do
		local _, owner = ClickTarget.GetObject(prompt)
		if owner == object and prompt.Enabled then
			table.insert(list, prompt)
		end
	end
	return list
end

-- 이 안내가 닿는 거리 안이고 벽에 막히지 않았는지
function ClickTarget.CanUse(root: BasePart, prompt: ProximityPrompt): boolean
	local part, object = ClickTarget.GetObject(prompt)
	local range = ClickTarget.Ranges[prompt]
	return part ~= nil and range ~= nil and (part.Position - root.Position).Magnitude <= range and Reach.CanReach(root, object :: Instance)
end

return ClickTarget
