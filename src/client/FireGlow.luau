-- StarterPlayer -> StarterPlayerScripts -> FireGlow (ModuleScript)
-- 로컬 파일: src/client/FireGlow.luau
--
-- 불 곁의 은은한 빛: 캄캄한 동굴에서 불 가까이에 있으면 내 화면의 주변 빛(Lighting.Ambient)을 불의 색으로 바로 밝힘. 쓰는 곳은 StormFX
--   불에 붙은 PointLight 는 Roblox 가 구역별로 차례차례 계산해서, 횃불을 들고 걸으면 몇 초 늦게 한꺼번에 밝아짐 (해의 시각이 계속 바뀌어 계산이 밀림)
--   주변 빛은 그 계산을 기다리지 않으므로, 이것이 먼저 고르게 밝히고 PointLight 는 그 위에 더해짐
-- 밝히는 것: 손에 든 횃불(모든 사람의 것), FireSource 태그의 불(모닥불·난로·벽난로), CaveLight 태그의 빛(수정 광석)
--   불을 새로 만들면 태그만 달면 됨

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local FireGlow = {}

local REACH = 1.4 -- 불의 PointLight 가 닿는 거리(Range)의 몇 배까지 밝힐지
local FULL = 0.35 -- 그 거리의 이만큼 안에서는 가장 밝음
local CHECK_SECONDS = 0.1 -- 가까운 불을 찾는 간격
local FOLLOW = 6 -- 밝기가 따라가는 빠르기 (클수록 빠름)

local BLACK = Color3.new(0, 0, 0)
local goal, current = BLACK, BLACK
local nextCheck = 0

-- 켜진 빛 하나가 position 을 밝히는 정도 (0~1)
local function getStrength(light: PointLight, position: Vector3): number
	local holder = light.Parent
	if not light.Enabled or not holder or not holder:IsA("BasePart") then
		return 0
	end
	local away = (holder.Position - position).Magnitude / (light.Range * REACH)
	return math.clamp((1 - away) / (1 - FULL), 0, 1)
end

local function findGoal(position: Vector3): Color3
	local best, color = 0, BLACK
	local function check(light: Instance?)
		if light and light:IsA("PointLight") then
			local strength = getStrength(light, position)
			if strength > best then
				best, color = strength, light.Color
			end
		end
	end
	for _, player in Players:GetPlayers() do
		local tool = player.Character and player.Character:FindFirstChildOfClass("Tool")
		check(tool and tool:FindFirstChildWhichIsA("PointLight", true))
	end
	for _, source in CollectionService:GetTagged("FireSource") do
		if source:GetAttribute("Lit") == true then
			check(source:FindFirstChildWhichIsA("PointLight", true))
		end
	end
	for _, light in CollectionService:GetTagged("CaveLight") do
		check(light)
	end
	return BLACK:Lerp(color, best)
end

-- 매 프레임: position 을 밝히는 불빛의 색 (가까운 불이 없으면 검정). 갑자기 바뀌지 않고 서서히 따라감
function FireGlow.Update(dt: number, position: Vector3): Color3
	nextCheck -= dt
	if nextCheck <= 0 then
		nextCheck = CHECK_SECONDS
		goal = findGoal(position)
	end
	current = current:Lerp(goal, 1 - math.exp(-dt * FOLLOW))
	if math.abs(current.R - goal.R) + math.abs(current.G - goal.G) + math.abs(current.B - goal.B) < 0.01 then
		current = goal
	end
	return current
end

function FireGlow.Reset()
	goal, current, nextCheck = BLACK, BLACK, 0
end

return FireGlow
