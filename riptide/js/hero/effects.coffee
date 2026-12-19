# effects: what is shown, not built: the air (vacuum), the tool camera's light and crosshair, the load cell's touch.
# Drawn over the scene as colour only (no outlines). Methods of Hero.

{sub, add, scale, cross, length, unit, perp, lerp} = require 'vec'
{Mesh, Dyn} = require 'glmesh'
{glowFan, strip, catmull} = require 'shapes'
{AIR, LIGHT, CELL, PAPER_T} = require 'paint'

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

  airBuild: (m, view) ->                        # open chevrons, arms at 45 deg, gliding along the paths
    return if @air < 0.01
    sz = Math.max(1, @cam.zoom / 70)             # readable in a wide view too
    bar = (a, b, w) ->                          # a stroke from a to b, w wide, facing the camera
      d = sub b, a
      side = cross d, view
      side = if length(side) < 1e-6 then perp(d) else unit(side)
      side = scale side, w / 2
      m.tri add(a, side), add(b, side), sub(b, side), view, view, view, AIR, 0, 3, 1
      m.tri add(a, side), sub(b, side), sub(a, side), view, view, view, AIR, 0, 3, 1
    for P in @paths[@airMode] or []
      n = Math.max 1, Math.floor(P.len / P.gap)
      for i in [0...n]
        s = ((@filmT or 0) * P.speed + P.phase + i * P.len / n) % P.len
        f = Math.min(1, s / 8, (P.len - s) / 8)   # grows in, shrinks out
        k = @air * f * f * (3 - 2 * f)
        continue if k < 0.05
        [p, tg] = @along P, s
        side = cross tg, view
        side = if length(side) < 1e-3 then perp(tg) else unit(side)
        a = 3.4 * k * sz                        # arm length along each axis: 45 deg
        tip = add p, scale(tg, a / 2)
        for sgn in [1, -1]
          end = add sub(tip, scale(tg, a)), scale(side, sgn * a)
          bar end, tip, 0.8 * sz * Math.max(k, 0.4)
    return

  # -- the tool camera: its LEDs light up, its field on the paper, a crosshair finds the cross it is aimed at -------
  lampBuild: (clear, marks) ->
    return if @lamp < 0.01
    l = @lensNow()
    z = @paperZ + PAPER_T + 0.06
    h = 11
    n = [0, 0, 1]
    foot = ([l[0] + u * h, l[1] + v * h, z] for [u, v] in [[-1, -1], [1, -1], [1, 1], [-1, 1]])
    top = ([l[0] + u * 1.4, l[1] + v * 1.4, l[2]] for [u, v] in [[-1, -1], [1, -1], [1, 1], [-1, 1]])
    for i in [0...4]
      j = (i + 1) % 4
      clear.tri top[i], top[j], foot[j], n, n, n, LIGHT, 0, 0, 1
      clear.tri top[i], foot[j], foot[i], n, n, n, LIGHT, 0, 0, 1
    clear.tri foot[0], foot[1], foot[2], n, n, n, LIGHT, 0, 0, 1
    clear.tri foot[0], foot[2], foot[3], n, n, n, LIGHT, 0, 0, 1
    col = if @lock > 0.5 then [60, 196, 104] else [250, 160, 36]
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
    return if @cell < 0.01 or not (p = @tip())
    z = @paperZ + PAPER_T + 0.1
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
    @dyn ?= {air: new Dyn(gl), clear: new Dyn(gl), marks: new Dyn(gl), glow: new Dyn(gl), touch: new Dyn(gl)}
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
        clear = new Mesh
        marks = new Mesh
        glow = new Mesh
        @lampBuild clear, marks
        glowFan glow, add(@lensNow(), [0, 0, -0.3]), [0, 0, 1], 4.5, (Math.round(x * @lamp) for x in LIGHT), 12
        toon.alpha 0.16 * @lamp
        toon.draw @dyn.clear.set(clear)
        toon.alpha @lamp
        toon.draw @dyn.marks.set(marks)
        toon.blend true
        toon.alpha 1
        toon.draw @dyn.glow.set(glow)
      if @cell > 0.01
        toon.blend false
        touch = new Mesh
        @touchBuild touch
        toon.alpha 1
        toon.draw @dyn.touch.set(touch)
    return
