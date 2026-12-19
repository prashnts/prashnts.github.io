# extras: what the CAD leaves out, as simple shapes: screws, magnets, bearings, pulleys (tools/extras.py lists where),
# the sheet of paper, the power box's LED and switch, the head's flat cable. Methods of Hero.

{sub, length, unit, centre} = require 'vec'
{Mesh} = require 'glmesh'
{lathe, prism, boxMesh} = require 'shapes'
{socketHead, gt2Pulley, bearing} = require 'hardware'
{partBox} = require 'cadstream'
{NICKEL, PAPER, PAPER_T, EXTRA_ID, CHROME, LED_ON, SWITCH, ROCKER} = require 'paint'

module.exports =
  extrasBuild: (meshes) ->                      # screws, magnets, bearings, pulleys; the sheet of paper
    X = @meta.extras or {}
    n = 0
    put = (x, build) =>
      g = @groupOf @meta.groups[x.g], {n: x.part}
      return unless g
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
    yz = [[-106.5, 99.95], [-75.05, 99.95], [-72.45, 97.05], [-70.9, 97.15], [-70.25, 97.8], [-70.25, zb]]
    for j in [1..14]
      a = Math.PI * (1 - j / 14)
      yz.push [-63.75 + 6.5 * Math.cos(a), zb + 6.5 * Math.sin(a)]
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
