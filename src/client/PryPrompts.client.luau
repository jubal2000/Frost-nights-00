-- StarterPlayer -> StarterPlayerScripts -> PryPrompts (LocalScript)
-- 로컬 파일: src/client/PryPrompts.client.luau
--
-- 집에 붙어 있는 창문의 "떼기" 안내(PryPrompt 태그)를 망치를 손에 들었을 때만 내 화면에 보여 줌
-- 표시만 바꿈. 정말 망치를 들었는지는 서버의 PropService 가 다시 확인

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildCatalog = require(ReplicatedStorage:WaitForChild("BuildCatalog"))

local TAG = "PryPrompt"
local player = Players.LocalPlayer
local isHolding = BuildCatalog.IsHoldingTool(player)

local function apply(prompt: Instance)
	if prompt:IsA("ProximityPrompt") then
		prompt.Enabled = isHolding
	end
end

-- 새로 생기거나 가까워져서 다시 나타난 것에도 적용
CollectionService:GetInstanceAddedSignal(TAG):Connect(apply)
for _, prompt in CollectionService:GetTagged(TAG) do
	apply(prompt)
end

player.AttributeChanged:Connect(function(attribute)
	if attribute ~= "HeldSlot" and not string.match(attribute, "^Equip_Gear") then
		return
	end
	local now = BuildCatalog.IsHoldingTool(player)
	if now ~= isHolding then
		isHolding = now
		for _, prompt in CollectionService:GetTagged(TAG) do
			apply(prompt)
		end
	end
end)
