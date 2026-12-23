class_name NoteData
extends RefCounted

const NOTES: Dictionary = {
	"note_1": {
		"is_chinese": true,
		"zh_title": "潟湖邊的明信片",
		"zh_body": "午後三點的陽光灑在池磚上。\n兩條藍色毛巾，整座島空無一人。\n我的手錶從昨天起就停在三點四十二分。",
		"title": "POSTCARD BY THE LAGOON",
		"date": "August 14, 1999",
		"body": "Three o'clock sun on the pool tiles.\nTwo blue towels. Not another soul on the island.\nMy wristwatch hasn't ticked past 3:42 since yesterday.",
	},
	"note_2": {
		"is_chinese": true,
		"zh_title": "瀑布旁的潮濕紙頁",
		"zh_body": "靠得太近時，瀑布聲就不像水聲了。\n比較像某扇關著的門後傳來的電視雜訊。\n今天的太陽有種說不出的怪異……",
		"title": "DAMP PAGE NEAR THE WATERFALL",
		"date": "August 16, 1999",
		"body": "Stand too close to the waterfall and it stops sounding like water.\nIt sounds like static behind a closed door.\nThere's something about the sun today...",
	},
	"note_3": {
		"is_chinese": true,
		"zh_title": "自助餐桌上的餐巾紙",
		"zh_body": "沒有其他房客下來吃早餐。\n我把公寓大廳鑰匙袋綁在餐桌旁的棕櫚樹上。\n日落前拿桌上的東西把它打下來。",
		"title": "BUFFET NAPKIN",
		"date": "August 18, 1999",
		"body": "No other guests came down for breakfast.\nI tied the Solamar Lobby Key pouch up in that palm tree right beside this table.\nGrab something off the buffet and knock it down before sunset.",
	},
	"note_4": {
		"is_chinese": true,
		"zh_title": "草坪躺椅上的摺紙",
		"zh_body": "那支灑水器整個下午都在轉一模一樣的圈。\n草地從來沒有變濕。\n每次眨眼，影子都比剛才拉長了一點。",
		"title": "FOLDED NOTE ON THE LAWN",
		"date": "August 19, 1999",
		"body": "That lawn sprinkler has been spinning in the exact same loop all afternoon.\nThe grass never gets wet.\nEvery time I blink, the shadows stretch a little closer.",
	},
	"note_5": {
		"is_chinese": true,
		"zh_title": "夾在書頁裡的紙條",
		"zh_body": "杯裡的冰塊過了三小時還沒融化。\n樓上幾乎所有房門都開著，只有四零二號房例外。\n門後面一直傳出規律的嗶嗶聲。",
		"title": "SLIPPED INSIDE THE BOOK",
		"date": "August 20, 1999",
		"body": "My iced drink hasn't melted in three hours.\nAlmost every door upstairs was left unlocked—except 402.\nSomething behind that wood keeps beeping.",
	},
	"note_6": {
		"is_chinese": true,
		"zh_title": "碼頭盡頭的風化紙條",
		"zh_body": "從這裡望出去整片海面靜得發慌。\n這個夏天剩下的東西，都在最頂樓等著。\n趁天還沒黑透之前——快進屋裡去。",
		"title": "WEATHERED NOTE AT THE PIER'S END",
		"date": "August 21, 1999",
		"body": "You can see the whole horizon from out here, and nothing moves.\nWhatever is left of this summer is waiting at the top of the building.\nDon't let the sky go dark while you're still outside.",
	},
	"note_lobby_desk": {
		"is_chinese": false,
		"title": "FRONT DESK — CHECK-IN LEDGER",
		"date": "August 14, 1999",
		"body": "SOLAMAR APARTMENTS — RECEPTION\n\nFloors 1 through 3 are closed for the late season.\nAll remaining keys and guest belongings were moved up to Floor 4.\n\nTake the stairs to the top landing. Please keep quiet past the third floor.",
	},
	"note_401": {
		"is_chinese": false,
		"title": "SCRATCHED NOTE — ROOM 401",
		"date": "August --, 1999",
		"body": "Something behind that humming door won't stop.\nI padlocked it shut and locked the slip inside Room 403's writing desk.\nTake the small brass key from this nightstand.",
	},
	"note_403": {
		"is_chinese": false,
		"is_bloodied": true,
		"title": "FADED GUEST SLIP — ROOM 403",
		"date": "August --, 1999",
		"body": "THE PADLOCK TAKES THREE DIGITS.\n\nI LEFT THEM WHERE NOBODY LOOKS TWICE:\n  I.   THE FOGGED MIRROR\n II.   THE AUGUST CALENDAR\nIII.   THE SLASHED PAINTING\n\nCHECK THE OTHER ROOMS DOWN THIS HALL.",
	},
	"note_final": {
		"is_chinese": false,
		"title": "ROOM 402 — ST. MERCY",
		"date": "November 3, 2004",
		"body": "August '99 ended five winters ago.\nRoom 402 was never a hotel room.\nThe sun isn't real. The humming isn't a hallway light.\n\nStep into the side room. Look at the screen.",
	},
}

static func get_note(note_id: String, _padlock_code: String = "000") -> Dictionary:
	if NOTES.has(note_id):
		return (NOTES[note_id] as Dictionary).duplicate()
	return {
		"is_chinese": false,
		"title": "FADED NOTE",
		"date": "1999",
		"body": "The ink has bled into the paper.",
	}
