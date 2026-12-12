# Disinfest Inc. / Godot 3D 试玩

在 Godot 打开此文件夹的 `project.godot`，按 **F5**。从街边进大厅，在暖光下的前台按 **E** 领工牌，从东侧绿色标牌去 01F。**V** 切换三个视角；第三人称会在墙前收回镜头，战术俯视不会隔墙提前揭开房间。**I / Tab** 打开夜班调查簿，翻阅随身物品、已读终端和本层回执；**Esc** 返回。HUD 会提示下一步，但不会标出钥匙的位置。

- 主角为本仓库根目录提供的 GLB；游戏内资源位于 `assets/characters/standard-avatar.glb`。新骨架动作在本地驱动。撬棍、手枪和手电的掌心位置与手指姿势分别调整；第一人称使用同一角色的蒙皮前臂，而不是悬浮道具。根目录的 VRM 和 GLB 不变。
- 大堂和楼层用了六种额外的开源许可实景道具，见 [ASSET_CREDITS.md](ASSET_CREDITS.md)。GLB 的颜色、法线和粗糙度贴图按原材质保留，碰撞按蓝图的占地预算设置，永久家具加入导航网格烘焙。
- **灯光参考**：[The Dark Mod 的环境底光](https://wiki.thedarkmod.com/index.php?title=Location_Settings)和[局部灯光、阴影](https://wiki.thedarkmod.com/index.php?title=Light_Properties)。这个项目用冷色低底光保持轮廓，再用可见灯具的照明锥形成亮区。前台单独加暖色工作灯，楼梯沿用低亮度绿标；只在少量重点灯启用动态阴影。没有复制参考游戏素材。
- **本机回归**：`bash tests/run_upgrade_qa.sh`。它使用不同应用名的临时项目跑种子、入口交互、角色视角以及门禁测试，不覆盖玩家存档。其他平台可通过 `GODOT_BIN` 指向对应的 Godot 4.7 可执行文件。

## 椅子和投掷道具

- 靠近可坐的椅子按 **E**。喝水约 2.6 秒，放下杯子后仍会坐着；再按 **E** 起身。如果在喝水期间按了 E，会先收好杯子再起身。
- 部分楼层的墙边补给点可拾取手榴弹；**8** 或滚轮选中，左键投出，红灯越闪越快并自动爆炸。C4 保留 **7** 选中、左键布置、落地后 **B** 引爆。
- 两种道具共用橙色爆焰和烟云。实墙可以挡住爆炸；没找到掩体时，范围内的普通敌人和玩家都可能被秒杀。第 10 层审计官使用常规伤害、护盾与阶段判定。

## 梦核楼层更新

- 肩后跟随距离 2.38 m，仍保留近墙避障；走路、跑步、蹲走来自 [Quaternius UAL (CC0)](https://quaternius.com/packs/universalanimationlibrary.html) 的重定向，实测走／跑速度约 3.84／6.35 m/s。见 [AVATAR_MOTION.md](AVATAR_MOTION.md)。
- 标题的「夜班委托」提供三个固定种子试玩入口。后勤按交接簿的相对线索排列五件档案，维护旋转风道让十二间房都通风，异空间用手电找到相互联动的光学盘。走近墙上终端按 **E**，**H** 给分级提示，**Esc** 可先离开；三项都是选做，不替代门禁。详见[夜班委托](docs/LOGISTICS_AND_OPTICAL_PREVIEW.md)。
- 温室草丛、餐厅档口和补给仓标识按现有房间定位。异空间实验室仍然默认断电：手电能照出受潮混凝土、不规则剥落与外露弯曲钢筋、瓷砖和破损顶灯。极少数灯短暂抖动并落下火星，墙上仪器不会主动照亮房间。
- 温室是楼内的伪户外：完整墙面与顶棚共用无接缝的 360° 田园投影，雪花和横向撕裂随机错峰出现在各块屏，不遮挡门洞，草花沿房间侧带长出，中央保留可走空间。电视原片为 Grzegorz Wronkowski 的 [Hausdorf Meadow](https://polyhaven.com/a/hausdorf_meadow)（CC0），本地转为 2048×1024 SDR。植物伪装怪可用手电辨认，濒水回声则按脚步声反应。
- 房间不是随机撒家具：办公工作站、会议桌座、档案/机柜通道、茶水间台面、洗手盆、更衣柜、泳池边就座各有不同编排。使用旋转足迹、局部 BFS 通行带和交互点间距筛选，新增内容不改门禁拓扑。审计官场地不摆高家具，以保留回避与断路器视线。
- 38 个本轮新增的 CC0 模型及署名见 [ASSET_CREDITS.md](ASSET_CREDITS.md)。Sketchfab 核验了有合适许可的候选，但未登录的官方下载口不提供文件，因此不冒用；本轮模型来自 Poly Haven、Innerscene 与 Free Game 3D Assets。桌椅、接待台和打印机按材质合批，原有贴图与三角面保留。
- 轿厢呼叫、配电/存档终端和各类拾取物有新的实景模型或独立识别形态；Lobby 呼叫反馈不绕过东侧门禁规则。Boss 撤离电梯在 Boss 击败后切到可用。

## 人体尺度 / 实体楼梯 / 表情

普通办公室使用 2.10 米的网格、2.84 米的有效层高（原来是 2.50／3.40 米）；洗手间、茶水间、主管房另有尺寸上限。大厅顶压到 5.85 米，保持公共大堂的挑高，温室和审计厅保持区别。家具与角色使用原来的米制，不整体放大。密集楼层一并保护显式门与实际走廊开口的家具净空。

从大厅前台领取工牌，穿过闸机到东侧防火门。**E 只开门**，持 W 实际爬过 16 级楼梯、到达约 2.80 米高的上平台才加载并保存上一层。生成楼层门装在出口房间墙面，缺少外部空间时改为围合的室内楼梯间。下一层通常从配对的楼梯出口进入；Boss 战后选择继续只解除门锁，仍须步行。返回大堂的撤离电梯仍是单独的剧情出口。楼梯用连续碰撞面保证角色移动平稳，画面有实体踏步，但没有逐级脚掌 IK。

表情绑定使用原模型已有的形态键：有不规律眨眼、待机环顾、奔跑后喘息、受击和专注，默认不持续微笑。待机按姿态及手持装备选用 Quaternius 的 CC0 动画，优先级架构参考 UniVRM。见 [AVATAR_MOTION.md](AVATAR_MOTION.md)。

回归命令仍为 `bash tests/run_upgrade_qa.sh`。楼梯专项从实际输入验证关门阻挡、上行平台、物理进层与正确存档。

## Movement and new floor ecologies

- Release sprint and stop to catch breath. Moving or acting interrupts the recovery. On dry ground **Space** triggers the forward burst and grounded sliding tackle. It chooses the initial direction from movement or facing; the pose blends from push-off through heel contact into the step-out. There are no slide-specific trails, flashes or camera shake, and contact does not pause the motion.
- Furnishings are chosen by room role: desks, chairs and screens as a workstation, and privacy/sanitary fixtures as a restroom group. Each group leaves a real route around fixture collision.
- Full flood floors are a seeded ecology separate from the normal shallow pool. The title menu has a fixed seed demo at 09F (77620). Open the intake fire door with **E**. In the flood, use **WASD** to swim, hold **Space** to rise, and hold **C** to dive. Submerged oxygen lasts about 20 seconds from full. Surface to breathe; the oxygen bar appears around the flood. **E** still works on the floor's keys and doors; attacks are not available while swimming.
- Greenhouse wall and roof tiles are both projected meadow/sky. Local plants remain solid scenery. Brief static is staggered per tile so the entire room never flashes at once.

## Scoped equipment

Enter **05F Supply Room** using the start menu for a quick test. Pick up the scoped equipment and its separate ammunition with **E**. Equip it with **6**, hold **left mouse** to scope, and release to fire a single shot and return to the original camera. If its magazine is empty, the release reloads from its own reserve instead of using pistol ammunition. Pausing, taking damage, sliding, or changing equipment cancels the shot. Pistol and scoped equipment have separate avatar/camera recoil pulses.

The bundled model is an original stylized, nonfunctional game prop. [The requested Sketchfab model](https://sketchfab.com/3d-models/cheytac-m200-intervention-sniper-rifle-231bc2d38c4c4cf2bbe882112caa1ba4) requires signing into Sketchfab to obtain it and is **not** included. To replace the appearance later, use a separately obtained, authorized visual asset as a child of an authored `res://assets/models/props/scoped_rifle_visual.tscn` scene. Normalize the visual origin and forward direction against the bundled reference in the editor, then check both hand sockets, the preview pickup, and visual flash location. Keep any required asset attribution. Runtime uses the same in-game equipment, state and inputs with either appearance.

Run the isolated regression with `tests/run_upgrade_qa.sh` from this directory.

## Front desk and first-sighting reaction

- Start a new run at **00F**, approach the reception desk, and press **E**. The clerk uses the new `frontdesk-avatar.glb` skin and its vowel morphs. The visible right-hand card handoff grants the badge and releases the turnstiles; pressing E repeatedly cannot mint another badge. Standard lip cues remain active even if an optional local Mandarin system voice is not available.
- `../frontdesk.glb` is the standalone importable copy. The source `../frontdesk.vrm` was not modified. To rebuild the game asset without changing the source: `python3 src/world/prepare_frontdesk.py ../frontdesk.vrm assets/characters/frontdesk-avatar.glb`. Both GLB copies preserve the source's author and permission metadata.
- On dry ground, stop with an undisguised monster visible in the active camera and no imminent attack. After a brief beat the avatar waves with her left hand, tilts her head and gives a quick smile. Movement, camera input, actions, losing sight and combat interrupt it, and revisiting the same monster does not loop the gesture. Third person shows the expression; first person shows the hand. See [AVATAR_MOTION.md](AVATAR_MOTION.md#first-sighting-greeting) for source and test.

## Street and presentation comfort

The city beyond the walkable street is a rendered, fogged district, not a playable extension. A continuous invisible perimeter and an overlapping foundation keep walking and sprinting inside the modeled block without retracting the camera. The lobby approach and all ground-floor interactions remain unchanged.

In the pause menu, **镜头震动** selects standard, reduced, or off. It adjusts the lateral impact shake, not the underlying action, model animation, sound, or existing recoil pose. It is stored separately from the floor save. On a flooded floor the top-right controls switch to swimming bindings; the previous shallow pool and dry rooms retain their normal controls.
