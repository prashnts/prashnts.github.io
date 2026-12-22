# hat: the Unicorn HAT HD on the Pi (16 x 16 LEDs) with limn's own UI on it, frame by frame along the film: panel.bin, what
# the machine's panel code draws when it is told this film (tools/filmlog.py, tools/panel.py in /models/cad/limn/hero).
# Methods of Hero.

{sub, add, scale, dot, cross, unit, centre} = require 'vec'
{Mesh, upload} = require 'glmesh'
{glowFan} = require 'shapes'
{triangulate} = require 'earcut'
{Reader, boxRecord, partBox} = require 'cadstream'

module.exports =
  # -- the Unicorn HAT HD on the Pi: a HAT-sized board, 16 x 16 LEDs ---------------------------------------------------
  hat: ->
    pcb = (k for p, k in @meta.parts when p.n is 'PCB, RPi4ModelB')[0]
    return unless pcb?
    rd = new Reader @s, @meta
    {c, h, axes} = boxRecord rd, @meta.parts[pcb].s
    order = [0, 1, 2].sort (a, b) -> h[a] - h[b]
    n = axes[order[0]]                          # out of the board
    w = axes[order[1]]
    l = axes[order[2]]                          # along the board, 85 mm
    find = (re) => (centre(partBox p) for p in @meta.parts when re.test p.n)[0]
    header = find /HEADER, IO, 2X20/
    usb = find /2X USB2\.0 PORTS/
    n = scale(n, -1) if header and dot(sub(header, c), n) < 0
    l = scale(l, -1) if usb and dot(sub(usb, c), l) > 0       # l now points away from the USB end
    hc = add add(c, scale(n, h[order[0]] + 12.6)), scale(l, (85 - 65) / 2)
    m = new Mesh
    board = [18, 20, 24]
    corner = (u, v) -> add hc, add(scale(l, u), scale(w, v))
    R = 3
    outline = []
    for [cu, cv, a0] in [[1, 1, 0], [-1, 1, 90], [-1, -1, 180], [1, -1, 270]]
      for j in [0..4]
        a = (a0 + j * 22.5) * Math.PI / 180
        outline.push [cu * (32.5 - R) + R * Math.cos(a), cv * (28.25 - R) + R * Math.sin(a)]
    idx = triangulate [outline]
    for side in [0, 1]
      lift = scale n, (if side then 1.6 else 0)
      nn = if side then n else scale(n, -1)
      for j in [0...idx.length] by 3
        pts = (add(corner(outline[i][0], outline[i][1]), lift) for i in [idx[j], idx[j + 1], idx[j + 2]])
        m.tri pts[0], pts[1], pts[2], nn, nn, nn, board, 60000, 0.5, 0
    for i in [0...outline.length]
      a = outline[i]
      b = outline[(i + 1) % outline.length]
      p0 = corner a...
      p1 = corner b...
      nn = unit cross(sub(p1, p0), n)
      m.tri p0, p1, add(p1, scale(n, 1.6)), nn, nn, nn, board, 60000, 0.5, 0
      m.tri p0, add(p1, scale(n, 1.6)), add(p0, scale(n, 1.6)), nn, nn, nn, board, 60000, 0.5, 0
    # each LED: a small dark package (lit by the room), its die (lit by itself), and a glow round it; the 16 rows
    # fill the board top to bottom, a gap each side
    pitch = 3.45
    for i in [0...16]
      for j in [0...16]
        u = (i - 7.5) * pitch
        v = (j - 7.5) * pitch
        q = (add(corner(u + du, v + dv), scale(n, 2.0)) for [du, dv] in [[-1.1, -1.1], [1.1, -1.1], [1.1, 1.1], [-1.1, 1.1]])
        m.tri q[0], q[1], q[2], n, n, n, [30, 30, 34], 60000, 0.55, 0
        m.tri q[0], q[2], q[3], n, n, n, [30, 30, 34], 60000, 0.55, 0
    @hatMesh = m
    @hatBase = m.count
    @ledAt = []
    for i in [0...16]
      for j in [0...16]
        u = (i - 7.5) * pitch
        v = (j - 7.5) * pitch
        q = (add(corner(u + du, v + dv), scale(n, 2.12)) for [du, dv] in [[-0.7, -0.7], [0.7, -0.7], [0.7, 0.7], [-0.7, 0.7]])
        m.tri q[0], q[1], q[2], n, n, n, [12, 12, 14], 60001 + i * 16 + j, 0.6, 1
        m.tri q[0], q[2], q[3], n, n, n, [12, 12, 14], 60001 + i * 16 + j, 0.6, 1
        @ledAt.push add(corner(u, v), scale(n, 2.3))
    @hatDraw = upload @gl, m, true
    @ledBytes = m.view('c').slice()
    @ledFrom = @hatBase * 3
    g = new Mesh                                # the glows: 8 wedges each, coloured every frame
    for c in @ledAt
      glowFan g, c, n, 4.8, [0, 0, 0], 8
    @glowDraw = upload @gl, g, true
    @glowBytes = g.view('c').slice()

  panelInit: (buf) ->                           # panel.bin: a JSON line, then each LED's colours along the film
    @panel = null
    return unless buf
    bytes = new Uint8Array buf
    cut = bytes.indexOf 10
    P = JSON.parse new TextDecoder().decode bytes.subarray 0, cut
    P.lo = bytes.subarray cut + 1, cut + 1 + 256 * P.n
    P.hi = bytes.subarray cut + 1 + 256 * P.n
    @panel = P if P.starts.length is @film.shots.length and P.hi.length is 256 * P.n   # (a chapter missing: dark)
    @panelStarts = @film.starts() if @panel and @own

  panelFrame: ->                                # the panel's frame now
    P = @panel
    F = @film
    i = F.shot
    from = P.starts[i]
    to = P.starts[i + 1] ? P.n
    t = Math.max 0, (@filmT or 0) - F.shotT0
    if @own and F.shots[i].name is 'key'        # a tune of the visitor's own is in it: the panel calm meanwhile (the
      tune = F.shots[i].steps.findIndex (s) -> s[0] is 'tune'   # next shot's frames, round and round), then on to its end
      if F.stepAt in [tune, tune + 1]
        n = (P.starts[i + 2] ? P.n) - to
        return to + Math.floor(t * P.fps) % n
      return Math.max from, Math.min(to - 1, to - Math.ceil((@panelStarts[i + 1] - @filmT) * P.fps)) if F.stepAt > tune
    Math.min to - 1, from + Math.floor(t * P.fps + 1e-6)

  ledsTick: ->
    return unless @hatDraw and @panel
    P = @panel
    at = @panelFrame()
    return if at is @panelAt
    @panelAt = at
    B = @ledBytes
    G = @glowBytes
    for led in [0...256]                        # (i to the left, seen from the front with the USB ports right; j down)
      o = ((led & 15) * 16 + 15 - (led >> 4)) * P.n + at
      q = P.colours[P.lo[o] + 256 * P.hi[o]]
      c = [(q >> 10) / 31, (q >> 5 & 31) / 31, (q & 31) / 31]
      lvl = Math.max c...
      c = (x / lvl for x in c) if lvl > 0
      # the die: saturated where dim, white-hot where bright (as a camera sees an LED)
      hot = 0.35 * lvl * lvl
      die = ((Math.min(255, 16 + 255 * lvl * (x * (1 - hot) + hot) * 1.25)) for x in c)
      o = @ledFrom + led * 18
      for k in [0...6]
        B[o + k * 3] = die[0]
        B[o + k * 3 + 1] = die[1]
        B[o + k * 3 + 2] = die[2]
      glow = ((Math.min(255, 255 * lvl * x * 0.6)) for x in c)
      o = led * 72                              # 8 wedges x 3 corners x rgb: the middle corner glows
      for k in [0...8]
        G[o + k * 9] = glow[0]
        G[o + k * 9 + 1] = glow[1]
        G[o + k * 9 + 2] = glow[2]
    gl = @gl
    gl.bindBuffer gl.ARRAY_BUFFER, @hatDraw.colours
    gl.bufferSubData gl.ARRAY_BUFFER, @ledFrom, B, @ledFrom, 256 * 18
    gl.bindBuffer gl.ARRAY_BUFFER, @glowDraw.colours
    gl.bufferSubData gl.ARRAY_BUFFER, 0, G
