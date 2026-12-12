# Web demo · 网页试玩移植

**Feasibility notes, not a browser build.** Keep the desktop renderer unchanged. Start with a separate single-thread Web preset for desktop browsers, using the matching Godot 4.7.2 export templates and Compatibility (WebGL 2 + WebAssembly).

**First playable route / 首次试玩路线**
Start → street → collect the badge at reception → solve the first office floor → use the stairs → reload the checkpoint. Run on a fixed seed and compare with the same desktop run. Keep later floors out of the first download.

## Before export

- **Rendering.** A five-frame headless Compatibility boot reported unsupported screen-space AA. Disable it for Web. Gate SSAO in StreetAndLobbyScene and FloorBuilder. PracticalLightRig already gates SSR; water_film already handles GL depth. Check lighting, outlines and water on a real browser; a headless boot cannot validate shaders. Avoid relying on the Forward+ normals buffer.
- **Size.** Source assets occupy roughly 168 MB on disk, not a download estimate. Start with smaller copies of the two avatar textures and exclude unrelated rooms. Audit dynamic resource paths (including AudioManager) before trimming. Measure the compressed PCK and WASM separately, cold start and peak memory.
- **Input and sound.** On a direct Start/Resume click, unlock audio and capture the pointer. Pause when lock is lost. Require a fresh click after Escape or focus loss; check inventory and camera recovery. Test the OfficeScore music bus and 3D sound attenuation with Web samples; compare Stream playback if effects are lost. Keep subtitles when speech is unavailable.
- **Save.** Check OS.is_userfs_persistent() and show a session-only warning when unavailable. Test GameState saves and presentation settings across a reload on the same origin, then in private browsing.

## Acceptance / 验收

Serve via localhost HTTP with the correct WASM MIME type. Test Chromium, Firefox and Safari with the console open. Record bytes transferred, time to input, floor transition time, frame pacing and any missing assets. No public hosting until distribution rights have been checked.

[Godot 4.7: Exporting for the Web](https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_web.html)

## Cloudflare deployment / Cloudflare 部署

1. Export the single-thread Compatibility preset to a separate folder as `index.html`. Keep the generated JavaScript, WASM and PCK next to it. Do not upload the Godot project or its original art assets.
2. Test the export via localhost, then deploy only that folder with [Pages Direct Upload](https://developers.cloudflare.com/pages/get-started/direct-upload/). In the dashboard, create a Direct Upload Pages project and upload the contents of `build/web`. For repeat uploads, use `npx wrangler pages deploy ./build/web --project-name <pages-project>` with your actual Pages project name.
3. [Pages limits each asset to 25 MiB](https://developers.cloudflare.com/pages/platform/limits/#file-size). If necessary, trim the first-floor pack and re-export; if an individual WASM or PCK is still too big, serve it from private R2 behind an authenticated same-origin route during testing. A zip upload does not remove the per-file limit.
4. A private GitHub repository does not make the Pages URL private. Use [Cloudflare Access](https://developers.cloudflare.com/pages/configuration/preview-deployments/) for invite-only tests; verify that unauthenticated visitors cannot load either the game page or its packs. Do not make a public build available until the avatar and audio distribution rights are cleared.
