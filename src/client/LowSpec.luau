-- StarterPlayer -> StarterPlayerScripts -> LowSpec (ModuleScript)
-- 로컬 파일: src/client/LowSpec.luau
--
-- 저사양 모드: 내 화면에 그리는 나무·밭·눈의 양을 줄임. 켜고 끄는 버튼은 SettingsUI
--   터치 기기(휴대폰, 태블릿)에서는 처음부터 켜져 있음. 직접 바꾼 것은 SettingsUI 가 서버에 저장함
--   오브젝트 수(나무와 밭)는 슬라이더로 따로 조절할 수도 있음. 저사양 모드를 켜면 LOW_AMOUNT, 끄면 100% 로 맞춰짐. 눈은 저사양 모드만 따름
--   안개와 보이는 거리는 줄이지 않으므로, 누구에게나 눈보라의 어려움은 같음
--   쓰는 곳에서는 LowSpec.Get(이름) 으로 지금 값을 읽음. 그리는 양을 바꾸려면 아래의 VALUES 만 고치면 됨

local UserInputService = game:GetService("UserInputService")

local LowSpec = {}

local LOW_AMOUNT = 25 -- 저사양 모드의 오브젝트 수 (%)
LowSpec.MinAmount = 10 -- 슬라이더의 가장 낮은 값 (%)

-- { 100% 일 때, LOW_AMOUNT 일 때 }. 그 사이와 그 아래는 같은 비율로 이어짐
local VALUES: { [string]: { number } } = {
	TreeShow = { 190, 90 },      -- 나무를 자세히 그리기 시작하는 거리 (스터드)
	TreeHide = { 230, 115 },     -- 자세한 나무를 치우는 거리
	TreeBuilds = { 8, 4 },       -- 한 번에 꾸미는 나무 수
	FieldShow = { 110, 60 },     -- 밭과 부들밭을 심는 거리
	FieldHide = { 130, 80 },     -- 치우는 거리
	FieldParts = { 11000, 2500 }, -- 심는 파트의 최대 개수. 넘으면 먼 칸부터 비움
	Footprints = { 400, 80 },    -- 플레이어 발자국의 최대 개수 (모두 합쳐서). 넘으면 오래된 것부터 치움
	SwayNear = { 45, 15 },       -- 이보다 먼 칸은 여섯 프레임에 한 번만 흔듦
	SwayStill = { 85, 30 },      -- 이보다 먼 칸은 흔들지 않음
}
local LOW_SNOW = 1 / 3 -- 저사양 모드에서 내리는 눈과 눈보라 입자 수의 배율
local SIMPLE_TREE_SHOW = 230 -- 100% 보다 적을 때, 자세히 그리지 않는 마른 나무를 간단한 모양으로 그리는 거리 (침엽수의 간단한 모양은 언제나 그림)

local isOn = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local amount = if isOn then LOW_AMOUNT else 100 -- 오브젝트 수 (%)
local changed = Instance.new("BindableEvent")

function LowSpec.IsOn(): boolean
	return isOn
end

function LowSpec.Get(name: string): number
	if name == "Snow" then
		return if isOn then LOW_SNOW else 1
	elseif name == "SimpleTreeShow" then
		return if amount < 100 then SIMPLE_TREE_SHOW else 0
	end
	local full, low = VALUES[name][1], VALUES[name][2]
	return low + (full - low) * (amount - LOW_AMOUNT) / (100 - LOW_AMOUNT)
end

function LowSpec.Set(new: boolean)
	if new ~= isOn then
		isOn = new
		amount = if isOn then LOW_AMOUNT else 100
		changed:Fire()
	end
end

-- 오브젝트 수 (%)
function LowSpec.GetAmount(): number
	return amount
end

function LowSpec.SetAmount(new: number)
	new = math.clamp(math.round(new), LowSpec.MinAmount, 100)
	if new ~= amount then
		amount = new
		changed:Fire()
	end
end

-- 켜거나 끄거나 오브젝트 수를 바꿀 때마다 action 을 부름
function LowSpec.OnChange(action: () -> ())
	changed.Event:Connect(action)
end

return LowSpec
