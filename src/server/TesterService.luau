-- ServerScriptService -> TesterService (ModuleScript)
-- 로컬 파일: src/server/TesterService.luau
--
-- 로컬 LLM 테스터 (Studio 에서만): Studio 의 여러 명 테스트(Server & Clients)로 켜진 가짜 플레이어를 LLM 이 조종해 같은 방에서 함께 플레이함
--   python3 tools/testers.py 가 켜져 있고, 가짜 플레이어(UserId 가 음수)일 때만 움직임. 혼자 하는 Play 와 실제 게임에는 아무 영향이 없음
--   움직이고 누르는 것은 클라이언트의 Tester 가 하고, 여기서는 그 요청을 프로그램에 전해 답을 받아 줌 (클라이언트는 HTTP 를 쓸 수 없음)
--   상태(2초마다)와 서버·클라이언트의 오류·경고도 함께 보내서 http://localhost:34875 의 대시보드에서 볼 수 있음
-- 플레이어 속성: Tester(몇 번째 테스터인지), TesterStart(시작할 임무 번호, 0이면 건너뜀)
-- Workspace 속성: TesterCount(같은 방에 모일 테스터 수)

local HttpService = game:GetService("HttpService")
local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ServerScriptService:WaitForChild("GameConfig")).Testers

local TesterService = {}

local SIGNAL = "frost-nights-testers"
local MAX_LOGS = 40 -- 한 번에 보내는 기록의 최대 개수 (오류가 쏟아져도 요청이 커지지 않게)

local isActive = false
local url = "http://localhost:" .. Config.Port
local logs: { any } = {}

-- 프로그램에 보내고 답을 받음. 꺼져 있거나 실패하면 nil
local function post(path: string, body: any): any
	local isOk, response = pcall(function()
		return HttpService:RequestAsync({
			Url = url .. path, Method = "POST",
			Headers = { ["Content-Type"] = "application/json" },
			Body = HttpService:JSONEncode(body),
		})
	end)
	if not isOk or not response.Success then
		return nil
	end
	local isRead, answer = pcall(HttpService.JSONDecode, HttpService, response.Body)
	return if isRead then answer else nil
end

local function addLog(source: string, level: string, message: string)
	if #logs < MAX_LOGS then
		table.insert(logs, { Source = source, Level = level, Message = string.sub(message, 1, 600) })
	end
end

local function getStatus(player: Player): any
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return {
		Tester = player:GetAttribute("Tester"),
		HP = player:GetAttribute("HP"), Warmth = player:GetAttribute("Warmth"), Hunger = player:GetAttribute("Hunger"), Stamina = player:GetAttribute("Stamina"),
		Downed = player:GetAttribute("Downed") == true,
		Mission = player:GetAttribute("TutorialMission") or 0, Step = player:GetAttribute("TutorialStep") or 0,
		X = if root then math.round(root.Position.X) else nil, Y = if root then math.round(root.Position.Y) else nil, Z = if root then math.round(root.Position.Z) else nil,
	}
end

local function sendStatus()
	local testers = {}
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("Tester") then
			table.insert(testers, getStatus(player))
		end
	end
	post("/status", {
		Lobby = workspace:GetAttribute("LobbyOpen") == true,
		Phase = workspace:GetAttribute("Phase"), Nights = workspace:GetAttribute("NightsSurvived"),
		Temperature = workspace:GetAttribute("Temperature"), Weather = workspace:GetAttribute("WeatherName"),
		Testers = testers,
	})
end

-- 가짜 플레이어는 Player1 이 -1, Player2 가 -2. 설정한 수보다 뒤의 사람은 직접 조종할 수 있게 그대로 둠
local function addPlayer(player: Player, setup: any)
	local index = -player.UserId
	if index >= 1 and index <= setup.Count then
		player:SetAttribute("TesterStart", setup.Starts[index] or 0)
		player:SetAttribute("Tester", index)
	end
end

-- 테스터를 준비함. 로비를 열기 전에 한 번 부름
function TesterService.Start()
	if not RunService:IsStudio() or not Config.Enabled then
		return
	end
	local isOk, body = pcall(HttpService.GetAsync, HttpService, url .. "/ping", true)
	if not isOk then
		if string.find(string.lower(tostring(body)), "not enabled") then
			warn("[TesterService] 테스터를 쓰려면 게임 설정의 보안에서 'HTTP 요청 허용'을 켜 주세요.")
		end
		return -- 프로그램이 꺼져 있음: 평소처럼 진행
	end
	local isRead, setup = pcall(HttpService.JSONDecode, HttpService, body)
	if not isRead or type(setup) ~= "table" or setup.Signal ~= SIGNAL then
		return
	end
	local first = Players:GetPlayers()[1] or Players.PlayerAdded:Wait()
	if first.UserId >= 0 then
		return -- 혼자 하는 Play
	end
	isActive = true
	post("/session", { Place = game.Name })
	workspace:SetAttribute("TesterCount", setup.Count)

	local remote = Instance.new("RemoteFunction")
	remote.Name = "TesterAsk"
	remote.OnServerInvoke = function(player: Player, kind: any, data: any): any
		local index = player:GetAttribute("Tester")
		if not index or type(data) ~= "table" then
			return nil
		elseif kind == "Decide" then
			data.Tester = index
			return post("/decide", data)
		elseif kind == "Log" then
			addLog("테스터 " .. index, tostring(data.Level), tostring(data.Message))
		end
		return nil
	end
	remote.Parent = ReplicatedStorage

	Players.PlayerAdded:Connect(function(player)
		addPlayer(player, setup)
	end)
	for _, player in Players:GetPlayers() do
		addPlayer(player, setup)
	end
	LogService.MessageOut:Connect(function(message, kind)
		if kind == Enum.MessageType.MessageError or kind == Enum.MessageType.MessageWarning then
			addLog("서버", if kind == Enum.MessageType.MessageError then "Error" else "Warning", message)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(Config.StatusSeconds)
			sendStatus()
			if #logs > 0 then
				local batch = logs
				logs = {}
				post("/log", { Logs = batch })
			end
		end
	end)
	print(string.format("[TesterService] 로컬 LLM 테스터 %d명을 준비합니다. 대시보드: %s", setup.Count, url))
end

-- 테스터가 하는 테스트인지. 그러면 Studio 에서도 로비부터 시작해 같은 방에 모임 (LobbyService)
function TesterService.IsActive(): boolean
	return isActive
end

return TesterService
