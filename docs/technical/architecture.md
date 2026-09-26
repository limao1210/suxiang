# 项目架构与开发规范

> Godot 4.7 · GDScript 2.0

## 1. 目录约定

- `assets/`：所有非代码资源（美术、音频、字体）。
- `scenes/`：场景文件 `.tscn`，按「角色 / 关卡 / UI / 道具」归档。
- `scripts/`：脚本 `.gd`，按「autoload / actors / components / systems / resources / utils」归档。
- `docs/`：项目文档。
- 按不同玩法类型进行细分文件夹，例如做一个拼图玩法，可以这么创建 scripts/resources/puzzle

## 2. 命名规范

### 文件与目录
- 场景 `.tscn`、脚本 `.gd`、资源 `.tres`、目录名一律 `snake_case`（如 `player.tscn`、`health_component.gd`）。

### 类名
- `class_name` 使用 `PascalCase`（如 `HealthComponent`、`EnemyData`）。

### 变量与函数
- 变量 / 函数：`snake_case`。
- 私有成员用 `_` 前缀（如 `_current_health`）。
- 常量：`UPPER_SNAKE_CASE`。

### 信号（强制）
- GDScript 信号一律 `snake_case`（如 `health_changed`、`enemy_died`）。
- 信号参数必须显式类型，禁止裸 `Variant`。
- 每个信号用 `##` 文档注释说明用途。

## 3. 静态类型（强制）

- 所有变量、函数参数、返回值都必须显式声明类型，生产代码禁止无类型 `var`。
- 仅当右侧表达式类型明确时使用 `:=` 推断。
- 集合一律使用类型化数组（如 `Array[EnemyData]`）。
- `@export` 属性必须带类型。
- 节点引用在 `_ready()` 里用 `@onready var xxx: Type = $Path` 获取，禁止在玩法逻辑中运行时 `get_node()`。

## 4. 信号与组件化

- 组件向上通信走信号，禁止 `get_parent()` / `owner` 向下调用。
- 跨场景事件统一走 EventBus Autoload。
- 每个组件独立可实例化，`F6` 单独运行不依赖父级上下文。

## 5. Autoload 规范

- 只放真正的全局状态：设置、存档、事件总线、输入映射。
- 禁止在 Autoload 中写玩法逻辑（无法实例化、无法隔离测试）。
- 文件顶部用注释说明用途与生命周期。

## 6. 资源文件（.tscn / .tres）规范

- 场景头部 `[gd_scene load_steps=N format=3]`，资源头部 `[gd_resource ... format=3]`。
- 场景文件中禁止写注释（`;` 或 `#`）。
- 不要手写 UID，交给引擎自动生成。
- 优先用编辑器右键创建资源；改完后在编辑器中验证可正常打开。

## 7. 生命周期

- `_ready()` 用于需要入树的初始化，不在 `_init()` 中做。
- 删除节点用 `queue_free()`，不要直接 `free()`。
- 在 `_exit_tree()` 断开信号，或使用 `CONNECT_ONE_SHOT` 处理一次性连接。
