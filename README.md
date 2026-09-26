# suxiang

Godot 4.7 游戏项目基础工程。

## 目录结构

```
suxiang/
├── project.godot          # 引擎配置文件
├── icon.svg               # 项目图标
├── addons/                # 第三方插件 / 编辑器工具
├── assets/                # 所有非代码资源
│   ├── art/               # 美术资源
│   │   ├── sprites/       #   精灵图 / 角色立绘
│   │   ├── textures/      #   贴图 / 纹理
│   │   ├── tilesets/      #   瓦片集
│   │   ├── animations/    #   动画资源
│   │   ├── effects/       #   粒子 / 特效
│   │   ├── shaders/       #   着色器
│   │   └── ui/            #   UI 素材
│   ├── audio/             # 音频资源
│   │   ├── music/         #   背景音乐 BGM
│   │   ├── sfx/           #   音效
│   │   └── voice/         #   语音
│   └── fonts/             # 字体
├── scenes/                # 场景文件 (.tscn)
│   ├── actors/            #   角色 / 实体
│   ├── levels/            #   关卡 / 地图
│   ├── ui/                #   界面
│   └── props/             #   道具 / 物件
├── scripts/               # GDScript 脚本 (.gd)
│   ├── autoload/          #   单例 / 全局 (Autoload)
│   ├── actors/            #   角色脚本
│   ├── components/        #   可复用组件 (Health / Movement ...)
│   ├── systems/           #   系统逻辑
│   ├── resources/         #   自定义 Resource 类
│   └── utils/             #   工具函数
└── docs/                  # 项目文档
    ├── design/            #   设计文档
    ├── technical/         #   技术 / 架构文档
    └── art/               #   美术规范文档
```

## 快速开始

1. 用 Godot 4.7 打开本项目根目录（选择 `project.godot`）。
2. 在编辑器里右键创建场景与脚本时，请按上述目录归档。
3. 更多规范见 `docs/`。

## 文档

- 游戏设计文档模板：[docs/design/GDD.md](docs/design/GDD.md)
- 项目架构与开发规范：[docs/technical/architecture.md](docs/technical/architecture.md)
