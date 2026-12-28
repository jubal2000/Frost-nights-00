-- StarterPlayer -> StarterPlayerScripts -> ThrowAim (LocalScript)
-- 로컬 파일: src/client/ThrowAim.client.luau
--
-- 돌 던지기 겨누기: 겨누는 동안 표시가 마우스를 따라가고, 동물(늑대와 곰도) 위에 올리면 이름과 명중률이 나옴. 맞았는지는 서버(throwStone)가 판단
--   H 키: 누르고 있는 동안 마우스로 겨누고, 오른쪽 클릭하면 던짐. 떼면 취소
--   가방 메뉴의 던지기 (내 화면의 속성 ThrowAim): 마우스로 겨누고 오른쪽 클릭하면 던짐. 왼쪽 클릭은 취소
--   터치: 가방 메뉴로 시작해서 화면 가운데로 겨누고, "던지기"나 "취소" 버튼을 누름
-- 표시는 AimMarker 가 그림

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local PlayerAction = ReplicatedStorage:WaitForChild("PlayerAction")
local FoodEffects = require(ReplicatedStorage:WaitForChild("FoodEffects"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local SkillCatalog = require(ReplicatedStorage:WaitForChild("SkillCatalog"))
local AimMarker = require(script.Parent:WaitForChild("AimMarker"))
local GuideTarget = require(script.Parent:WaitForChild("GuideTarget"))

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local SURE_MISSION = 7 -- 반드시 맞는 임무 (TutorialService 의 IsSure 와 같게)

local throw: () -> ()
local marker = AimMarker.new("ThrowAim", "🪨 던지기", function()
	throw()
end)
local gui = marker.Gui

-- 가방 메뉴로 시작했을 때 화면을 덮는 버튼: 손에 든 도구가 함께 휘둘러지지 않게 클릭을 받음
local cover = Instance.new("TextButton")
cover.Size = UDim2.fromScale(1, 1)
cover.BackgroundTransparency = 1
cover.Text = ""
cover.Visible = false
cover.ZIndex = 0
cover.Parent = gui

GuideTarget.Set(marker.FireButton, "Throw")

local mode: string? = nil -- "Key"(H 를 누르는 중), "Menu"(가방 메뉴로 시작)
local target: BasePart? = nil -- 표시로 겨눈 동물의 몸통

local function getEye(): Vector3? -- 서버가 돌이 나가는 곳으로 보는 자리
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return if root then root.Position + Vector3.new(0, 1.5, 0) else nil
end

local function getRange(): number
	return workspace:GetAttribute("ThrowRange") or 60
end

local function canAim(): boolean
	return getEye() ~= nil and not player:GetAttribute("BuildMode") and not player:GetAttribute("ModalOpen") and not player:GetAttribute("Downed") and not player:GetAttribute("Editing")
		and (player:GetAttribute("Carrying") or "") == "" and workspace:GetAttribute("Phase") ~= "Over"
		and workspace.CurrentCamera.CameraType ~= Enum.CameraType.Scriptable -- 조준경(Hunting)을 보는 중이 아닐 때
		and not player:GetAttribute("Shooting") -- 권총이나 활을 겨누는 중이 아닐 때
end

local function stop()
	mode, target = nil, nil
	player:SetAttribute("Throwing", nil)
	gui.Enabled = false
end

local function start(newMode: string)
	if not canAim() then
		return
	elseif Inventory.Count(player, "Stone") <= 0 then
		PlayerAction:FireServer("Throw") -- 돌이 없다는 알림은 서버가 보냄
		return
	end
	mode = newMode
	player:SetAttribute("Throwing", newMode) -- 임무의 버튼 안내(TutorialUI)가 봄
	cover.Visible = newMode == "Menu" and not isTouch
	marker.SetHint(if newMode == "Key" then '🖱️ <font color="#FDE047">오른쪽 클릭: 던지기</font>   ·   H 키 놓기: 취소' else '🖱️ <font color="#FDE047">오른쪽 클릭: 던지기</font>   ·   왼쪽 클릭: 취소')
	gui.Enabled = true
end

function throw()
	local eye = getEye()
	if not mode or not eye then
		return
	end
	local aim
	if target and target.Parent then
		aim = target.Position
	elseif isTouch then
		local camera = workspace.CurrentCamera
		aim = eye + camera.CFrame.LookVector * getRange()
	else
		aim = mouse.Hit.Position
	end
	if mode == "Menu" then
		stop()
	end -- H 키를 누르고 있는 동안에는 계속 겨눔
	PlayerAction:FireServer("Throw", aim)
end

RunService:BindToRenderStep("ThrowAim", Enum.RenderPriority.Camera.Value + 2, function()
	if not mode then
		return
	end
	local eye = getEye()
	if not eye or not canAim() or Inventory.Count(player, "Stone") <= 0 then
		stop()
		return
	end
	target = marker.Update(eye, getRange(), function(reach)
		return if player:GetAttribute("TutorialMission") == SURE_MISSION then 1 else FoodEffects.Boost(player, "Aim", SkillCatalog.GetThrowChance(SkillCatalog.GetLevel(player, "Throw"), reach))
	end)
end)

UserInputService.InputBegan:Connect(function(input, typing)
	if not typing and input.KeyCode == Enum.KeyCode.H then
		start("Key")
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.H and mode == "Key" then
		stop()
	end
end)
UserInputService.WindowFocusReleased:Connect(stop) -- 다른 창으로 넘어가면 키를 뗀 것을 알 수 없음

cover.Activated:Connect(stop)
marker.CancelButton.Activated:Connect(stop)

-- 가방 메뉴(InventoryUI)의 던지기
player:GetAttributeChangedSignal("ThrowAim"):Connect(function()
	if player:GetAttribute("ThrowAim") then
		player:SetAttribute("ThrowAim", nil)
		start("Menu")
	end
end)
