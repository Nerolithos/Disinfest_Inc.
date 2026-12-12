# Disinfest 游戏配乐

## 前一版：两首原创曲（已停用）
| 游戏位置 | 曲目 | 编曲重点 |
| --- | --- | --- |
| 标题、街道与无敌人的补给区域 | **夜班余波 / Night Service** | 176 BPM 网格上听成 88 BPM，电钢琴与空气感和弦在前、压低后的断拍在后。没有明显落拍高潮。 |
| 有敌人的楼层（包括 Boss） | **楼上有人 / Occupied Floors** | 176 BPM 双倍拍感，低频旋律、错位碎拍和疏密变化；保留同一个四音动机。 |

两首都是无歌词原创录音。共同的四音动机是 C♯–E–G♯–A，用 F♯ 小调和带 #11 的悬置和弦建立同一栋楼的声色。安全区更安静，但不完全明亮；遇敌层增加律动而不加尖锐主奏，给提示音和环境音留空间。没有使用第三方采样、歌曲或录音。

游戏使用 48 kHz 立体声 Ogg Vorbis，各 64 小节 / 87.27 s。持续的和声与房间反射在同一环形时间线上渲染，没有人为淡出到静音。游戏保留原环境声，通过自己的 Music 音量做缓入缓出。

开发过程：尝试通过 [ACE-Step 官方展示](https://huggingface.co/spaces/ACE-Music/Ace-Step-v1.5) 做两首无歌词模型候选，服务返回生成错误，未拿到音频。最终交付由明确编排的音符和鼓点，用本地合成和混音生成，不冒充该模型音频。原始编曲与混音可以重现：

```sh
python3 tools/audio/build_disinfest_score.py /tmp/disinfest-score
ffmpeg -i /tmp/disinfest-score/night_service.wav -c:a libvorbis -q:a 5 night_service.ogg
ffmpeg -i /tmp/disinfest-score/occupied_floors.wav -c:a libvorbis -q:a 5 occupied_floors.ogg
```

生成脚本需要 NumPy；Godot 运行时没有模型、联网或 Python 依赖。

## 当前版本：统一背景音乐

游戏现在使用玩家提供的 Suno 录音（仓库根目录 `bgm1.mov`）作为标题、街道、补给层、有敌楼层和 Boss 的唯一 BGM。以上两首原创曲保留存档，不再调用。跨场景不中断或回放开头；暂停时保留轻度降音量。

`assets/audio/music/bgm1.mp3` 为 48 kHz 立体声，时长约 176.43 秒。只裁掉首尾近静音，接点加 25 ms 淡变并降低 2 dB 留出峰值余量；没有重混或重排。源视频保留未改。来自用户的录音仅在本地使用；公开分发前应核对其 Suno 生成时的使用条款。
