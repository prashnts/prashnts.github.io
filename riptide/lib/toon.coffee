# toon: an outlined, flat-tone WebGL2 renderer. The scene is drawn once into colour + (part id, normal) + depth;
# a post pass outlines where the part, the depth or the facing changes, smooths with ss x ss samples, and casts a
# soft ground shadow. Orthographic camera {at, yaw, pitch, zoom (half height, mm), hide, cf}: hide: some of the scene
# is left out (whole parts, never cut open: the scene knows which); cf (0..1) fades them out, drawing the view
# without them under the whole one.
#
#   toon = new Toon gl; toon.resize cw, ch, ss
#   toon.frame cam, size, scene, ground   ->   scene(toon, without) draws with toon.draw(d, model) and toon.clear(fn)

{IDENT, add, scale, unit, M4, basis} = require 'vec'
{compile} = require 'glmesh'

GRAIN = 0                                       # grain: off (0.008 was too busy: it moves every frame); toon.grain to change it
GEO_VS = '''#version 300 es
layout(location=0) in vec3 aPos;
layout(location=1) in vec3 aNor;
layout(location=2) in vec3 aCol;
layout(location=3) in float aPart;
layout(location=4) in vec2 aExtra;
uniform mat4 uVP, uModel;
uniform float uBias;
out vec3 vNor, vCol, vW, vO;
flat out float vPart, vFx;
void main() {
  vW = (uModel * vec4(aPos, 1.0)).xyz;
  gl_Position = uVP * vec4(vW, 1.0);
  gl_Position.z -= aExtra.x * uBias * gl_Position.w;   // small parts win coplanar faces: no flicker
  vO = aPos;
  vNor = mat3(uModel) * aNor;
  vCol = aCol;
  vPart = aPart;
  vFx = aExtra.y;
}'''

GEO_FS = '''#version 300 es
precision highp float;
in vec3 vNor, vCol, vW, vO;
flat in float vPart, vFx;
uniform vec4 uCut;                                 // keeps what has dot(uCut.xyz, p) + uCut.w >= 0 (cut())
uniform vec3 uLight, uFill, uView;
uniform mat3 uViewRot;
uniform float uHi, uHiAmt, uAlpha;
uniform vec3 uHiCol;
uniform bool uProbe;
uniform vec3 uLamp[5];
uniform vec3 uShine;                               // the light sanded metal shines in, a point
layout(location=0) out vec4 oCol;
layout(location=1) out vec4 oInfo;
float hash(vec2 p) {
  p = fract(p * vec2(0.4438, 0.4414));
  p += dot(p, p.yx + 19.19);
  return fract((p.x + p.y) * p.x * 7.13);
}
float scratch(vec2 p, float a, float w, float len) {   // fine lines along the angle a, w wide, about len long, each
  vec2 q = vec2(p.x * cos(a) + p.y * sin(a), (p.y * cos(a) - p.x * sin(a)) / w);   // lighter or darker (-1..1);
  float row = floor(q.y);                             // gone where they are finer than a pixel (no shimmer)
  float v = hash(vec2(floor(q.x / len + 9.0 * hash(vec2(row, 3.0))), row)) * 2.0 - 1.0;
  return v * (1.0 - smoothstep(0.45, 1.3, fwidth(q.y)));
}
vec3 sanded(vec3 c, vec3 n, vec2 p, float k) {     // copper sanded one way, then across: its shine is two wide soft bars,
  vec2 s = vec2(0.6 * scratch(p, 0.62, 0.14, 7.0) + 0.6 * scratch(p, 0.68, 0.42, 19.0),    // square to the scratches,
                0.6 * scratch(p, -0.66, 0.14, 7.0) + 0.6 * scratch(p, -0.72, 0.42, 19.0));  // barely broken up by them: a satin, not lines
  vec3 h = normalize(normalize(uShine - vW) - uView);
  float a = dot(h, vec3(0.80, 0.60, 0.0)) + 0.012 * s.x;
  float b = dot(h, vec3(0.78, -0.62, 0.0)) + 0.012 * s.y;
  float bars = exp(-a * a * 45.0) + exp(-b * b * 45.0);
  float lobe = pow(abs(dot(n, h)), 24.0);
  float worn = sin(p.x * 0.31 + 1.7 * sin(p.y * 0.23)) * sin(p.y * 0.37 + 1.3 * sin(p.x * 0.17));   // not even
  c *= 1.0 + k * (0.014 * (s.x + s.y) + 0.02 * worn);
  return c + k * vec3(0.15, 0.135, 0.115) * lobe * bars * (0.8 + 0.1 * (s.x + s.y));
}
void main() {
  if (dot(uCut.xyz, vW) + uCut.w < 0.0) discard;
  vec3 n = normalize(vNor);
  if (dot(n, uView) > 0.0) n = -n;                 // two-sided: the side we see
  float key = max(dot(n, -uLight), 0.0);
  float fill = max(dot(n, -uFill), 0.0);
  float sky = 0.5 + 0.5 * n.z;                     // faces looking up catch the room's light
  float l = 0.36 + 0.44 * key + 0.12 * fill + 0.16 * sky;
  l = mix(l, floor(l * 6.0 + 0.5) / 6.0, 0.35);   // soft steps: drawn, not photographed
  float rim = 1.0 - 0.16 * pow(1.0 - abs(dot(n, uView)), 2.0);   // round things turn away gently
  vec3 c = mix(vCol, vec3(1.0), 0.05) * l * rim;
  float tone = l * rim;
  if (vFx > 0.5 && vFx < 1.5) c = vCol;                                   // glows
  if (vFx > 7.5) c = sanded(c, n, vO.xy, vFx > 8.5 ? 0.6 : 1.0);           // sanded copper (9: less, etched since)
  else if (vFx > 1.5) c = mix(vCol * tone, uLamp[int(vFx - 1.5)], 0.85);       // lit by lamp k (effect 2 + k)
  if (abs(vPart - uHi) < 0.5) c = mix(c, uHiCol, uHiAmt);
  oCol = vec4(c, uAlpha);
  vec3 nv = uViewRot * n;
  oInfo = vec4(mod(vPart, 256.0) / 255.0, floor(vPart / 256.0) / 255.0, nv.xy * 0.5 + 0.5);
  if (uProbe) oInfo = vec4(mod(vPart, 256.0), mod(floor(vPart / 256.0), 256.0), floor(vPart / 65536.0), 255.0) / 255.0;
}'''

POST_VS = '''#version 300 es
const vec2 P[3] = vec2[3](vec2(-1.0, -1.0), vec2(3.0, -1.0), vec2(-1.0, 3.0));
out vec2 vUv;
void main() { vUv = P[gl_VertexID] * 0.5 + 0.5; gl_Position = vec4(P[gl_VertexID], 0.0, 1.0); }'''

POST_FS = '''#version 300 es
precision highp float;
in vec2 vUv;
uniform sampler2D uCol, uInfo, uDepth;
uniform vec2 uPx;                                  // one framebuffer pixel in uv
uniform float uW;                                  // outline half-width, framebuffer pixels
uniform float uFar;
uniform float uStep;                               // a depth step that counts as an outline, mm
uniform float uMm;                                 // mm per framebuffer pixel
uniform vec3 uEye, uDir, uRight, uUp, uGround;
uniform int uSS;
uniform vec2 uShadow;
uniform float uMix;
uniform float uGrain;                              // film grain: how strong (0: none), a grain's size in canvas
uniform float uGrainPx;                            // pixels, and a seed that moves it every frame
uniform float uSeed;
out vec4 oCol;
float hash(vec2 p) {
  p = fract(p * vec2(443.897, 441.423));
  p += dot(p, p.yx + 19.19);
  return fract((p.x + p.y) * p.x);
}
float edgeAt(vec2 uv) {
  vec4 i0 = texture(uInfo, uv);
  float d0 = texture(uDepth, uv).r;
  vec3 n0 = vec3(i0.zw * 2.0 - 1.0, 0.0);
  n0.z = sqrt(max(0.0, 1.0 - dot(n0.xy, n0.xy)));
  float e = 0.0;
  float slope = length(n0.xy) / max(n0.z, 0.08);   // a face seen at a slant deepens from pixel to pixel on its own
  float allow = uStep + slope * uW * uMm * 1.3;
  for (int k = 0; k < 4; k++) {
    vec2 o = (k == 0 ? vec2(1, 0) : k == 1 ? vec2(-1, 0) : k == 2 ? vec2(0, 1) : vec2(0, -1)) * uPx * uW;
    vec4 i1 = texture(uInfo, uv + o);
    float d1 = texture(uDepth, uv + o).r;
    if (d0 > 0.9999 && d1 > 0.9999) continue;
    if (distance(i0.xy, i1.xy) > 0.001) e = 1.0;                       // another part
    if (abs(d0 - d1) * uFar > allow) e = 1.0;                           // a step in depth
    vec3 n1 = vec3(i1.zw * 2.0 - 1.0, 0.0);
    n1.z = sqrt(max(0.0, 1.0 - dot(n1.xy, n1.xy)));
    if (dot(n0, n1) < 0.8) e = max(e, 0.55);                            // a crease: lighter
  }
  return e;
}
vec4 shadowAt(vec2 uv) {
  vec2 ndc = uv * 2.0 - 1.0;
  vec3 o = uEye + uRight * ndc.x + uUp * ndc.y;                       // orthographic: parallel rays
  if (abs(uDir.z) < 1e-4) return vec4(0.0);
  float t = (uGround.z - o.z) / uDir.z;
  vec2 p = (o + uDir * t).xy - uGround.xy;
  float d = length(p / uShadow);
  return vec4(0.16, 0.18, 0.28, 0.17 * (1.0 - smoothstep(0.55, 1.05, d)));
}
void main() {
  vec4 acc = vec4(0.0);
  int n = uSS * uSS;
  for (int k = 0; k < 4; k++) {                                        // ss x ss samples: smooth lines
    if (k >= n) break;
    vec2 uv = vUv + (vec2(k % uSS, k / uSS) - 0.5 * float(uSS - 1)) * uPx;
    vec4 s = texture(uCol, uv);
    float ek = edgeAt(uv);
    vec3 ink = s.a > 0.0 ? s.rgb * 0.3 : vec3(0.16, 0.18, 0.26);
    vec4 c = vec4(mix(s.rgb, ink, ek), max(s.a, ek));
    if (c.a < 0.01) c = shadowAt(uv);
    acc += vec4(c.rgb * c.a, c.a);
  }
  vec4 c = acc.a > 0.0 ? vec4(acc.rgb / acc.a, acc.a / float(n) * uMix) : vec4(0.0);
  if (uGrain > 0.0) {                                                  // grain: the machine a shade lighter or darker,
    float g = hash(floor(gl_FragCoord.xy / uGrainPx) + uSeed) - 0.5;   // and faint specks on the page round it
    c.rgb = clamp(c.rgb + g * uGrain, 0.0, 1.0);
    float sa = abs(g) * uGrain * 1.1 * uMix;
    float oa = c.a + sa * (1.0 - c.a);
    c = oa > 0.0 ? vec4((c.rgb * c.a + vec3(step(0.0, g)) * sa * (1.0 - c.a)) / oa, oa) : vec4(0.0);
  }
  oCol = c;
}'''

class Toon
  constructor: (@gl, opts = {}) ->
    @probing = opts.probe or false              # part ids as exact colours (tooling: which parts are seen)
    @light = opts.light or unit [-0.3, -0.6, -1]   # the key light's direction (where it goes)
    @fill = opts.fill or unit [-0.5, 0.7, -0.3]
    @lamps = new Float32Array 15                # the colours of lamps 0..4 (effect 2 + k)
    @hi = {part: -1, col: [1, 0.85, 0.3], amt: 0.45}   # one part tinted (inspection, a sensor feeling)
    @shine = [0, 0, 0]                          # what sanded metal lies round (effects 8, 9): it shines there
    @geo = compile @gl, GEO_VS, GEO_FS
    @post = compile @gl, POST_VS, POST_FS

  resize: (@cw, @ch, @ss) ->                     # canvas pixels, supersampling
    gl = @gl
    @fw = @cw * @ss
    @fh = @ch * @ss
    for t in [@tCol, @tInfo, @tDepth] when t
      gl.deleteTexture t
    tex = (internal, format, type, filter) =>
      t = gl.createTexture()
      gl.bindTexture gl.TEXTURE_2D, t
      gl.texImage2D gl.TEXTURE_2D, 0, internal, @fw, @fh, 0, format, type, null
      gl.texParameteri gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, filter
      gl.texParameteri gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, filter
      gl.texParameteri gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE
      gl.texParameteri gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE
      t
    @tCol = tex gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, gl.LINEAR
    @tInfo = tex gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE, gl.NEAREST
    @tDepth = tex gl.DEPTH_COMPONENT24, gl.DEPTH_COMPONENT, gl.UNSIGNED_INT, gl.NEAREST
    @fbo ?= gl.createFramebuffer()
    gl.bindFramebuffer gl.FRAMEBUFFER, @fbo
    gl.framebufferTexture2D gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, @tCol, 0
    gl.framebufferTexture2D gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT1, gl.TEXTURE_2D, @tInfo, 0
    gl.framebufferTexture2D gl.FRAMEBUFFER, gl.DEPTH_ATTACHMENT, gl.TEXTURE_2D, @tDepth, 0
    gl.drawBuffers [gl.COLOR_ATTACHMENT0, gl.COLOR_ATTACHMENT1]
    gl.bindFramebuffer gl.FRAMEBUFFER, null

  # the whole frame; ground = {at: [x, y, z], r: [rx, ry]}: the shadow's ellipse on the floor (or null)
  frame: (cam, size, scene, ground) ->
    @seed = ((@seed or 0) + 1) % 4096           # the grain moves every frame
    cf = if cam.hide then (cam.cf ? 1) else 0
    if 0.002 < cf < 0.998
      @pass cam, size, true, scene, ground, 1
      @pass cam, size, false, scene, ground, 1 - cf
    else
      @pass cam, size, cf >= 0.998, scene, ground, 1
    return

  pass: (cam, size, without, scene, ground, mix) ->  # mix < 1: drawn over what the canvas has, that much
    gl = @gl
    {dir, right, up} = basis cam.yaw, cam.pitch
    @dir = dir
    eye = add cam.at, scale(dir, size * 2)
    far = size * 4
    near = 1
    view = M4.lookAt eye, cam.at, [0, 0, 1]
    aspect = @cw / @ch
    vp = M4.mul M4.ortho(cam.zoom * aspect, cam.zoom, near, far), view

    gl.bindFramebuffer gl.FRAMEBUFFER, @fbo
    gl.viewport 0, 0, @fw, @fh
    gl.drawBuffers [gl.COLOR_ATTACHMENT0, gl.COLOR_ATTACHMENT1]
    gl.clearBufferfv gl.COLOR, 0, [0, 0, 0, 0]
    gl.clearBufferfv gl.COLOR, 1, (if @probing then [0, 0, 0, 0] else [1, 1, 0.5, 0.5])
    gl.clearBufferfi gl.DEPTH_STENCIL, 0, 1, 0
    gl.enable gl.DEPTH_TEST
    gl.useProgram @geo.prog
    u = @geo.u
    gl.uniformMatrix4fv u.uVP, false, vp
    gl.uniform3fv u.uLight, @light
    gl.uniform3fv u.uFill, @fill
    gl.uniform3fv u.uView, scale(dir, -1)
    gl.uniformMatrix3fv u.uViewRot, false, new Float32Array [view[0], view[1], view[2], view[4], view[5],
      view[6], view[8], view[9], view[10]]
    gl.uniform1f u.uHi, @hi.part
    gl.uniform3fv u.uHiCol, @hi.col
    gl.uniform1f u.uHiAmt, @hi.amt
    gl.uniform1i u.uProbe, if @probing then 1 else 0
    gl.uniform1f u.uBias, 0.05 * 2 / (far - near)
    gl.uniform1f u.uAlpha, 1
    gl.uniform4f u.uCut, 0, 0, 0, 1
    gl.uniform3fv u.uLamp, @lamps
    gl.uniform3fv u.uShine, add(@shine, scale(unit([0.1 - dir[0], 0.06 - dir[1], dir[2]]), 110))   # a lamp across from
                                                # the eye: a flat face shines round @shine from wherever it is seen
    scene this, without
    gl.bindVertexArray null

    gl.bindFramebuffer gl.FRAMEBUFFER, null
    gl.viewport 0, 0, @cw, @ch
    gl.disable gl.DEPTH_TEST
    if mix >= 1
      gl.clearColor 0, 0, 0, 0
      gl.clear gl.COLOR_BUFFER_BIT
    else
      gl.enable gl.BLEND
      gl.blendFuncSeparate gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA, gl.ONE, gl.ONE_MINUS_SRC_ALPHA
    p = @post.u
    gl.useProgram @post.prog
    gl.uniform1f p.uMix, mix
    for [name, t, unitNo] in [['uCol', @tCol, 0], ['uInfo', @tInfo, 1], ['uDepth', @tDepth, 2]]
      gl.activeTexture gl.TEXTURE0 + unitNo
      gl.bindTexture gl.TEXTURE_2D, t
      gl.uniform1i p[name], unitNo
    gl.uniform2f p.uPx, 1 / @fw, 1 / @fh
    gl.uniform1i p.uSS, @ss
    gl.uniform1f p.uW, 1.6
    gl.uniform1f p.uFar, far - near
    gl.uniform1f p.uStep, Math.max(0.6, 6 * 2 * cam.zoom / @fh)
    gl.uniform1f p.uMm, 2 * cam.zoom / @fh
    gl.uniform3fv p.uEye, eye                   # the shadow: each background pixel cast onto the floor
    gl.uniform3fv p.uDir, scale(dir, -1)
    gl.uniform3fv p.uRight, scale(right, cam.zoom * aspect)
    gl.uniform3fv p.uUp, scale(up, cam.zoom)
    g = ground or {at: [0, 0, -1e6], r: [1, 1]}
    gl.uniform3fv p.uGround, g.at
    gl.uniform2fv p.uShadow, g.r
    gl.uniform1f p.uGrain, (if @probing then 0 else @grain ? GRAIN)
    gl.uniform1f p.uGrainPx, @grainPx or 1
    gl.uniform1f p.uSeed, (@seed or 0) * 1.618
    gl.drawArrays gl.TRIANGLES, 0, 3
    gl.disable gl.BLEND
    return

  # -- for the scene ---------------------------------------------------------------------------------------------------
  draw: (d, model = IDENT, count = d.count) ->   # a {vao, count} with its model matrix
    return unless count
    gl = @gl
    gl.uniformMatrix4fv @geo.u.uModel, false, model
    gl.bindVertexArray d.vao
    gl.drawArrays gl.TRIANGLES, 0, count

  alpha: (a) -> @gl.uniform1f @geo.u.uAlpha, a

  cut: (plane) ->                               # draw only where dot(plane[0..2], p) + plane[3] >= 0; null: all
    p = plane or [0, 0, 0, 1]
    @gl.uniform4f @geo.u.uCut, p[0], p[1], p[2], p[3]

  clear: (fn, additive = false) ->             # see-through or light: colour only (no outlines), blended
    gl = @gl
    gl.drawBuffers [gl.COLOR_ATTACHMENT0, gl.NONE]
    gl.enable gl.BLEND
    @blend additive
    gl.depthMask false
    fn()
    @alpha 1
    gl.depthMask true
    gl.disable gl.BLEND
    gl.drawBuffers [gl.COLOR_ATTACHMENT0, gl.COLOR_ATTACHMENT1]

  blend: (additive) ->                          # inside clear(): add light, or lay colour over
    gl = @gl
    if additive then gl.blendFuncSeparate gl.ONE, gl.ONE, gl.ZERO, gl.ONE
    else gl.blendFuncSeparate gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA, gl.ONE, gl.ONE_MINUS_SRC_ALPHA

  # what the last frame saw: {id: pixels} from the part ids (with probe: true)
  seen: ->
    gl = @gl
    gl.bindFramebuffer gl.FRAMEBUFFER, @fbo
    gl.readBuffer gl.COLOR_ATTACHMENT1
    px = new Uint8Array @fw * @fh * 4
    gl.readPixels 0, 0, @fw, @fh, gl.RGBA, gl.UNSIGNED_BYTE, px
    gl.bindFramebuffer gl.FRAMEBUFFER, null
    count = {}
    for j in [0...px.length] by 4 when px[j + 3] is 255
      id = px[j] + px[j + 1] * 256 + px[j + 2] * 65536
      count[id] = (count[id] or 0) + 1
    count

module.exports = {Toon}
