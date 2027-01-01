-- StarterPlayer -> StarterPlayerScripts -> ButtonLock (ModuleScript)
-- 로컬 파일: src/client/ButtonLock.luau
--
-- 임무(튜토리얼) 중에는 지금 단계에 필요한 버튼만 누를 수 있게 하고, 나머지는 흐리게 잠금
--   필요한 버튼은 따로 적지 않고 TutorialSteps 의 그 단계 Guide 가 가리키는 이름(GuideTarget)을 그대로 씀
--   가방은 먹고 치료해야 하므로 항상 열림. 다쳤을 때는 붕대와 부목을 만들 수 있게 제작도 열림
--   가방의 아이템도 그 단계의 Guide 가 "Bag:이름" 으로 가리키는 것과 단계의 Items 에 적은 것만 누를 수 있음. 입은 장비는 모두 잠금
--   제작 창의 "만들기"도 그 단계의 Guide 가 "Recipe:이름" 으로 가리키는 것만 누를 수 있음. 다쳤는데 치료할 것이 없으면 붕대와 부목은 풀림
--   살아남는 데 필요한 것은 풀림: 다쳤을 때의 치료 아이템, 배고플 때의 음식, HP 가 적을 때의 구급상자, 기력이 적을 때의 피로회복제. 가방이 가득 차면 버릴 수 있게 모두 풀림
--   잠기는 것은 창을 여는 버튼(키 포함)과 스킬 창의 탭뿐. 닫기와 Y 키의 불 피우기, 방장의 멤버 관리는 잠그지 않음

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuideTarget = require(script.Parent:WaitForChild("GuideTarget"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local TutorialSteps = require(ReplicatedStorage:WaitForChild("TutorialSteps"))

local player = Players.LocalPlayer
local ButtonLock = {}

-- name: GuideTarget 의 이름표 (OpenEquip, OpenCraft, OpenSkills, OpenBuild, OpenMarket, "Tab:Craft" ...)
function ButtonLock.IsLocked(name: string): boolean
	local info = TutorialSteps[player:GetAttribute("TutorialMission") or 0]
	if not info then
		return false -- 임무 중이 아님
	end
	if (name == "OpenCraft" or name == "Tab:Craft") and (player:GetAttribute("Bleeding") or player:GetAttribute("Fracture")) and player:GetAttribute("TutorialMission") > 1 then
		return false
	end
	local step = info.Steps[player:GetAttribute("TutorialStep") or 1]
	for _, entry in if step then step.Guide else {} do
		if entry.Target == name then
			return false
		end
	end
	return true
end

local function getStep(): any
	local info = TutorialSteps[player:GetAttribute("TutorialMission") or 0]
	return info and info.Steps[player:GetAttribute("TutorialStep") or 1]
end

-- 지금 이 아이템으로 낫거나 배를 채워야 하는지
local LOW_HP, LOW_STAMINA = 50, 50
local function isNeeded(item: any): boolean
	if item.Cures == "Infection" then
		return (player:GetAttribute("InfectedUntil") or 0) > 0 or player:GetAttribute("SevereWound") == true
	elseif item.Cures then
		return player:GetAttribute(item.Cures) == true or (item.Cures == "Parasite" and (player:GetAttribute("FoodPoisonUntil") or 0) > 0)
	elseif item.Vitamin and not item.Hunger then
		return player:GetAttribute("Scurvy") == true or player:GetAttribute("ScurvyRisk") == true
	elseif item.Heal then
		return (player:GetAttribute("HP") or 100) <= LOW_HP
	elseif item.Energy then
		return (player:GetAttribute("Stamina") or 100) <= LOW_STAMINA
	end
	return item.Hunger ~= nil and player:GetAttribute("Starving") == true
end

-- 가방의 아이템을 누를 수 없는지
function ButtonLock.IsItemLocked(id: string): boolean
	local step, item = getStep(), Inventory.Items[id]
	if not step or not item or isNeeded(item) then
		return false
	end
	local name = GuideTarget.GetItemName(id)
	if step.Items and table.find(step.Items, name) then
		return false
	end
	for _, entry in step.Guide do
		if entry.Target == "Bag:" .. name then
			return false
		end
	end
	for slot = 1, Inventory.GetCapacity(player) do
		if Inventory.Read(player, slot) == "" then
			return true
		end
	end
	return false -- 빈칸이 없음
end

-- 제작·재봉·요리의 "만들기"와 수선을 누를 수 없는지 (id: 제작법 Id. 수선은 "Repair")
function ButtonLock.IsRecipeLocked(id: string): boolean
	local step = getStep()
	if not step then
		return false
	elseif (id == "Bandage" and player:GetAttribute("Bleeding")) or (id == "Splint" and player:GetAttribute("Fracture")) then
		return Inventory.Count(player, id) > 0 -- 이미 있으면 더 만들지 않음
	end
	for _, entry in step.Guide do
		if entry.Target == "Recipe:" .. id then
			for _, fact in entry.Without or {} do
				if (player:GetAttribute("TutorialFact_" .. fact) or 0) > 0 then
					return true -- 이번 임무에서 이미 만듦
				end
			end
			return false
		end
	end
	return true
end

-- 아래쪽 장비 칸을 누를 수 없는지. 손에 들 장비가 정해진 단계에서 다른 장비만 잠금 (숫자 키는 위험할 때를 위해 항상 됨)
function ButtonLock.IsGearLocked(id: string): boolean
	local step = getStep()
	if not step or id == "" then
		return false
	end
	local kind, hasGear = Inventory.GetKind(id), false
	if step.Items and table.find(step.Items, kind) then
		return false
	end
	for _, entry in step.Guide do
		if entry.Target == "Gear:" .. kind then
			return false
		end
		hasGear = hasGear or (entry.Target ~= nil and string.match(entry.Target, "^Gear:") ~= nil)
	end
	return hasGear
end

-- 칸을 어둡게 덮는 가림막. 잠겼을 때만 보이게 하고, 누르는 것은 칸이 직접 막음 (마우스를 올리면 정보는 계속 나옴)
function ButtonLock.AddCover(button: GuiObject, radius: number): Frame
	local cover = Instance.new("Frame")
	cover.Name = "LockCover"
	cover.Size = UDim2.fromScale(1, 1)
	cover.BackgroundColor3 = Color3.fromRGB(10, 14, 22)
	cover.BackgroundTransparency = 0.35
	cover.ZIndex = 5
	cover.Visible = false
	cover.Parent = button
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = cover
	return cover
end

-- 이 속성이 바뀌면 잠긴 것이 달라질 수 있음
local RELATED = { "TutorialMission", "TutorialStep", "Bleeding", "Fracture", "Parasite", "FoodPoisonUntil", "InfectedUntil", "SevereWound", "Starving", "Scurvy", "ScurvyRisk" }
function ButtonLock.OnChange(run: () -> ())
	for _, attribute in RELATED do
		player:GetAttributeChangedSignal(attribute):Connect(run)
	end
	for attribute, limit in { HP = LOW_HP, Stamina = LOW_STAMINA } do -- 자주 바뀌므로 기준을 넘나들 때만
		local wasLow = false
		player:GetAttributeChangedSignal(attribute):Connect(function()
			local isLow = (player:GetAttribute(attribute) or 100) <= limit
			if isLow ~= wasLow then
				wasLow = isLow
				run()
			end
		end)
	end
end

-- 잠기면 흐려지고 눌리지 않는 버튼으로 만듦
function ButtonLock.Add(button: TextButton, name: string)
	local text, back = button.TextTransparency, button.BackgroundTransparency
	local labels: { TextLabel } = {} -- 그림과 이름이 따로 있는 버튼 (MenuButtons)
	for _, child in button:GetChildren() do
		if child:IsA("TextLabel") then
			table.insert(labels, child)
		end
	end
	local function refresh()
		local isLocked = ButtonLock.IsLocked(name)
		button.Interactable = not isLocked
		button.TextTransparency = if isLocked then 0.65 else text
		for _, label in labels do
			label.TextTransparency = if isLocked then 0.65 else 0
		end
		button.BackgroundTransparency = if isLocked then math.max(back, 0.7) else back
	end
	ButtonLock.OnChange(refresh)
	refresh()
end

return ButtonLock
