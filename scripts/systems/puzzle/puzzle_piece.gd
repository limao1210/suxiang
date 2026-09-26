class_name PuzzlePiece
extends TextureRect

## 与另一块碎片请求交换位置（由 PuzzleGame 控制器统一处理）。
## [param from_piece] 被拖起的碎片，[param to_piece] 被放下的目标碎片。
signal swap_requested(from_piece: PuzzlePiece, to_piece: PuzzlePiece)

## 碎片的正确目标槽位索引（0 ~ grid_size^2 - 1），即它在原图中的位置。
var correct_index: int = 0

## 碎片当前所处的槽位索引。
var current_slot: int = 0

## 是否已归位并被锁定（锁定后不可拖动、不可被交换）。
var is_locked: bool = false

var _grid_size: int = 3
var _piece_size: float = 0.0


## 初始化碎片：设置正确索引、裁切贴图、显示尺寸与行列数。
func setup(index: int, texture_region: AtlasTexture, piece_size: float, grid_size: int) -> void:
	correct_index = index
	current_slot = index
	texture = texture_region
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	_piece_size = piece_size
	_grid_size = grid_size
	custom_minimum_size = Vector2(piece_size, piece_size)
	size = Vector2(piece_size, piece_size)
	apply_position()


## 根据 current_slot 更新自身在父容器中的位置。
func apply_position() -> void:
	var col: int = current_slot % _grid_size
	var row: int = current_slot / _grid_size
	position = Vector2(col * _piece_size, row * _piece_size)


## 设置锁定状态：归位时变暗锁定，未归位时恢复正常亮度。
func set_locked(locked: bool) -> void:
	is_locked = locked
	modulate = Color(0.55, 0.55, 0.55, 1.0) if locked else Color.WHITE


## 恢复完整亮度（拼图完成时使用）。
func restore_brightness() -> void:
	modulate = Color.WHITE


## 开始拖动：仅未锁定碎片可拖动，返回自身作为拖拽数据。
func _get_drag_data(_at_position: Vector2) -> Variant:
	if is_locked:
		return null
	var preview := TextureRect.new()
	preview.texture = texture
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.custom_minimum_size = Vector2(_piece_size, _piece_size) * 0.85
	preview.modulate = Color(1.0, 1.0, 1.0, 0.8)
	set_drag_preview(preview)
	return self


## 判断是否可放下：目标是另一块且双方都未锁定。
func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	var other := data as PuzzlePiece
	if other == null or other == self:
		return false
	return not other.is_locked and not is_locked


## 放下时发出交换请求，由控制器执行交换。
func _drop_data(_at_position: Vector2, data: Variant) -> void:
	var other := data as PuzzlePiece
	if other == null or other == self:
		return
	swap_requested.emit(other, self)
