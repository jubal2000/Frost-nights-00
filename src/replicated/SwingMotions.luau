-- ReplicatedStorage -> SwingMotions (ModuleScript)
-- 로컬 파일: src/replicated/SwingMotions.luau
--
-- 근접 도구를 휘두르는 동작. 움직임은 클라이언트(SwingMotion)가 그리고, 서버는 Strike(맞는 순간)만 사용
--   시간(초): Raise 까지 들어 올림 → Strike 에 내려침 → Follow 까지 이어짐 → Length 에 원래 자세로
--   Poses: { 들어 올린 자세, 내려친 자세, 이어진 자세 }. 여러 벌이면 번갈아 사용
--   자세 각도(도): Arm = 팔을 앞으로 올림(90이면 앞으로 뻗음), Side = 팔을 옆으로(+왼쪽, -오른쪽), Elbow = 팔꿈치, Wrist = 손목(-면 날이 앞으로),
--                 Lean = 허리(-면 앞으로 숙임), Twist = 허리 돌리기(+왼쪽, -오른쪽),
--                 LeftArm·LeftSide·LeftElbow = 왼팔 (생략하면 왼팔은 움직이지 않음)

return {
	-- 도끼: 오른쪽 위에서 왼쪽 아래로 크게 비스듬히 내려찍음
	Axe = {
		Raise = 0.17, Strike = 0.25, Follow = 0.33, Length = 0.55,
		Poses = {
			{
				{ Arm = 150, Side = -35, Elbow = 40, Wrist = 0, Lean = 8, Twist = -28 },
				{ Arm = 58, Side = 22, Elbow = 5, Wrist = -40, Lean = -18, Twist = 22 },
				{ Arm = 40, Side = 34, Elbow = 8, Wrist = -40, Lean = -20, Twist = 28 },
			},
		},
	},
	-- 망치: 머리 위로 들었다가 곧장 내려치고 살짝 튕김
	Hammer = {
		Raise = 0.2, Strike = 0.28, Follow = 0.36, Length = 0.58,
		Poses = {
			{
				{ Arm = 172, Side = -6, Elbow = 48, Wrist = 0, Lean = 13, Twist = -8 },
				{ Arm = 60, Side = 6, Elbow = 4, Wrist = -44, Lean = -24, Twist = 8 },
				{ Arm = 72, Side = 6, Elbow = 14, Wrist = -40, Lean = -18, Twist = 6 },
			},
		},
	},
	-- 곡괭이: 머리 뒤까지 크게 들었다가 온몸으로 내려찍음
	Pickaxe = {
		Raise = 0.22, Strike = 0.31, Follow = 0.4, Length = 0.6,
		Poses = {
			{
				{ Arm = 176, Side = -10, Elbow = 56, Wrist = 0, Lean = 16, Twist = -12 },
				{ Arm = 56, Side = 8, Elbow = 4, Wrist = -46, Lean = -28, Twist = 12 },
				{ Arm = 48, Side = 10, Elbow = 8, Wrist = -44, Lean = -26, Twist = 12 },
			},
		},
	},
	-- 나이프: 빠르게 옆으로 베기와 찌르기를 번갈아
	Knife = {
		Raise = 0.09, Strike = 0.16, Follow = 0.23, Length = 0.38,
		Poses = {
			{
				{ Arm = 85, Side = -50, Elbow = 50, Wrist = -50, Lean = 0, Twist = -22 },
				{ Arm = 80, Side = 22, Elbow = 10, Wrist = -78, Lean = -8, Twist = 18 },
				{ Arm = 72, Side = 50, Elbow = 15, Wrist = -78, Lean = -8, Twist = 26 },
			},
			{
				{ Arm = 20, Side = -8, Elbow = 100, Wrist = -110, Lean = 3, Twist = -26 },
				{ Arm = 86, Side = 10, Elbow = 2, Wrist = -82, Lean = -12, Twist = 26 },
				{ Arm = 82, Side = 10, Elbow = 8, Wrist = -82, Lean = -10, Twist = 22 },
			},
		},
	},
	-- 횃불: 앞을 넓게 쓸어 냄
	Torch = {
		Raise = 0.14, Strike = 0.23, Follow = 0.34, Length = 0.52,
		Poses = {
			{
				{ Arm = 88, Side = -58, Elbow = 30, Wrist = -20, Lean = 0, Twist = -26 },
				{ Arm = 78, Side = 12, Elbow = 6, Wrist = -40, Lean = -8, Twist = 10 },
				{ Arm = 80, Side = 48, Elbow = 12, Wrist = -34, Lean = -6, Twist = 26 },
			},
		},
	},
	-- 낚싯대: 뒤로 젖혔다가 앞으로 던짐. FromServer: 클릭할 때가 아니라 서버가 던졌다고 알려 줄 때만 움직임
	FishingRod = {
		FromServer = true,
		Raise = 0.28, Strike = 0.44, Follow = 0.6, Length = 0.9,
		Poses = {
			{
				{ Arm = 150, Side = -12, Elbow = 35, Wrist = 12, Lean = 8, Twist = -14 },
				{ Arm = 78, Side = 4, Elbow = 4, Wrist = -28, Lean = -12, Twist = 8 },
				{ Arm = 86, Side = 4, Elbow = 6, Wrist = -12, Lean = -8, Twist = 6 },
			},
		},
	},
	-- 낚싯대를 채서 당김 (도구 이름이 아니라 서버가 Motion 으로 알려 줌)
	FishingReel = {
		FromServer = true,
		Raise = 0.1, Strike = 0.26, Follow = 0.5, Length = 0.8,
		Poses = {
			{
				{ Arm = 74, Side = 0, Elbow = 4, Wrist = -20, Lean = -10, Twist = 0 },
				{ Arm = 135, Side = -8, Elbow = 40, Wrist = 14, Lean = 14, Twist = -10 },
				{ Arm = 128, Side = -8, Elbow = 44, Wrist = 12, Lean = 12, Twist = -8 },
			},
		},
	},
	-- 돌 던지기: 손을 어깨 뒤로 당겼다가 앞으로 휙 던짐. 맞는 순간(Strike)에 돌이 손을 떠남
	Throw = {
		FromServer = true,
		Raise = 0.16, Strike = 0.26, Follow = 0.36, Length = 0.6,
		Poses = {
			{
				{ Arm = 160, Side = -30, Elbow = 85, Wrist = 0, Lean = 12, Twist = -30 },
				{ Arm = 100, Side = 8, Elbow = 6, Wrist = -10, Lean = -14, Twist = 20 },
				{ Arm = 45, Side = 24, Elbow = 8, Wrist = -20, Lean = -20, Twist = 30 },
			},
		},
	},
	-- 소총의 장전: 총구를 들고, 왼손으로 노리쇠를 당겼다가 밀어 넣음. 노리쇠를 다 당기는 순간(Strike)에 탄피가 나옴
	BoltReload = {
		FromServer = true,
		Raise = 0.28, Strike = 0.46, Follow = 0.66, Length = 0.95,
		Poses = {
			{
				{ Arm = 74, Side = 6, Elbow = 34, Wrist = 0, Lean = -2, Twist = -12, LeftArm = 66, LeftSide = -34, LeftElbow = 42 },
				{ Arm = 78, Side = 6, Elbow = 38, Wrist = 4, Lean = 3, Twist = -18, LeftArm = 48, LeftSide = -30, LeftElbow = 84 },
				{ Arm = 76, Side = 6, Elbow = 32, Wrist = 0, Lean = -3, Twist = -10, LeftArm = 68, LeftSide = -34, LeftElbow = 40 },
			},
		},
	},
	-- 권총의 장전: 반동으로 튀어 오르고, 왼손으로 슬라이드를 짧게 당김. 탄피는 쏘자마자 나옴
	SlideReload = {
		FromServer = true,
		Raise = 0.12, Strike = 0.22, Follow = 0.32, Length = 0.46,
		Poses = {
			{
				{ Arm = 100, Side = 10, Elbow = 26, Wrist = 0, Lean = 2, Twist = -6, LeftArm = 82, LeftSide = -34, LeftElbow = 28 },
				{ Arm = 92, Side = 10, Elbow = 32, Wrist = 0, Lean = 2, Twist = -10, LeftArm = 68, LeftSide = -32, LeftElbow = 62 },
				{ Arm = 90, Side = 6, Elbow = 18, Wrist = 0, Lean = 0, Twist = -4, LeftArm = 76, LeftSide = -30, LeftElbow = 40 },
			},
		},
	},
}
