# touches: how limn plotted before the bed was meshed (plot/live.py, 2026-11; still what a sheet without a mesh gets):
# the pen touches where a stroke goes, from its end back to its start, every 10 mm at most, and only where no touch is
# near; the last touch is the pen coming down, the stroke is drawn from there. Every touch goes into one model of the
# surface, so the strokes near it need none. Methods of Hero (with pcb's strokes).

{Mesh} = require 'glmesh'
{strip} = require 'shapes'
{CELL, SPOT, PAPER_T, CLAD_TOP} = require 'paint'

SPACING = 10                                    # mm between touches along a stroke (live's `spacing`)
HOP = 1.2                                       # mm the pen lifts between touches and strokes
FEEL = 2                                        # mm/s, a touch's way down (PROBE)
KNOWN = [60, 196, 104]                          # ground a touch vouches for (the camera's found green)

far = (known, p) ->                             # mm to the nearest touch
  d = Infinity
  d = Math.min d, Math.hypot(q[0] - p[0], q[1] - p[1]) for q in known
  d

along = (pts, d) ->                             # the point d mm along
  for i in [1...pts.length]
    l = Math.hypot pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]
    if d <= l or i is pts.length - 1
      w = Math.min 1, d / (l or 1)
      return [pts[i - 1][0] + (pts[i][0] - pts[i - 1][0]) * w, pts[i - 1][1] + (pts[i][1] - pts[i - 1][1]) * w]
    d -= l
  pts[0]

scout = (pts, known) ->                         # live.py's scout_points: the touches a stroke needs, in their order
  total = 0
  total += Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]) for i in [1...pts.length]
  n = Math.ceil total / SPACING - 0.5
  marks = (along(pts, total * k / n) for k in [1..n] by 1)
  keep = (p for p in marks when far(known, p) > SPACING / 2)
  if far(known, pts[0]) > SPACING / 4           # (the pen-down: touched unless one is very near, `skip_near` 2.5)
    keep = [pts[0]].concat(p for p in keep when far([pts[0]], p) > SPACING / 2)
  keep.reverse()

module.exports =
  scoutInit: ->                                 # every stroke's touches, in the order they are plotted
    @touchPts = []
    @touchUpto = []                             # how many are done once stroke i is drawn
    @touchOf = for s in @strokes
      mine = scout s, @touchPts
      @touchPts.push mine...
      @touchUpto.push @touchPts.length
      mine

  # the first strokes as limn plotted them: the touches each needs, then the line
  touchSteps: (n, speed, rest) ->
    steps = []
    said = ['the stroke touched first, from its end'
            'next to it: known ground, no touch'
            'a longer one: only its ends']
    done = 0
    for s, i in @strokes[...n]
      steps.push ['scout', i], ['say', said[i] or null], ['move', {pen: HOP}], rest(0.6)
      mine = @touchOf[i]
      for p in mine
        done += 1
        steps.push ['move', {X: p[0], Y: p[1], pen: HOP}], ['move', {pen: 0}, {F: FEEL}], ['cell', 1, 0.08],
          ['touched', done], rest(0.25), ['cell', 0, 0.12]
        steps.push ['move', {pen: HOP}] unless p is s[0]
      steps.push ['move', {X: s[0][0], Y: s[0][1], pen: HOP}], ['move', {pen: 0}] unless mine[mine.length - 1] is s[0]
      steps.push ['line', s, speed], ['move', {pen: HOP}], rest(0.3)
    steps.concat [['say', null], ['scout', null]]

  touchReset: ->
    @scoutOn = null                             # the stroke whose touches are shown
    @touchedN = 0                               # touches done

  touchesNow: ->                                # the time-lapse: each stroke's as it is reached
    return @touchedN unless @lapsing and @lapse > 0 and @carried and not @carried.knife
    i = @lapseAt[0] + @realN
    @touchUpto[Math.min i, @touchUpto.length - 1]

  strokesBox: ->                                # the strokes shown, on the clad
    pts = [].concat (@worldOf(p...) for p in s for s in @strokes[...@realN])...
    xs = (p[0] for p in pts)
    ys = (p[1] for p in pts)
    [[Math.min(xs...) - 4, Math.min(ys...) - 7, @paperZ], [Math.max(xs...) + 4, Math.max(ys...) + 7, @paperZ + 16]]

  # what is known: a dot where the pen touched, the ground round it that needs no other; the stroke to come, dashed
  touchMarks: (toon, dyn) ->
    n = @touchesNow()
    shown = @scoutOn?
    return unless @cladOn and (shown or (@lapsing and n > 0))
    z = @paperZ + PAPER_T + CLAD_TOP + 0.3
    if shown
      m = new Mesh
      for p in @touchPts[...n]
        w = @worldOf p...
        k = 40
        N = [0, 0, 1]
        r = SPACING / 2
        for i in [0...k]
          a = 2 * Math.PI * i / k
          b = 2 * Math.PI * (i + 1) / k
          m.tri [w[0], w[1], z], [w[0] + r * Math.cos(a), w[1] + r * Math.sin(a), z],
            [w[0] + r * Math.cos(b), w[1] + r * Math.sin(b), z], N, N, N, KNOWN, 0, 3, 1
      toon.alpha 0.13
      toon.draw dyn.ground.set(m)
      toon.alpha 1
    m = new Mesh
    if shown
      s = (@worldOf(p...) for p in @strokes[@scoutOn])
      for i in [1...s.length]
        l = Math.hypot s[i][0] - s[i - 1][0], s[i][1] - s[i - 1][1]
        for d in [0...l] by 1.6
          e = Math.min l, d + 0.9
          at = (x) -> [s[i - 1][0] + (s[i][0] - s[i - 1][0]) * x / l, s[i - 1][1] + (s[i][1] - s[i - 1][1]) * x / l, z]
          strip m, at(d), at(e), 0.16, SPOT, z
      @touchDot m, p, 0.5, SPOT, z + 0.01 for p in @touchOf[@scoutOn]
    @touchDot m, p, (if shown then 0.62 else 0.5), CELL, z + 0.02 for p in @touchPts[...n]
    toon.draw dyn.dots.set(m)

  touchDot: (m, p, r, col, z) ->
    w = @worldOf p...
    N = [0, 0, 1]
    k = 14
    for i in [0...k]
      a = 2 * Math.PI * i / k
      b = 2 * Math.PI * (i + 1) / k
      m.tri [w[0], w[1], z], [w[0] + r * Math.cos(a), w[1] + r * Math.sin(a), z],
        [w[0] + r * Math.cos(b), w[1] + r * Math.sin(b), z], N, N, N, col, 0, 3, 1
    return
