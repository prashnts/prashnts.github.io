# pcb: the camera board chapter. limn draws its own tool camera's board on a copper clad with the black marker (tool
# 42); the clad is etched (by magic: a sweep), Kapton goes over both boards and the knife (tool 44) cuts the pad
# windows in place (one long cut seen close: kisscut), the excess is peeled off (peel); the boards are cut out,
# populated, wired (wires), and go onto the head: the main
# board into the head top's tray (where the user's CAD has it), the LED board with the camera tip under the
# carriage, in its mount. Before that the head has limn 2.1's top and no camera. Methods of Hero.
#
# Data: camboard.json (tools/camboard.py, from limn's KiCad camera_board; KiCad mm x 100). A board's own frame K:
# x = KiCad x, y = -KiCad y (mm), z up from the board's bottom face (FR4 0.8, copper 0.035 on top, the parts on it).

{IDENT, sub, add, scale, dot, cross, unit, lerp, smooth, easeOut, M4, xf, unrigid} = require 'vec'
{Mesh, Dyn, upload} = require 'glmesh'
{lathe, strip, glowFan} = require 'shapes'
{triangulate} = require 'earcut'
{PAPER_T, FR4, CLAD_CU, COPPER, RESIST, TIN, CHIP, LED_BODY, PHOSPHOR, CAP, FERRITE, ZERO_PCB, LENS,
 SPOT, KAPTON, BLADE_OFF, BLADE_DOWN, TAPE} = require 'paint'

T_FR4 = 0.8
TOP = T_FR4 + 0.035                             # the copper's face
CLAD = [97.2, 93.4, 177.2, 128.4]               # the clad, KiCad mm (x0, y0, x1, y1): both boards and a margin
PCB_ID = 49000                                  # part ids: the clad, then each board
HOP = 1.2                                       # mm the marker lifts between strokes (limn's pcb preset)
LAPSE = 9                                       # film s for the time-lapse (all but the first strokes)
SHOWN = [700, 710, 736]                         # strokes drawn in real time first, their touches before them: in one
                                                # pour, a 20 mm line, the next one over it, a longer one (camboard.json)
REAL = SHOWN.length
INK_F = 10                                      # mm/s, a marker on copper (F600: it takes no ink in, as paper does)
CUT_LAPSE = 6                                   # film s for the knife's windows
CUT_REAL = 34 * 60                              # s: run 15's camera board, all its windows (DIY PCB, 11-26)
K_Z = [TOP + 0.03, TOP + 0.06]                  # the Kapton over the copper (25 um film + glue, drawn thicker)
EXTRA_BLADE = 49090                             # the blade's part id (outlined on its own)
# the knife's blade, made here (the CAD's is a stand-in): a 45 deg drag knife blade on the CAD's shank
BLADE_R = 1.0                                   # mm: the shank, Ø2 (the CAD's)
BLADE_WEDGE = 18 * Math.PI / 180                # half the angle between the two ground faces that make the edge
BLADE_HEEL = 70 * Math.PI / 180                 # the short face behind the point, up to the shank's back
BLADE_CONE = 0.8                                # mm: the back end's cone (it turns on the holder's pivot)

# where the boards go (the carriage's frame at the model's pose): the main board as the user's CAD has it (fitted on
# their ref's Q1131-4, Q1101 and Zero: 0.02 mm), the LED board in camera mount v4 (H1 = the lens axis), LEDs down
MAIN_ROT = -160.01 * Math.PI / 180
MAIN_AT = new Float32Array [Math.cos(MAIN_ROT), Math.sin(MAIN_ROT), 0, 0, -Math.sin(MAIN_ROT), Math.cos(MAIN_ROT), 0, 0,
                            0, 0, 1, 0, 238.811, -158.047, 105.7, 1]
HEAD_AT = new Float32Array [-1, 0, 0, 0, 0, 1, 0, 0, 0, 0, -1, 0, 178.09, 42.57, 20.74, 1]
FROM_HEAD = unrigid MAIN_AT                     # from there back to the main board's own frame
HELD_UP = 7                                     # mm the boards are held over the sheet while the parts go on
SANDED = 8                                      # toon's effect: sanded copper (+ 1: the etched traces, less)

quatOf = (m) ->                                 # a rotation matrix's quaternion [x, y, z, w]
  [a, b, c, d, e, f, g, h, i] = [m[0], m[4], m[8], m[1], m[5], m[9], m[2], m[6], m[10]]
  tr = a + e + i
  if tr > 0
    s = 0.5 / Math.sqrt(tr + 1)
    [(h - f) * s, (c - g) * s, (d - b) * s, 0.25 / s]
  else if a > e and a > i
    s = 2 * Math.sqrt(1 + a - e - i)
    [0.25 * s, (b + d) / s, (c + g) / s, (h - f) / s]
  else if e > i
    s = 2 * Math.sqrt(1 + e - a - i)
    [(b + d) / s, 0.25 * s, (f + h) / s, (c - g) / s]
  else
    s = 2 * Math.sqrt(1 + i - a - e)
    [(c + g) / s, (f + h) / s, 0.25 * s, (d - b) / s]

flight = (c, from, to, f, high) ->              # a board (its middle c) from one place to another, f of the way: over
  e = smooth f                                  # a hump, turning as it goes
  p = add lerp3(xf(from, c), xf(to, c), e), [0, 0, high * Math.sin(Math.PI * e)]
  R = matOf slerp(quatOf(from), quatOf(to), smooth((f - 0.15) / 0.7)), [0, 0, 0]
  M4.mul M4.translate(p), M4.mul(R, M4.translate(scale(c, -1)))

slerp = (p, q, t) ->
  d = p[0] * q[0] + p[1] * q[1] + p[2] * q[2] + p[3] * q[3]
  q = q.map((v) -> -v) if d < 0
  d = Math.abs d
  if d > 0.9995
    r = (lerp(p[k], q[k], t) for k in [0..3])
  else
    th = Math.acos d
    a = Math.sin((1 - t) * th) / Math.sin th
    b = Math.sin(t * th) / Math.sin th
    r = (a * p[k] + b * q[k] for k in [0..3])
  n = Math.hypot r...
  r.map (v) -> v / n

matOf = ([x, y, z, w], at) ->                   # a quaternion and a place -> a matrix
  new Float32Array [1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w), 0,
    2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w), 0,
    2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y), 0, at[0], at[1], at[2], 1]

ringsOf = (flat) -> ([flat[i] / 100, -flat[i + 1] / 100] for i in [0...flat.length] by 2)   # KiCad x100 -> K

slab = (m, rings, z0, z1, col, id, bias, sides = true, fx = 0) ->   # a flat body: the outline (and holes) from z0 to z1
  if sides
    for r in rings
      for p, i in r
        q = r[(i + 1) % r.length]
        n = unit [q[1] - p[1], p[0] - q[0], 0]
        m.tri [p[0], p[1], z0], [q[0], q[1], z0], [q[0], q[1], z1], n, n, n, col, id, bias
        m.tri [p[0], p[1], z0], [q[0], q[1], z1], [p[0], p[1], z1], n, n, n, col, id, bias
  pts = [].concat rings...
  idx = triangulate rings
  for z, k in [z0, z1]
    n = [0, 0, (if k then 1 else -1)]
    continue if not sides and k is 0
    for j in [0...idx.length] by 3
      a = pts[idx[j]]
      b = pts[idx[j + 1]]
      c = pts[idx[j + 2]]
      m.tri [a[0], a[1], z], [b[0], b[1], z], [c[0], c[1], z], n, n, n, col, id, bias, fx
  return

obox = (m, c, rot, lo, hi, col, id, s = 1) ->   # a box lo..hi round the part's centre c (K, z from the copper), turned
  cs = Math.cos rot                             # rot about z, s its size (popping in)
  sn = Math.sin rot
  P = (x, y, z) -> [c[0] + s * (x * cs - y * sn), c[1] + s * (x * sn + y * cs), TOP + s * z]
  N = (x, y, z) -> [x * cs - y * sn, x * sn + y * cs, z]
  [x0, y0, z0] = lo
  [x1, y1, z1] = hi
  faces = [[[x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1], N(0, 0, 1)],
           [[x0, y0, z0], [x0, y1, z0], [x1, y1, z0], [x1, y0, z0], N(0, 0, -1)],
           [[x0, y0, z0], [x1, y0, z0], [x1, y0, z1], [x0, y0, z1], N(0, -1, 0)],
           [[x1, y1, z0], [x0, y1, z0], [x0, y1, z1], [x1, y1, z1], N(0, 1, 0)],
           [[x1, y0, z0], [x1, y1, z0], [x1, y1, z1], [x1, y0, z1], N(1, 0, 0)],
           [[x0, y1, z0], [x0, y0, z0], [x0, y0, z1], [x0, y1, z1], N(-1, 0, 0)]]
  for [a, b, cc, d, n] in faces
    m.tri P(a...), P(b...), P(cc...), n, n, n, col, id, 1.5
    m.tri P(a...), P(cc...), P(d...), n, n, n, col, id, 1.5
  return

disc = (m, c, z0, z1, r, col, id, s = 1) ->
  lathe m, [c[0], c[1], TOP + s * z0], [0, 0, 1], [[0, 0], [0, r * s], [(z1 - z0) * s, r * s], [(z1 - z0) * s, 0]],
    col, id, 1.6, 18

PARTS =                                         # each kind as boxes round its centre (camera_board_fc.py's sizes)
  LED_3528: (m, c, r, id, s) ->
    obox m, c, r, [-1.75, -1.4, 0], [1.75, 1.4, 1.9], LED_BODY, id, s
    disc m, c, 1.9, 1.95, 1.2, PHOSPHOR, id, s
  'SOT-23': (m, c, r, id, s) ->
    obox m, c, r, [-0.65, -1.45, 0.08], [0.65, 1.45, 1.03], CHIP, id, s
    for [px, py] in [[-1, -0.95], [-1, 0.95], [1, 0]]
      obox m, c, r, [px * 1.05 - 0.28, py - 0.2, 0], [px * 1.05 + 0.28, py + 0.2, 0.13], TIN, id, s
  R_0805: (m, c, r, id, s) -> chip m, c, r, id, s, 0.5, CHIP
  C_0805: (m, c, r, id, s) -> chip m, c, r, id, s, 0.85, CAP
  L_0805: (m, c, r, id, s) -> chip m, c, r, id, s, 0.85, FERRITE

chip = (m, c, r, id, s, h, col) ->
  obox m, c, r, [-0.6, -0.625, 0], [0.6, 0.625, h], col, id, s
  obox m, c, r, [-1.0, -0.625, 0], [-0.6, 0.625, h], TIN, id, s
  obox m, c, r, [0.6, -0.625, 0], [1.0, 0.625, h], TIN, id, s

module.exports =
  # -- built once: the clad, the resist, both boards (slab + copper), from camboard.json --------------------------------
  pcbInit: (data) ->
    return unless data and not @probing
    @pcb = data
    gl = @gl
    id = (k) -> PCB_ID + k
    [x0, y0, x1, y1] = CLAD
    clad = [[[x0, -y1], [x1, -y1], [x1, -y0], [x0, -y0]]]
    m = new Mesh
    slab m, clad, 0, T_FR4, FR4, id(0), 0.4
    cu = new Mesh
    slab cu, clad, T_FR4, TOP, CLAD_CU, id(0), 0.5, false, SANDED
    resist = new Mesh
    copper = {head: new Mesh, main: new Mesh}
    bench = {head: new Mesh, main: new Mesh}    # the same on the clad before the cut: the clad's id, no outlines
    for poly in data.copper
      rings = (ringsOf r for r in poly)
      slab resist, rings, TOP, TOP + 0.02, RESIST, id(0), 0.8, false
      side = if rings[0][0][0] < 121 then 'head' else 'main'
      slab copper[side], rings, T_FR4, TOP, COPPER, id(if side is 'head' then 1 else 2), 0.9, false, SANDED + 1
      slab bench[side], rings, T_FR4, TOP, COPPER, id(0), 0.9, false, SANDED + 1
    boards = {}
    for name, k in ['head', 'main']
      b = data.boards[name]
      holes = for [hx, hy, hd] in b.holes
        ([hx / 100 + hd / 200 * Math.cos(a), -hy / 100 + hd / 200 * Math.sin(a)] for a in (i * Math.PI / 9 for i in [0...18]))
      sm = new Mesh
      slab sm, [ringsOf(b.outline)].concat(holes), 0, T_FR4, FR4, id(k + 1), 0.6
      pts = ringsOf b.outline
      c = [(Math.min((p[0] for p in pts)...) + Math.max((p[0] for p in pts)...)) / 2,
           (Math.min((p[1] for p in pts)...) + Math.max((p[1] for p in pts)...)) / 2, 0.4]
      boards[name] = {slab: upload(gl, sm), copper: upload(gl, copper[name]), copperBench: upload(gl, bench[name]), c,
                      id: id(k + 1), parts: new Dyn(gl),
                      key: null, at: (if name is 'main' then MAIN_AT else HEAD_AT)}
    tape = new Mesh                             # the clad sits in a window cut in its sheet, its edges taped down
    x0t = x0 + 6
    x1t = x1 - 6
    for [a, b, out] in [[[x0t, -y0], [x1t, -y0], [0, 1]], [[x0t, -y1], [x1t, -y1], [0, -1]],
                        [[x0, -y1 + 5], [x0, -y0 - 5], [-1, 0]], [[x1, -y1 + 5], [x1, -y0 - 5], [1, 0]]]
      edgeTape tape, a, b, out, id(0)
    @pcbGl = {clad: upload(gl, m), cladCu: upload(gl, cu), resist: upload(gl, resist), boards, tape: upload(gl, tape),
              glow: new Dyn(gl), spot: new Dyn(gl), fade: {}}
    @kaptonInit data.kapton, id(0) if data.kapton
    @wiresInit MAIN_AT, HEAD_AT
    # on the sheet: the clad's middle on the paper's middle, the boards' long side along the sheet's
    @lens0 = xf HEAD_AT, [110, -110, TOP + 3.8]  # the tool camera where the CAD has it (mount v4's H1): the board is drawn
    kc = [(x0 + x1) / 2, -(y0 + y1) / 2, 0]
    @benchM = M4.mul M4.translate([@paperAt[0], @paperAt[1], @paperZ + PAPER_T]), M4.translate(scale(kc, -1))
    # the marker's strokes in sheet coordinates (where the pen's tip lands), and how long limn takes for them
    sheetOf = (w) =>
      d = sub w, @meta.tip
      [@pose.X + dot(d, @axes.X), @pose.Y + dot(d, @axes.Y)]
    @strokes = for s in data.strokes
      (sheetOf(xf(@benchM, [s[i] / 100, -s[i + 1] / 100, 0])) for i in [0...s.length] by 2)
    @strokes = (@strokes[i] for i in SHOWN).concat(s for s, i in @strokes when i not in SHOWN)
    @realN = REAL
    @scoutInit()
    @lapseLen = lens @strokes[REAL..]           # the time-lapse: the strokes after the first REAL, end to end
    ink = @lapseLen[@lapseLen.length - 1]
    real = ink / INK_F + (@strokes.length - REAL) * (4 * HOP / 5 + 0.25)   # Z hops at 5 mm/s, travel
    @lapseRate = Math.round(real / LAPSE / 10) * 10
    if data.kapton                              # the knife's windows, the same way
      cuts = for c in data.kapton.cuts
        pts = (sheetOf(xf(@benchM, [c[i] / 100, -c[i + 1] / 100, 0])) for i in [0...c.length] by 2)
        pts.concat [pts[0], pts[1]]             # closed, and on past the start: the blade turns into the first side
      small = 0                                 # one about 11 mm round first, in real time (a 2.8 mm pad's window:
      away = (c) -> Math.abs(lens([c])[1] - 11) # big enough to see the blade turn); the rest in the time-lapse
      small = i for c, i in cuts when away(c) < away(cuts[small])
      @cutFirst = cuts[small]
      @cuts = (c for c, i in cuts when i isnt small)
      if (r = data.kapton.ride)                 # then one long side, close and slow (kisscut); the time-lapse goes
        same = (a, x, y) -> Math.abs(a[0] - x * 100) + Math.abs(a[1] - y * 100) < 2   # on round that window
        for c, i in data.kapton.cuts when i isnt small
          pts = ([c[k], c[k + 1]] for k in [0...c.length - 2] by 2)
          n = pts.length
          k = pts.findIndex (p, k) -> same(p, r.x0, r.y) and same(pts[(k + 1) % n], r.x1, r.y)
          continue if k < 0
          round = (sheetOf(xf(@benchM, [p[0] / 100, -p[1] / 100, 0])) for p in pts[k..].concat(pts[...k], [pts[k]]))
          @kissLine = round[0..1]
          @cuts.splice (if i > small then i - 1 else i), 1
          @cuts.unshift round[1..]
          @kissInit r
          break
      @cutLen = lens @cuts
      @cutRate = Math.round(CUT_REAL / CUT_LAPSE / 10) * 10
    return

  # the Kapton: each strip on its own (laid one after the other), ends down onto the paper past the clad; what stays
  # on the clad once peeled; the windows that come off; what stays on each board once cut out
  kaptonInit: (K, cid) ->
    gl = @gl
    [x0, y0, x1, y1] = CLAD
    [za, zb] = K_Z
    G = @pcbGl
    tape = (m, xa, xb, ys) ->                   # a strip's top over [y, z] points along it (K: y = -KiCad y)
      n = [0, 0, 1]
      for i in [1...ys.length]
        [ya, a] = ys[i - 1]
        [yb, b] = ys[i]
        m.tri [xa, ya, a], [xb, ya, a], [xb, yb, b], n, n, n, KAPTON, cid, 2.4
        m.tri [xa, ya, a], [xb, yb, b], [xa, yb, b], n, n, n, KAPTON, cid, 2.4
      return
    ramp = (ya, yb) -> [[ya, 0.03], [ya + 0.4 * (yb - ya), 0.03], [yb, zb]]   # off the paper, up the clad's edge
    ends = new Mesh
    G.strips = for r in K.strips
      [sx0, sy0, sx1, sy1] = (v / 100 for v in r)
      m = new Mesh
      ys = ramp(-sy1, -y1).concat [[-y0, zb]], ramp(-sy0, -y0).reverse()
      tape m, sx0, sx1, ys
      tape ends, sx0, sx1, ramp(-sy1, -y1)
      tape ends, sx0, sx1, ramp(-sy0, -y0).reverse()
      {draw: upload(gl, m), ya: -sy1, yb: -sy0}
    G.ends = upload gl, ends
    left = new Mesh
    slab left, (ringsOf r for r in poly), za, zb, KAPTON, cid, 1.2, false for poly in K.left
    G.left = upload gl, left
    first = if K.ride then [(K.ride.x0 + K.ride.x1) / 2, -K.ride.y - 1] else [0, 0]   # the window the kiss cut opens
    @peelInit ({rings: (ringsOf r for r in poly)} for poly in K.windows), first
    for name, B of G.boards
      onBoard = new Mesh
      slab onBoard, (ringsOf r for r in poly), za, zb, KAPTON, B.id, 1.2, false for poly in K.board[name] or []
      B.kapton = upload gl, onBoard
    return

  # -- the film's state ------------------------------------------------------------------------------------------------
  chapterState: (name) ->                       # each chapter's start: what exists by then
    board = name in ['board', 'cell']           # before the camera: pen touch (user: limn 2.1's top, as it was), the
                                                # toolhead camera chapter
    @cladOn = 0                                 # (the 'clad' step: with the sheet that brings it)
    @gone = @coverSee = @spot = @kiss = @kissD = 0
    @wireSee = 1
    @lapsing = false
    if board                                    # before the camera: limn 2.1's top, a bare clad to come
      @etch = @cut = @parts = @wires = @flyMain = @flyHead = @kapton = @peel = 0
      @top21 = 1
      @mod = @top242 = 0
      @resistOn = false
      @lapse = @klapse = 0
      @lapseAt = [0, 0]
      @cutAt = [0, 0]
    else                                        # the camera on the head (the card, the load cell)
      @cut = @parts = @wires = @flyMain = @flyHead = @etch = @kapton = @peel = 1
      @top21 = 0
      @mod = @top242 = 1
    @cardChapter name                           # (the card's: its pens in the dock)
    return

  rewind: (u) ->                                # into the camera board chapter: the camera and today's top go,
    away = Math.min 1, u / 0.55                 # limn 2.1's top comes back: first today's and the camera go up
    back = Math.max 0, Math.min(1, (u - 0.45) / 0.55)   # and away, then the old one comes down
    @gone = away
    @mod = @top242 = 1 - away
    @top21 = back
    @chapterState 'board' if u >= 1

  # a time-lapse: the tool along paths; its line laid as it passes (not traced from the tip)
  lapseTo: (v) -> @lapseAt = @lapseAlong @strokes[REAL..], @lapseLen, @lapseAt, v   # the marker, after REAL
  cutTo: (v) -> @cutAt = @lapseAlong @cuts, @cutLen, @cutAt, v                      # the knife, all its windows

  lapseAlong: (S, L, at, v) ->                  # at: [path, mm into it] drawn up to there; on to v of the way
    P = @line.pts                               # what the tip traced before stops here: no line from it to where
    P.push null if P.length and P[P.length - 1] # the time-lapse ends
    D = v * L[L.length - 1]
    [i, d] = at
    seg = (a, b) => @segment @worldOf(a...), @worldOf(b...)
    knife = @carried?.knife
    while i < S.length
      s = S[i]
      start = L[i]
      walked = 0
      for k in [1...s.length]
        l = Math.hypot(s[k][0] - s[k - 1][0], s[k][1] - s[k - 1][1])
        a = start + walked
        b = a + l
        walked += l
        continue if b <= start + d
        lo = Math.max(0, start + d - a) / (l or 1)
        hi = Math.min(1, (D - a) / (l or 1))
        break if hi <= lo and D < b
        p = [lerp(s[k - 1][0], s[k][0], lo), lerp(s[k - 1][1], s[k][1], lo)]
        q = [lerp(s[k - 1][0], s[k][0], hi), lerp(s[k - 1][1], s[k][1], hi)]
        seg p, q
        lead = [0, 0]
        if knife                                # the axis ahead of the point, the blade along the side
          ux = s[k][0] - s[k - 1][0]
          uy = s[k][1] - s[k - 1][1]
          ul = Math.hypot(ux, uy) or 1
          lead = [BLADE_OFF * ux / ul, BLADE_OFF * uy / ul]
          w0 = @worldOf s[k - 1]...
          w1 = @worldOf s[k]...
          wl = Math.hypot(w1[0] - w0[0], w1[1] - w0[1]) or 1
          @bladeSet @worldOf(q...), [(w1[0] - w0[0]) / wl, (w1[1] - w0[1]) / wl]
        @machine.X = q[0] + lead[0] - @tipOff.X
        @machine.Y = q[1] + lead[1] - @tipOff.Y
        break if D < b
      if D < start + walked
        d = D - start
        break
      i += 1
      d = 0
    @machine.Z = @zFor 0
    [i, d]

  # -- where things are ------------------------------------------------------------------------------------------------
  boardM: (name, T) ->                          # a board on the sheet, on its way, or on the head
    B = @pcbGl.boards[name]
    f = if name is 'main' then @flyMain else @flyHead
    bench = M4.mul (T.paper or IDENT), @benchM
    if @parts > 0                               # held up a little while the parts go on (the camera and its cable
      bench = M4.mul M4.translate([0, 0, HELD_UP * smooth(@parts * 3)]), bench   # come out below)
    home = M4.mul T.camY, B.at                  # in the camera's parts: they come and go together
    return home if f >= 1
    return bench if f <= 0
    flight B.c, bench, home, f, 70

  tipNow: ->                                    # the camera tip's lens, where it is (head board)
    return null unless @pcbGl
    xf @boardM('head', @transforms()), [110, -110, TOP + 3.8]

  ledsNow: ->                                   # the LED board's four LEDs (their faces, down), where they are; or
    return [@lensNow()] unless @pcbGl           # the lens, with no boards
    M = @boardM 'head', @transforms()
    (xf(M, [p.at[0], -p.at[1], TOP + 1.95]) for p in @pcb.parts when p.kind is 'LED_3528')

  pcbBox: (what) ->
    return [sub(@paperAt, [60, 30, 0]), add(@paperAt, [60, 30, 20])] unless @pcbGl
    if what is 'clad'
      [x0, y0, x1, y1] = CLAD
      a = xf @benchM, [x0, -y1, 0]
      b = xf @benchM, [x1, -y0, 0]
      return [[a[0] - 6, a[1] - 6, a[2]], [b[0] + 6, b[1] + 6, b[2] + 14]]
    if what is 'boards'                         # both boards and the wires round them
      a = xf @benchM, [98, -139, 0]
      b = xf @benchM, [181, -93, 0]
      return [[a[0], a[1], a[2]], [b[0], b[1], b[2] + 14]]
    p = @tipNow()
    [[p[0] - 16, p[1] - 16, @paperZ], [p[0] + 16, p[1] + 16, p[2] + 14]]

  # -- drawn ----------------------------------------------------------------------------------------------------------
  partsBuild: (name, m) ->                      # the parts of one board, popping in one by one (@parts 0..1)
    list = (p for p in @pcb.parts when p.board is name)
    pop = (k) => @partPop k, list.length
    id = @pcbGl.boards[name].id
    for p, k in list
      s = pop k
      continue if s < 0.02
      c = [p.at[0], -p.at[1]]
      r = p.rot * Math.PI / 180
      if p.kind is 'RP2040_Zero'
        continue if @pcbGl.zero                 # (in full: zeroDraw)
        o = @pcb.zero.outline                   # 18 x 23.5, its USB-C at the low KiCad y end
        cz = [(o[0] + o[2]) / 2, -(o[1] + o[3]) / 2]
        hw = (o[2] - o[0]) / 2
        hh = (o[3] - o[1]) / 2
        obox m, cz, 0, [-hw, -hh, 0.07], [hw, hh, 0.87], ZERO_PCB, id, s   # (its chip is under it)
        obox m, cz, 0, [-4.49, hh - 6.3, 0.87], [4.45, hh + 1.05, 4.0], TIN, id, s
        obox m, cz, 0, [-6, -6.5, 0.87], [-3, -1.9, 3.3], TIN, id, s
        obox m, cz, 0, [3, -6.5, 0.87], [6, -1.9, 3.3], TIN, id, s
      else
        PARTS[p.kind]? m, c, r, id, s
    if name is 'head'                           # last: the camera itself, a tip through H1, its lens down past the LEDs
      s = pop list.length + 1
      if s > 0.02
        t = @pcb.tip
        c = [t.at[0], -t.at[1]]
        z1 = T_FR4 + t.out - TOP
        z0 = z1 - t.len
        lathe m, [c[0], c[1], TOP + s * z0], [0, 0, 1], [[0, 0], [0, t.d / 2 * s], [(z1 - z0) * s, t.d / 2 * s],
          [(z1 - z0) * s, 0]], CHIP, id + 20, 1.6, 20
        disc m, c, z1, z1 + 0.05, 0.9, LENS, id + 20, s
    return

  partPop: (k, n) -> easeOut(Math.max(0, Math.min(1, (@parts * 1.35 - k / (n + 2)) / 0.35)))   # part k of n: its size

  zeroDraw: (toon, M) ->                        # the RP2350-Zero in full (boards.json has it where the CAD does, on
    list = (p for p in @pcb.parts when p.board is 'main')   # the main board on the head)
    s = @partPop (k for p, k in list when p.kind is 'RP2040_Zero')[0], list.length
    return if s < 0.02
    o = @pcb.zero.outline
    c = [(o[0] + o[2]) / 2, -(o[1] + o[3]) / 2, TOP]
    grow = new Float32Array [s, 0, 0, 0, 0, s, 0, 0, 0, 0, s, 0, c[0] * (1 - s), c[1] * (1 - s), c[2] * (1 - s), 1]
    toon.draw @pcbGl.zero, M4.mul(M, M4.mul(grow, FROM_HEAD))

  pcbDraw: (toon, T) ->
    G = @pcbGl
    return unless G
    toon.shine = xf @benchM, [(CLAD[0] + CLAD[2]) / 2, -(CLAD[1] + CLAD[3]) / 2, TOP]
    bench = M4.mul (T.paper or IDENT), @benchM
    plane = (sign, s) ->                        # keeps the clad's x > s (sign 1) or x < s (-1)
      p = xf bench, [s, 0, 0]
      n = scale unit(sub(xf(bench, [1, 0, 0]), xf(bench, [0, 0, 0]))), sign
      [n[0], n[1], n[2], -dot(n, p)]
    sweep = lerp CLAD[0] - 2, CLAD[2] + 2, @etch
    if @cladOn and @cut <= 0
      if @etch < 1                              # not etched yet: the clad, its copper, the resist
        toon.cut plane(1, sweep)
        toon.draw G.clad, bench
        toon.draw G.cladCu, bench
        toon.draw G.resist, bench if @resistOn
      if @etch > 0                              # etched: bare FR4 and the traces
        toon.cut plane(-1, sweep)
        toon.draw G.clad, bench
        toon.draw b.copperBench, bench for k, b of G.boards
      toon.cut null
    if @cut > 0 and @cellSolo < 0.01            # (going, they go up with the camera's parts, solid)
      @boardDraw toon, name, b, T for name, b of G.boards
      @wiresDraw toon, T if @wireSee > 0.99
    @bladeDraw toon, T unless @cellSolo > 0.5
    return

  boardDraw: (toon, name, b, T) ->
    M = @boardM name, T
    toon.draw b.slab, M
    toon.draw b.copper, M
    if @parts > 0
      key = Math.round(@parts * 200) + (if @pcbGl.zero then 0.5 else 0)
      if b.key isnt key
        b.key = key
        pm = new Mesh
        @partsBuild name, pm
        b.parts.set pm
      toon.draw b.parts, M
      @zeroDraw toon, M if name is 'main' and @pcbGl.zero
    return

  pcbClear: (toon, T) ->                        # see-through and light: the clad's offcut, the etch's glow, the
    G = @pcbGl                                  # Kapton, the spot
    return unless G
    bench = M4.mul (T.paper or IDENT), @benchM
    fade = 1 - @cellSolo                        # the boards fading: the load cell shown alone
    if @cut > 0 and 0.01 < fade < 1
      toon.blend false
      toon.alpha fade
      @boardDraw toon, name, b, T for name, b of G.boards
      @wiresDraw toon, T
      toon.alpha 1
    if @cut > 0 and 0.01 < @wireSee <= 0.99 and @cellSolo < 0.01   # the wires fading (the boards about to be carried,
      toon.blend false                          # or just seated)
      toon.alpha @wireSee
      @wiresDraw toon, T
      toon.alpha 1
    if @cladOn and 0 < @cut < 1                 # the offcut sinks away (its tape with it)
      toon.blend false
      toon.alpha 1 - @cut
      M = M4.mul M4.translate([0, 0, -2.5 * @cut]), bench
      toon.draw G.clad, M
      toon.alpha 1
    if @cladOn and @cut < 1                     # the masking tape at the clad's edges
      toon.blend false
      toon.alpha 0.88 * (1 - @cut)
      toon.draw G.tape, (if @cut > 0 then M4.mul(M4.translate([0, 0, -2.5 * @cut]), bench) else bench)
      toon.alpha 1
    if @cladOn and 0 < @etch < 1                # the etch: a band of light sweeping along the clad
      x = lerp CLAD[0] - 2, CLAD[2] + 2, @etch
      g = new Mesh
      n = [0, 0, 1]
      hot = [255, 236, 190]
      dark = [0, 0, 0]
      for i in [0...12]
        ya = -lerp(CLAD[1], CLAD[3], i / 12)
        yb = -lerp(CLAD[1], CLAD[3], (i + 1) / 12)
        z = TOP + 0.08
        for [xa, xb, ca, cb] in [[x - 5, x, dark, hot], [x, x + 2.5, hot, dark]]
          g.triC xf(bench, [xa, ya, z]), xf(bench, [xb, ya, z]), xf(bench, [xb, yb, z]), n, ca, cb, cb, 0, 0, 1
          g.triC xf(bench, [xa, ya, z]), xf(bench, [xb, yb, z]), xf(bench, [xa, yb, z]), n, ca, cb, ca, 0, 0, 1
      toon.blend true
      toon.draw G.glow.set(g)
      toon.blend false
    @kaptonDraw toon, T, bench if G.strips
    if @spot > 0.01 and (p = @tipNow())         # the camera tip: rings round it, it is that small
      m = new Mesh
      for k in [0, 0.33, 0.66]
        f = ((@filmT or 0) * 0.9 + k) % 1
        r = 2.2 + 9 * f
        a = @spot * (1 - f)
        continue if a < 0.05
        for i in [0...36]
          t0 = 2 * Math.PI * i / 36
          t1 = 2 * Math.PI * (i + 1) / 36
          strip m, [p[0] + r * Math.cos(t0), p[1] + r * Math.sin(t0), p[2]],
            [p[0] + r * Math.cos(t1), p[1] + r * Math.sin(t1), p[2]], 0.35 + 0.3 * a, SPOT, p[2] - 0.2
      toon.alpha Math.min(1, @spot)
      toon.draw G.spot.set(m)
      toon.alpha 1
    return

  kaptonDraw: (toon, T, bench) ->               # see-through amber over the copper
    G = @pcbGl
    a = 0.55 * (1 - @gone) * (1 - @cellSolo)
    return if a < 0.01
    toon.blend false
    toon.alpha a
    if @cladOn and @cut <= 0 and @kapton > 0
      if @peel <= 0                             # laid, a strip at a time, from the near end over the clad
        dy = unit sub(xf(bench, [0, 1, 0]), xf(bench, [0, 0, 0]))
        for st, k in G.strips
          u = Math.max 0, Math.min(1, @kapton * G.strips.length - k)
          continue if u <= 0
          p = xf bench, [0, lerp(st.ya, st.yb, u), 0]
          toon.cut [-dy[0], -dy[1], -dy[2], dot(dy, p)]
          toon.draw st.draw, bench
        toon.cut null
      else                                      # peeled: the windows come off one by one
        toon.draw G.ends, bench
        toon.draw G.left, bench
        @peelDraw toon, bench, a, K_Z[1], PCB_ID if @peel < 1
    if @cut > 0 and @peel >= 1                  # on each board (trimmed), wherever it goes
      toon.draw B.kapton, @boardM(name, T) for name, B of G.boards
    toon.alpha 1
    return

  # -- the knife: a drag knife, its blade's point 0.5 mm behind the axis; the blade turns to trail the way it is
  # pulled (the point a trailer behind the axis), so at a corner the head swings round the point (knifePath)
  bladeOf: ->                                   # the knife tool (Cutter), if the model has one
    @knife ?= (t for t in @tools when /Cutter/.test t.name)[0] or false

  bladeFollow: ->                               # the point dragged after the axis (the knife's tip, now)
    t = @bladeOf()
    return null unless t
    c = add t.tip, @toolAt(t)                   # the swivel axis's foot
    u = t.bladeU or [1, 0]
    P = t.bladeP or [c[0] - BLADE_OFF * u[0], c[1] - BLADE_OFF * u[1]]
    v = [c[0] - P[0], c[1] - P[1]]
    l = Math.hypot v...
    if l > BLADE_OFF                            # pulled: the point follows, the blade turns to trail
      u = [v[0] / l, v[1] / l]
      P = [c[0] - BLADE_OFF * u[0], c[1] - BLADE_OFF * u[1]]
    else if l > 1e-4 then u = [v[0] / l, v[1] / l]
    t.bladeU = u
    t.bladeP = P
    [P[0], P[1], c[2]]

  bladeAim: (a, b) ->                           # the blade along a -> b (sheet mm), its point on a
    w0 = @worldOf a...
    w1 = @worldOf b...
    l = Math.hypot(w1[0] - w0[0], w1[1] - w0[1]) or 1
    @bladeSet w0, [(w1[0] - w0[0]) / l, (w1[1] - w0[1]) / l]

  bladeSet: (P, u) ->                           # a time-lapse puts the point on its path, the blade along it
    t = @bladeOf()
    return unless t
    t.bladeU = u
    t.bladeP = P

  bladeFind: (m) ->                             # the blade's axis and where its point is (the CAD's), once
    return unless m and m.count
    P = m.view 'p'
    lo = Infinity
    lo = Math.min lo, P[i + 2] for i in [0...P.length] by 3
    xs = []
    ys = []
    [x0, y0, x1, y1] = [Infinity, Infinity, -Infinity, -Infinity]
    for i in [0...P.length] by 3
      [x0, x1] = [Math.min(x0, P[i]), Math.max(x1, P[i])]
      [y0, y1] = [Math.min(y0, P[i + 1]), Math.max(y1, P[i + 1])]
      if P[i + 2] < lo + 0.05
        xs.push P[i]
        ys.push P[i + 1]
    c = [(x0 + x1) / 2, (y0 + y1) / 2]          # the shank's axis
    px = xs.reduce(((a, b) -> a + b), 0) / xs.length - c[0]
    py = ys.reduce(((a, b) -> a + b), 0) / ys.length - c[1]
    @bladeCAD = {c, angle: Math.atan2(py, px), off: Math.hypot(px, py)}

  bladeBuild: (m) ->                            # the blade in the CAD's place, colour and id: the edge rises at 45 deg
    B = @bladeCAD                               # from the point (BLADE_OFF off the axis) across to the shank's far
    return m unless m and m.count and B         # side, between two ground faces; a steep heel behind the point
    P = m.view 'p'
    z0 = Infinity
    z1 = -Infinity
    for i in [2...P.length] by 3
      z0 = Math.min z0, P[i]
      z1 = Math.max z1, P[i]
    C = m.view 'c'
    col = [C[0], C[1], C[2]]
    id = m.view('k')[0]
    bias = m.view('x')[0]
    e = [-Math.cos(B.angle), -Math.sin(B.angle)]   # a: from the point across the axis (the way it cuts)
    s = [-e[1], e[0]]                           # b: across the blade
    W = (a, b, z) -> [B.c[0] + a * e[0] + b * s[0], B.c[1] + a * e[1] + b * s[1], z0 + z]
    R = BLADE_R
    o = BLADE_OFF
    tw = Math.tan BLADE_WEDGE
    th = Math.tan BLADE_HEEL
    faces = [[1, 1 / tw, o], [1, -1 / tw, o], [-th, 0, -o * th]]   # z = p a + q b + r: the ground faces (their
    N = 48                                      # crease, b = 0, is the edge: z = a + o), the heel; steel above all
    rim = ([R * Math.cos(2 * Math.PI * i / N), R * Math.sin(2 * Math.PI * i / N)] for i in [0...N])
    side = R * Math.cos(Math.PI / N)
    onRim = (p, q) ->                           # an edge along one of the shank outline's sides
      for i in [0...N]
        t = 2 * Math.PI * (i + 0.5) / N
        dp = Math.cos(t) * p[0] + Math.sin(t) * p[1] - side
        dq = Math.cos(t) * q[0] + Math.sin(t) * q[1] - side
        return true if Math.abs(dp) < 1e-6 and Math.abs(dq) < 1e-6
      false
    clip = (poly, h) ->                         # keep h[0] a + h[1] b + h[2] >= 0
      out = []
      for A, i in poly
        Q = poly[(i + 1) % poly.length]
        va = h[0] * A[0] + h[1] * A[1] + h[2]
        vb = h[0] * Q[0] + h[1] * Q[1] + h[2]
        out.push A if va >= 0
        if (va >= 0) isnt (vb >= 0)
          t = va / (va - vb)
          out.push [A[0] + (Q[0] - A[0]) * t, A[1] + (Q[1] - A[1]) * t]
      out
    top = z1 - z0 - BLADE_CONE
    out = new Mesh
    radial = (p) -> unit [p[0] * e[0] + p[1] * s[0], p[0] * e[1] + p[1] * s[1], 0]
    for F, i in faces                           # each face where it is the lowest, then the shank up from it
      poly = rim
      poly = clip(poly, [F[0] - G[0], F[1] - G[1], F[2] - G[2]]) for G, j in faces when j isnt i
      continue if poly.length < 3
      zf = (p) -> F[0] * p[0] + F[1] * p[1] + F[2]
      n = unit [F[0] * e[0] + F[1] * s[0], F[0] * e[1] + F[1] * s[1], -1]
      for k in [1...poly.length - 1]
        [p, q, r] = [poly[0], poly[k], poly[k + 1]]
        out.tri W(p..., zf(p)), W(q..., zf(q)), W(r..., zf(r)), n, n, n, col, id, bias
      for p, k in poly
        q = poly[(k + 1) % poly.length]
        continue unless onRim p, q
        [np, nq] = [radial(p), radial(q)]
        out.tri W(p..., zf(p)), W(q..., zf(q)), W(q..., top), np, nq, nq, col, id, bias
        out.tri W(p..., zf(p)), W(q..., top), W(p..., top), np, nq, np, col, id, bias
    lathe out, W(0, 0, 0), [0, 0, 1], [[top, R], [top + BLADE_CONE, 0]], col, id, bias, N
    out

  bladeMatrix: (T) ->                           # the blade turned about its axis so its point trails (or as docked)
    return IDENT unless @tools
    t = @bladeOf()
    B = @bladeCAD
    return (if t then T[t.name] else IDENT) unless t and B
    u = t.bladeU or [Math.cos(B.angle + Math.PI), Math.sin(B.angle + Math.PI)]
    turn = Math.atan2(-u[1], -u[0]) - B.angle   # the point goes to -u (it trails)
    M4.mul T[t.name], M4.about([B.c[0], B.c[1], 0], [0, 0, 1], turn)

  bladeDraw: (toon, T) ->                       # (the blade is drawn as a group, turned: bladeMatrix); docked or on
    t = @bladeOf()                              # its way, its point stays where the blade is
    return unless t and not t.carried
    c = add t.tip, t.at
    u = t.bladeU or [1, 0]
    t.bladeP = [c[0] - BLADE_OFF * u[0], c[1] - BLADE_OFF * u[1]]
    return

  knifePath: (pts) ->                           # where the axis goes so the point cuts pts (sheet mm): ahead of the
    out = []                                    # point along each side, then round each corner about it
    for i in [1...pts.length]
      a = pts[i - 1]
      b = pts[i]
      l = Math.hypot(b[0] - a[0], b[1] - a[1]) or 1
      u = [(b[0] - a[0]) / l, (b[1] - a[1]) / l]
      out.push [a[0] + BLADE_OFF * u[0], a[1] + BLADE_OFF * u[1]] if i is 1
      out.push [b[0] + BLADE_OFF * u[0], b[1] + BLADE_OFF * u[1]]
      continue unless i < pts.length - 1
      c = pts[i + 1]
      l2 = Math.hypot(c[0] - b[0], c[1] - b[1]) or 1
      v = [(c[0] - b[0]) / l2, (c[1] - b[1]) / l2]
      a0 = Math.atan2 u[1], u[0]
      a1 = Math.atan2 v[1], v[0]
      da = a1 - a0
      da -= 2 * Math.PI while da > Math.PI
      da += 2 * Math.PI while da < -Math.PI
      for k in [1..6]                           # the swivel: the axis on a circle round the corner
        th = a0 + da * k / 6
        out.push [b[0] + BLADE_OFF * Math.cos(th), b[1] + BLADE_OFF * Math.sin(th)]
    out

  firstCut: -> @cutFirst                        # the window cut in real time

lerp3 = (a, b, t) -> [lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t)]

edgeTape = (m, a, b, out, id) ->                # masking tape along a clad edge (K, a -> b), 3.5 on the clad,
  prof = [[-3.5, TOP + 0.03], [0, TOP + 0.03], [0.9, 0.04], [5.5, 0.04]]   # down its edge, 5.5 on the sheet
  n = [0, 0, 1]
  for i in [1...prof.length]
    [d0, z0] = prof[i - 1]
    [d1, z1] = prof[i]
    A = [a[0] + out[0] * d0, a[1] + out[1] * d0, z0]
    B = [b[0] + out[0] * d0, b[1] + out[1] * d0, z0]
    C = [b[0] + out[0] * d1, b[1] + out[1] * d1, z1]
    D = [a[0] + out[0] * d1, a[1] + out[1] * d1, z1]
    m.tri A, B, C, n, n, n, TAPE, id, 2.6
    m.tri A, C, D, n, n, n, TAPE, id, 2.6
  return

lens = (paths) ->                               # where each path starts along all of them, end to end (and the total)
  out = [0]
  for s in paths
    l = 0
    l += Math.hypot(s[i][0] - s[i - 1][0], s[i][1] - s[i - 1][1]) for i in [1...s.length]
    out.push out[out.length - 1] + l
  out
