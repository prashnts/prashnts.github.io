# effects: what is shown, not built: the air (vacuum), the tool camera's LEDs and what it sees (its field, a
# crosshair), the load cell's touch.
# Drawn over the scene as colour only (no outlines). Methods of Hero.

{sub, add, scale, cross, length, unit, perp, lerp} = require 'vec'
{Mesh, Dyn} = require 'glmesh'
{glowFan, strip, catmull} = require 'shapes'
{AIR, LIGHT, CELL, PAPER_T, CLAD_TOP} = require 'paint'

arrow = (m, tip, u, view, L, a, w, col) ->     # an MDI arrow pointing along u: a shaft L long, a head of two arms a
  # back and a across; round-capped, round-joined, w wide; its plane holds u and faces the camera as much as it can
  v = cross u, view
  v = if length(v) < 1e-6 then perp(u) else unit(v)
  nrm = cross v, u
  r = w / 2
  P = (x, y) -> add tip, add(scale(u, x), scale(v, y))
  disc = (x, y) ->
    for j in [0...12]
      t0 = 2 * Math.PI * j / 12
      t1 = 2 * Math.PI * (j + 1) / 12
      m.tri P(x, y), P(x + r * Math.cos(t0), y + r * Math.sin(t0)), P(x + r * Math.cos(t1), y + r * Math.sin(t1)),
        nrm, nrm, nrm, col, 0, 3, 1
    return
  stroke = (x0, y0, x1, y1) ->                  # a line in the plane, w wide (ends: the discs)
    l = Math.hypot(x1 - x0, y1 - y0) or 1
    ox = -(y1 - y0) / l * r
    oy = (x1 - x0) / l * r
    m.tri P(x0 + ox, y0 + oy), P(x1 + ox, y1 + oy), P(x1 - ox, y1 - oy), nrm, nrm, nrm, col, 0, 3, 1
    m.tri P(x0 + ox, y0 + oy), P(x1 - ox, y1 - oy), P(x0 - ox, y0 - oy), nrm, nrm, nrm, col, 0, 3, 1
    disc x0, y0
  stroke -L, 0, 0, 0
  stroke -a, a, 0, 0
  stroke -a, -a, 0, 0
  disc 0, 0
  return

module.exports =
  # -- the air: arrows down through the paper, under it to the port, up both hoses, through both blowers, out ----------
  airPaths: ->
    c = @paperAt
    z = @paperZ
    path = (pts, speed, gap, phase = 0) ->      # smoothed, so the arrows turn gently at the bends
      pts = catmull pts, 8 if pts.length > 2
      cum = [0]
      for i in [1...pts.length]
        cum.push cum[i - 1] + length sub(pts[i], pts[i - 1])
      {pts, cum, len: cum[cum.length - 1], speed, gap, phase}
    paper = []
    for i in [0..3]
      for j in [0..2]
        x = c[0] + (i - 1.5) * 50
        y = c[1] + (j - 1) * 44
        paper.push path [[x, y, z + 20], [x, y, z + 0.8]], 9, 10, (i * 3 + j) * 7.3
    f1 = @fans[0]?.c or [-40.8, 186, 50.8]
    f2 = @fans[1]?.c or [39.7, 189, 54.1]
    hoses = for hx in [-31, -20]
      path [[c[0] + 20, c[1] + 40, z - 2.4], [-14, 120, z - 2.4], [-25.7, 146, z - 2.4], [-25.7, 156, 1], [hx, 166, 3],
            [hx, 181, 9], [hx, 189, 20], [f1[0] + 4, f1[1], f1[2] - 14], [f1[0], f1[1], f1[2]],
            [f1[0] + 11, f1[1], f1[2] + 11], [-16, f1[1] - 2, 70], [4, f1[1], 70], [f2[0] - 16, f2[1], f2[2] + 8],
            [f2[0], f2[1], f2[2]], [f2[0] + 11, f2[1], f2[2] + 11], [57, f2[1] - 1, 79], [57, f2[1] - 1, 108]], 26, 15
    @paths = {paper, all: paper.concat hoses}

  along: (P, s) ->                              # the point s mm along a path, and the way it goes there
    i = 1
    i += 1 while i < P.pts.length - 1 and P.cum[i] < s
    a = P.pts[i - 1]
    b = P.pts[i]
    w = (s - P.cum[i - 1]) / ((P.cum[i] - P.cum[i - 1]) or 1)
    [add(a, scale(sub(b, a), w)), unit sub(b, a)]

  airBuild: (m, view) ->                        # arrows (MDI's: round ends, round joins), gliding along the paths;
    return if @air < 0.01                       # each one flat in its own plane, along the way it goes
    sz = Math.max(1, @cam.zoom / 70)             # readable in a wide view too
    for P in @paths[@airMode] or []
      n = Math.max 1, Math.floor(P.len / P.gap)
      for i in [0...n]
        s = ((@filmT or 0) * P.speed + P.phase + i * P.len / n) % P.len
        f = Math.min(1, s / 8, (P.len - s) / 8)   # grows in, shrinks out
        k = @air * f * f * (3 - 2 * f)
        continue if k < 0.05
        [p, tg] = @along P, s
        L = 5.2 * k * sz                        # the shaft; the head's arms 45 deg back from the tip
        arrow m, add(p, scale(tg, L / 2)), tg, view, L, 0.42 * L, 0.85 * sz * Math.max(k, 0.4), AIR
    return

  # -- the tool camera: its four LEDs light the paper; the camera only looks: its field (thin lines from the lens to
  # its corners on the paper), a crosshair that finds the cross it is aimed at
  lightBuild: (light) ->                        # each LED: a cone of light down to a pool on the paper, its own glow
    z = @paperZ + PAPER_T + (if @cladOn then CLAD_TOP else 0) + 0.06
    k = @lamp
    dark = [0, 0, 0]
    up = [0, 0, 1]
    for p in @ledsNow()
      r = 0.6 * (p[2] - z)                      # the pool: wide (120 deg LEDs), soft
      pool = (Math.round(v * 0.32 * k) for v in LIGHT)
      glowFan light, [p[0], p[1], z], up, r, pool, 24
      side = (Math.round(v * 0.16 * k) for v in LIGHT)
      n = 16
      for i in [0...n]                          # the cone: bright at the LED, nothing at the paper
        a0 = 2 * Math.PI * i / n
        a1 = 2 * Math.PI * (i + 1) / n
        A = [p[0] + 0.8 * Math.cos(a0), p[1] + 0.8 * Math.sin(a0), p[2]]
        B = [p[0] + 0.8 * Math.cos(a1), p[1] + 0.8 * Math.sin(a1), p[2]]
        C = [p[0] + r * Math.cos(a1), p[1] + r * Math.sin(a1), z]
        D = [p[0] + r * Math.cos(a0), p[1] + r * Math.sin(a0), z]
        light.triC A, B, C, up, side, side, dark, 0, 0, 1
        light.triC A, C, D, up, side, dark, dark, 0, 0, 1
      glowFan light, sub(p, [0, 0, 0.15]), [0, 0, -1], 2.4, (Math.round(v * k) for v in LIGHT), 12
    return

  lampBuild: (marks, view) ->
    return if @lamp < 0.01
    l = @lensNow()
    z = @paperZ + PAPER_T + 0.06
    h = 11
    foot = ([l[0] + u * h, l[1] + v * h, z] for [u, v] in [[-1, -1], [1, -1], [1, 1], [-1, 1]])
    col = if @lock > 0.5 then [60, 196, 104] else [250, 160, 36]
    lens = add l, [0, 0, -0.2]
    for f in foot                               # what the camera sees: lines from its lens to the field's corners
      d = sub f, lens
      s = cross d, view
      s = if length(s) < 1e-6 then perp(d) else unit(s)
      s = scale s, 0.09
      marks.tri add(lens, s), add(f, s), sub(f, s), view, view, view, col, 0, 3, 1
      marks.tri add(lens, s), sub(f, s), sub(lens, s), view, view, view, col, 0, 3, 1
    for i in [0...4]                            # the field's corners
      a = foot[i]
      for b in [foot[(i + 1) % 4], foot[(i + 3) % 4]]
        strip marks, a, add(a, scale(sub(b, a), 0.22)), 0.45, col, z + 0.02
    c = @crosshair l, z
    for [dx, dy] in [[1, 0], [0, 1]]
      strip marks, [c[0] - dx * 5.5, c[1] - dy * 5.5, z], [c[0] - dx * 1.4, c[1] - dy * 1.4, z], 0.35, col, z + 0.03
      strip marks, [c[0] + dx * 1.4, c[1] + dy * 1.4, z], [c[0] + dx * 5.5, c[1] + dy * 5.5, z], 0.35, col, z + 0.03
    for i in [0...4]                            # and a small square round its middle
      a0 = [[-1, -1], [1, -1], [1, 1], [-1, 1]][i]
      a1 = [[-1, -1], [1, -1], [1, 1], [-1, 1]][(i + 1) % 4]
      strip marks, [c[0] + a0[0] * 2.2, c[1] + a0[1] * 2.2, z], [c[0] + a1[0] * 2.2, c[1] + a1[1] * 2.2, z], 0.3, col,
        z + 0.03
    return

  crosshair: (l, z) ->                          # where the crosshair is: from its start to the aimed cross, by @scan
    t = @aimAt()
    from = @aimFrom or [l[0] + 2.6, l[1] - 1.8]
    return [from[0], from[1], z] unless t
    [lerp(from[0], t[0], @scan), lerp(from[1], t[1], @scan), z]

  aimAt: ->                                     # the aimed cross where it really landed (a pen not yet measured
    a = @aims?[@aim]                            # lands off by its own offset)
    return null unless a
    x = a.at[0] + (if a.raw then @tipOff.X else 0)
    y = a.at[1] + (if a.raw then @tipOff.Y else 0)
    @worldOf x, y

  # -- the load cell: the head lights up where it feels the pen touch, rings spread from the tip -----------------------
  touchBuild: (marks) ->
    p = if @carried?.knife then @bladeFollow() else @tip()   # the knife: where its point is
    return if @cell < 0.01 or not p
    z = @ringZ p
    for k in [0, 0.5]
      f = ((@filmT or 0) * 1.6 + k) % 1
      r = 1.2 + 7 * f
      a = @cell * (1 - f)
      continue if a < 0.05
      n = 28
      for i in [0...n]
        t0 = 2 * Math.PI * i / n
        t1 = 2 * Math.PI * (i + 1) / n
        strip marks, [p[0] + r * Math.cos(t0), p[1] + r * Math.sin(t0), z], [p[0] + r * Math.cos(t1), p[1] + r * Math.sin(t1), z],
          0.45 * a + 0.1, CELL, z
    return

  overlays: (toon) ->                           # light and air, on top: colour only, no outlines
    gl = @gl
    @dyn ?= {air: new Dyn(gl), clear: new Dyn(gl), marks: new Dyn(gl), glow: new Dyn(gl), touch: new Dyn(gl),
             strip: new Dyn(gl), card: new Dyn(gl), ground: new Dyn(gl), dots: new Dyn(gl)}
    toon.clear =>
      if @glowDraw                              # the HAT's LEDs add light round themselves
        toon.blend true
        toon.draw @glowDraw
      toon.blend false
      if @air > 0.01                            # the air: faint through what hides it, plain where it shows
        air = new Mesh
        @airBuild air, toon.dir
        @dyn.air.set air
        gl.disable gl.DEPTH_TEST
        toon.alpha 0.3
        toon.draw @dyn.air
        gl.enable gl.DEPTH_TEST
        toon.alpha 1
        toon.draw @dyn.air
      if @lamp > 0.01
        marks = new Mesh
        light = new Mesh
        @lampBuild marks, toon.dir
        @lightBuild light
        toon.blend true                         # the LEDs' light, added
        toon.alpha 1
        toon.draw @dyn.glow.set(light)
        toon.blend false
        toon.alpha @lamp
        toon.draw @dyn.marks.set(marks)
        toon.alpha 1
      toon.blend false
      @touchMarks toon, @dyn if @strokes        # the touches along the marker's strokes (touches)
      if (@stripHits or 0) > 0 or (@found or 0) > 0.01 or @tries?.length  # the XY strip: the rims touched, the middle found
        toon.blend false
        found = new Mesh
        @stripBuild found
        toon.alpha 1
        toon.draw @dyn.strip.set(found)
      if @marksFound > 0 and @cardPrint         # the card's ArUco marks the camera found (cardplot)
        toon.blend false
        found = new Mesh
        @cardMarksBuild found
        toon.alpha 1
        toon.draw @dyn.card.set(found)
      if @cell > 0.01
        toon.blend false
        touch = new Mesh
        @touchBuild touch
        toon.alpha 1
        toon.draw @dyn.touch.set(touch)
    return
