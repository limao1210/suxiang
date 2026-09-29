class_name PlayerData
extends RefCounted

## 玩家数据模型，字段与服务端返回一致。

var player_id: String = ""
var player_name: String = ""
var avatar: String = ""
var total_points: int = 0
var remaining_points: int = 0
var stamina: int = 0
var currency_s: int = 0
var currency_a: int = 0
var currency_b: int = 0
var coupon_count: int = 0
var items: Dictionary = {}
var cleared_image_ids: Array[int] = []


## 从服务端返回的 Dictionary 填充数据。
func from_dict(data: Dictionary) -> void:
	player_id = str(data.get("player_id", ""))
	player_name = str(data.get("player_name", ""))
	avatar = str(data.get("avatar", ""))
	total_points = int(data.get("total_points", 0))
	remaining_points = int(data.get("remaining_points", 0))
	stamina = int(data.get("stamina", 0))
	currency_s = int(data.get("currency_s", 0))
	currency_a = int(data.get("currency_a", 0))
	currency_b = int(data.get("currency_b", 0))
	coupon_count = int(data.get("coupon_count", 0))
	items = data.get("items", {})
	cleared_image_ids.clear()
	for id in data.get("cleared_image_ids", []):
		cleared_image_ids.append(int(id))


## 转为 Dictionary（预留，本地调试或序列化用）。
func to_dict() -> Dictionary:
	return {
		"player_id": player_id,
		"player_name": player_name,
		"avatar": avatar,
		"total_points": total_points,
		"remaining_points": remaining_points,
		"stamina": stamina,
		"currency_s": currency_s,
		"currency_a": currency_a,
		"currency_b": currency_b,
		"coupon_count": coupon_count,
		"items": items,
		"cleared_image_ids": cleared_image_ids,
	}
