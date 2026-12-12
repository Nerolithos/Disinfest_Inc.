#!/usr/bin/env python3
"""Copy a Godot Web export to a new Cloudflare Pages upload folder."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil

LIMIT = 25 * 1024**2
CHUNK = 24 * 1024**2
MIMES = {".wasm": "application/wasm", ".pck": "application/octet-stream"}

WORKER = """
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
"""

def prepare(src: Path, out: Path) -> None:
    src, out = src.resolve(), out.resolve()
    if out.exists() or src in out.parents:
        raise ValueError("Choose a new output directory outside the export folder.")
    entries = sorted(src.iterdir())
    if any(p.is_symlink() or not p.is_file() for p in entries):
        raise ValueError("Pass only the flat Godot export folder, without symlinks or subfolders.")
    if not {"index.html", "index.js", "index.wasm", "index.pck"} <= {p.name for p in entries}:
        raise ValueError("Export as index.html and keep all Godot companion files in the folder.")
    if {"_worker.js", "_routes.json"} & {p.name for p in entries}:
        raise ValueError("Input must contain the untouched Godot export.")
    for p in entries:
        if p.stat().st_size > LIMIT and p.name not in {"index.wasm", "index.pck"}:
            raise ValueError(f"{p.name} exceeds the 25 MiB per-asset limit.")
    out.mkdir(parents=True)
    files = {}
    for p in entries:
        if p.stat().st_size <= LIMIT:
            shutil.copyfile(p, out / p.name)
            continue
        with p.open("rb") as f:
            token = hashlib.file_digest(f, "sha256").hexdigest()[:20]
        directory = out / "godot-parts" / (p.name + "-" + token)
        directory.mkdir(parents=True)
        parts = []
        with p.open("rb") as f:
            while data := f.read(CHUNK):
                dest = directory / f"{len(parts):03}.bin"
                dest.write_bytes(data)
                parts.append("/" + dest.relative_to(out).as_posix())
        files["/" + p.name] = {"mime": MIMES[p.suffix], "parts": parts}
        print(f"{p.name}: {p.stat().st_size:,} bytes → {len(parts)} static assets.")
    if files:
        routes = {"version": 1, "include": list(files), "exclude": []}
        (out / "_routes.json").write_text(json.dumps(routes) + "\n")
        (out / "_worker.js").write_text("const files = " + json.dumps(files) + ";\n" + WORKER)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("export_folder", type=Path)
    parser.add_argument("output_folder", type=Path)
    args = parser.parse_args()
    prepare(args.export_folder, args.output_folder)
