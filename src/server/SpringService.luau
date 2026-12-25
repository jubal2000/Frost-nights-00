-- ServerScriptService -> SpringService (ModuleScript)
-- 로컬 파일: src/server/SpringService.luau
--
-- 분지의 온천. 땅의 웅덩이는 LandscapeBuilder 가 파고, 여기서는 물·김·바윗덩이와 효과를 맡음
--   물속이나 물가에 있으면 불이 없어도 체온이 빠르게 오름 (MainGameServer 가 IsNear 로 확인)
--   대신 머무는 동안 옷이 젖음(플레이어 속성 Damp, 0 ~ 100). 젖은 만큼 옷의 방한이 줄고, 온천을 떠나면 천천히 마름 (불 곁에서는 빨리)
--   많이 젖을 만큼 오래 머물면 어지러워서 온천에 있는 동안 포만감이 빨리 줄어듦 (플레이어 속성 SpringDizzy)
--   설정은 GameConfig.Springs

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local LandscapeBuilder = require(script.Parent:WaitForChild("LandscapeBuilder"))
local Config = GameConfig.Springs

local SpringService = {}

local function makePart(name: string, size: Vector3, cframe: CFrame, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false -- 걸어 들어갈 수 있고, 클릭이나 레이캐스트를 막지 않음
	part.CastShadow = false
	part.Size = size
	part.CFrame = cframe
	part.Parent = parent
	return part
end

-- 게임 시작 때 한 번: 웅덩이마다 물과 김을 만듦
function SpringService.Build(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Springs"
	for _, pool in LandscapeBuilder.SpringPools do
		local place = CFrame.new(pool.X, pool.Y - Config.WaterDrop, pool.Z)
		-- 물: 웅덩이보다 넓은 원판. 가장자리는 땅에 가려져서 웅덩이 모양대로 보임
		local width = pool.Radius * 2.5
		local water = makePart("SpringWater", Vector3.new(0.2, width, width), place * CFrame.Angles(0, 0, math.pi / 2), folder)
		water.Shape = Enum.PartType.Cylinder
		water.Color = Color3.fromRGB(92, 188, 186)
		water.Material = Enum.Material.Glass
		water.Transparency = 0.35
		local light = Instance.new("PointLight") -- 밤에도 은은하게 보이게
		light.Color = Color3.fromRGB(150, 230, 220)
		light.Range = pool.Radius * 1.6
		light.Brightness = 0.7
		light.Parent = water

		-- 김: 물 위의 보이지 않는 판에서 피어오름
		local vent = makePart("SpringSteam", Vector3.new(pool.Radius * 1.5, 0.2, pool.Radius * 1.5), place, folder)
		vent.Transparency = 1
		local steam = Instance.new("ParticleEmitter")
		steam.Texture = "rbxasset://textures/particles/smoke_main.dds"
		steam.EmissionDirection = Enum.NormalId.Top
		steam.Rate = pool.Radius * 0.7
		steam.Lifetime = NumberRange.new(4, 7)
		steam.Speed = NumberRange.new(1.5, 3)
		steam.SpreadAngle = Vector2.new(15, 15)
		steam.Rotation = NumberRange.new(0, 360)
		steam.RotSpeed = NumberRange.new(-12, 12)
		steam.Color = ColorSequence.new(Color3.fromRGB(240, 246, 250))
		steam.LightInfluence = 1 -- 밤에는 어둡게
		steam.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 12) })
		steam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.75), NumberSequenceKeypoint.new(1, 1) })
		steam.Parent = vent
	end
	folder.Parent = parent
end

-- 온천의 온기가 닿는 곳인지 (물속과 물가)
function SpringService.IsNear(position: Vector3): boolean
	for _, pool in LandscapeBuilder.SpringPools do
		local dx, dz = position.X - pool.X, position.Z - pool.Z
		if math.abs(position.Y - pool.Y) < 12 and math.sqrt(dx * dx + dz * dz) < pool.Radius + Config.Reach then
			return true
		end
	end
	return false
end

-- 생존 계산 때마다 부름. 젖은 정도를 바꾸고, 옷의 방한에 곱할 값과 포만감 감소에 곱할 값을 돌려줌
-- byFire: 불 곁이라 빨리 마르는지
function SpringService.Update(player: Player, isNear: boolean, byFire: boolean, dt: number): (number, number)
	local before = player:GetAttribute("Damp") or 0
	local change = if isNear then 100 / Config.SoakSeconds else -100 / Config.DrySeconds * (if byFire then Config.FireDryScale else 1)
	local damp = math.clamp(before + change * dt, 0, 100)
	local isDizzy = isNear and damp >= Config.DizzyFrom
	player:SetAttribute("Damp", damp)
	player:SetAttribute("SpringDizzy", isDizzy)
	return 1 - damp / 100 * Config.DampWarmthLoss, if isDizzy then Config.DizzyHungerScale else 1
end

-- 새 판: 마른 옷으로 시작
function SpringService.Reset(player: Player)
	player:SetAttribute("Damp", 0)
	player:SetAttribute("SpringDizzy", false)
end

return SpringService
