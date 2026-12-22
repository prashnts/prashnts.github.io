# extras: what the CAD leaves out, as simple shapes: screws, magnets, bearings, pulleys (tools/extras.py lists where),
# the sheet of paper, the power box's LED and switch, the head's flat cable. Methods of Hero.

{sub, length, unit, centre} = require 'vec'
{Mesh, Dyn} = require 'glmesh'
{lathe, prism, boxMesh} = require 'shapes'
{socketHead, gt2Pulley, bearing} = require 'hardware'
{partBox} = require 'cadstream'
{NICKEL, PAPER, PAPER_T, EXTRA_ID, CHROME, LED_ON, SWITCH, ROCKER, KSHOW} = require 'paint'

ROW = [-84, -42, 0, 42, 84]                     # the magnets' middles, [x, y, long side along y]: a row at the
BED_MAGNETS = [].concat ([x, y, false] for x in ROW for y in [-56.3, 108.3])..., [[-116.5, 13.5, true], [116.5, 13.5, true]]
FRAME_MAGNETS = [].concat ([x, y, false] for x in ROW when y > 0 or x < 84 for y in [-56.3, 108.3])...,   # (its pogo
  [[-115.3, 13.5, true], [115.3, 13.5, true]]                                                             # block there)

module.exports =
  extrasBuild: (meshes) ->                      # screws, magnets, bearings, pulleys; the sheet of paper
    X = @meta.extras or {}
    n = 0
    put = (x, build) =>
      g = @groupOf @meta.groups[x.g], {n: x.part}
      return unless g
      g = 'k:' + g if KSHOW.test x.part         # (faded out while K is shown)
      id = if @probing then 0 else EXTRA_ID + n
      n += 2
      build (meshes[g] ?= new Mesh), x, id, 1.2
    put s, socketHead for s in X.screws or []
    for s in X.shapes or []
      switch s.kind
        when 'box' then put s, (m, x, id, b) -> boxMesh m, x.lo, x.hi, NICKEL, id, b
        when 'cyl' then put s, (m, x, id, b) ->
          d = unit sub(x.b, x.a)
          lathe m, x.a, d, [[0, 0], [0, x.r], [length(sub x.b, x.a), x.r], [length(sub x.b, x.a), 0]], NICKEL, id, b, 14
        when 'bearing' then put s, bearing
        when 'pulley' then put s, gt2Pulley
    # the magnets that hold the A5 frame down (10 x 5 x 1), in the bed's pockets and in the frame's, 0.2 under flush
    for [g, z, list] in [['frame', 0.5, BED_MAGNETS], ['a5', 1.9, FRAME_MAGNETS]] when meshes[g]
      for [x, y, along] in list
        h = if along then [2.5, 5] else [5, 2.5]
        boxMesh meshes[g], [x - h[0], y - h[1], z], [x + h[0], y + h[1], z + 1], NICKEL, (if @probing then 0 else EXTRA_ID + n), 1.2
        n += 2
    @powerBuild meshes
    # the paper: A5 across the frame's window, on the bed
    frame = (p for p in @meta.parts when p.n is 'Composant5')[0]
    bed = (p for p in @meta.parts when /Vacuum bed body|Cutting Mat/.test p.n)[0]
    return unless frame and bed
    c = centre partBox(frame)
    z = bed.b[5]
    m = meshes.paper = new Mesh
    id = if @probing then 0 else EXTRA_ID - 1
    boxMesh m, [c[0] - 105, c[1] - 74, z - 0.01], [c[0] + 105, c[1] + 74, z + PAPER_T], PAPER, id, 2.2
    @paperAt = [c[0], c[1], z]
    @paperId = id
    @paperWave = {lo: [c[0] - 105, c[1] - 74, z - 0.01], hi: [c[0] + 105, c[1] + 74, z + PAPER_T], id, dyn: null, key: null}

  # the sheet before the vacuum takes it: off a pack, a little curled at its ends and wavy; w 0..1 (1: as laid
  # down, 0: flat). Rebuilt while it changes; flat, the box above is drawn instead
  waveBuild: (w) ->
    W = @paperWave
    return null unless W and w > 0.002
    key = Math.round w * 400
    return W.dyn if W.key is key and W.dyn
    W.key = key
    W.dyn ?= new Dyn @gl
    [x0, y0, z0] = W.lo
    [x1, y1, z1] = W.hi
    nx = 28
    ny = 20
    h = (u, v) ->                               # mm over the bed, u v in -1..1 (u along the sheet's long side)
      w * (6 * u ** 4 + 2.5 * v ** 4 + 1.4 * (1 + Math.sin(2.6 * u + 0.7) * Math.cos(2.1 * v - 0.4)) +
        0.8 * (1 + Math.sin(5.3 * u - 1.1 + 1.7 * v)))
    P = (i, j, top) ->
      u = 2 * i / nx - 1
      v = 2 * j / ny - 1
      [x0 + (x1 - x0) * i / nx, y0 + (y1 - y0) * j / ny, (if top then z1 else z0) + h(u, v)]
    N = (i, j) ->
      e = 0.02
      u = 2 * i / nx - 1
      v = 2 * j / ny - 1
      dx = (h(u + e, v) - h(u - e, v)) / (2 * e) * 2 / (x1 - x0)
      dy = (h(u, v + e) - h(u, v - e)) / (2 * e) * 2 / (y1 - y0)
      unit [-dx, -dy, 1]
    m = new Mesh
    for i in [0...nx]
      for j in [0...ny]
        a = P(i, j, true)
        b = P(i + 1, j, true)
        c = P(i + 1, j + 1, true)
        d = P(i, j + 1, true)
        na = N(i, j)
        nb = N(i + 1, j)
        nc = N(i + 1, j + 1)
        nd = N(i, j + 1)
        m.tri a, b, c, na, nb, nc, PAPER, W.id, 2.2, 0
        m.tri a, c, d, na, nc, nd, PAPER, W.id, 2.2, 0
    for [i0, j0, i1, j1, n] in [[0, 0, nx, 0, [0, -1, 0]], [nx, 0, nx, ny, [1, 0, 0]], [nx, ny, 0, ny, [0, 1, 0]],
                                [0, ny, 0, 0, [-1, 0, 0]]]
      steps = Math.max(Math.abs(i1 - i0), Math.abs(j1 - j0))
      for s in [0...steps]                      # its thin edges, all round
        ia = i0 + (i1 - i0) * s / steps
        ja = j0 + (j1 - j0) * s / steps
        ib = i0 + (i1 - i0) * (s + 1) / steps
        jb = j0 + (j1 - j0) * (s + 1) / steps
        m.tri P(ia, ja, false), P(ib, jb, false), P(ib, jb, true), n, n, n, PAPER, W.id, 2.2, 0
        m.tri P(ia, ja, false), P(ib, jb, true), P(ia, ja, true), n, n, n, PAPER, W.id, 2.2, 0
    W.dyn.set m

  powerBuild: (meshes) ->                       # the power box's LED and rocker switch (holes only in the CAD)
    box = (p for p in @meta.parts when p.n is 'Limn-MCU-Power-Box')[0]
    return unless box and @groupOf(@meta.groups[box.g], box) is 'frame'
    m = meshes.frame ?= new Mesh
    y = box.b[4]                                # its front face; the holes' places from that face's loops
    id = if @probing then 0 else EXTRA_ID - 20
    d = [0, 1, 0]
    led = [-2.75, y, -1.4]                      # Ø9.1 hole: a chrome bezel, the lit dome
    lathe m, led, d, [[-4, 4.4], [0, 4.4], [0, 5.3], [0.8, 5.3], [1.0, 4.7], [1.0, 2.7]], CHROME, id, 1.2, 24
    lathe m, led, d, [[1.0, 2.7], [2.2, 2.6], [3.0, 1.8], [3.3, 0]], LED_ON, id + 1, 1.3, 20, 1
    sw = [19.05, y, -5.75]                      # 7.9 x 10.5 cut-out: a mini rocker, on
    boxMesh m, [sw[0] - 4.7, y - 3, sw[2] - 6.0], [sw[0] + 4.7, y + 1.0, sw[2] + 6.0], SWITCH, id + 2, 1.2
    prism m, [sw[0] - 3.3, y, sw[2]], [1, 0, 0], [[-4.8, -0.9], [4.8, -0.9], [4.8, -1.9], [-4.8, -3.3]], 0, 6.6,
      ROCKER, id + 3, 1.4
    return

  # the head's flat cable: from the carriage, up, over a bend and down to the head. A rolling loop: when the head
  # moves dz, the bend moves dz / 2 and the cable's length stays (y, z of the 2.42 cable at the STEP's pose)
  ffcBuild: ->
    F = @ffc
    dz = @machine.Z - @pose.Z
    key = dz.toFixed(3)
    return F.dyn if F.key is key
    F.key = key
    zb = Math.max 97.8, 104.4 + dz / 2
    # its back leg 1.3 mm off the tray's FFC guide wall (y -70.33) and in front of the calque cover's lip (y -69.0,
    # from z 106.2): on the wall itself it went into both; the front leg stays where it enters the holder
    yz = [[-106.5, 99.95], [-75.05, 99.95], [-72.45, 97.05], [-70.6, 97.1], [-69.5, 97.45], [-68.95, 98.1],
          [-68.95, zb]]
    for j in [1..14]
      a = Math.PI * (1 - j / 14)
      yz.push [-63.1 + 5.85 * Math.cos(a), zb + 5.85 * Math.sin(a)]
    yz.push [-57.25, 85.5 + dz], [-58.1, 84.65 + dz], [-67.65, 84.65 + dz], [-68.45, 83.9 + dz], [-68.45, 81.2 + dz]
    m = new Mesh
    for i in [0...yz.length - 1]
      [y0, z0] = yz[i]
      [y1, z1] = yz[i + 1]
      n = unit [0, -(z1 - z0), y1 - y0]
      A = [F.x0, y0, z0]
      B = [F.x1, y0, z0]
      C = [F.x1, y1, z1]
      D = [F.x0, y1, z1]
      m.tri A, B, C, n, n, n, F.col, F.id, 0.4, 0
      m.tri A, C, D, n, n, n, F.col, F.id, 0.4, 0
    F.dyn.set m          # the tool camera rides on the carriage
