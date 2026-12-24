-- ReplicatedStorage -> SwingMotions (ModuleScript)
-- 로컬 파일: src/replicated/SwingMotions.luau
--
-- 근접 도구를 휘두르는 동작. 움직임은 클라이언트(SwingMotion)가 그리고, 서버는 Strike(맞는 순간)만 사용
--   시간(초): Raise 까지 들어 올림 → Strike 에 내려침 → Follow 까지 이어짐 → Length 에 원래 자세로
--   Poses: { 들어 올린 자세, 내려친 자세, 이어진 자세 }. 여러 벌이면 번갈아 사용
--   자세 각도(도): Arm = 팔을 앞으로 올림(90이면 앞으로 뻗음), Side = 팔을 옆으로(+왼쪽, -오른쪽), Elbow = 팔꿈치, Wrist = 손목(-면 날이 앞으로),
--                 Lean = 허리(-면 앞으로 숙임), Twist = 허리 돌리기(+왼쪽, -오른쪽)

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
}
