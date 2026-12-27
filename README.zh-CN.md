# Disinfest Inc.

[English](README.md) · **简体中文**　/　[实机演示 · 29 秒，无声 MP4](docs/media/night-shift.mp4)

前台递给你一张工牌。楼上有人在日光灯下种了一整片草原。每隔几秒，天空就会丢一次信号。

![夜班场景巡览：档案室、办公区与室内温室](docs/media/night-tour.gif)

*实机片段与引擎画面定帧混剪。[温室原图](docs/media/greenhouse.png)。*

**Disinfest Inc.** 是一款单人生存恐怖游戏。写字楼的每一层都由程序生成。找到门禁卡，推开防火门，沿楼梯继续往上走。顺便记一下，刚才是哪只文件柜在呼吸。

## 夜班须知

- **回头看一眼。** 有东西被你盯着就不动了。还有东西趴在吊顶里听脚步。要不要跑，先想清楚。
- **留意指示牌。** 办公室淹水后，到出口最近的路未必能一口气游完。找亮着的 *AIR POCKET* 标志，那里能换气。
- **有空就绕点路。** 给档案排序，接通风道，或是调整一组彼此联动的镜子。[实机演示](docs/media/night-shift.mp4)录自较早的开发版，展示了三种谜题，含少量提示。
- **记住楼层。** 五楼可以歇脚补给。十楼，审计官在等你。

| 大堂前台 | 机房 |
|:---:|:---:|
| ![暖灯下的前台](docs/media/lobby.png) | ![走线架下的机柜](docs/media/datacenter.png) |
| **餐厅后厨** | **淹水办公层** |
| ![第一人称视角下的厨房备餐台](docs/media/kitchen.png) | ![游向换气区](docs/media/submerged.png) |

*截图来自 macOS 0.8.1 独立预览版，已开启插画渲染。源码启动后进入开发菜单；macOS 打包版带独立标题界面和三渲二插画模式，见 [macOS 打包说明](docs/macos-build.md)。*

## 从源码启动

目前是**开发中的试玩原型**，游戏内文字为中文。使用 [Godot 4.7 标准版](https://godotengine.org/download/archive/)（macOS 上使用 4.7.2 测试），导入 [project.godot](project.godot)。等资源导入完成，按 **F5** 运行。选择新游戏，从楼下街边开始。

如果命令行能直接调用 Godot，也可以在仓库根目录执行：

```sh
godot --headless --path . --import
godot --path .
```

| 按键 | 动作 |
|---|---|
| WASD · 鼠标 · Shift | 移动、转动视角、奔跑 |
| E · F · I | 交互、开关手电筒、打开背包 |
| 空格 | 静止时招手，移动时滑铲，靠近低矮家具时翻越 |
| 水中空格 / C | 上浮 / 下潜 |
| F6 | 切换三渲二插画渲染 |
| V | 切换第一人称、背后跟随、俯视 |
| 解谜时 H · Z · R · Enter | 提示、撤销、复原、核验 |

## 大楼内部

| 系统 | 技术实现 |
|---|---|
| 运行环境 | Godot 4.7 · GDScript · [Main.tscn](scenes/Main.tscn) |
| [楼层生成](src/pcg/) | 种子、楼层号和生成器版本决定布局。家具摆放与怪物遭遇各用独立随机序列。 |
| [渲染](shaders/) | Forward+ · Godot 着色器 · glTF/GLB 模型 |
| [角色](AVATAR_MOTION.md) | 骨骼动画与程序化姿态修正 |
| [声音](docs/ENEMY_AUDIO_CREDITS.md) | 怪物方位声、按地面材质切换的脚步声与真人录音 |

导入后，可单独运行[谜题逻辑测试](tests/night_shift_logic_test.gd)：

```sh
godot --headless --path . --script res://tests/night_shift_logic_test.gd
```

### 素材与授权

[美术资源](ASSET_CREDITS.md) · [动作](AVATAR_MOTION.md) · [主角音效](docs/PLAYER_AUDIO_CREDITS.md) · [门声](docs/DOOR_AUDIO_CREDITS.md) · [怪物音效](docs/ENEMY_AUDIO_CREDITS.md)

当前仅供内部试玩，项目整体未授予开源许可。第三方素材分别遵循各自的授权条款，请勿转发安装包或演示素材。
