-- ServerScriptService -> CampBuilder (ModuleScript)
-- 로컬 파일: src/server/CampBuilder.luau
--
-- 스킬로 만드는 임시 시설: 작은 모닥불(불피우기). 나무토막이 다 타거나, 가려지지 않은 센 바람을 맞거나, 직접 끄면 꺼짐
-- 꺼진 모닥불은 검게 탄 채로 GameConfig.Camp.Fire.Burnt.Seconds 동안 남았다가 사라짐. 남은 나무토막의 시간은 줄지 않음
--   다시 켜기: 남은 나무토막이 있으면 성냥으로(Relight), 나무토막을 채우면서 불피우기로(Rekindle)
-- 모델의 속성: Lit, FireName, NeedsMatch(성냥으로 붙일 수 있는지), IgniteWood(꺼졌을 때 다시 피우는 데 더 넣어야 하는 나무토막), IgniteBonus(더해지는 성공률), BurnSeconds(더 탈 수 있는 시간, 초. 꺼졌으면 0), IsCoal(석탄이 타는 중이라 더 뜨거운지)

local CollectionService = game:GetService("CollectionService")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ServerScriptService:WaitForChild("GameConfig"))
local ShapeKit = require(ServerScriptService:WaitForChild("ShapeKit"))
local WeatherService = require(ServerScriptService:WaitForChild("WeatherService"))

local CampBuilder = {}

local Camp = GameConfig.Camp
local folder = Instance.new("Folder")
folder.Name = "Camps"
folder.Parent = workspace

-- Risk: 바람에 약해진 정도 (1이면 꺼짐), EndsAt: 타고 있으면 나무토막이 다 타는 시각, 꺼졌으면 사라지는 시각, Left: 꺼졌을 때 남아 있는 타는 시간 (초), Coal: 남은 시간 가운데 석탄으로 타는 시간 (석탄부터 탐), Logs: 장작과 원래 색
type Fire = { Position: Vector3, EndsAt: number, Left: number, Coal: number, Logs: { [BasePart]: Color3 }, Model: Model, Lit: boolean, Risk: number, Ember: Part, Prompt: ProximityPrompt, OnBlownOut: () -> (), OnRelight: (Player) -> boolean }
local fires: { Fire } = {}

local function makePart(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- 남은 시간(초)에 따라 열기가 닿는 거리의 배율. 벽난로(BuildService)도 함께 씀
function CampBuilder.GetHeatScale(seconds: number): number
	local shrink = Camp.HeatShrink
	return shrink.MinScale + (1 - shrink.MinScale) * math.clamp(seconds / shrink.FullSeconds, 0, 1)
end

-- 불꽃과 불빛도 열기만큼 작아짐. 값이 조금씩 계속 바뀌지 않게 20단계로 나눔
function CampBuilder.ShrinkFlame(ember: Instance, seconds: number, flameSize: number, lightRange: number)
	local scale = math.ceil(CampBuilder.GetHeatScale(seconds) * 20) / 20
	for _, effect in ember:GetChildren() do
		if effect:IsA("Fire") then
			effect.Size = flameSize * scale
		elseif effect:IsA("PointLight") then
			effect.Range = lightRange * scale
		end
	end
end

local FLAME_SIZE = 4
local BURNT_COLOR = Color3.fromRGB(26, 24, 24)

-- 남은 나무토막으로 정해지는 속성 (불 메뉴와 임무의 안내가 봄)
local function updateFuel(fire: Fire)
	fire.Model:SetAttribute("BurnSeconds", if fire.Lit then math.max(0, math.ceil(fire.EndsAt - os.clock())) else 0)
	if fire.Lit then
		CampBuilder.ShrinkFlame(fire.Ember, fire.EndsAt - os.clock(), FLAME_SIZE, Camp.Fire.Radius * 2)
	end
	fire.Model:SetAttribute("IsCoal", fire.Lit and fire.Coal > 0)
	fire.Model:SetAttribute("NeedsMatch", fire.Left > 0)
	fire.Model:SetAttribute("IgniteWood", if fire.Lit then nil else CampBuilder.GetMissingWood(fire))
end

local function setFireLit(fire: Fire, isLit: boolean)
	local now = os.clock()
	if isLit then
		fire.EndsAt = now + fire.Left
	elseif fire.Lit then
		fire.Left = math.max(0, fire.EndsAt - now)
		fire.Coal = math.min(fire.Coal, fire.Left)
		fire.EndsAt = now + Camp.Fire.Burnt.Seconds
	end
	fire.Lit = isLit
	for log, color in fire.Logs do
		log.Color = if isLit then color else BURNT_COLOR
	end
	fire.Risk = 0
	fire.Ember.Material = if isLit then Enum.Material.Neon else Enum.Material.Slate
	fire.Ember.Color = if isLit then Color3.fromRGB(255, 130, 45) else Color3.fromRGB(52, 48, 46)
	for _, effect in fire.Ember:GetChildren() do
		if effect:IsA("Fire") or effect:IsA("PointLight") then
			effect.Enabled = isLit
		end
	end
	fire.Prompt.ObjectText = if isLit then "작은 모닥불" else "꺼진 모닥불"
	updateFuel(fire)
	fire.Model:SetAttribute("Lit", isLit)
end

-- 꺼진 모닥불을 불피우기로 다시 피우려면 더 넣어야 하는 나무토막. 이미 넣어 둔 것은 뺌
function CampBuilder.GetMissingWood(fire: Fire): number
	return math.max(0, Camp.Fire.Wood - math.floor(fire.Left / Camp.Fire.SecondsPerWood))
end

-- 불피우기에 성공해서 다시 탐. 모자란 나무토막은 부르는 쪽에서 가방에서 빼고, 바람에 꺼지면 이제 다시 피운 사람에게 알림
function CampBuilder.Rekindle(fire: Fire, onBlownOut: () -> ())
	fire.Left = math.max(Camp.Fire.Seconds, fire.Left + CampBuilder.GetMissingWood(fire) * Camp.Fire.SecondsPerWood)
	fire.OnBlownOut = onBlownOut
	setFireLit(fire, true)
end

-- 가장 가까운 꺼진 모닥불. range 안에 없으면 nil
function CampBuilder.FindBurnt(position: Vector3, range: number): Fire?
	local best, bestDistance = nil, range
	for _, fire in fires do
		local distance = (fire.Position - position).Magnitude
		if not fire.Lit and distance <= bestDistance then
			best, bestDistance = fire, distance
		end
	end
	return best
end

-- 성냥으로 붙이기. 나무토막이 남아 있어야 함
function CampBuilder.Relight(fire: Fire, player: Player)
	if not fire.Lit and fire.Left > 0 and fire.OnRelight(player) then
		setFireLit(fire, true)
	end
end

-- 메뉴에서 고른 작은 모닥불. 없으면 nil
function CampBuilder.GetFire(model: Instance): Fire?
	for _, fire in fires do
		if fire.Model == model then
			return fire
		end
	end
	return nil
end

function CampBuilder.PutOut(fire: Fire)
	setFireLit(fire, false)
end

-- 꺼진 모닥불이 적어도 이만큼은 더 남아 있게 함 (불을 피우는 도중에 사라지지 않게)
function CampBuilder.Keep(fire: Fire, seconds: number)
	if not fire.Lit then
		fire.EndsAt = math.max(fire.EndsAt, os.clock() + seconds)
	end
end

-- 더 탈 수 있는 시간 (초)
function CampBuilder.GetSeconds(fire: Fire): number
	return if fire.Lit then fire.EndsAt - os.clock() else fire.Left
end

-- 타는 시간을 늘리거나 줄임. isCoal: 석탄을 넣은 것인지
function CampBuilder.AddSeconds(fire: Fire, seconds: number, isCoal: boolean?)
	fire.Coal = math.clamp(fire.Coal + (if isCoal then seconds else 0), 0, math.max(0, CampBuilder.GetSeconds(fire) + seconds))
	if fire.Lit then
		fire.EndsAt += seconds
		updateFuel(fire)
		return
	end
	fire.Left = math.max(0, fire.Left + seconds)
	if seconds > 0 then
		fire.EndsAt = os.clock() + Camp.Fire.Burnt.Seconds -- 나무토막을 넣은 불이 바로 사라지지 않게 다시 셈
	end
	updateFuel(fire)
end

-- 가까이에 나무토막이 남은 꺼진 모닥불이 있으면 불을 붙이려 함. 꺼진 불이 없으면 false
function CampBuilder.RelightNear(player: Player, position: Vector3, range: number): boolean
	for _, fire in fires do
		if not fire.Lit and fire.Left > 0 and (fire.Position - position).Magnitude <= range then
			CampBuilder.Relight(fire, player)
			return true
		end
	end
	return false
end

-- onBlownOut(): 바람에 꺼졌을 때, onRelight(player): 꺼진 불에 불을 붙이려 할 때 (true 면 붙음)
function CampBuilder.PlaceFire(position: Vector3, onBlownOut: () -> (), onRelight: (Player) -> boolean): Fire
	local model = Instance.new("Model")
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- 스트리밍: 부품이 따로 나타나지 않고 통째로
	model.Name = "SmallFire"
	for i = 1, 6 do
		local angle = i / 6 * math.pi * 2
		local offset = Vector3.new(math.cos(angle) * 1.7, 0.3, math.sin(angle) * 1.7)
		local stone = makePart("Stone", Vector3.new(0.9, 0.7, 0.8) * (0.9 + math.random() * 0.4), CFrame.new(position + offset) * CFrame.Angles(0, math.random() * math.pi, 0), ShapeKit.Vary(Color3.fromRGB(104, 106, 112), 0.08), Enum.Material.Slate, model)
		local round = Instance.new("SpecialMesh")
		round.MeshType = Enum.MeshType.Sphere
		round.Parent = stone
	end
	ShapeKit.Blob(Vector3.new(2.6, 0.5, 2.6), CFrame.new(position + Vector3.new(0, 0.2, 0)), Color3.fromRGB(78, 74, 72), Enum.Material.Sand, model)
	local others = {}
	for _, piece in model:GetChildren() do
		others[piece] = true
	end
	for i = 1, 4 do -- 가운데로 기대어 세운 나뭇가지
		local lean = CFrame.new(position + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, i / 4 * math.pi * 2, 0) * CFrame.new(0.6, 0.4, 0) * CFrame.Angles(0, 0, math.rad(46))
		ShapeKit.Log(0.34, 1.8, lean, ShapeKit.Vary(Color3.fromRGB(84, 58, 40), 0.06), model)
	end
	local logs: { [BasePart]: Color3 } = {}
	for _, piece in model:GetChildren() do
		if piece:IsA("BasePart") then
			if not others[piece] then
				logs[piece] = piece.Color
			end
			piece.CanQuery = true -- 어디를 눌러도 메뉴가 나오게
		end
	end
	local ember = makePart("Ember", Vector3.new(0.9, 0.5, 0.9), CFrame.new(position + Vector3.new(0, 0.5, 0)), Color3.fromRGB(255, 130, 45), Enum.Material.Neon, model)
	ember.CanCollide = false
	local flame = Instance.new("Fire")
	flame.Size = FLAME_SIZE
	flame.Heat = 7
	flame.Parent = ember
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 160, 80)
	light.Range = Camp.Fire.Radius * 2
	light.Brightness = 2
	light.Parent = ember
	local prompt = Instance.new("ProximityPrompt")
	prompt.Style = Enum.ProximityPromptStyle.Custom -- 안내는 클라이언트의 PromptBar 가 화면 아래에 그림
	prompt.ActionText = "불 다루기" -- 메뉴는 클라이언트의 FireMenu 가 띄움
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = ember
	model.Parent = folder
	local fire: Fire = {
		Position = position,
		EndsAt = 0,
		Left = Camp.Fire.Seconds,
		Coal = 0,
		Logs = logs,
		Model = model,
		Lit = true,
		Risk = 0,
		Ember = ember,
		Prompt = prompt,
		OnBlownOut = onBlownOut,
		OnRelight = onRelight,
	}
	setFireLit(fire, true)
	model:SetAttribute("FireName", "작은 모닥불")
	model:SetAttribute("IgniteBonus", Camp.Fire.Burnt.Bonus)
	CollectionService:AddTag(model, "FireSource")
	table.insert(fires, fire)
	return fire
end

-- 그 자리에 닿는 작은 모닥불의 열기: 닿지 않으면 0, 나무토막이 타면 1, 석탄이 타면 GameConfig.Fuels 의 Heat. 닿는 거리는 남은 시간이 줄수록 좁아짐
function CampBuilder.GetHeat(position: Vector3): number
	local heat = 0
	for _, fire in fires do
		if fire.Lit and (fire.Position - position).Magnitude <= Camp.Fire.Radius * CampBuilder.GetHeatScale(fire.EndsAt - os.clock()) then
			heat = math.max(heat, if fire.Coal > 0 then GameConfig.Fuels.Coal.Heat else 1)
		end
	end
	return heat
end

function CampBuilder.IsNearFire(position: Vector3): boolean
	return CampBuilder.GetHeat(position) > 0
end

-- 가장 가까운 타고 있는 모닥불의 자리. range 안에 없으면 nil
function CampBuilder.FindNearest(position: Vector3, range: number): Vector3?
	local best, bestDistance = nil, range
	for _, fire in fires do
		local distance = (fire.Position - position).Magnitude
		if fire.Lit and distance < bestDistance then
			best, bestDistance = fire.Position, distance
		end
	end
	return best
end

-- 나무토막이 다 탄 불을 끄고, 꺼진 지 오래된 것을 치우고, 바람에 불이 꺼지는지 확인
function CampBuilder.Step(dt: number)
	local now = os.clock()
	for index = #fires, 1, -1 do
		if now >= fires[index].EndsAt then
			if fires[index].Lit then
				setFireLit(fires[index], false) -- 나무토막이 다 탐
			else
				fires[index].Model:Destroy()
				table.remove(fires, index)
			end
		elseif fires[index].Lit then
			local fire = fires[index]
			fire.Coal = math.clamp(fire.Coal - dt, 0, fire.EndsAt - now) -- 석탄부터 탐
			updateFuel(fire) -- 불 메뉴에 나오는 남은 시간
			fire.Risk = WeatherService.UpdateRisk(fire.Risk, fire.Position, { fire.Model }, dt)
			if fire.Risk >= 1 then
				setFireLit(fire, false)
				fire.OnBlownOut()
			end
		end
	end
end

-- 새 판: 모두 치움
function CampBuilder.Clear()
	folder:ClearAllChildren()
	table.clear(fires)
end

return CampBuilder
