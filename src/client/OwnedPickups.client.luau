-- StarterPlayer -> StarterPlayerScripts -> OwnedPickups (LocalScript)
-- 로컬 파일: src/client/OwnedPickups.client.luau
--
-- 다른 사람의 임무 재료(나뭇가지, 나무토막, 식용버섯 등)를 내 화면에서 지움. 주인만 보고 주울 수 있음
--   바닥의 아이템의 속성 OwnerId 가 주인의 UserId (없으면 모두의 것). 줍는 것도 서버가 주인인지 확인함 (WorldBuilder)

local Players = game:GetService("Players")

local player = Players.LocalPlayer

local function check(part: Instance)
	local ownerId = part:GetAttribute("OwnerId")
	if ownerId and ownerId ~= player.UserId then
		task.defer(part.Destroy, part) -- 내 화면에서만 없어짐
	end
end

-- 섬은 로비가 끝난 뒤에 만들어지므로 오래 기다릴 수 있음
local drops = workspace:WaitForChild("FrostWorld", math.huge):WaitForChild("Drops", math.huge)
drops.ChildAdded:Connect(check) -- 멀리 있다가 다시 나타난 것도 (스트리밍)
for _, part in drops:GetChildren() do
	check(part)
end
