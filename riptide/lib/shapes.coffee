# shapes: simple solids and strips into a Mesh (glmesh). Points are [x, y, z]; col is [r, g, b] bytes; id the part id;
# bias the depth bias (see glmesh).

{sub, add, scale, cross, length, unit, perp} = require 'vec'
{triangulate} = require 'earcut'

glowFan = (m, c, n, r, col, k = 10) ->          # a disc of light: its colour in the middle, nothing at the rim
  e1 = perp n
  e2 = cross n, e1
  for j in [0...k]
    a0 = 2 * Math.PI * j / k
    a1 = 2 * Math.PI * (j + 1) / k
    p0 = add c, add(scale(e1, r * Math.cos a0), scale(e2, r * Math.sin a0))
    p1 = add c, add(scale(e1, r * Math.cos a1), scale(e2, r * Math.sin a1))
    m.triC c, p0, p1, n, col, [0, 0, 0], [0, 0, 0], 0, 0, 1
  return

strip = (m, a, b, w, col, z) ->                 # a flat line at height z (normal up), w wide
  d = sub b, a
  side = scale unit([-d[1], d[0], 0]), w / 2
  n = [0, 0, 1]
  A = [a[0] + side[0], a[1] + side[1], z]
  B = [b[0] + side[0], b[1] + side[1], z]
  C = [b[0] - side[0], b[1] - side[1], z]
  D = [a[0] - side[0], a[1] - side[1], z]
  m.tri A, B, C, n, n, n, col, 0, 3, 1
  m.tri A, C, D, n, n, n, col, 0, 3, 1

catmull = (P, k = 5) ->                         # a smooth line through the points, k pieces between two
  out = [P[0]]
  for i in [0...P.length - 1]
    p0 = P[Math.max(0, i - 1)]
    p1 = P[i]
    p2 = P[i + 1]
    p3 = P[Math.min(P.length - 1, i + 2)]
    for j in [1..k]
      t = j / k
      t2 = t * t
      t3 = t2 * t
      out.push (0.5 * (2 * p1[a] + (p2[a] - p0[a]) * t + (2 * p0[a] - 5 * p1[a] + 4 * p2[a] - p3[a]) * t2 +
        (3 * p1[a] - p0[a] - 3 * p2[a] + p3[a]) * t3) for a in [0..2])
  out

frames = (C) ->                                 # along a line: tangent, a side kept level, and up
  side = null
  for c, i in C
    T = unit sub(C[Math.min(C.length - 1, i + 1)], C[Math.max(0, i - 1)])
    s = cross T, [0, 0, 1]
    side = if length(s) > 0.2 then unit(s) else (side or perp T)
    {c, T, side, up: cross(side, T)}

sweep = (mesh, F, prof, cols, id, bias, smoothN) ->   # a closed profile [[side, up]...] along the frames F
  at = (f, q) -> add f.c, add(scale(f.side, q[0]), scale(f.up, q[1]))
  for i in [0...F.length - 1]
    f0 = F[i]
    f1 = F[i + 1]
    for j in [0...prof.length]
      q0 = prof[j]
      q1 = prof[(j + 1) % prof.length]
      if smoothN
        n0 = unit add(scale(f0.side, q0[0] - smoothN[0]), scale(f0.up, q0[1] - smoothN[1]))
        n1 = unit add(scale(f0.side, q1[0] - smoothN[0]), scale(f0.up, q1[1] - smoothN[1]))
      else
        n0 = n1 = unit add(scale(f0.side, q1[1] - q0[1]), scale(f0.up, q0[0] - q1[0]))
      col = cols[j] or cols[0]
      mesh.tri at(f0, q0), at(f0, q1), at(f1, q1), n0, n1, n1, col, id, bias, 0
      mesh.tri at(f0, q0), at(f1, q1), at(f1, q0), n0, n1, n0, col, id, bias, 0
  return

tube = (mesh, F, cx, cy, r, col, id, bias) ->
  prof = for j in [0...10]
    a = 2 * Math.PI * j / 10
    [cx + r * Math.cos(a), cy + r * Math.sin(a)]
  sweep mesh, F, prof, [col], id, bias, [cx, cy]

lathe = (mesh, a, d, prof, col, id, bias, n = 16, fx = 0) ->   # a profile [[t, r]...] turned about the axis a + t d
  e1 = perp d
  e2 = cross d, e1
  rim = for j in [0..n]
    th = 2 * Math.PI * j / n
    add scale(e1, Math.cos th), scale(e2, Math.sin th)
  for i in [0...prof.length - 1]
    [t0, r0] = prof[i]
    [t1, r1] = prof[i + 1]
    dt = t1 - t0
    dr = r1 - r0
    continue if Math.abs(dt) + Math.abs(dr) < 1e-9
    for j in [0...n]
      u0 = rim[j]
      u1 = rim[j + 1]
      A = add a, add(scale(d, t0), scale(u0, r0))
      B = add a, add(scale(d, t0), scale(u1, r0))
      C = add a, add(scale(d, t1), scale(u1, r1))
      D = add a, add(scale(d, t1), scale(u0, r1))
      na = unit add(scale(d, -dr), scale(u0, dt))
      nb = unit add(scale(d, -dr), scale(u1, dt))
      mesh.tri A, B, C, na, nb, nb, col, id, bias, fx if r0 > 1e-6
      mesh.tri A, C, D, na, nb, na, col, id, bias, fx if r1 > 1e-6
  return

prism = (mesh, a, d, poly, t0, t1, col, id, bias) ->   # a polygon [[x, y]...] (in the plane square to d) from t0 to t1
  e1 = perp d
  e2 = cross d, e1
  at = (p, t) -> add a, add(scale(d, t), add(scale(e1, p[0]), scale(e2, p[1])))
  for p, i in poly
    q = poly[(i + 1) % poly.length]
    nn = unit add(scale(e1, q[1] - p[1]), scale(e2, p[0] - q[0]))
    mesh.tri at(p, t0), at(q, t0), at(q, t1), nn, nn, nn, col, id, bias, 0
    mesh.tri at(p, t0), at(q, t1), at(p, t1), nn, nn, nn, col, id, bias, 0
  idx = triangulate [poly]
  for t in [t0, t1]
    nn = if t is t1 then d else scale(d, -1)
    for j in [0...idx.length] by 3
      mesh.tri at(poly[idx[j]], t), at(poly[idx[j + 1]], t), at(poly[idx[j + 2]], t), nn, nn, nn, col, id, bias, 0
  return

boxMesh = (mesh, lo, hi, col, id, bias) ->
  c = scale add(lo, hi), 0.5
  h = scale sub(hi, lo), 0.5
  for [ax, s] in [[0, 1], [0, -1], [1, 1], [1, -1], [2, 1], [2, -1]]
    nn = [0, 0, 0]
    nn[ax] = s
    q = for [u, v] in [[-1, -1], [1, -1], [1, 1], [-1, 1]]
      p = [0, 0, 0]
      p[ax] = s
      p[(ax + 1) % 3] = u
      p[(ax + 2) % 3] = v
      [c[0] + p[0] * h[0], c[1] + p[1] * h[1], c[2] + p[2] * h[2]]
    mesh.tri q[0], q[1], q[2], nn, nn, nn, col, id, bias, 0
    mesh.tri q[0], q[2], q[3], nn, nn, nn, col, id, bias, 0
  return

module.exports = {glowFan, strip, catmull, frames, sweep, tube, lathe, prism, boxMesh}
