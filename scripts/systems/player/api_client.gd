class_name ApiClient
extends Node

## HTTP 客户端封装：统一处理请求、token 注入、JSON 解析。
## 客户端只保存服务端 API 地址，不包含任何 MySQL 连接信息。

## 服务端 API 基础地址（部署到远程时改这里）。
const BASE_URL: String = "http://127.0.0.1:3000/api"

## 当前登录令牌。
var token: String = ""

var _http: HTTPRequest
var _texture_cache: Dictionary = {}


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 10.0
	add_child(_http)


func set_token(new_token: String) -> void:
	token = new_token


## 通用请求：返回服务端 JSON 解析后的 Dictionary（统一 { success, data, message }）。
func _request(method: HTTPClient.Method, path: String, body: Dictionary = {}) -> Dictionary:
	var url := BASE_URL + path
	var headers := PackedStringArray(["Content-Type: application/json"])
	if token != "":
		headers.append("Authorization: Bearer " + token)
	var body_str := ""
	if method != HTTPClient.METHOD_GET and not body.is_empty():
		body_str = JSON.stringify(body)
	var err := _http.request(url, headers, method, body_str)
	if err != OK:
		return {"success": false, "message": "网络请求失败", "code": "NETWORK_ERROR"}
	var result: Array = await _http.request_completed
	var body_bytes: PackedByteArray = result[3]
	var parsed: Variant = JSON.parse_string(body_bytes.get_string_from_utf8())
	if parsed is Dictionary:
		return parsed
	return {"success": false, "message": "服务端响应解析失败", "code": "BAD_RESPONSE"}


func register(player_name: String, password: String) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/register", {"player_name": player_name, "password": password})


func login(player_name: String, password: String) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/login", {"player_name": player_name, "password": password})


func get_me() -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, "/player/me")


func submit_clear(image_id: int, difficulty: String) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/clear", {"image_id": image_id, "difficulty": difficulty})


func draw_lottery(times: int) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/lottery/draw", {"times": times})


func get_lottery_pool() -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, "/lottery/pool")


func exchange_item(item_id: String, currency_type: String, amount: int) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/exchange", {"item_id": item_id, "currency_type": currency_type, "amount": amount})


func use_item(item_id: String, amount: int) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/use-item", {"item_id": item_id, "amount": amount})


func get_inventory() -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, "/inventory")


func use_inventory_item(item_id: String, amount: int) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/inventory/use", {"item_id": item_id, "amount": amount})


func get_exchange() -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, "/exchange")


func execute_exchange(exchange_id: String, times: int) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/exchange/execute", {"exchange_id": exchange_id, "times": times})


func get_shop() -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, "/shop")


func claim_free_package() -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/shop/claim-free", {})


func buy_coupon_package(package_id: String) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/shop/buy-coupon", {"package_id": package_id})


func buy_rmb_package(package_id: String) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/shop/buy-rmb", {"package_id": package_id})


func use_skip_card(image_id: int, difficulty: String) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/clear", {"image_id": image_id, "difficulty": difficulty, "use_skip_card": true})


func consume_stamina(amount: int) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/stamina/consume", {"amount": amount})


func restore_stamina(amount: int) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/stamina/restore", {"amount": amount})


func add_coupons(amount: int) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/coupons/add", {"amount": amount})


func spend_coupons(amount: int) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, "/coupons/spend", {"amount": amount})


func get_collection() -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, "/collection")


func get_gallery() -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, "/gallery")


func get_leaderboard(limit: int = 50, offset: int = 0) -> Dictionary:
	return await _request(HTTPClient.METHOD_GET, "/leaderboard?limit=%d&offset=%d" % [limit, offset])


## 从 URL 下载图片并缓存（图鉴缩略图/大图复用）。
func load_texture_from_url(url: String) -> Texture2D:
	if url == "":
		return null
	if _texture_cache.has(url):
		return _texture_cache[url]
	var http := HTTPRequest.new()
	http.timeout = 10.0
	add_child(http)
	var err := http.request(url)
	if err != OK:
		http.queue_free()
		return null
	var response: Array = await http.request_completed
	http.queue_free()
	if int(response[1]) != 200:
		return null
	var body: PackedByteArray = response[3]
	var image := Image.new()
	var load_err := image.load_png_from_buffer(body)
	if load_err != OK:
		load_err = image.load_jpg_from_buffer(body)
	if load_err != OK:
		return null
	var tex := ImageTexture.create_from_image(image)
	_texture_cache[url] = tex
	return tex
