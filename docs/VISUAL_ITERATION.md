# 夜班美术回归：同一镜头比较

进入 game 目录操作。建议复制整个游戏到临时目录，并在副本中单独设置 project.godot 的 application/config/name，避免测试碰到常用的 user:// 数据。以下以 macOS 的 Godot 4.7.2 为例，测试将在前台启动真实渲染窗口，忽略键盘、鼠标和手柄输入。

```sh
godot=/Applications/Godot.app/Contents/MacOS/Godot
"$godot" --headless --editor --import --path .
"$godot" --path . --resolution 960x600 --rendering-driver metal --disable-vsync --fixed-fps 60 \
  -s res://tests/visual_tour.gd -- --tour-dir=/tmp/disinfest-review --tour-samples=30
"$godot" --path . --fixed-fps 60 -s res://tests/lighting_rig_test.gd
mkdir -p /tmp/disinfest-motion
"$godot" --path . --resolution 768x640 --fixed-fps 60 \
  -s res://tests/check_avatar_inertia.gd -- --proof=/tmp/disinfest-motion
```

- 使用真实主场景、固定种子 20261210，指定每层主题，隐藏 HUD 并停用敌人移动，不是随机游玩或完整通关。输出目录限 /tmp 下。可选参数 `--tour-themes=ENTRY,OFFICE,SURREAL`。在 16 张 PNG 和 tour.json 中比较同名机位，先核对 camera、mode、size；任何一个不同都不要当作同机位对比。
- 日常检查包括第三人称、第一人称与俯视切面，水处理、淹水、全黑层开关手电，以及大堂、补给、温室、后勤、维护、餐厅、机房、审计官大厅。若实机暂停、相机错误、缺乏可见细节或开灯未改变亮度，脚本以非零退出。俯视下高处装饰与建筑一起剖切。
- 现场调优优先级：减少白衬衣和桌面过曝；灯光落在灯具下而非墙面硬圆斑；前台细格与室内导视按尺度制作，房间小件合并绘制，不引入碰撞。脚底补影仅按有支撑地面和足部高度计算；抬脚时淡出。角色的落脚、转向和刹停详见 AVATAR_MOTION.md。
- Forward+ 抛光表面使用屏幕空间反射，透明水面单独沿视空间深度短步追踪；画面外和被遮挡的信息无法恢复。俯视、低反射房间和全黑层避免额外全屏反射。非硬件光线追踪或路径追踪。地板附近最多选两盏近场灯投射实时阴影，保留切换余量，避免边走边跳灯。
- 本次 M1 Pro Metal 3.2、960×600、固定模拟步长、关垂直同步，两版依次独立采集。16 个机位矩阵均一致，开灯前后画面平均亮度 0.0110→0.0779。每机位预热后记录 30 次实际 post-draw 间隔，16 个机位各自中位数的中位数为 2.33→2.66 ms；水处理机位 2.41→3.39 ms。这个增量是画质代价，不是 GPU 单项时间、实际游玩帧率或全分辨率性能承诺。
