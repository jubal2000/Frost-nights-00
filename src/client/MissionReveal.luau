-- MissionReveal (ModuleScript)
-- 로컬 파일: src/client/MissionReveal.luau
--
-- 임무(튜토리얼) 중에는 아직 배우지 않은 게이지와 버튼을 감춤
--   무엇이 언제 나오는지는 TutorialSteps 의 임무마다 Shows 에 적은 이름: 그 임무를 마치면 나타남. 어디에도 없는 이름은 항상 보임
--   임무를 하는 데 눌러야 하는 버튼은 마치기 전이라도 그 단계에서 보임 (ButtonLock 에서 풀렸을 때)
--   임무를 하지 않거나 모두 마치거나 건너뛰면 모두 보임

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ButtonLock = require(script.Parent:WaitForChild("ButtonLock"))
local TutorialSteps = require(ReplicatedStorage:WaitForChild("TutorialSteps"))

local player = Players.LocalPlayer
local MissionReveal = {}

local shownAfter: { [string]: number } = {} -- 이름 = 마쳐야 하는 임무의 번호
for number, info in TutorialSteps do
	for _, id in info.Shows or {} do
		shownAfter[id] = number
	end
end

-- buttonName: 버튼이면 ButtonLock 의 이름
function MissionReveal.IsShown(id: string, buttonName: string?): boolean
	local mission = player:GetAttribute("TutorialMission") or 0
	return mission == 0 or mission > (shownAfter[id] or 0) or (buttonName ~= nil and not ButtonLock.IsLocked(buttonName))
end

-- 버튼이나 게이지가 알아서 나타나게 함. Visible 을 직접 바꾸는 것은 IsShown 을 함께 확인할 것
function MissionReveal.Add(object: GuiObject, id: string, buttonName: string?)
	local function refresh()
		object.Visible = MissionReveal.IsShown(id, buttonName)
	end
	ButtonLock.OnChange(refresh)
	refresh()
end

return MissionReveal
