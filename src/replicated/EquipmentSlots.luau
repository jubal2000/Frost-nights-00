-- ReplicatedStorage -> EquipmentSlots (ModuleScript)
-- 로컬 파일: src/replicated/EquipmentSlots.luau
--
-- 캐릭터가 장착할 수 있는 칸 목록 (서버와 클라이언트가 함께 사용. 화면에도 이 순서로 나옴)
-- 한 줄에 3칸씩, 앞의 9칸은 왼쪽, 뒤의 9칸은 오른쪽. NewRow = true 를 적으면 앞줄이 덜 찼어도 새 줄에서 시작
-- NeedsHolster: 허리에 권총 홀스터를 차고 있을 때만 있는 칸 (Inventory.HasSlot). 권총만 들어감
-- 장착 상태는 플레이어 속성 "Equip_" .. Id 에 저장 (Inventory 모듈로 읽고 씀). 빈 문자열이면 비어 있음

return {
	{ Id = "Hat", Name = "모자", Icon = "🧢" },
	{ Id = "Face", Name = "얼굴", Icon = "🥽" },
	{ Id = "Neck", Name = "목", Icon = "🧣" },
	{ Id = "Coat", Name = "외투", Icon = "🧥" },
	{ Id = "Jumper", Name = "점퍼", Icon = "🦺" },
	{ Id = "Shirt", Name = "셔츠", Icon = "👔" },
	{ Id = "Gloves", Name = "장갑", Icon = "🧤" },
	{ Id = "OuterPants", Name = "겉 바지", Icon = "👖" },
	{ Id = "Pants", Name = "바지", Icon = "👖" },
	{ Id = "Gear1", Name = "장비 1", Icon = "🪓" },
	{ Id = "Gear2", Name = "장비 2", Icon = "🔦" },
	{ Id = "Gear3", Name = "장비 3", Icon = "🔨" },
	{ Id = "Back", Name = "등", Icon = "🎒" },
	{ Id = "Waist1", Name = "허리 1", Icon = "👝" },
	{ Id = "Waist2", Name = "허리 2", Icon = "👝" },
	{ Id = "Socks1", Name = "양말 1", Icon = "🧦" },
	{ Id = "Socks2", Name = "양말 2", Icon = "🧦" },
	{ Id = "Shoes", Name = "신발", Icon = "🥾" },
	{ Id = "Gear4", Name = "권총집", Icon = "🔫", NeedsHolster = true },
}
