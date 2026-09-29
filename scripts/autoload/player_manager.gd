extends Node

## 玩家系统全局管理器（Autoload：PlayerManager）。
## 职责：持有当前玩家数据、调用 ApiClient、对外广播信号。
## 注意：本文件不包含任何 MySQL 连接信息，一切数据都通过服务端 API 获取。

signal player_logged_in(player_name: String)
signal player_logged_out
signal player_data_updated
signal points_changed(total_points: int, remaining_points: int)
signal stamina_changed(stamina: int)
signal items_changed
signal currency_changed
signal coupons_changed(coupon_count: int)
signal image_cleared(image_id: int)

## 每次通关消耗的体力（与服务端一致）。
const STAMINA_COST_PER_CLEAR: int = 1

## 主界面选择的拼图难度（0=简单 1=普通 2=困难，对应 PuzzleConfig.Difficulty）。
var selected_puzzle_difficulty: int = 0

var current_data: PlayerData = PlayerData.new()

var api: ApiClient
var _is_logged_in: bool = false


func _ready() -> void:
	api = ApiClient.new()
	api.name = "ApiClient"
	add_child(api)


func is_logged_in() -> bool:
	return _is_logged_in


## 注册：成功后保存 token、标记登录、拉取完整数据。
func register(player_name: String, password: String) -> Dictionary:
	var res := await api.register(player_name, password)
	if res.get("success", false):
		api.set_token(str(res["data"].get("token", "")))
		_is_logged_in = true
		player_logged_in.emit(str(res["data"].get("player_name", "")))
		await get_me()
	return res


## 登录：成功后保存 token、标记登录、拉取完整数据。
func login(player_name: String, password: String) -> Dictionary:
	var res := await api.login(player_name, password)
	if res.get("success", false):
		api.set_token(str(res["data"].get("token", "")))
		_is_logged_in = true
		player_logged_in.emit(str(res["data"].get("player_name", "")))
		await get_me()
	return res


func logout() -> void:
	api.set_token("")
	_is_logged_in = false
	current_data = PlayerData.new()
	player_logged_out.emit()


## 拉取当前玩家完整数据。
func get_me() -> Dictionary:
	var res := await api.get_me()
	if res.get("success", false):
		current_data.from_dict(res["data"])
		player_data_updated.emit()
		_emit_stat_signals()
	return res


## 提交通关（服务端计算积分、扣体力、记录图鉴）。
func submit_clear(image_id: int, difficulty: String) -> Dictionary:
	var res := await api.submit_clear(image_id, difficulty)
	if res.get("success", false):
		current_data.from_dict(res["data"])
		player_data_updated.emit()
		_emit_stat_signals()
		image_cleared.emit(image_id)
	return res


func draw_lottery(times: int) -> Dictionary:
	var res := await api.draw_lottery(times)
	if res.get("success", false):
		update_from_server(res["data"].get("player", {}))
	return res


func get_lottery_pool() -> Dictionary:
	return await api.get_lottery_pool()


## 用服务端返回的玩家数据更新本地数据并广播信号。
func update_from_server(player_data: Dictionary) -> void:
	if player_data.is_empty():
		return
	current_data.from_dict(player_data)
	player_data_updated.emit()
	_emit_stat_signals()


func exchange_item(item_id: String, currency_type: String, amount: int) -> Dictionary:
	var res := await api.exchange_item(item_id, currency_type, amount)
	if res.get("success", false):
		current_data.from_dict(res["data"])
		player_data_updated.emit()
		_emit_stat_signals()
	return res


func use_item(item_id: String, amount: int) -> Dictionary:
	var res := await api.use_item(item_id, amount)
	if res.get("success", false):
		current_data.from_dict(res["data"])
		player_data_updated.emit()
		items_changed.emit()
	return res


func consume_stamina(amount: int) -> Dictionary:
	var res := await api.consume_stamina(amount)
	if res.get("success", false):
		current_data.from_dict(res["data"])
		player_data_updated.emit()
		stamina_changed.emit(current_data.stamina)
	return res


func restore_stamina(amount: int) -> Dictionary:
	var res := await api.restore_stamina(amount)
	if res.get("success", false):
		current_data.from_dict(res["data"])
		player_data_updated.emit()
		stamina_changed.emit(current_data.stamina)
	return res


func add_coupons(amount: int) -> Dictionary:
	var res := await api.add_coupons(amount)
	if res.get("success", false):
		current_data.from_dict(res["data"])
		player_data_updated.emit()
		coupons_changed.emit(current_data.coupon_count)
	return res


func spend_coupons(amount: int) -> Dictionary:
	var res := await api.spend_coupons(amount)
	if res.get("success", false):
		current_data.from_dict(res["data"])
		player_data_updated.emit()
		coupons_changed.emit(current_data.coupon_count)
	return res


func get_collection() -> Dictionary:
	return await api.get_collection()


func get_gallery() -> Dictionary:
	return await api.get_gallery()


## 获取仓库数据（货币 + 道具列表）。
func get_inventory() -> Dictionary:
	return await api.get_inventory()


## 使用仓库道具：成功则同步本地道具数量并广播 items_changed。
func use_inventory_item(item_id: String, amount: int) -> Dictionary:
	var res := await api.use_inventory_item(item_id, amount)
	if res.get("success", false):
		var cur := int(current_data.items.get(item_id, 0))
		current_data.items[item_id] = maxi(0, cur - amount)
		items_changed.emit()
	return res


func get_leaderboard(limit: int = 50, offset: int = 0) -> Dictionary:
	return await api.get_leaderboard(limit, offset)


## 下载并缓存图片（图鉴缩略图/大图）。
func load_image(url: String) -> Texture2D:
	return await api.load_texture_from_url(url)


## 统一广播常用数值变化信号。
func _emit_stat_signals() -> void:
	points_changed.emit(current_data.total_points, current_data.remaining_points)
	stamina_changed.emit(current_data.stamina)
	currency_changed.emit()
	coupons_changed.emit(current_data.coupon_count)
	items_changed.emit()
