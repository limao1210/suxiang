class_name LoginScene
extends Control

## 注册/登录界面。登录或注册成功后进入主界面。

var _name_input: LineEdit
var _password_input: LineEdit
var _message: Label
var _login_button: Button
var _register_button: Button


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.color = Color(0.13, 0.14, 0.18)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var center := VBoxContainer.new()
	center.name = "CenterBox"
	center.add_theme_constant_override("separation", 12)
	center.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	center.grow_horizontal = Control.GROW_DIRECTION_BOTH
	center.grow_vertical = Control.GROW_DIRECTION_BOTH
	center.custom_minimum_size = Vector2(340, 0)
	add_child(center)

	var title := Label.new()
	title.name = "Title"
	title.text = "拼图游戏"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	center.add_child(title)

	_name_input = LineEdit.new()
	_name_input.name = "NameInput"
	_name_input.placeholder_text = "玩家名（2~20 字符）"
	_name_input.max_length = 20
	center.add_child(_name_input)

	_password_input = LineEdit.new()
	_password_input.name = "PasswordInput"
	_password_input.placeholder_text = "密码（至少 6 位）"
	_password_input.secret = true
	center.add_child(_password_input)

	_login_button = Button.new()
	_login_button.name = "LoginButton"
	_login_button.text = "登录"
	_login_button.pressed.connect(_on_login_pressed)
	center.add_child(_login_button)

	_register_button = Button.new()
	_register_button.name = "RegisterButton"
	_register_button.text = "注册"
	_register_button.pressed.connect(_on_register_pressed)
	center.add_child(_register_button)

	_message = Label.new()
	_message.name = "Message"
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	center.add_child(_message)


func _on_login_pressed() -> void:
	_set_busy(true)
	var res := await PlayerManager.login(_name_input.text.strip_edges(), _password_input.text)
	_set_busy(false)
	if res.get("success", false):
		_go_main_menu()
	else:
		_message.text = str(res.get("message", "登录失败"))


func _on_register_pressed() -> void:
	_set_busy(true)
	var res := await PlayerManager.register(_name_input.text.strip_edges(), _password_input.text)
	_set_busy(false)
	if res.get("success", false):
		_go_main_menu()
	else:
		_message.text = str(res.get("message", "注册失败"))


func _set_busy(busy: bool) -> void:
	_login_button.disabled = busy
	_register_button.disabled = busy
	if busy:
		_message.text = "请求中…"


func _go_main_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/main_menu/main_menu.tscn")
