# Disinfest Inc. · 网页内测构建

`public/` 是预编译的 Godot 网页试玩，仅供访问受控的测试。它不是 macOS 发行版，也不改变 `main` 的桌面渲染配置。

## Cloudflare Pages

1. 进入 Workers & Pages → Create application → Pages → Import an existing Git repository。仅授权 `Nerolithos/Disinfest_Inc.`。
2. 选择部署分支 `web-demo`；Framework preset 选 **None**，Build command **留空**，Build output directory 填 **public**；Root directory 保持仓库根目录。
3. 上线游戏前配置 Cloudflare Access。若作为 production 分支部署，务必覆盖生产 `pages.dev`、正式域名及可能存在的预览地址；只打开 “Enable access policy” 默认仅保护预览，不保护生产地址。先用无痕窗口试 `/`、`/index.wasm` 和相关分片，再发试玩链接。

官方文档：[Git integration](https://developers.cloudflare.com/pages/get-started/git-integration/) · [Access for preview deployments](https://developers.cloudflare.com/pages/configuration/preview-deployments/) · [Pages per-file limits](https://developers.cloudflare.com/pages/platform/limits/#file-size)。

## 为什么有 _worker.js

官方 Godot Web 模板的 WASM 已超过 Pages 单文件 25 MiB 上限。打包器将超限的 WASM / PCK 分成不超过 24 MiB 的文件；`public/_worker.js` 用正确 MIME 类型把它们按顺序串流给浏览器。部署时不要删掉该文件或 `_routes.json`。在本地请用 `npx wrangler pages dev public`，简单的静态 HTTP 文件服务器不会重组分片。


## 本地重新导出

在此分支的**一次性克隆**中执行，避免纹理导入设置影响桌面工作区。先通过 Godot 4.7.2 编辑器安装匹配的官方导出模板；命令中 `godot` 指该版本的编辑器可执行文件。

```sh
python3 tools/web/tune_web_textures.py .
godot --headless --path . --import
raw="$(mktemp -d)"
godot --headless --path . --export-release "Web Demo" "$raw/index.html"
python3 tools/web/prepare_pages.py "$raw" "$raw-pages"
cp -R public/credits "$raw-pages/credits"
npx wrangler pages dev "$raw-pages" --compatibility-date=2026-05-03
```

此分支约 173 MB 未压缩，首次加载需要下载游戏资源和引擎。优先在桌面浏览器内测；本包使用 Compatibility（WebGL 2），不包含 macOS 版的 Forward+ 插画渲染。本试玩为个人非商业发布，背景曲由 Suno 生成。先确认 [素材授权](ASSET_CREDITS.md) 再改变分发范围。

## 0.8.1 Web r2

- 新主界面沿用桌面版雨夜窗景和字标；包含正式存档、独立试玩档、音量设置，以及可切换的插画／原画（游戏中 `F6`）。
- 网页以 1280×720 为渲染目标并保持比例，关闭 MSAA 和场景灯具的动态阴影，手电筒照明保留。楼梯平台出口门在切层前就存在；走过门槛后，遮罩下分帧构建新楼层。
- 试玩最高 10F。击败审计官后可撤离到大堂，不能进 11F；超出范围的旧存档不会被覆盖。
- 浏览器需点击或按键后才启用配乐。优先播放桌面 0.8.1 同款 `bgm1.mp3`（Suno 生成，仅供个人非商业试玩）。原备用曲仅在原曲不可用时启用。
- 冷加载与切层时间因浏览器、显卡和缓存而异。使用独立桌面浏览器，不要嵌入禁用 Pointer Lock 的页面。
- 上线后可访问同域 `/build.json` 看当前是否为 `0.8.1-web-r3`；若返回旧页，请在 Cloudflare 检查部署源分支或使用新版 ZIP。
