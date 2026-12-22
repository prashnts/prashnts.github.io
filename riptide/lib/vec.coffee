# vec: 3-vectors as [x, y, z], 4x4 matrices column-major (as GL wants them), boxes [[lo], [hi]], easings.

IDENT = new Float32Array [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]

sub = (a, b) -> [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
add = (a, b) -> [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
scale = (a, k) -> [a[0] * k, a[1] * k, a[2] * k]
dot = (a, b) -> a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
cross = (a, b) -> [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
length = (a) -> Math.sqrt dot a, a
unit = (a) ->
  l = length(a) or 1
  [a[0] / l, a[1] / l, a[2] / l]
perp = (n) ->                                   # some unit vector square to n
  unit cross n, (if Math.abs(n[0]) < 0.9 then [1, 0, 0] else [0, 1, 0])
lerp = (a, b, t) -> a + (b - a) * t

M4 =
  mul: (a, b) ->
    o = new Float32Array 16
    for c in [0..3]
      for r in [0..3]
        o[c * 4 + r] = a[r] * b[c * 4] + a[4 + r] * b[c * 4 + 1] +
          a[8 + r] * b[c * 4 + 2] + a[12 + r] * b[c * 4 + 3]
    o
  translate: (t) -> new Float32Array [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, t[0], t[1], t[2], 1]
  lookAt: (eye, at, up) ->
    z = unit sub eye, at
    x = unit cross up, z
    y = cross z, x
    new Float32Array [x[0], y[0], z[0], 0, x[1], y[1], z[1], 0, x[2], y[2], z[2], 0,
      -dot(x, eye), -dot(y, eye), -dot(z, eye), 1]
  rotate: (d, a) ->                             # about the unit axis d, a radians
    [x, y, z] = d
    c = Math.cos a
    s = Math.sin a
    t = 1 - c
    new Float32Array [t * x * x + c, t * x * y + s * z, t * x * z - s * y, 0,
      t * x * y - s * z, t * y * y + c, t * y * z + s * x, 0,
      t * x * z + s * y, t * y * z - s * x, t * z * z + c, 0, 0, 0, 0, 1]
  about: (c, d, a) ->                           # about the axis through c along d
    M4.mul M4.translate(c), M4.mul(M4.rotate(d, a), M4.translate(scale(c, -1)))
  ortho: (hw, hh, near, far) ->
    new Float32Array [1 / hw, 0, 0, 0, 0, 1 / hh, 0, 0, 0, 0, -2 / (far - near), 0,
      0, 0, -(far + near) / (far - near), 1]

xf = (m, p) ->                                  # a point through a matrix
  [m[0] * p[0] + m[4] * p[1] + m[8] * p[2] + m[12], m[1] * p[0] + m[5] * p[1] + m[9] * p[2] + m[13],
   m[2] * p[0] + m[6] * p[1] + m[10] * p[2] + m[14]]

unrigid = (m) ->                                # the inverse of a turn and a shift
  t = [m[12], m[13], m[14]]
  new Float32Array [m[0], m[4], m[8], 0, m[1], m[5], m[9], 0, m[2], m[6], m[10], 0,
    -dot([m[0], m[1], m[2]], t), -dot([m[4], m[5], m[6]], t), -dot([m[8], m[9], m[10]], t), 1]

boxOfPoints = (p, n = p.length / 3) ->          # the box of n points in a flat [x, y, z, ...] array
  lo = [Infinity, Infinity, Infinity]
  hi = [-Infinity, -Infinity, -Infinity]
  for j in [0...n * 3] by 3
    for a in [0..2]
      lo[a] = Math.min lo[a], p[j + a]
      hi[a] = Math.max hi[a], p[j + a]
  [lo, hi]

centre = (b) -> [(b[0][0] + b[1][0]) / 2, (b[0][1] + b[1][1]) / 2, (b[0][2] + b[1][2]) / 2]
union = (boxes) ->
  [[0, 1, 2].map((a) -> Math.min((b[0][a] for b in boxes)...)), [0, 1, 2].map((a) -> Math.max((b[1][a] for b in boxes)...))]
span = (b, d) ->                                # a box's extent along a direction
  lo = Infinity
  hi = -Infinity
  for x in [b[0][0], b[1][0]]
    for y in [b[0][1], b[1][1]]
      for z in [b[0][2], b[1][2]]
        v = dot [x, y, z], d
        lo = Math.min lo, v
        hi = Math.max hi, v
  [lo, hi]

# a camera's frame for yaw (0 looks along -x) and pitch, degrees: dir from the target to the eye
basis = (yaw, pitch) ->
  y = yaw * Math.PI / 180
  p = pitch * Math.PI / 180
  dir = [Math.cos(p) * Math.cos(y), Math.cos(p) * Math.sin(y), Math.sin(p)]
  right = unit cross([0, 0, 1], dir)
  up = cross dir, right
  {dir, right, up}

# ---- easings: t in 0..1 (clamped) -> 0..1

smooth = (t) ->
  t = Math.min(Math.max(t, 0), 1)
  t * t * (3 - 2 * t)

easeOut = (t) ->                                # a little past, then back: the whimsy
  t = Math.min(Math.max(t, 0), 1)
  c = 1.2
  1 + (c + 1) * (t - 1) ** 3 + c * (t - 1) ** 2

snapIn = (t, k = 2.4) -> Math.min(1, Math.max(0, t) ** k)   # faster and faster, then stops: a magnet's pull

module.exports = {IDENT, sub, add, scale, dot, cross, length, unit, perp, lerp, M4, xf, unrigid, boxOfPoints, centre, union, span,
  basis, smooth, easeOut, snapIn}
