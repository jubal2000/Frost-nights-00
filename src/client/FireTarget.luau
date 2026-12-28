-- StarterPlayer -> StarterPlayerScripts -> FireTarget (ModuleScript)
-- 로컬 파일: src/client/FireTarget.luau
--
-- 마우스가 가리키는 불(작은 모닥불, 난로, 벽난로) 찾기. FireMenu 와 Hunting 이 함께 사용
-- 서버가 불마다 "FireSource" 태그와 속성 Lit(타고 있는지), FireName(이름), NeedsMatch(성냥으로 붙일 수 있는지), IgniteWood(꺼진 모닥불이나 난로를 다시 피우는 데 드는 나무토막)를 붙여 둠

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Reach = require(script.Parent:WaitForChild("Reach"))

local FireTarget = {}

local RANGE = 12 -- 서버의 GameConfig.Inventory.UseDistance 와 맞춤
local player = Players.LocalPlayer
local mouse = player:GetMouse()

-- part 가 속한 불. 불이 아니면 nil
function FireTarget.FindSource(part: Instance?): Instance?
	while part and part ~= workspace do
		if CollectionService:HasTag(part, "FireSource") then
			return part
		end
		part = part.Parent
	end
	return nil
end

function FireTarget.IsNear(source: Instance): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and (root.Position - (source :: PVInstance):GetPivot().Position).Magnitude <= RANGE
end

-- 마우스로 가리킨, 손이 닿는 불
function FireTarget.GetUnderMouse(): Instance?
	local source = FireTarget.FindSource(mouse.Target)
	if not source or not FireTarget.IsNear(source) then
		return nil
	end
	local root = (player.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
	return if Reach.CanReach(root, source) then source else nil -- 벽 너머의 불은 뺌
end

return FireTarget
