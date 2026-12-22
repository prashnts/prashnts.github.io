# peel: the Kapton over the pads coming off, piece by piece, as film does: one edge lifts, the piece rolls back over
# itself along a front that crosses it, and it is pulled away. Methods of Hero (pcb.coffee draws the rest of the film).
#
# A piece is cut once into thin slabs across the way it is pulled, its points as [s, q]: s mm along the pull from the
# edge that lifts first, q across. Each frame only maps them: flat ahead of the front, round a roll behind it, then
# straight on where it is held.

{dot, lerp, smooth} = require 'vec'
{Mesh, Dyn} = require 'glmesh'
{triangulate} = require 'earcut'
{KAPTON} = require 'paint'

LEAN = 0.32                                     # rad: the pull is this much off a piece's long side: a corner first
HELD = 128 * Math.PI / 180                      # how far round the roll goes before the film runs straight to the hand
EDGE = 0.1                                      # mm: a piece's cut edge, drawn dark (the knife's line, as ink draws it)
CUT = [62, 44, 26]
ALONE = 0.34                                    # the first piece's part of the whole time (it is seen close)

clipS = (poly, at, side) ->                     # a convex polygon of [s, q]: what has side * (s - at) >= 0
  out = []
  for A, i in poly
    B = poly[(i + 1) % poly.length]
    a = side * (A[0] - at)
    b = side * (B[0] - at)
    out.push A if a >= 0
    if (a >= 0) isnt (b >= 0)
      t = a / (a - b)
      out.push [at, lerp(A[1], B[1], t)]
  out

slabs = (tris, step) ->                         # triangles of [s, q] cut every `step` mm of s
  out = []
  for t in tris
    s0 = Math.min t[0][0], t[1][0], t[2][0]
    s1 = Math.max t[0][0], t[1][0], t[2][0]
    for k in [Math.floor(s0 / step)..Math.floor(s1 / step)]
      p = clipS clipS(t, k * step, 1), (k + 1) * step, -1
      out.push [p[0], p[i], p[i + 1]] for i in [1...p.length - 1] if p.length > 2
  out

module.exports =
  peelInit: (windows, first) ->                 # windows: [{rings}] in K; first: a point in the one that goes first
    G = @pcbGl
    pieces = for w in windows
      xs = (p[0] for p in w.rings[0])
      ys = (p[1] for p in w.rings[0])
      [x0, x1, y0, y1] = [Math.min(xs...), Math.max(xs...), Math.min(ys...), Math.max(ys...)]
      th = if x1 - x0 >= y1 - y0 then -LEAN else -Math.PI / 2 - LEAN   # to the right, or towards the front
      d = [Math.cos(th), Math.sin(th)]
      e = [-d[1], d[0]]
      s0 = Math.min((dot([p[0], p[1], 0], [d[0], d[1], 0]) for p in w.rings[0])...)
      sq = (p) -> [p[0] * d[0] + p[1] * d[1] - s0, p[0] * e[0] + p[1] * e[1]]
      rings = ((sq p for p in r) for r in w.rings)
      pts = [].concat rings...
      len = Math.max((p[0] for p in rings[0])...)
      R = Math.max 0.7, Math.min(1.9, 0.2 * len)
      idx = triangulate rings
      face = slabs ([pts[idx[j]], pts[idx[j + 1]], pts[idx[j + 2]]] for j in [0...idx.length] by 3), R * 0.22
      edge = []
      for r, k in rings                         # the cut edge: a thin band inside each outline
        area = 0
        area += p[0] * r[(i + 1) % r.length][1] - r[(i + 1) % r.length][0] * p[1] for p, i in r
        inward = (if area > 0 then 1 else -1) * (if k then -1 else 1)
        for p, i in r
          q = r[(i + 1) % r.length]
          l = Math.hypot(q[0] - p[0], q[1] - p[1]) or 1
          n = [-(q[1] - p[1]) / l * EDGE * inward, (q[0] - p[0]) / l * EDGE * inward]
          a = [p[0] + n[0], p[1] + n[1]]
          b = [q[0] + n[0], q[1] + n[1]]
          edge.push [p, q, b], [p, b, a]
      {d, e, s0, len, R, face, edge: slabs(edge, R * 0.22), x: x0, size: Math.sqrt((x1 - x0) * (y1 - y0)),
      first: x0 <= first[0] <= x1 and y0 - 0.01 <= first[1] <= y1 + 0.01}
    # when each goes: the first alone, then the rest across the boards, the next one started before the last is off
    pieces.sort (a, b) -> (b.first - a.first) or (a.x - b.x)
    t = 0
    for p, k in pieces
      p.t0 = t
      p.t1 = t + 1 + 0.35 * p.size
      t = if k then t + 0.42 * (p.t1 - p.t0) else p.t1
    end = Math.max((p.t1 for p in pieces[1..])...)
    one = pieces[0].t1
    for p, k in pieces
      f = (v) -> if k then ALONE + (1 - ALONE) * (v - one) / (end - one) else ALONE * v / one
      [p.t0, p.t1] = [f(p.t0), f(p.t1)]
    G.film = {pieces, dyn: new Dyn(@gl)}
    return

  peelFirst: -> ALONE                           # @peel once the first piece is off

  peelDraw: (toon, bench, a, z, id) ->          # @peel 0..1: the pieces still down, then each on its way (see-through)
    F = @pcbGl.film
    return unless F
    still = new Mesh
    for p in F.pieces
      u = (@peel - p.t0) / (p.t1 - p.t0)
      continue if u >= 1
      if u <= 0
        @pieceMesh still, p, 0, z, id
        continue
      front = if u < 0.72 then p.len * smooth(u / 0.72) * 0.999 else p.len + 0.45 * (u - 0.72) / 0.28 * (p.len + 14)
      m = new Mesh
      @pieceMesh m, p, front, z, id
      toon.alpha lerp(a, Math.min(1, a * 1.5), smooth(u * 6)) * (1 - smooth((u - 0.86) / 0.14))
      toon.draw F.dyn.set(m), bench
    toon.alpha a
    toon.draw F.dyn.set(still), bench
    return

  pieceMesh: (m, p, front, z, id) ->            # one piece, its roll's front that far along it
    {d, e, s0, R} = p
    [sh, ch] = [Math.sin(HELD), Math.cos(HELD)]
    at = ([s, q], up) ->                        # -> its place and normal (K)
      b = front - s                             # mm of film behind the front
      if b <= 0
        [x, h, nx, nz] = [s, 0, 0, 1]
      else if b < R * HELD
        th = b / R
        [x, h, nx, nz] = [front - R * Math.sin(th), R * (1 - Math.cos(th)), Math.sin(th), Math.cos(th)]
      else
        c = b - R * HELD
        [x, h, nx, nz] = [front - R * sh - c * ch, R * (1 - ch) + c * sh, sh, ch]
      x += s0 + up * nx
      [[x * d[0] + q * e[0], x * d[1] + q * e[1], z + h + up * nz], [nx * d[0], nx * d[1], nz]]
    for [list, col, up, bias] in [[p.face, KAPTON, 0, 1.2], [p.edge, CUT, 0.015, 1.6]]
      for t in list
        [A, na] = at t[0], up
        [B, nb] = at t[1], up
        [C, nc] = at t[2], up
        m.tri A, B, C, na, nb, nc, col, id, bias
    return
