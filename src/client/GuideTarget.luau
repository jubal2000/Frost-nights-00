-- StarterPlayer -> StarterPlayerScripts -> GuideTarget (ModuleScript)
-- 로컬 파일: src/client/GuideTarget.luau
--
-- 임무의 버튼 안내(TutorialUI)가 가리킬 버튼의 이름표. 각 화면이 버튼을 만들 때 Set 으로 이름을 붙이고, TutorialUI 가 Find 로 찾음
--   이름: OpenBag, CloseBag, OpenCraft, OpenSkills, OpenBuild, "Bag:아이템", "Menu:요청:아이템", "TakeAll:상자", "Tab:탭", "Recipe:제작법",
--         OpenEquip, CloseEquip, EquipTotals(능력치 합계), "EquipSlot:장착 칸",
--         "Throw"(터치로 돌을 겨눌 때의 던지기), "Skill:스킬", "Fire:일"(불 메뉴의 줄), "Prompt:Fire"(타고 있는 불의 "불 다루기" 안내), "Prompt:BurntFire"(꺼진 모닥불의 안내), "Prompt:아이템"(바닥의 아이템 줍기 안내), "Gear:장비"(손에 들지 않은 것), "Build:부품", "Selected:부품"(고른 부품)
--   어떤 단계에서 무엇을 가리킬지는 ReplicatedStorage 의 TutorialSteps 의 Guide

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))

local GuideTarget = {}

local names: { [GuiObject]: string } = {}
local watched: { [GuiObject]: boolean } = {} -- 없어지면 이름표도 지우도록 지켜보는 버튼

-- name 이 nil 이면 가리킬 수 없는 버튼이 됨 (누를 수 없거나 이미 고른 것)
function GuideTarget.Set(button: GuiObject, name: string?)
	names[button] = name :: any
	if name and not watched[button] then
		watched[button] = true
		button.Destroying:Once(function()
			names[button], watched[button] = nil, nil
		end)
	end
end

-- 아이템의 이름표: 장비는 종류(등급 상관없음), 옷은 입는 칸, 나머지는 Id
function GuideTarget.GetItemName(id: string): string
	local item = Inventory.Items[id]
	if item and item.Slots and not item.IsGear then
		return item.Slots[1]
	end
	return Inventory.GetKind(id)
end

local function isShown(button: GuiObject): boolean
	local current: Instance? = button
	while current and not current:IsA("LayerCollector") do
		if current:IsA("GuiObject") and not current.Visible then
			return false
		end
		current = current.Parent
	end
	return current ~= nil and (current :: LayerCollector).Enabled and current.Parent ~= nil and button.AbsoluteSize.X > 0
end

-- 지금 화면에 보이는 버튼. 스크롤해야 보이는 자리에 있으면 그 목록과 true 를 돌려줌
function GuideTarget.Find(name: string): (GuiObject?, boolean)
	for button, buttonName in names do
		if buttonName == name and isShown(button) then
			local list = button:FindFirstAncestorOfClass("ScrollingFrame")
			if list then
				local middle = button.AbsolutePosition.Y + button.AbsoluteSize.Y / 2
				if middle < list.AbsolutePosition.Y or middle > list.AbsolutePosition.Y + list.AbsoluteSize.Y then
					return list, true
				end
			end
			return button, false
		end
	end
	return nil, false
end

return GuideTarget
