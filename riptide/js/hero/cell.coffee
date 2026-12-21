# cell: the load cell in the head and LIT, the board that reads it. The printed parallelogram (LoadCell41) carries
# four BF350 strain gauges in its pockets, two on top, two under, one at each end of its window, the two on a face
# facing each other (grids by the beam's roots, tabs toward mid-span: the cell's drawing, 10-27): a touch lifts its
# free end (the toolchanger's) and bends both beams into an S (drawn ~x1300), so the two ends of each beam feel it
# the opposite way (stretched: warm, squeezed: cool). LIT (on the front, under the bumper) reads the bridge; its
# status pixel turns LED_TOUCH while the touch line is triggered. Methods of Hero.

{IDENT, sub, add, scale, lerp, smooth} = require 'vec'
{Mesh, Dyn} = require 'glmesh'
{glowFan, strip} = require 'shapes'
{GAUGE, FOIL, TENSION, SQUEEZE, LIT_PX, SPOT, EXTRA_ID} = require 'paint'

GAUGE_ID = EXTRA_ID + 40                        # part ids: the gauges (outlined on their own)
# the gauge pockets in the cell's STEP (head-top/ref/PrintedCell.step), against the part's box in the hero: centres
# 29.96 and 41.06 mm in from its +X end, in the middle of its 10 mm width; on its top face (10.9 up) and its bottom
POCKETS = [29.96, 41.06]
CELL_H = 10.9
G_LEN = 7.0                                     # a gauge's backing (the pocket: 7.5 x 4.5)
G_WID = 4.2
SIGNS = [[1, -1], [-1, 1]]                      # [top, bottom] at each pocket: + stretched by a touch, - squeezed
LIT_LED = [-20.0, -158.2, 43.9]                 # LIT's status pixel: the Pro Micro's WS2812, by its boot button
                                                # (placed from a photo of the board)
PEAK_G = 9                                      # g: a touch as PROBE trips it at 2 mm/s (Load cell note)
FLEX = 1.3                                      # mm the free end is drawn to rise at a full touch
REAL = PEAK_G / 1000 * 9.81 / 90                # mm it really does (k ~90 N/mm): ~1 um
BEND_X = Math.round(FLEX / REAL / 100) * 100
# the flexure (the same STEP): its window from 45.01 to 26.01 mm in from the +X end; beams 2.4 thick (the top one
# 8.5-10.9 up); the tongue inside it (from the fixed end, to 36.02 in) stays; the +X end, the toolchanger's, is free
WIN = [45.01, 26.01]
TONGUE = 36.02

module.exports =
  cellParts: ->                                 # the cell's box (model pose) and its gauges' places, once
    return @cellAt if @cellAt?
    p = (q for q in @meta.parts when /PrintedCell/.test q.n)[0]
    return @cellAt = false unless p
    b = p.b
    gauges = []
    for x, i in POCKETS
      for z, j in [b[2] + CELL_H, b[2]]
        gauges.push {c: [b[3] - x, b[1] + 5, z], up: (if j is 0 then 1 else -1), sign: SIGNS[i][j],
        dir: (if x < (POCKETS[0] + POCKETS[1]) / 2 then -1 else 1)}   # its tabs' way along X: toward mid-span
    @cellAt = {box: [[b[0], b[1], b[2]], [b[3], b[4], b[5]]], gauges}

  strainOf: (g) -> g.sign * @flexNow()          # what a gauge feels now (-1..1)

  flexNow: -> Math.max (@cell or 0), (@press or 0)   # a touch, or a push to show it

  flexAt: (x, z) ->                             # how far a point of the cell (model pose) moves up now: a guided
    f = @flexNow()                              # beam (3u^2 - 2u^3 along the window) between the fixed end and the
    return 0 if f < 1e-4                        # free one. The pen stays on the paper, the toolchanger with it: Z
                                                # goes on down, the fixed end (on the Z rider) with it (zDip)
    C = @cellParts()
    b3 = C.box[1][0]
    xa = b3 - WIN[0]
    xb = b3 - WIN[1]
    d = FLEX * f
    return 0 if x >= xb
    return -d if x <= xa
    h = z - C.box[0][2]
    return -d if 2.6 < h < 8.3 and x < b3 - TONGUE + 0.3   # the tongue (from the fixed end)
    u = (x - xa) / (xb - xa)
    d * u * u * (3 - 2 * u) - d

  zDip: -> FLEX * @flexNow()                    # mm the Z rider is drawn lower than the pen on the paper

  flexInit: (m) ->                              # the cell's triangles, all but their places uploaded once
    return unless m and @cellParts()
    @flexBase = m.view('p').slice()
    @flexP = new Float32Array @flexBase.length
    @flexDyn = new Dyn(@gl).set m
    @flexKey = null

  flexDraw: (toon, T) ->                        # the cell bent (its places moved, when the bend changes)
    return unless @flexDyn and @flexNow() > 0.002
    key = Math.round @flexNow() * 400
    if key isnt @flexKey
      @flexKey = key
      B = @flexBase
      P = @flexP
      for i in [0...B.length] by 3
        P[i] = B[i]
        P[i + 1] = B[i + 1]
        P[i + 2] = B[i + 2] + @flexAt(B[i], B[i + 2])
      gl = @gl
      gl.bindBuffer gl.ARRAY_BUFFER, @flexDyn.buffers[0]
      gl.bufferSubData gl.ARRAY_BUFFER, 0, P
    toon.draw @flexDyn, T.Z

  flexCaption: ->                               # what the caption says while it bends
    parts = []
    parts.push "#{@touchGrams().toFixed(1)} g" if (@cell or 0) > 0.02
    parts.push "bend ×#{BEND_X}" if @flexNow() > 0.02
    if parts.length then parts.join(' · ') else null

  gaugeBuild: (m, xray = false) ->              # each gauge: its backing, the foil grid (lit by its strain), tabs
    C = @cellParts()
    for g in C.gauges
      s = @strainOf g
      hot = if s >= 0 then TENSION else SQUEEZE
      a = Math.min 1, Math.abs(s) * 1.4
      grid = (Math.round(lerp(FOIL[k], hot[k], a)) for k in [0..2])
      fx = if a > 0.05 then 1 else 0
      z = g.c[2] + g.up * 0.04
      n = [0, 0, g.up]
      bend = (x) => @flexAt x, g.c[2]           # on the beam as it bends
      P = (x, y, dz = 0) ->                     # (under: mirrored across; dir: tabs toward the other gauge)
        X = g.c[0] + x * g.dir
        [X, g.c[1] + y * g.up, z + g.up * dz + bend(X)]
      quad = (x0, y0, x1, y1, col, dz, f = 0) ->
        A = P(x0, y0, dz)
        B = P(x1, y0, dz)
        Cc = P(x1, y1, dz)
        D = P(x0, y1, dz)
        if g.up > 0
          m.tri A, B, Cc, n, n, n, col, GAUGE_ID, 2, f
          m.tri A, Cc, D, n, n, n, col, GAUGE_ID, 2, f
        else
          m.tri A, Cc, B, n, n, n, col, GAUGE_ID, 2, f
          m.tri A, D, Cc, n, n, n, col, GAUGE_ID, 2, f
      quad -G_LEN / 2, -G_WID / 2, G_LEN / 2, G_WID / 2, GAUGE, 0 unless xray
      rows = 7                                  # the grid: lines along the beam, joined at alternate ends
      for r in [0...rows]
        y = -1.3 + 2.6 * r / (rows - 1)
        quad -2.4, y - 0.09, 1.4, y + 0.09, grid, 0.02, fx
        if r < rows - 1
          x = if r % 2 then -2.4 else 1.4
          quad x - 0.09, y, x + 0.09, y + 2.6 / (rows - 1), grid, 0.02, fx
      quad 2.0, -1.5, 3.1, -0.35, FOIL, 0.02    # the solder tabs
      quad 2.0, 0.35, 3.1, 1.5, FOIL, 0.02
    return

  cellDraw: (toon, T) ->                        # the cell bent (if it is), the gauges on it (they go with the head)
    return unless @cellParts()
    @flexDraw toon, T
    m = new Mesh
    @gaugeBuild m
    toon.draw (@cellDyn ?= {gauges: new Dyn(@gl), glow: new Dyn(@gl), xray: new Dyn(@gl), px: new Dyn(@gl),
                            lit: new Dyn(@gl), spot: new Dyn(@gl)}).gauges.set(m), T.Z
    return

  cellClear: (toon, T) ->                       # light: the gauges' strain, LIT's pixel; the gauges through the head
    return unless @cellParts() and @cellDyn
    D = @cellDyn
    C = @cellAt
    if @cellSee > 0.01                          # see-through: the gauges under the cell too
      x = new Mesh
      @gaugeBuild x, true
      gl = @gl
      gl.disable gl.DEPTH_TEST
      toon.blend false
      toon.alpha 0.45 * @cellSee
      toon.draw D.xray.set(x), T.Z
      toon.alpha 1
      gl.enable gl.DEPTH_TEST
    g = new Mesh
    for q in C.gauges
      s = @strainOf q
      continue if Math.abs(s) < 0.02
      col = ((if s > 0 then TENSION else SQUEEZE)[k] * Math.min(1, Math.abs(s)) for k in [0..2])
      glowFan g, [q.c[0], q.c[1], q.c[2] + q.up * 0.08 + @flexAt(q.c[0], q.c[2])], [0, 0, q.up], 6.5,
        col.map(Math.round), 16
    l = new Mesh                                # LIT's pixel: a bright core and the light round it
    px = @litColour()
    glowFan l, LIT_LED, [0, 0, 1], 9, (Math.round(v * 0.9) for v in px), 20
    glowFan l, add(LIT_LED, [0, 0, 0.05]), [0, 0, 1], 2.2, (Math.min(255, Math.round(v * 1.6 + 40)) for v in px), 12
    toon.blend true
    toon.draw D.glow.set(g), T.Z
    toon.draw D.lit.set(l), IDENT
    toon.draw D.px.set(@litPx()), IDENT
    toon.blend false
    if @gaugeSpot > 0.01                        # what the film points at: rings round the gauges
      m = new Mesh
      c = [(C.gauges[0].c[0] + C.gauges[1 * 2].c[0]) / 2, C.gauges[0].c[1], C.gauges[0].c[2] + 0.3]
      for k in [0, 0.33, 0.66]
        f = ((@filmT or 0) * 0.9 + k) % 1
        r = 7 + 11 * f
        a = @gaugeSpot * (1 - f)
        continue if a < 0.05
        for i in [0...40]
          t0 = 2 * Math.PI * i / 40
          t1 = 2 * Math.PI * (i + 1) / 40
          strip m, [c[0] + r * Math.cos(t0), c[1] + 0.55 * r * Math.sin(t0), c[2]],
            [c[0] + r * Math.cos(t1), c[1] + 0.55 * r * Math.sin(t1), c[2]], 0.35 + 0.3 * a, SPOT, c[2]
      toon.alpha Math.min(1, @gaugeSpot)
      toon.draw D.spot.set(m), T.Z
      toon.alpha 1
    return

  litColour: ->                                 # LIT's pixel now (0..255): idle, or LED_TOUCH while touched
    t = smooth Math.min(1, (@cell or 0) * 2.5)
    (Math.min(255, lerp(LIT_PX.idle[k] * 1.6, LIT_PX.touch[k] * 1.75, t)) for k in [0..2])

  litPx: ->                                     # the pixel itself: a small lit square (WS2812-2020)
    m = new Mesh
    c = @litColour()
    col = (Math.round(Math.min(255, v * 1.3 + 30)) for v in c)
    n = [0, 0, 1]
    [x, y, z] = LIT_LED
    m.tri [x - 1, y - 1, z], [x + 1, y - 1, z], [x + 1, y + 1, z], n, n, n, col, 0, 0, 1
    m.tri [x - 1, y - 1, z], [x + 1, y + 1, z], [x - 1, y + 1, z], n, n, n, col, 0, 0, 1
    m

  touchGrams: -> PEAK_G * (@cell or 0)          # what LIT reads, g (relative: the cell reads 1.19x high)

  cellBox: (look) ->                            # the cell (where the head is), LIT, or both; or the pen on the paper
    T = @transforms()                           # and LIT (tip+lit)
    C = @cellParts()
    lit = [sub(LIT_LED, [16, 16, 4]), add(LIT_LED, [16, 16, 8])]
    if look is 'tip+lit' and (p = @tip())
      tip = [sub(p, [10, 10, 2]), add(p, [10, 10, 26])]
      return [[Math.min(tip[0][0], lit[0][0]), Math.min(tip[0][1], lit[0][1]), Math.min(tip[0][2], lit[0][2])],
              [Math.max(tip[1][0], lit[1][0]), Math.max(tip[1][1], lit[1][1]), Math.max(tip[1][2], lit[1][2])]]
    return lit if look is 'lit' or not C
    o = [T.Z[12], T.Z[13], T.Z[14]]
    cell = [sub(add(C.box[0], o), [6, 6, 4]), add(add(C.box[1], o), [6, 6, 4])]
    return cell if look is 'cell'
    [[Math.min(cell[0][0], lit[0][0]), Math.min(cell[0][1], lit[0][1]), Math.min(cell[0][2], lit[0][2])],
     [Math.max(cell[1][0], lit[1][0]), Math.max(cell[1][1], lit[1][1]), Math.max(cell[1][2], lit[1][2])]]
