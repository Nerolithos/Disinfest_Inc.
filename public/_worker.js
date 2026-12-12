const files = {"/index.pck": {"mime": "application/octet-stream", "parts": ["/godot-parts/index.pck-342044e44ea7a3f23025/000.bin", "/godot-parts/index.pck-342044e44ea7a3f23025/001.bin", "/godot-parts/index.pck-342044e44ea7a3f23025/002.bin", "/godot-parts/index.pck-342044e44ea7a3f23025/003.bin", "/godot-parts/index.pck-342044e44ea7a3f23025/004.bin", "/godot-parts/index.pck-342044e44ea7a3f23025/005.bin"]}, "/index.wasm": {"mime": "application/wasm", "parts": ["/godot-parts/index.wasm-fc74679e3b97f7687894/000.bin", "/godot-parts/index.wasm-fc74679e3b97f7687894/001.bin"]}};

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const file = Object.hasOwn(files, url.pathname) ? files[url.pathname] : null;
    if (!file || !["GET", "HEAD"].includes(request.method)) return env.ASSETS.fetch(request);
    const headers = {
      "Content-Type": file.mime,
      "Cache-Control": "no-cache",
      "X-Content-Type-Options": "nosniff",
      "Accept-Ranges": "none",
    };
    if (request.method === "HEAD") return new Response(null, { headers });
    let i = 0;
    let active = null;
    const stream = new ReadableStream({
      async pull(controller) {
        for (;;) {
          if (active) {
            const {done, value} = await active.read();
            if (!done) { controller.enqueue(value); return; }
            active.releaseLock();
            active = null;
          }
          if (i === file.parts.length) { controller.close(); return; }
          const part = await env.ASSETS.fetch(new URL(file.parts[i++], url).toString());
          if (!part.ok || !part.body || part.headers.get("content-type")?.startsWith("text/html")) {
            await part.body?.cancel();
            throw new Error("Missing chunk of " + url.pathname);
          }
          active = part.body.getReader();
        }
      },
      async cancel(reason) { if (active) await active.cancel(reason); },
    });
    return new Response(stream, { headers });
  },
};
