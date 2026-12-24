#!/usr/bin/env python3
"""Draws the watch's glass droplet, moon and heart from the app's own Metal shaders.

SwiftUI shaders do not exist on watchOS, so the watch shows frames rendered here from
Haru/UI/Shaders/Shaders.metal: the same glass, light and water as on the iPhone. Run it again after
changing a shader:

    python3 scripts/watch/render.py            # needs Pillow, pillow-heif, node and Playwright's Chromium

It writes HaruWatch/Resources/Art/: water-NN (one strip per fill level, one cell per tilt), moon-NN and
heart-NN. The counts and sizes here are repeated in `Art` in HaruWatch/UI/Art.swift.
"""
import json, math, re, subprocess, sys, tempfile
from pathlib import Path
from PIL import Image
from pillow_heif import register_heif_opener

register_heif_opener()
ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "HaruWatch/Resources/Art"
SCALE = 4                      # supersampling
WATER = dict(levels=41, tilts=range(-18, 19, 2), canvas=300, crop=(46, 4, 254, 296))
MOON = dict(levels=21, canvas=380)
HEART = dict(levels=41, canvas=380)


def glsl() -> str:
    """The Metal file as GLSL ES 3.00: the two differ only in type names and struct literals here."""
    s = (ROOT / "Haru/UI/Shaders/Shaders.metal").read_text()
    s = re.sub(r"#include.*\n|using namespace metal;", "", s)
    s = s.replace("[[ stitchable ]] ", "").replace("static ", "").replace("__attribute__((noinline)) ", "").replace("constant ", "const ")
    for a, b in [("float2x2", "mat2"), ("float3x3", "mat3"), ("half", "float"), ("float2", "vec2"),
                 ("float3", "vec3"), ("float4", "vec4")]:
        s = re.sub(rf"\b{a}\b", b, s)
    s = re.sub(r"\bhalf(\d)\b", r"vec\1", s)
    s = re.sub(r"\b(WaterU|HeartU) u = \{(.*?)\};", r"\1 u = \1(\2);", s)
    return "#version 300 es\nprecision highp float; precision highp int;\n#define WATCH\n" + s


MAIN = """
uniform vec2 uSize; uniform vec3 uUp; uniform float uLevel, uPhase, uFill; uniform int uKind;
out vec4 o;
void main() {
  vec2 p = vec2(gl_FragCoord.x, uSize.y - gl_FragCoord.y);
  if (uKind == 0) o = waterGlass(p, vec4(1.), uSize, uUp, vec2(0.), vec4(0., 0., 20., 0.), uPhase, 0., uLevel);
  else if (uKind == 1) o = moon(p, vec4(1.), uSize, 4., uFill, vec2(0.));
  else o = glassHeart(p, vec4(1.), uSize, 4., uFill, 0., 1.);
}
"""

JS = r"""
const { chromium } = require('playwright'); const fs = require('fs');
(async () => {
  const [, , jobFile, outDir] = process.argv; const job = JSON.parse(fs.readFileSync(jobFile));
  const b = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const page = await b.newPage();
  const err = await page.evaluate(({ fs_ }) => {
    const c = document.createElement('canvas'); window.c = c;
    const gl = window.gl = c.getContext('webgl2', { premultipliedAlpha: true, preserveDrawingBuffer: true });
    const sh = (t, s) => { const x = gl.createShader(t); gl.shaderSource(x, s); gl.compileShader(x);
      if (!gl.getShaderParameter(x, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(x)); return x; };
    const p = window.p = gl.createProgram();
    gl.attachShader(p, sh(gl.VERTEX_SHADER, '#version 300 es\nin vec2 a; void main(){ gl_Position = vec4(a,0.,1.); }'));
    gl.attachShader(p, sh(gl.FRAGMENT_SHADER, fs_)); gl.linkProgram(p); gl.useProgram(p);
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1,-1,3,-1,-1,3]), gl.STATIC_DRAW);
    gl.enableVertexAttribArray(0); gl.vertexAttribPointer(gl.getAttribLocation(p,'a'), 2, gl.FLOAT, false, 0, 0);
  }, { fs_: job.shader });
  for (const f of job.frames) {
    const url = await page.evaluate((f) => {
      c.width = c.height = f.size; gl.viewport(0, 0, f.size, f.size);
      const u = n => gl.getUniformLocation(p, n);
      gl.uniform2f(u('uSize'), f.size, f.size); gl.uniform3f(u('uUp'), ...f.up);
      gl.uniform1f(u('uLevel'), f.level); gl.uniform1f(u('uPhase'), 0.7); gl.uniform1f(u('uFill'), f.fill);
      gl.uniform1i(u('uKind'), f.kind); gl.drawArrays(gl.TRIANGLES, 0, 3); return c.toDataURL('image/png');
    }, f);
    fs.writeFileSync(`${outDir}/${f.name}.png`, Buffer.from(url.split(',')[1], 'base64'));
  }
  await b.close();
})().catch(e => { console.error(e); process.exit(1); });
"""


def surface(fill: float, tilt: float) -> float:
    """Height of the water along `up` for a fill fraction: the same volume count as `Drop.levels`."""
    bottom, top, reach, k = -1.607, 1.527, 1.902, 0.1960
    cols = []
    for j in range(144):
        y = bottom + (j + .5) / 144 * (top - bottom)
        r = math.sqrt(k * (y - bottom) * (top - y) * (reach - y))
        for i in range(88):
            x = ((i + .5) / 88 * 2 - 1) * 1.1
            if abs(x) < r:
                cols.append((-x * math.sin(tilt) + y * math.cos(tilt), math.sqrt(r * r - x * x)))
    cols.sort()
    want, total = max(.006, min(.994, fill)) * sum(v for _, v in cols), 0
    for h, v in cols:
        total += v
        if total >= want:
            return h
    return cols[-1][0]


def main():
    frames = []
    for n in range(WATER["levels"]):
        fill = n / (WATER["levels"] - 1)
        for t, deg in enumerate(WATER["tilts"]):
            a = math.radians(deg)
            # An empty vessel holds no water at all, so its surface sits below the glass.
            level = surface(fill, a) if n else -3
            frames.append(dict(name=f"water-{n:02}-{t}", kind=0, size=WATER["canvas"] * SCALE,
                               up=[-math.sin(a), math.cos(a), 0], level=level, fill=0))
    for kind, name, spec in [(1, "moon", MOON), (2, "heart", HEART)]:
        for n in range(spec["levels"]):
            fill = n / (spec["levels"] - 1)
            frames.append(dict(name=f"{name}-{n:02}", kind=kind, size=spec["canvas"] * SCALE, up=[0, 1, 0],
                               level=0, fill=max(.02 if kind == 1 else .06, fill)))
    if "--quick" in sys.argv:
        frames = [f for f in frames if re.search(r"-(00|08|28|29|40|14|20)(-|$)", f["name"])]
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        js = Path(tmp, "render.js")
        js.write_text(JS)
        shader, workers, running = glsl() + MAIN, 3, []
        for w in range(workers):
            job = Path(tmp, f"job{w}.json")
            job.write_text(json.dumps(dict(shader=shader, frames=frames[w::workers])))
            running.append(subprocess.Popen(["node", str(js), str(job), tmp]))
        if any([r.wait() for r in running]):
            sys.exit("rendering failed")

        def load(name, canvas):
            # Averaged while premultiplied, so the glass keeps a clean edge.
            im = Image.open(Path(tmp, name + ".png")).convert("RGBA").convert("RGBa")
            return im.resize((canvas, canvas), Image.LANCZOS).convert("RGBA")

        def save(im, name):
            # HEIC, not WebP: watchOS cannot decode WebP.
            im.save(OUT / f"{name}.heic", quality=70 if name.startswith("water") else 75)

        for n in range(WATER["levels"]):
            if not Path(tmp, f"water-{n:02}-0.png").exists():
                continue
            x0, y0, x1, y1 = WATER["crop"]
            strip = Image.new("RGBA", ((x1 - x0) * len(WATER["tilts"]), y1 - y0))
            for t in range(len(WATER["tilts"])):
                strip.paste(load(f"water-{n:02}-{t}", WATER["canvas"]).crop(WATER["crop"]), ((x1 - x0) * t, 0))
            save(strip, f"water-{n:02}")
        for f in frames:
            if f["kind"]:
                save(load(f["name"], MOON["canvas"]), f["name"])


if __name__ == "__main__":
    main()
