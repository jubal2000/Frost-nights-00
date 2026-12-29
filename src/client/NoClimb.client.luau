-- StarterPlayer -> StarterPlayerScripts -> NoClimb (LocalScript)
-- 로컬 파일: src/client/NoClimb.client.luau
--
-- 가구 선반이나 비행기 잔해를 사다리로 착각해 매달리는 것과, 물에서 헤엄치는 동작을 막음
-- 나무나 벽에 붙어 점프를 되풀이해 꼭대기까지 타고 오르는 것도 막음: 발밑의 바닥에서 점프 높이보다 더 올라가지 못함
-- (내 캐릭터의 움직임은 내 컴퓨터가 계산하므로 클라이언트에서 꺼야 함)
-- 나중에 사다리를 만들면 이 스크립트를 고쳐야 오를 수 있음

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

-- 걸어 오를 수 있는 가장 가파른 경사 (도). 기본값은 89 라서 조금 기울어진 나무줄기(최대 8.5도쯤 기움)의 옆면도 걸어 오름
-- (이것만으로는 점프로 타고 오르는 것을 못 막아서 아래의 "벽 타기 막기"가 함께 있음)
local MAX_SLOPE = 78

local function disableStates(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, false) -- 물에서는 헤엄치지 않고 걸음
	humanoid.MaxSlopeAngle = MAX_SLOPE
end

player.CharacterAdded:Connect(disableStates) -- 리스폰할 때마다 다시 적용
if player.Character then
	disableStates(player.Character)
end

-- 벽 타기 막기 -------------------------------------------------------------------
local MARGIN = 0.4 -- 점프 높이에 더해 주는 여유 (스터드)
local STANDING_GAP = 0.6 -- 발밑의 바닥이 이 거리 안이면 서 있는 것으로 침

local STEP = 1.2 -- 발보다 이만큼 넘게 높은 면은 아직 올라선 바닥이 아님 (몸통만 줄기 꼭대기보다 높아졌을 때)
local FLOOR_NORMAL = 0.5 -- 윗면이 이보다 가파른 물건은 바닥으로 치지 않음 (1 이면 평평함)

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.RespectCanCollide = true
groundParams.IgnoreWater = true

-- 발밑의 바닥 찾기. 기울어진 나무줄기의 옆면은 바닥이 아니므로 건너뛰고 그 아래를 봄 (가파른 비탈의 땅은 바닥으로 침)
local function findFloor(character: Model, from: Vector3, reach: number, feetY: number): RaycastResult?
	local ignored: { Instance } = { character }
	for _ = 1, 4 do
		groundParams.FilterDescendantsInstances = ignored
		local hit = workspace:Raycast(from, Vector3.new(0, -reach, 0), groundParams)
		if not hit or hit.Instance == workspace.Terrain or (hit.Normal.Y >= FLOOR_NORMAL and hit.Position.Y <= feetY + STEP) then
			return hit
		end
		table.insert(ignored, hit.Instance)
	end
	return nil
end

local standingRoot: BasePart? = nil
local standingY = 0 -- 마지막으로 서 있던 바닥에서의 몸통 높이. 벼랑 끝에서 바깥으로 뛸 때도 점프가 잘리지 않게

RunService.Stepped:Connect(function()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not root or not humanoid or root.Anchored then
		standingRoot = nil
		return
	end
	local jump = if humanoid.UseJumpPower then humanoid.JumpPower ^ 2 / (2 * workspace.Gravity) else humanoid.JumpHeight
	local stand = root.Size.Y / 2 + humanoid.HipHeight + (if humanoid.RigType == Enum.HumanoidRigType.R6 then 2 else 0)
	local y = root.Position.Y
	local hit = findFloor(character, root.Position, stand + jump + 6, y - stand)
	local floorY = if hit then hit.Position.Y + stand else -math.huge
	if standingRoot ~= root or y - floorY <= STANDING_GAP then
		standingRoot, standingY = root, if hit then floorY else y
	end
	local velocity = root.AssemblyLinearVelocity
	if velocity.Y > 0 and y > math.max(standingY, floorY) + jump + MARGIN then
		root.AssemblyLinearVelocity = Vector3.new(velocity.X, 0, velocity.Z)
	end
end)
