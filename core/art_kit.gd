class_name ArtKit
extends RefCounted
## v120 美术素材（宗主 2026-12-29 用 AI 生成后上传）：人物立绘 art/lh、关键时刻插画 art/cg、界面图 art/ui/fx。
## 立绘为米白纸色底，直接当画卷用（不抠图）；face_* 为头肩裁切，放进人物卡的圆框。

## 势力序号 0..7 与 world_data FAC 同序：天剑宗 玄女宫 血煞教 青丘狐族 万妖山 大周王朝 万宝商会 散修联盟
const FAC_LH := ["lingxiaozi", "suyue", "xuewuya", "tushanli", "canglang", "jihao", "jinwanliang", "duguyou"]
const ELDER_LH := ["dazhanglao", "xuanweizi", "zhifa"]   # 与 SectElders.POSTS 同序：大长老、传功长老、执法长老

## 关键时刻插画：键 -> [文件名, 标题, 一句话]
const CG := {
	"kaizong": ["cg_kaizong", "开宗立派", "云海之上，浮空仙门自此立于九州。"],
	"tupo": ["cg_tupo", "境界突破", "门下弟子结成金丹，灵气直冲云霄。"],
	"dujie": ["cg_dujie", "渡劫", "天雷落下，门下弟子迎劫而立。"],
	"shouchao": ["cg_shouchao", "兽潮来袭", "妖兽压境，守山之战开始。"],
	"mojie": ["cg_mojie", "魔劫降世", "魔劫起于九州，护山大阵金光大作。"],
	"mijing": ["cg_mijing", "秘境探险", "弟子执灯，深入上古洞府。"],
	"dabi": ["cg_dabi", "九州宗门大比", "白玉擂台之上，各派天骄争锋。"],
	"feisheng": ["cg_feisheng", "飞升天门", "九重天门洞开，宗主踏光而上。"],
}
const CG_ORDER := ["kaizong", "tupo", "shouchao", "mijing", "dabi", "mojie", "dujie", "feisheng"]


## 交谈 id / 人物卡键 -> 立绘名（没有立绘返回空串）
static func lh_key(id: String) -> String:
	if id == "elder":
		return "xuanweizi"
	if id == "merchant":
		return "husanniang"
	if id == "zongzhu":
		return "zongzhu"
	if id.begins_with("elder:") and id.substr(6).is_valid_int():
		return ELDER_LH[clampi(int(id.substr(6)), 0, ELDER_LH.size() - 1)]
	if id.begins_with("f") and id.length() == 2 and id.substr(1).is_valid_int():
		var f := int(id.substr(1))
		if f >= 0 and f < FAC_LH.size():
			return FAC_LH[f]
	return ""


static func lihui(id: String) -> Texture2D:
	var k := lh_key(id)
	return UiTheme.tex("res://art/lh/lh_%s.png" % k) if k != "" else null


static func face(id: String) -> Texture2D:
	var k := lh_key(id)
	return UiTheme.tex("res://art/lh/face_%s.png" % k) if k != "" else null


static func cg_tex(key: String) -> Texture2D:
	if not CG.has(key):
		return null
	return UiTheme.tex("res://art/cg/%s.png" % str(CG[key][0]))


## 看过的插画记在设置文件（不进存档）
static func cg_seen() -> Array:
	var s := AppSettings.get_s("cg_seen")
	var out: Array = []
	for k in s.split(",", false):
		if CG.has(k):
			out.append(k)
	return out


static func mark_seen(key: String) -> void:
	var a := cg_seen()
	if not key in a:
		a.append(key)
		AppSettings.setv("cg_seen", ",".join(PackedStringArray(a)))
