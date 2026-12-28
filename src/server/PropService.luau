-- ServerScriptService -> PropService (ModuleScript)
-- 로컬 파일: src/server/PropService.luau
--
-- 부서진 집에서 떼어 옮길 수 있는 것: 창문, 테이블, 의자, 침대, 수납 가구(캐비닛·서랍장·상자)
--   집에 붙어 있는 창문: 망치를 손에 들고 G 를 꾹 누르면 두 번 두드린 뒤 떼어짐 / 가구와 이미 떼어 낸 창문: 망치 없이 G 로 바로 듦
--   떼거나 들면 두 손으로 듦. 드는 동안 플레이어 속성 Carrying = 아이템 Id (아니면 "")
--   G 를 다시 누르거나, 다른 장비를 들거나, 기절하거나, 캐릭터가 사라지면 그 자리 바닥에 내려놓음
--   수납 가구는 안에 든 것까지 함께 옮겨짐. 새 판이 시작되면 모두 원래 자리로 돌아감
--   건물 안의 가구는 새 판마다 무작위: 자리마다 정한 확률(GameConfig.Props.Chance)로 나오고, 수납 가구는 종류도 바뀜

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildCatalog = require(ReplicatedStorage:WaitForChild("BuildCatalog"))
local ContainerBuilder = require(script.Parent:WaitForChild("ContainerBuilder"))
local DryingService = require(script.Parent:WaitForChild("DryingService"))
local StaminaService = require(script.Parent:WaitForChild("StaminaService"))
local GameConfig = require(script.Parent:WaitForChild("GameConfig"))
local LandscapeBuilder = require(script.Parent:WaitForChild("LandscapeBuilder"))
local ShapeKit = require(script.Parent:WaitForChild("ShapeKit"))
local GameEvent = ReplicatedStorage:WaitForChild("GameEvent")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local SwingMotions = require(ReplicatedStorage:WaitForChild("SwingMotions"))

local PropService = {}

local WOOD, PLANKS, GLASS = Enum.Material.Wood, Enum.Material.WoodPlanks, Enum.Material.Glass
local LIGHT_WOOD, DARK_WOOD = Color3.fromRGB(142, 106, 74), Color3.fromRGB(70, 50, 38)
local CARRY_SCALE = { Window = 0.75, Table = 0.65, Chair = 0.85, Bed = 0.5, Cabinet = 0.55, Drawers = 0.65, Chest = 0.7, DryingRack = 0.6 } -- 들었을 때의 크기
local BED_LOOKS = { -- 침대 등급별 담요의 색과 두께, 매트의 색
	{ Blanket = Color3.fromRGB(96, 62, 58), Thick = 0.2, Mattress = Color3.fromRGB(196, 188, 172) },
	{ Blanket = Color3.fromRGB(78, 112, 84), Thick = 0.28, Mattress = Color3.fromRGB(206, 200, 186) },
	{ Blanket = Color3.fromRGB(226, 220, 204), Thick = 0.36, Mattress = Color3.fromRGB(150, 168, 190) },
	{ Blanket = Color3.fromRGB(112, 78, 52), Thick = 0.46, Mattress = Color3.fromRGB(168, 142, 176) },
	{ Blanket = Color3.fromRGB(238, 242, 248), Thick = 0.56, Mattress = Color3.fromRGB(196, 158, 78) },
}
local BED_TOP = 1.7 -- 침대 매트 윗면의 높이
local CHAIR_TOP = 1.8 -- 의자 앉는 판 윗면의 높이
local CARRY_OFFSET = CFrame.new(0, -1, -2.4) * CFrame.Angles(0, math.pi, 0) -- 몸통에서 물건 바닥까지. 앞면이 나를 향함

-- State: 수납 가구의 내용물 (다른 물건은 nil). Dry: 건조대의 칸마다 남은 날 (속성 이름 → 값)
type State = { Slots: { string }, Checked: boolean, InRuin: boolean, Dry: { [string]: any } }
type Carried = { Id: string, Model: Model, State: State?, From: CFrame }

local folder = Instance.new("Folder")
folder.Name = "Props"
folder.Parent = workspace

-- 새 판마다 놓이는 원래 자리
--   Key: 맵 에디터에서 쓰는 번호, Owner: 속한 건물의 Id("H3", "C1") 또는 "Free"(맵 에디터로 따로 놓은 것). 공장이나 등대처럼 옮길 수 없는 시설의 것이면 nil
--   Model: 이번 판에 놓은 모델 (누가 들고 갔으면 props 에 없음)
export type Home = { Key: string, Id: string, Frame: CFrame, Bonus: string?, Owner: string?, Model: Model? }
local homes: { Home } = {}
local homeOf: { [Model]: Home } = {}
local homeCount, currentOwner = 0, nil :: string?
local props: { [Model]: string } = {} -- 놓여 있는 물건 → 아이템 Id
local fixed: { [Model]: boolean } = {} -- 아직 집에 붙어 있어서 망치로 떼야 하는 것
local carried: { [Player]: Carried } = {}
local prying: { [Player]: boolean } = {} -- 망치로 떼고 있는 중

-- MainGameServer 가 시작할 때 넣어 주는 것
--   Containers: 열 수 있는 가구 목록, OnOpen: 가구를 열 때, CanUse: 지금 움직일 수 있는지, EmptyHands: 손에 든 장비 내리기, UseHammer: 망치를 한 번 써서 닳게 함, OnTableGone: 테이블이 있던 자리에서 없어졌을 때
type Handlers = {
	Containers: { [Model]: boolean },
	OnOpen: (Player, Model) -> (),
	CanUse: (Player) -> boolean,
	EmptyHands: (Player) -> (),
	UseHammer: (Player) -> (),
	OnTableGone: (CFrame) -> (),
}
local handlers: Handlers
function PropService.Setup(newHandlers: Handlers)
	handlers = newHandlers
end

local function notify(player: Player, message: string, color: string)
	GameEvent:FireClient(player, "Notify", { Message = message, Color = color })
end

-- 침대는 등급마다 아이템이 다르지만(Bed, Bed2 ~ Bed5) 가구의 종류는 모두 "Bed"
local function getKind(id: string): string
	return if Inventory.Items[id].BedTier then "Bed" else id
end

-- 새 판에 놓을 침대의 등급을 비중(GameConfig.Beds)대로 뽑음
local bedIds: { string } = {} -- 등급 → 아이템 Id
for id, item in Inventory.Items do
	if item.BedTier then
		bedIds[item.BedTier] = id
	end
end
local function pickBed(): string
	local weights = GameConfig.Beds.TierWeights
	local total = 0
	for _, weight in weights do
		total += weight
	end
	local roll = math.random() * total
	for tier, weight in weights do
		roll -= weight
		if roll < 0 then
			return bedIds[tier]
		end
	end
	return bedIds[1]
end

-- 모양 ----------------------------------------------------------------------
-- frame 은 물건 바닥의 가운데, 앞쪽은 -Z
local function solid(size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, model: Model): Part
	local part = ShapeKit.Detail(size, cframe, color, material, model)
	part.Name = "Body"
	part.CanCollide, part.CanQuery, part.CanTouch = true, true, true
	return part
end

local SHAPES: { [string]: (CFrame, Model, string) -> BasePart } = {
	Window = function(frame, model) -- 건축의 창문 구멍과 같은 4 x 4
		local glass = solid(Vector3.new(4, 4, 0.2), frame * CFrame.new(0, 2, 0), Color3.fromRGB(150, 185, 215), GLASS, model)
		glass.Transparency = 0.45
		for _, side in { -1, 1 } do
			ShapeKit.Detail(Vector3.new(0.35, 4, 0.45), frame * CFrame.new(side * 1.83, 2, 0), LIGHT_WOOD, WOOD, model)
			ShapeKit.Detail(Vector3.new(3.4, 0.35, 0.45), frame * CFrame.new(0, 2 + side * 1.83, 0), LIGHT_WOOD, WOOD, model)
		end
		ShapeKit.Detail(Vector3.new(0.18, 3.4, 0.3), frame * CFrame.new(0, 2, 0), LIGHT_WOOD, WOOD, model)
		ShapeKit.Detail(Vector3.new(3.4, 0.18, 0.3), frame * CFrame.new(0, 2, 0), LIGHT_WOOD, WOOD, model)
		return glass
	end,
	Table = function(frame, model)
		local top = solid(Vector3.new(4, 0.4, 4), frame * CFrame.new(0, 2.8, 0), LIGHT_WOOD, PLANKS, model)
		for _, side in { -1, 1 } do
			for _, edge in { -1, 1 } do
				solid(Vector3.new(0.4, 2.6, 0.4), frame * CFrame.new(side * 1.6, 1.3, edge * 1.6), DARK_WOOD, WOOD, model)
			end
			ShapeKit.Detail(Vector3.new(3.2, 0.4, 0.2), frame * CFrame.new(0, 2.4, side * 1.6), DARK_WOOD, WOOD, model)
		end
		return top
	end,
	Chair = function(frame, model)
		local seat = solid(Vector3.new(1.8, 0.3, 1.8), frame * CFrame.new(0, CHAIR_TOP - 0.15, 0), LIGHT_WOOD, WOOD, model)
		for _, side in { -1, 1 } do
			for _, edge in { -1, 1 } do
				ShapeKit.Detail(Vector3.new(0.25, 1.5, 0.25), frame * CFrame.new(side * 0.72, 0.75, edge * 0.72), DARK_WOOD, WOOD, model)
			end
			ShapeKit.Detail(Vector3.new(0.25, 1.9, 0.25), frame * CFrame.new(side * 0.72, 2.7, 0.75), DARK_WOOD, WOOD, model)
		end
		for _, y in { 2.6, 3.3 } do -- 등받이
			ShapeKit.Detail(Vector3.new(1.4, 0.4, 0.15), frame * CFrame.new(0, y, 0.75), LIGHT_WOOD, WOOD, model)
		end
		return seat
	end,
	Bed = function(frame, model, id) -- 베개가 뒤쪽(+Z)
		local look = BED_LOOKS[Inventory.Items[id].BedTier]
		local mattress = solid(Vector3.new(3.3, 0.7, 6.8), frame * CFrame.new(0, BED_TOP - 0.35, 0), look.Mattress, Enum.Material.Fabric, model)
		solid(Vector3.new(3.6, 0.5, 7), frame * CFrame.new(0, BED_TOP - 0.95, 0), LIGHT_WOOD, PLANKS, model)
		ShapeKit.Detail(Vector3.new(3.4, look.Thick, 4.2), frame * CFrame.new(0, BED_TOP - 0.08 + look.Thick / 2, -1.3), look.Blanket, Enum.Material.Fabric, model) -- 담요
		ShapeKit.Detail(Vector3.new(2.4, 0.45, 1.3), frame * CFrame.new(0, BED_TOP + 0.15, 2.5), Color3.fromRGB(222, 218, 206), Enum.Material.Fabric, model)
		for _, side in { -1, 1 } do
			for _, edge in { -1, 1 } do
				ShapeKit.Detail(Vector3.new(0.4, 1.2, 0.4), frame * CFrame.new(side * 1.6, 0.6, edge * 3.3), DARK_WOOD, WOOD, model)
			end
		end
		ShapeKit.Detail(Vector3.new(3.8, 3, 0.3), frame * CFrame.new(0, 1.5, 3.6), DARK_WOOD, PLANKS, model) -- 머리판
		return mattress
	end,
}

-- 돌려주는 값: 모델, 안내(프롬프트)를 붙일 파트
local function build(id: string, frame: CFrame, parent: Instance?): (Model, BasePart)
	if GameConfig.Containers.Kinds[id] then
		local model = ContainerBuilder.Create(id, frame, parent :: any, handlers.OnOpen)
		return model, model:FindFirstChild("PromptPoint") :: BasePart
	end
	local model = Instance.new("Model")
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- 스트리밍: 부품이 따로 나타나지 않고 통째로
	model.Name = id
	local main = SHAPES[getKind(id)](frame, model, id)
	model.WorldPivot = frame
	model.Parent = parent
	return model, main
end

-- 놓기와 치우기 ----------------------------------------------------------------
local take: (Player, Model) -> () -- 아래에서 정의

local function spawnProp(id: string, frame: CFrame, state: State?, isFixed: boolean?): Model
	local model, main = build(id, frame, folder)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Style = Enum.ProximityPromptStyle.Custom -- 안내는 클라이언트의 PromptBar 가 화면 아래에 그림
	prompt.ActionText = if isFixed then "떼기" else "들기"
	if isFixed then
		CollectionService:AddTag(prompt, "PryPrompt") -- 클라이언트의 PryPrompts 가 망치를 들었을 때만 보여 줌
	end
	prompt.ObjectText = Inventory.Items[id].Name
	prompt.KeyboardKeyCode = Enum.KeyCode.G
	prompt.HoldDuration = GameConfig.Props.HoldSeconds
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(function(player)
		take(player, model)
	end)
	props[model] = id
	fixed[model] = isFixed
	if GameConfig.Containers.Kinds[id] then
		if state then
			for slot, value in state.Slots do
				model:SetAttribute("Slot" .. slot, value)
			end
			for name, value in state.Dry do
				model:SetAttribute(name, value)
			end
			model:SetAttribute("InRuin", state.InRuin)
			model:SetAttribute("Checked", state.Checked)
		end
		handlers.Containers[model] = true
		if DryingService.IsRack(model) then
			DryingService.Watch(model)
		end
	end
	prompt.Parent = main
	if getKind(id) == "Bed" then
		StaminaService.AddBed(main, frame * CFrame.new(0, BED_TOP, 0), id)
	elseif id == "Chair" then
		StaminaService.AddChair(main, frame * CFrame.new(0, CHAIR_TOP, 0))
	end
	return model
end

local function readState(model: Model): State?
	if not GameConfig.Containers.Kinds[props[model]] then
		return nil
	end
	local slots, dry = {}, {}
	for name, value in model:GetAttributes() do
		if string.match(name, "^DryLeft%d") or string.match(name, "^Keep%d") then
			dry[name] = value
		end
	end
	for slot = 1, Inventory.GetCapacity(model) do
		slots[slot] = model:GetAttribute("Slot" .. slot) or ""
	end
	return { Slots = slots, Checked = model:GetAttribute("Checked") == true, InRuin = model:GetAttribute("InRuin") == true, Dry = dry }
end

local function removeProp(model: Model)
	local tableFrame = if props[model] == "Table" then model:GetPivot() else nil
	props[model] = nil
	fixed[model] = nil
	homeOf[model] = nil
	handlers.Containers[model] = nil
	model:Destroy()
	if tableFrame then
		handlers.OnTableGone(tableFrame) -- 위에 놓여 있던 물건을 바닥으로 내림
	end
end

local function getParams(ignored: Instance?): RaycastParams
	local list: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	if ignored then
		table.insert(list, ignored)
	end
	local sleds = workspace:FindFirstChild("Sleds") -- 썰매는 움직이므로 그 위에 놓지 않음
	if sleds then
		table.insert(list, sleds)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = list
	return params
end

-- 몸통 from 의 앞 바닥. 앞이 벽으로 막혔으면 옆이나 뒤에 놓음. 물건의 앞면이 from 쪽을 봄
local function findPlace(from: CFrame): CFrame
	local params = getParams()
	local flat = from.LookVector * Vector3.new(1, 0, 1)
	local look = if flat.Magnitude > 0.05 then flat.Unit else Vector3.new(0, 0, -1)
	local spot = from.Position + look * 1.5
	for _, angle in { 0, 90, -90, 180 } do
		local direction = CFrame.Angles(0, math.rad(angle), 0):VectorToWorldSpace(look)
		if not workspace:Raycast(from.Position, direction * 6, params) then
			spot = from.Position + direction * 4
			break
		end
	end
	local hit = workspace:Raycast(spot + Vector3.new(0, 2, 0), Vector3.new(0, -24, 0), params)
	local y = if hit then hit.Position.Y else LandscapeBuilder.GetGround(spot.X, spot.Z)
	return CFrame.lookAt(Vector3.new(spot.X, y, spot.Z), Vector3.new(from.Position.X, y, from.Position.Z))
end
PropService.FindPlace = findPlace

-- 들기와 내려놓기 ----------------------------------------------------------------
function PropService.IsCarrying(player: Player): boolean
	return carried[player] ~= nil
end

-- part 를 target 에 지금 자리 그대로 붙임. 부딪히지도 무게가 나가지도 않음
function PropService.Weld(part: BasePart, target: BasePart)
	part.CanCollide, part.CanQuery, part.CanTouch, part.Massless = false, false, false, true
	local weld = Instance.new("Weld")
	weld.Part0, weld.Part1 = target, part
	weld.C0 = target.CFrame:ToObjectSpace(part.CFrame)
	weld.Parent = part
	part.Anchored = false
end

-- 모양만 있는 물건을 만들어 target 파트에 붙임 (손에 든 것, 썰매에 실린 것)
function PropService.Attach(id: string, target: BasePart, frame: CFrame, scale: number, parent: Instance): Model
	local model = build(id, CFrame.new(), nil)
	model:ScaleTo(scale)
	model:PivotTo(frame)
	for _, item in model:GetDescendants() do
		if item:IsA("ProximityPrompt") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			PropService.Weld(item, target)
		end
	end
	model.Name = "CarriedProp"
	model.Parent = parent
	return model
end

-- 두 손으로 듦. 이미 들고 있거나 캐릭터가 없으면 false
function PropService.Carry(player: Player, id: string, state: State?): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not root then
		return false
	elseif carried[player] then
		notify(player, "🙌 두 손이 차 있어요! 먼저 내려놓으세요. (G 키 또는 장비 칸)", "#FCA5A5")
		return false
	end
	handlers.EmptyHands(player)
	local model = PropService.Attach(id, root, root.CFrame * CARRY_OFFSET, CARRY_SCALE[getKind(id)], character)
	carried[player] = { Id = id, Model = model, State = state, From = root.CFrame }
	player:SetAttribute("Carrying", id)
	return true
end

local function release(player: Player): Carried?
	local carry = carried[player]
	if carry then
		carried[player] = nil
		carry.Model:Destroy()
		player:SetAttribute("Carrying", "")
	end
	return carry
end

-- 들고 있던 것을 앞 바닥에 내려놓음. 들고 있지 않으면 아무 일도 없음
function PropService.Drop(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local carry = release(player)
	if carry then
		spawnProp(carry.Id, findPlace(if root then root.CFrame else carry.From), carry.State) -- 몸통이 이미 없으면 떼어 낸 곳에
	end
end

-- 들고 있던 것을 공용상자나 썰매에 넣음
function PropService.Stash(player: Player, chest: Model)
	local carry = carried[player]
	if not carry then
		return
	end
	local name = Inventory.Items[carry.Id].Name
	if carry.State then
		for _, value in carry.State.Slots do
			if value ~= "" then
				notify(player, string.format("📦 %s 안의 물건을 먼저 비워야 넣을 수 있어요!", name), "#FCA5A5")
				return
			end
		end
	end
	if Inventory.Add(chest, carry.Id, 1) > 0 then
		notify(player, "📦 가득 차서 더 넣을 수 없어요!", "#FCA5A5")
		return
	end
	release(player)
	notify(player, string.format("📦 %s에 넣었어요: %s", chest:GetAttribute("DisplayName"), name), "#86EFAC")
end

-- 망치로 두드려서 떼어 냄. 다 두드릴 때까지 망치를 들고 곁에 있어야 함
local function pry(player: Player, model: Model): boolean
	if not BuildCatalog.IsHoldingTool(player) then
		notify(player, "🔨 망치를 손에 들고 있어야 떼어 낼 수 있어요!", "#FCA5A5")
		return false
	elseif prying[player] then
		return false
	end
	local function canContinue(): boolean
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		return root ~= nil and props[model] ~= nil and handlers.CanUse(player) and BuildCatalog.IsHoldingTool(player)
			and (root.Position - model:GetPivot().Position).Magnitude <= 13
	end
	prying[player] = true
	local position = model:GetPivot().Position + Vector3.new(0, 1.5, 0)
	local strike = SwingMotions[BuildCatalog.Tool].Strike -- 망치가 내려와 맞는 순간
	for _ = 1, GameConfig.Props.Hits do
		if not canContinue() then
			break
		end
		local tool = (player.Character :: Model):FindFirstChildOfClass("Tool")
		if tool then
			GameEvent:FireAllClients("Effect", { Kind = "Swing", Tool = tool })
		end
		task.wait(strike)
		GameEvent:FireAllClients("Effect", { Kind = "Build", Position = position })
		task.wait(math.max(0, GameConfig.Props.HitSeconds - strike))
	end
	prying[player] = nil
	return canContinue()
end

-- 놓인 물건을 듦. 집에 붙어 있으면 먼저 망치로 떼어 냄
function take(player: Player, model: Model)
	if not props[model] or not handlers.CanUse(player) then
		return -- 동료가 먼저 가져갔을 수도 있음
	end
	if fixed[model] then
		if carried[player] == nil and not pry(player, model) then
			return
		elseif carried[player] == nil then
			handlers.UseHammer(player)
		end
	end
	if PropService.Carry(player, props[model], readState(model)) then
		removeProp(model)
	end
end

-- 아침마다: 놓여 있는 건조대에 걸린 것을 말림 (들고 다니는 동안에는 마르지 않음). 돌려주는 값: 새로 다 마른 개수
function PropService.NewDay(): number
	local done = 0
	for model, id in props do
		if id == DryingService.Kind then
			done += DryingService.Age(model)
		end
	end
	return done
end

-- 플레이어 앞 바닥에 새로 놓음 (창문 달린 벽을 철거했을 때, 건조대를 만들었을 때)
function PropService.Place(id: string, from: CFrame)
	spawnProp(id, findPlace(from))
end

-- 가운데가 center 이고 너비가 width 인 칸의 바닥이 생기거나 없어졌을 때, 그 위의 물건 높이를 맞춤
-- top: 새로 생긴 바닥의 높이. 이보다 조금 낮은 물건은 바닥 위로 올림
function PropService.Settle(center: Vector3, width: number, top: number?)
	local moved: { [Model]: CFrame } = {}
	for model in props do
		local frame = model:GetPivot()
		local position = frame.Position
		if math.abs(position.X - center.X) <= width / 2 and math.abs(position.Z - center.Z) <= width / 2 then
			local from = if top and position.Y < top and position.Y > top - 12 then top else position.Y
			local hit = workspace:Raycast(Vector3.new(position.X, from + 0.5, position.Z), Vector3.new(0, -40, 0), getParams(model))
			if hit and math.abs(hit.Position.Y - position.Y) > 0.1 then
				moved[model] = frame + Vector3.new(0, hit.Position.Y - position.Y, 0)
			end
		end
	end
	for model, frame in moved do -- 문이 여닫히는 자리도 바뀌므로 새로 만듦
		local id, state, isFixed, home = props[model], readState(model), fixed[model], homeOf[model]
		removeProp(model)
		local new = spawnProp(id, frame, state, isFixed)
		if home then
			home.Model, homeOf[new] = new, home
		end
	end
end

-- 원래 자리 ----------------------------------------------------------------
-- bonus: 이 보관함에 꼭 더 들어가는 아이템 Id (속성 Bonus 로 적어 두면 MainGameServer 가 채움)
function PropService.AddHome(id: string, frame: CFrame, bonus: string?): Home
	homeCount += 1
	local home: Home = { Key = "P" .. homeCount, Id = id, Frame = frame, Bonus = bonus, Owner = currentOwner }
	table.insert(homes, home)
	return home
end

-- action 을 하는 동안 더한 자리는 모두 owner 의 것이 됨
function PropService.WithOwner(owner: string, action: () -> ())
	currentOwner = owner
	action()
	currentOwner = nil
end

-- 원래 자리에 놓음. id 를 생략하면 자리에 적힌 가구를 놓고, 침대는 등급을 새로 뽑음
local function placeHome(home: Home, state: State?, isFixed: boolean?, id: string?)
	local model = spawnProp(id or (if home.Id == "Bed" then pickBed() else home.Id), home.Frame, state or { Slots = {}, Checked = false, InRuin = true, Dry = {} }, isFixed)
	model:SetAttribute("Bonus", home.Bonus)
	home.Model, homeOf[model] = model, home
end

-- 맵 에디터: 자리 목록, 자리 옮기기(안에 든 것은 그대로), 자리 없애기
function PropService.GetHomes(): { Home }
	return homes
end

function PropService.MoveHome(home: Home, frame: CFrame)
	home.Frame = frame
	local model, state, isFixed = home.Model, nil, home.Id == "Window"
	local id: string? = nil -- 이미 놓인 침대는 등급을 그대로 둠
	if model and props[model] then
		state, isFixed, id = readState(model), fixed[model], props[model]
		removeProp(model)
	end
	placeHome(home, state, isFixed, id)
end

function PropService.RemoveHome(home: Home)
	local index = table.find(homes, home)
	if index then
		table.remove(homes, index)
	end
	if home.Model and props[home.Model] then
		removeProp(home.Model)
	end
end

-- 이 건물의 저장된 가구 자리는 불러오지 않음 (처음부터 딸린 가구를 씀). LoadSaved 보다 먼저 부를 것
local skipped: { [string]: boolean } = {}
function PropService.SkipSaved(owner: string)
	skipped[owner] = true
end

-- 맵 에디터로 저장한 가구 자리를 불러옴
function PropService.LoadSaved(saved: { any }?)
	for _, prop in saved or {} do
		if skipped[prop[6]] then
			continue
		end
		local home = PropService.AddHome(prop[1], CFrame.new(prop[2], prop[3], prop[4]) * CFrame.Angles(0, math.rad(prop[5]), 0), if prop[7] ~= "" then prop[7] else nil)
		home.Owner = prop[6]
	end
end

-- 저장된 맵을 불러올 때: 건물에 처음부터 딸린 가구 자리를 비움 (창문은 벽에 맞춰져 있으므로 남김)
function PropService.ClearFurniture(owner: string)
	for index = #homes, 1, -1 do
		if homes[index].Owner == owner and homes[index].Id ~= "Window" then
			table.remove(homes, index)
		end
	end
end

-- 이번 판에 이 자리에 놓을 가구를 무작위로 고름. 나오지 않으면 nil
local function pickFurniture(home: Home): string?
	if home.Id == "Window" or home.Owner == "Free" or home.Bonus then
		return home.Id
	end
	local config = GameConfig.Props
	if math.random() >= (config.Chance[home.Id] or 1) then
		return nil
	end
	return if table.find(config.Swap, home.Id) then config.Swap[math.random(#config.Swap)] else home.Id
end

-- 새 판: 들고 있거나 옮긴 것을 모두 치우고 원래 자리에 새로 놓음 (내용물은 MainGameServer 가 채움)
function PropService.Reset()
	for player in table.clone(carried) do
		release(player)
	end
	for model in table.clone(props) do
		removeProp(model)
	end
	for _, home in homes do
		home.Model = nil
		local id = pickFurniture(home)
		if id then
			placeHome(home, nil, id == "Window", if id == "Bed" then nil else id) -- 창문만 망치로 떼어야 함. 가구는 바로 들 수 있음
		end
	end
end

-- 리스폰하거나 나갈 때는 있던 자리에 내려놓음
local function watch(player: Player)
	player.CharacterRemoving:Connect(function()
		PropService.Drop(player)
	end)
end
Players.PlayerAdded:Connect(watch)
for _, player in Players:GetPlayers() do
	watch(player)
end
Players.PlayerRemoving:Connect(PropService.Drop)

return PropService
