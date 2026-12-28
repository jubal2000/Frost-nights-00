-- ReplicatedFirst -> BootCover (LocalScript)
-- 로컬 파일: src/first/BootCover.client.luau
--
-- 게임에서 가장 먼저 실행되어 화면을 검게 덮음. 섬이나 덜 그려진 화면이 잠깐 비치며 깜빡이지 않게
-- 그 뒤에 눈보라색으로 바꾸고 걷는 것은 OpeningUI (이름 "OpeningCover" 로 찾음)

local Players = game:GetService("Players")

local gui = Instance.new("ScreenGui")
gui.Name = "OpeningCover"
gui.ResetOnSpawn = false
gui.ScreenInsets = Enum.ScreenInsets.None -- 위쪽 막대와 휴대폰의 가장자리까지
gui.ClipToDeviceSafeArea = false
gui.DisplayOrder = 151 -- 추락 안내(150)보다 앞, 로비(200)보다 뒤

local cover = Instance.new("TextButton") -- 버튼이라서 뒤의 화면이 눌리지 않음
cover.Name = "Cover"
cover.AnchorPoint = Vector2.new(0.5, 0.5)
cover.Position = UDim2.fromScale(0.5, 0.5)
cover.Size = UDim2.new(1, 8000, 1, 8000) -- 화면 크기가 정해지기 전에도 가장자리가 보이지 않게 훨씬 크게
cover.BackgroundColor3 = Color3.new(0, 0, 0)
cover.BorderSizePixel = 0
cover.AutoButtonColor = false
cover.Text = ""
cover.Parent = gui

gui.Parent = (Players.LocalPlayer :: Player):WaitForChild("PlayerGui")
