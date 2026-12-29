-- StarterPlayer -> StarterPlayerScripts -> RankBoard (ModuleScript)
-- 로컬 파일: src/client/RankBoard.luau
--
-- 인원별(4·3·2·1인) 버틴 밤의 랭킹 보드. 위에는 인원 탭, 가운데에는 순위, 아래에는 내 최고 기록
--   로비(LobbyUI)와 게임 중의 랭킹 창(RankingUI)이 함께 씀. 순위는 서버의 RecordService 가 보냄
--   사용법: local board = RankBoard.new(놓을 곳) → board.SetRanking(서버가 보낸 랭킹), board.Refresh()

local Players = game:GetService("Players")

local player = Players.LocalPlayer

local ROW_COLOR = Color3.fromRGB(38, 48, 64)
local BLUE = Color3.fromRGB(45, 95, 155)
local GOLD = Color3.fromRGB(253, 224, 71)
local GRAY = Color3.fromRGB(165, 180, 200)
local WHITE = Color3.new(1, 1, 1)
local LEFT, CENTER = Enum.TextXAlignment.Left, Enum.TextXAlignment.Center
local MEDALS = { "🥇", "🥈", "🥉" }

local RankBoard = {}

local function make(className: string, parent: Instance, properties: { [string]: any }): any
	local instance = Instance.new(className) :: any
	for name, value in properties do
		instance[name] = value
	end
	instance.Parent = parent
	return instance
end

-- isName: 플레이어의 이름. 번역표의 낱말과 같아도 번역하지 않음
local function addText(parent: Instance, position: UDim2, size: UDim2, textSize: number, text: string, color: Color3, align: Enum.TextXAlignment, isName: boolean?): TextLabel
	return make("TextLabel", parent, {
		Position = position, Size = size, BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = textSize,
		TextColor3 = color, TextXAlignment = align, TextTruncate = Enum.TextTruncate.AtEnd, AutoLocalize = not isName, Text = text,
	})
end

function RankBoard.new(parent: Instance)
	local board = {}
	local shownSize = 4 -- 보고 있는 인원
	local ranking: any = nil -- 서버가 보낸 인원별 랭킹. 아직 안 왔으면 nil

	local tabs: { [number]: TextButton } = {}
	for index, size in { 4, 3, 2, 1 } do
		local tab = make("TextButton", parent, {
			Position = UDim2.fromOffset((index - 1) * 104, 0), Size = UDim2.fromOffset(96, 40), BackgroundColor3 = ROW_COLOR, BorderSizePixel = 0,
			Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = WHITE, Text = size .. "인",
		})
		make("UICorner", tab, { CornerRadius = UDim.new(0, 10) })
		tab.Activated:Connect(function()
			shownSize = size
			board.Refresh()
		end)
		tabs[size] = tab
	end
	local list = make("ScrollingFrame", parent, {
		Position = UDim2.fromOffset(0, 54), Size = UDim2.new(1, 0, 1, -100), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6,
		ScrollingDirection = Enum.ScrollingDirection.Y, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
	})
	make("UIListLayout", list, { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder })
	local emptyText = addText(parent, UDim2.fromScale(0, 0.45), UDim2.new(1, 0, 0, 40), 17, "", GRAY, CENTER)
	local myBestText = addText(parent, UDim2.new(0, 0, 1, -34), UDim2.new(1, 0, 0, 34), 17, "", GOLD, CENTER)

	function board.Refresh()
		for size, tab in tabs do
			tab.BackgroundColor3 = if size == shownSize then BLUE else ROW_COLOR
		end
		local best = player:GetAttribute("Best_" .. shownSize)
		myBestText.Text = if best then string.format("내 %d인 최고 기록: %d밤", shownSize, best) else "아직 내 기록이 없어요"
		for _, child in list:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		local rows = if ranking then ranking[tostring(shownSize)] else nil
		emptyText.Visible = not rows or #rows == 0
		emptyText.Text = if not ranking then "랭킹을 불러오는 중이에요..."
			elseif not rows then "랭킹을 불러오지 못했어요. 잠시 뒤 다시 보여 줄게요."
			else "아직 기록이 없어요. 첫 번째로 이름을 올려 보세요!"
		local place, lastNights = 0, nil
		for index, team in rows or {} do
			if team.Nights ~= lastNights then -- 버틴 밤이 같으면 같은 등수
				place, lastNights = index, team.Nights
			end
			local isMine = table.find(team.UserIds, player.UserId) ~= nil
			local row = make("Frame", list, { Size = UDim2.new(1, -12, 0, 46), BackgroundColor3 = if isMine then BLUE else ROW_COLOR, BorderSizePixel = 0, LayoutOrder = index })
			make("UICorner", row, { CornerRadius = UDim.new(0, 10) })
			addText(row, UDim2.fromOffset(8, 0), UDim2.new(0, 50, 1, 0), 18, MEDALS[place] or tostring(place), WHITE, CENTER, true)
			addText(row, UDim2.fromOffset(68, 0), UDim2.new(1, -190, 1, 0), 16, table.concat(team.Names, ", "), WHITE, LEFT, true)
			addText(row, UDim2.new(1, -116, 0, 0), UDim2.new(0, 104, 1, 0), 17, string.format("🌙 %d밤", team.Nights), GOLD, CENTER)
		end
	end

	function board.SetRanking(new: any)
		ranking = new
		board.Refresh()
	end

	board.Refresh()
	return board
end

return RankBoard
