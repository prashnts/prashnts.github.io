# strip: the XY strip on the A5 frame (limn's xytouch): a tool finds where it lands by touching a square pocket's
# rims with itself; the knife does it before it cuts (user 12-14: the camera for pens, the strip for the knife).
# Square A: 8 x 8 mm, 2.2 deep, in the frame's top (3.0 over the bed). Its top touched first (PROBE, 2 mm/s, from
# the height a just-picked tool travels at), then PROBE_XY from inside the pocket, 0.4 under the top, out to each
# rim at 0.5 mm/s until the load cell feels 3 g; the square's middle is half way between opposite rims. Methods of
# Hero. A soft nib (the marker) bends before a side probe trips: its rims are found by touches from above, on the top or
# fallen into the pocket, the gap between the two halved each time (xytouch's `drop`).

{sub, lerp} = require 'vec'
{strip} = require 'shapes'
{CELL, SQUEEZE, PAPER_T, BLADE_OFF} = require 'paint'

SQUARE = [-72.5, 74.1]                          # model mm: square A's middle (the 2.42 frame's three, 11 apart: the
HALF = 4                                        # one nearest the paper); half its side
TOP = 4.7                                       # model z: the frame's top round it
SIDE_DEPTH = 0.4                                # PROBE_XY runs this far under the top
EDGE = 0.4                                      # the 45 deg edge meets the rim this far ahead of the point
REACH = 1.6                                     # mm a side probe runs from its start to the rim
LAPSE = 4                                       # the last three rims: their probes 4x faster than limn's
PEN_R = 0.3                                     # a pen's nib meets a rim this far from its tip's middle (pens.toml:
                                                # the Stabilo's tip 0.3)
FOUND = [60, 196, 104]                          # the camera's found green
FLOOR = 2.2                                     # the pocket's depth
DROP_HOP = 0.8                                  # mm the nib lifts between two touches
# where a soft nib touches, mm out from where it just falls in: the first rim from far apart, the others near
# where the first one was (the edge itself drawn a little off a round number, as it would be)
HALVED = [-1.2, 0.8, -0.2, 0.3, 0.05, -0.075, -0.0125]
NEAR = [0.2, -0.1, 0.05, -0.025]

module.exports =
  stripSquare: ->                               # square A's middle in the sheet's coordinates (machine X, Y)
    return @stripSq if @stripSq
    d = sub [SQUARE[0], SQUARE[1], @meta.tip[2]], @meta.tip
    @stripSq =
      X: @pose.X + d[0] * @axes.X[0] + d[1] * @axes.X[1]
      Y: @pose.Y + d[0] * @axes.Y[0] + d[1] * @axes.Y[1]

  zTop: (h) ->                                  # the head's Z that holds the carried tool's tip h mm over the top
    t = @carried
    return @machine.Z unless t?.tip
    @pose.Z + TOP + h - (t.tip[2] + t.rel[2])

  stripTopZ: -> TOP

  stripRim: (u) ->                              # a rim's middle (model coordinates, on the top), u in the sheet's axes
    w = [u[0] * @axes.X[0] + u[1] * @axes.Y[0], u[0] * @axes.X[1] + u[1] * @axes.Y[1]]
    [SQUARE[0] + HALF * w[0], SQUARE[1] + HALF * w[1], TOP]

  stripBox: -> [[SQUARE[0] - 8, SQUARE[1] - 8, TOP - 2.2], [SQUARE[0] + 8, SQUARE[1] + 8, TOP + 9]]

  # the steps: a top touch beside the square, then each rim (+X, -X, +Y, -Y): from 1.6 short of it, out until the
  # cell feels it. The knife: the tip of a move is the CAD's point, the blade trails the axis BLADE_OFF: the axis
  # stops HALF + BLADE_OFF - EDGE from the middle; a pen: its nib's middle PEN_R short of the rim. quick: every rim
  # as a time-lapse (the first one shown in real time before)
  stripSteps: (rest, knife = true, quick = false) ->
    s = @stripSquare()
    B = @bladeCAD
    a = if B then B.angle else 0
    o = if knife and B then BLADE_OFF else 0    # (the model's knife: its blade's point off the axis)
    cad =                                       # the CAD's point against the axis, in the sheet's axes
      X: o * (Math.cos(a) * @axes.X[0] + Math.sin(a) * @axes.X[1])
      Y: o * (Math.cos(a) * @axes.Y[0] + Math.sin(a) * @axes.Y[1])
    at = (u, r) -> {X: s.X + u[0] * r + cad.X, Y: s.Y + u[1] * r + cad.Y}
    stop = if knife then HALF + o - EDGE else HALF - PEN_R
    spot = at [0, 1], 5.5                       # the top touch: on the wall between A and B (3 mm, 11 apart)
    steps = [['move', Object.assign(spot, {top: 3})], ['move', {top: 0}, {F: 2}], ['cell', 1, 0.12], rest(0.25),
             ['cell', 0, 0.2], ['move', {top: 1}, {F: 5}]]
    for u, i in [[1, 0], [-1, 0], [0, 1], [0, -1]]
      fast = quick or i > 0
      steps = steps.concat [
        ['move', Object.assign(at(u, stop - REACH), {top: 1})], ['move', {top: -SIDE_DEPTH}, {F: 5}],
        ['move', Object.assign(at(u, stop), {top: -SIDE_DEPTH}),
         {F: 0.5 * (if fast then LAPSE else 1), say: (if fast then "time-lapse ×#{LAPSE}" else null)}],
        ['cell', 0.33, 0.08], ['rim', i + 1], rest(if fast then 0.1 else 0.3), ['cell', 0, 0.15],
        ['move', Object.assign(at(u, stop - 0.3), {top: -SIDE_DEPTH}), {F: 2}], ['move', {top: 1}, {F: 5}]]
    steps.concat [['move', Object.assign(at([0, 0], 0), {top: 2})], ['found', 1, 0.35], rest(0.9)]

  # a soft nib's: the top touched, then each rim halved between a touch on the top and one that fell in; the first in real
  # time, the others (pace: a time-lapse) from the first's guess
  rimSteps: (rest, pace) ->
    s = @stripSquare()
    at = (u, r) -> {X: s.X + u[0] * r, Y: s.Y + u[1] * r}
    edge = HALF - PEN_R
    steps = [['move', Object.assign(at([0, 1], 5.5), {top: 3})], ['move', {top: 0}, {F: 2}], ['cell', 1, 0.12],
             rest(0.25), ['cell', 0, 0.2], ['move', {top: 1}, {F: 5}]]
    for u, i in [[1, 0], [-1, 0], [0, 1], [0, -1]]
      one = []
      [fell, on_] = [null, null]
      for d in (if i then NEAR else HALVED)
        if d > 0 then on_ = d else fell = d
        gap = if on_? and fell? then on_ - fell else null
        one.push ['move', Object.assign(at(u, edge + d), {top: DROP_HOP})],
          ['move', {top: (if d > 0 then 0 else -FLOOR)}, {F: 4}], ['cell', (if d > 0 then 1 else 0.6), 0.06],
          ['try', [u, d]]
        one.push ['say', "the rim, halved by touches: #{gap.toFixed 2} mm"] if gap and i is 0
        one.push rest(0.2), ['cell', 0, 0.08], ['move', {top: DROP_HOP}]
      one.push ['rim', i + 1], ['try', null]
      steps = steps.concat if i then pace(one) else one.concat([['say', null]])
    steps.concat [['move', Object.assign(at([0, 0], 0), {top: 2})], ['found', 1, 0.35], rest(0.9)]

  # what it found: a tick on each rim it touched (amber, green once the middle is found), the middle's crosshair
  stripBuild: (m) ->
    hits = @stripHits or 0
    k = @found or 0
    z = TOP + 0.03
    col = (lerp(CELL[c], FOUND[c], k) for c in [0..2])
    for u, i in [[1, 0], [-1, 0], [0, 1], [0, -1]] when i < hits
      r = @stripRim u
      along = [-u[1], u[0]]
      w = [along[0] * @axes.X[0] + along[1] * @axes.Y[0], along[0] * @axes.X[1] + along[1] * @axes.Y[1]]
      strip m, [r[0] - 1.6 * w[0], r[1] - 1.6 * w[1], z], [r[0] + 1.6 * w[0], r[1] + 1.6 * w[1], z], 0.4, col, z
    for [u, d], n in @tries or []              # a soft nib's touches at this rim: on the top, or fallen in
      r = @stripRim u
      out = [u[0] * @axes.X[0] + u[1] * @axes.Y[0], u[0] * @axes.X[1] + u[1] * @axes.Y[1]]
      w = [-out[1], out[0]]
      l = 1.7 - 0.16 * n
      q = [r[0] + d * out[0], r[1] + d * out[1]]
      strip m, [q[0] - l * w[0], q[1] - l * w[1], z], [q[0] + l * w[0], q[1] + l * w[1], z], 0.13,
        (if d > 0 then CELL else SQUEEZE), z
    return if k < 0.01
    c = [SQUARE[0], SQUARE[1]]
    for [dx, dy] in [[1, 0], [0, 1]]           # across the square, a gap in the middle, a small square round it
      strip m, [c[0] - dx * (HALF + 2), c[1] - dy * (HALF + 2), z], [c[0] - dx * 1.1, c[1] - dy * 1.1, z], 0.3,
        FOUND, z
      strip m, [c[0] + dx * 1.1, c[1] + dy * 1.1, z], [c[0] + dx * (HALF + 2), c[1] + dy * (HALF + 2), z], 0.3,
        FOUND, z
    sq = [[-1, -1], [1, -1], [1, 1], [-1, 1]]
    for i in [0...4]
      a = sq[i]
      b = sq[(i + 1) % 4]
      strip m, [c[0] + a[0] * 0.8, c[1] + a[1] * 0.8, z], [c[0] + b[0] * 0.8, c[1] + b[1] * 0.8, z], 0.25, FOUND, z
    return

  ringZ: (p) ->                                 # where a touch's rings spread: on the paper, or on the frame's top
    paper = @paperZ + PAPER_T + 0.1
    if p[2] > @paperZ + 2 then TOP + 0.05 else paper
