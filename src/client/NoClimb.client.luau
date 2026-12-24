-- StarterPlayer -> StarterPlayerScripts -> NoClimb (LocalScript)
-- 로컬 파일: src/client/NoClimb.client.luau
--
-- 가구 선반이나 비행기 잔해를 사다리로 착각해 매달리는 것을 막음
-- (내 캐릭터의 움직임은 내 컴퓨터가 계산하므로 클라이언트에서 꺼야 함)
-- 나중에 사다리를 만들면 이 스크립트를 고쳐야 오를 수 있음

local Players = game:GetService("Players")

local player = Players.LocalPlayer

local function disableClimbing(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
end

player.CharacterAdded:Connect(disableClimbing) -- 리스폰할 때마다 다시 적용
if player.Character then
	disableClimbing(player.Character)
end
