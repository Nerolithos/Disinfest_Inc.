# 怪物音效 / Creature foley

原有怪物的在场、预警和阶段音效是本项目原创合成，不包含第三方采样；观测者的低笑由声门振荡、共振峰与气流噪声合成，未模仿特定真人。此次新增的受击声则使用下列可再分发实录。

| 异常 | 声音设计 |
| --- | --- |
| 复写审查员 | 石墨纸擦动、短促复写机与干薄纸撕响 |
| 吊顶听客（蜘蛛） | 不规则口器咔哒，抬身时从高处传来；准备冲刺时变成更紧的四下 |
| 文件柜拟态 | 木抽屉顿挫、弹簧与压抑的吞咽 |
| 泣面观测者 | 玩家实际背向并持续短暂片刻时发出低笑，回头或墙面遮挡会止息；偏头不算背向 |
| 叶客 | 湿叶摩擦夹细枝折响，植物伪装时不循环暴露 |
| 回水客 | 不同水泡的上扬尾音，警戒时带低处的冒泡气流 |
| 审计官 | 低频室压与金属边模；冲击圈、力场阶段均有独立提示 |

源脚本：`assets/audio/creatures/_generate.py`（Python 标准库、固定种子，游戏无需 Python）。37 个在场/预警 WAV，32 kHz / 16-bit / 单声道。每类三种间歇性声音、两种短预警，审计官有额外两种阶段音。运行时每只怪物使用一个跟随实体的原生 Godot 三维声源；距离、射线遮挡、变奏与冷却独立于配乐。普通在场声最多两路同时出现，战斗预警有优先权。

回归测试：`godot --headless --path . --fixed-fps 60 -s res://tests/enemy_audio_test.gd`。去掉 `--headless` 和 `--fixed-fps 60` 可以在真实窗口验证音频总线采样。

## 受击声 / Recorded creature impacts

各原作者的 Freesound 作品页标明 [CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/)，允许复制、修改和随仓库再分发。这里使用作品页提供的公开 HQ 预览进行裁剪，不需要账号或游戏运行时下载。保留作者名字和来源，便于核对。下面的本地名是可选的离线复现脚本所需输入名，仓库只带已剪辑的最终 14 个 WAV。

| 脚本输入 | 作品、作者与实录来源 |
| --- | --- |
| `cloth.mp3` | [Hand Slap on Sweater](https://freesound.org/people/oscaraudiogeek/sounds/333516/)，oscaraudiogeek；隔毛衣拍枕垫 |
| `wood.mp3` | [drop06.wav](https://freesound.org/people/newagesoup/sounds/339364/)，newagesoup；木质物体的敲击声 |
| `metal.mp3` | [Knuckles Hitting a Metal Box](https://freesound.org/people/bassimat/sounds/863059/)，bassimat；用指关节敲金属箱 |
| `wet.mp3` | [Slime 4.wav](https://freesound.org/people/Archos/sounds/433824/)，Archos；挤压橡胶减压球 |
| `water.mp3` | [squelching.mp3](https://freesound.org/people/tiddles451/sounds/547446/)，tiddles451；将水浸海绵挤入玻璃杯 |
| `grunt1.mp3` | [Voice_AdultMale_PainGrunts_13.wav](https://freesound.org/people/MrFossy/sounds/547192/)，MrFossy；真人拟声表演 |
| `grunt2.mp3` | [Voice_AdultMale_PainGrunts_01.wav](https://freesound.org/people/MrFossy/sounds/547203/)，MrFossy；真人拟声表演 |

各族受击材质组合不同：蜘蛛是短硬甲壳，文件柜是木面和金属扣，叶客是湿枝和衣料，回水客是湿闷击，观测者、审查员和审计官另混入不同份量、速度的真人短闷哼。修改：下混为单声道、裁剪、滤波、变速、叠层、淡变和峰值控制。不使用合成声替代这些受击录音，也未替换现有怪物预警、声音总线或配乐。

游戏内只有实际减少 HP 才发出受击声，不因挥空、无效药伤、脚本击败或打在阶段血量保护上而触发。每只怪物最短间隔约 0.28 秒，最多三路受击声同时响（额外声部逐个降增益），远距离截止，墙后衰减；与攻击预警使用不同的三维播放节点，击杀时不吞掉最后一下的声音。

复现剪辑：`python3 assets/audio/creatures/impact/_edit_recordings.py /path/to/cc0_previews`（仅此离线步骤需 FFmpeg）。回归：`godot --headless --path . --fixed-fps 60 -s res://tests/enemy_impact_test.gd`，原生音频总线测试需去掉 `--headless` 与 `--fixed-fps 60`。
