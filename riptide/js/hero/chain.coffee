# chain: the drag chain follows the carriage (its links on a curve of the right length), and its cables with it.
# Methods of Hero.

{sub, add, scale, unit} = require 'vec'
{Mesh, Dyn} = require 'glmesh'
{catmull, frames, sweep, tube} = require 'shapes'
{EXTRA_ID, RIBBON, RIBBON_RED, CAT6, USBC} = require 'paint'

module.exports =
  # the chain's pins for a carriage shifted by `shift`: a curve that leaves the carriage and arrives at the anchor
  # the way the links do at rest, its bulge (k) found so that n chords of one pitch end at the anchor
  chainShape: (shift) ->
    key = "#{shift[0].toFixed(2)} #{shift[1].toFixed(2)}"
    return @chainLast[1] if @chainLast?[0] is key
    {P, n, pitch, t0, tn} = @chain
    q0 = [P[0][0] + shift[0], P[0][1] + shift[1]]
    qn = [P[n][0], P[n][1]]
    curve = (k, u) ->                           # Hermite: q0 along t0, qn along tn
      u2 = u * u
      u3 = u2 * u
      a = 2 * u3 - 3 * u2 + 1
      b = u3 - 2 * u2 + u
      c = -2 * u3 + 3 * u2
      d = u3 - u2
      [a * q0[0] + b * k * t0[0] + c * qn[0] + d * k * tn[0], a * q0[1] + b * k * t0[1] + c * qn[1] + d * k * tn[1]]
    S = 160
    sample = (k) ->                             # the curve as S segments, with the length up to each point
      pts = [curve(k, 0)]
      acc = [0]
      for j in [1..S]
        c = curve k, j / S
        acc.push acc[j - 1] + Math.hypot(c[0] - pts[j - 1][0], c[1] - pts[j - 1][1])
        pts.push c
      {pts, acc}
    L = n * pitch                               # the bulge whose curve is as long as the chain (smooth in the inputs)
    lo = 0
    hi = 3 * L
    for it in [0...30]
      mid = (lo + hi) / 2
      if sample(mid).acc[S] < L then lo = mid else hi = mid
    {pts: c, acc} = sample (lo + hi) / 2
    at = (len) ->                               # the point that far along the curve
      j = 0
      j += 1 while j < S - 1 and acc[j + 1] < len
      w = (len - acc[j]) / ((acc[j + 1] - acc[j]) or 1)
      [c[j][0] + (c[j + 1][0] - c[j][0]) * w, c[j][1] + (c[j + 1][1] - c[j][1]) * w]
    pts = (at(i * acc[S] / n) for i in [0..n])
    toward = (a, b) ->                          # a point one pitch from a, towards b
      d = Math.hypot(b[0] - a[0], b[1] - a[1]) or 1
      [a[0] + (b[0] - a[0]) / d * pitch, a[1] + (b[1] - a[1]) / d * pitch]
    for pass in [0...4]                         # links exactly one pitch, both ends held
      pts[n] = qn
      for i in [n - 1..1] by -1
        pts[i] = toward pts[i + 1], pts[i]
      pts[0] = q0
      for i in [1...n]
        pts[i] = toward pts[i - 1], pts[i]
    pts[n] = qn
    @chainLast = [key, pts]
    pts

  # the drag chain's cables: the 10-way ribbon (26 AWG, on edge), two CAT6 (silicone, Ø2.5) and a USB-C (Ø3.8), along
  # the links' middle, out of the carriage end into the head and out of the far end down the duct
  cablesBuild: ->
    return null unless @chain
    o = @offsets().Y
    key = "#{o[0].toFixed(2)} #{o[1].toFixed(2)}"
    return @cables.dyn if @cables?.key is key
    @cables ?= {dyn: new Dyn(@gl)}
    @cables.key = key
    pins = @chainShape o
    P = @chain.P
    n = @chain.n
    pts = ([pins[i][0], pins[i][1], P[i][2]] for i in [0..n])
    t0 = unit sub(pts[1], pts[0])
    tn = unit sub(pts[n], pts[n - 1])
    a = pts[0]
    b = pts[n]
    path = [add(a, add(scale(t0, -12), [0, 0, -16])), add(a, add(scale(t0, -10), [0, 0, -6])), add(a, scale(t0, -4))]
    path = path.concat pts, [add(b, scale(tn, 6)), add(b, add(scale(tn, 9), [0, 0, -8])),
                             add(b, add(scale(tn, 10), [0, 0, -30])), add(b, add(scale(tn, 10), [0, 0, -52]))]
    F = frames catmull(path, 6)
    m = new Mesh
    id = if @probing then 0 else EXTRA_ID - 30
    sweep m, F, [[-2.3, -6.35], [-1.4, -6.35], [-1.4, 6.35], [-2.3, 6.35]], [RIBBON, RIBBON, RIBBON_RED, RIBBON], id, 0.8
    tube m, F, 1.4, -4.0, 1.9, USBC, id + 1, 0.8
    tube m, F, 1.6, 0.4, 1.25, CAT6, id + 2, 0.8
    tube m, F, 1.6, 3.2, 1.25, CAT6, id + 3, 0.8
    @cables.dyn.set m
