-- ServerScriptService -> CampBuilder (ModuleScript)
-- 로컬 파일: src/server/CampBuilder.luau
--
-- 스킬로 만드는 임시 시설: 작은 모닥불(불피우기). 시간이 지나면 사라짐
-- 작은 모닥불도 가려지지 않은 센 바람에 꺼짐. 꺼진 불은 타는 시간이 남아 있으면 다시 붙일 수 있음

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

-- Risk: 바람에 약해진 정도 (1이면 꺼짐)
type Fire = { Position: Vector3, EndsAt: number, Model: Model, Lit: boolean, Risk: number, Ember: Part, Prompt: ProximityPrompt, OnBlownOut: () -> (), OnRelight: (Player) -> boolean }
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

local function setFireLit(fire: Fire, isLit: boolean)
	fire.Lit = isLit
	fire.Risk = 0
	fire.Ember.Material = if isLit then Enum.Material.Neon else Enum.Material.Slate
	fire.Ember.Color = if isLit then Color3.fromRGB(255, 130, 45) else Color3.fromRGB(52, 48, 46)
	for _, effect in fire.Ember:GetChildren() do
		if effect:IsA("Fire") or effect:IsA("PointLight") then
			effect.Enabled = isLit
		end
	end
	fire.Prompt.ObjectText = if isLit then "작은 모닥불" else "꺼진 불"
	fire.Model:SetAttribute("Lit", isLit)
end

function CampBuilder.Relight(fire: Fire, player: Player)
	if not fire.Lit and fire.OnRelight(player) then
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

-- 타는 시간을 늘리거나 줄임
function CampBuilder.AddSeconds(fire: Fire, seconds: number)
	fire.EndsAt += seconds
end

-- 가까이에 꺼진 작은 모닥불이 있으면 불을 붙이려 함. 꺼진 불이 없으면 false
function CampBuilder.RelightNear(player: Player, position: Vector3, range: number): boolean
	for _, fire in fires do
		if not fire.Lit and (fire.Position - position).Magnitude <= range then
			CampBuilder.Relight(fire, player)
			return true
		end
	end
	return false
end

-- onBlownOut(): 바람에 꺼졌을 때, onRelight(player): 꺼진 불에 불을 붙이려 할 때 (true 면 붙음)
function CampBuilder.PlaceFire(position: Vector3, onBlownOut: () -> (), onRelight: (Player) -> boolean)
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
	for i = 1, 4 do -- 가운데로 기대어 세운 나뭇가지
		local lean = CFrame.new(position + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, i / 4 * math.pi * 2, 0) * CFrame.new(0.6, 0.4, 0) * CFrame.Angles(0, 0, math.rad(46))
		ShapeKit.Log(0.34, 1.8, lean, ShapeKit.Vary(Color3.fromRGB(84, 58, 40), 0.06), model)
	end
	for _, piece in model:GetChildren() do
		if piece:IsA("BasePart") then
			piece.CanQuery = true -- 어디를 눌러도 메뉴가 나오게
		end
	end
	local ember = makePart("Ember", Vector3.new(0.9, 0.5, 0.9), CFrame.new(position + Vector3.new(0, 0.5, 0)), Color3.fromRGB(255, 130, 45), Enum.Material.Neon, model)
	ember.CanCollide = false
	local flame = Instance.new("Fire")
	flame.Size = 4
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
		EndsAt = os.clock() + Camp.Fire.Seconds,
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
	model:SetAttribute("NeedsMatch", true)
	CollectionService:AddTag(model, "FireSource")
	table.insert(fires, fire)
end

-- 작은 모닥불의 열기 안인지
function CampBuilder.IsNearFire(position: Vector3): boolean
	for _, fire in fires do
		if fire.Lit and (fire.Position - position).Magnitude <= Camp.Fire.Radius then
			return true
		end
	end
	return false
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

-- 시간이 다 된 것을 치우고, 바람에 불이 꺼지는지 확인
function CampBuilder.Step(dt: number)
	local now = os.clock()
	for index = #fires, 1, -1 do
		if now >= fires[index].EndsAt then
			fires[index].Model:Destroy()
			table.remove(fires, index)
		elseif fires[index].Lit then
			local fire = fires[index]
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
