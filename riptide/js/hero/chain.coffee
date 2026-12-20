# chain: the drag chain follows the carriage (its links on a curve of the right length), and its cables with it.
# Methods of Hero.

{sub, add, scale, unit} = require 'vec'
{Mesh, Dyn} = require 'glmesh'
{catmull, frames, sweep, tube} = require 'shapes'
{EXTRA_ID, RIBBON, RIBBON_RED, CAT6, USBC} = require 'paint'

MAX_JOINT = 72 * Math.PI / 180                  # a link turns at most this on the next (the rest pose's most: 68)

solve3 = (A, b) ->                              # A x = b for 3 x 3 (Cramer); null if singular
  det = (M) -> M[0][0] * (M[1][1] * M[2][2] - M[1][2] * M[2][1]) - M[0][1] * (M[1][0] * M[2][2] - M[1][2] * M[2][0]) +
    M[0][2] * (M[1][0] * M[2][1] - M[1][1] * M[2][0])
  d = det A
  return null if Math.abs(d) < 1e-9
  for c in [0..2]
    M = (row.slice() for row in A)
    M[r][c] = b[r] for r in [0..2]
    det(M) / d

module.exports =
  # the chain's pins for a carriage shifted by `shift`: a stiff chain. Its links one pitch each, the first leaving the
  # carriage and the last arriving at the anchor as they do at rest (clamped), and of all the shapes that do, the one
  # that bends least (sum of its joints' angles squared, each joint at most MAX_JOINT). Found from the rest pose, the
  # carriage moved there in steps: the same shape, played or seeked
  chainShape: (shift) ->
    key = "#{shift[0].toFixed(2)} #{shift[1].toFixed(2)}"
    return @chainLast[1] if @chainLast?[0] is key
    {P, n, pitch, t0, tn} = @chain
    m = n - 1                                   # joints between links
    a0 = Math.atan2 t0[1], t0[0]
    an = Math.atan2 tn[1], tn[0]
    wrap = (a) -> Math.atan2 Math.sin(a), Math.cos(a)
    @chainRest ?= do ->                         # the rest pose's joint angles
      dirs = (Math.atan2(P[i + 1][1] - P[i][1], P[i + 1][0] - P[i][0]) for i in [0...n])
      dirs[0] = a0
      (wrap(dirs[i] - dirs[i - 1]) for i in [1...n])
    th = @chainRest.slice()
    qn = [P[n][0], P[n][1]]
    shape = (q0) ->                             # pins and each link's direction for the joints th
      phi = [a0]
      phi.push phi[i - 1] + th[i - 1] for i in [1...n]
      pts = [q0]
      for i in [0...n]
        pts.push [pts[i][0] + pitch * Math.cos(phi[i]), pts[i][1] + pitch * Math.sin(phi[i])]
      {pts, phi}
    STEPS = 8
    for s in [1..STEPS]
      q0 = [P[0][0] + shift[0] * s / STEPS, P[0][1] + shift[1] * s / STEPS]
      for it in [0...6]
        {pts, phi} = shape q0
        g = [pts[n][0] - qn[0], pts[n][1] - qn[1], wrap(phi[n - 1] - an)]
        # J: how the end's x, y and the last link's direction move with each joint
        J = [[], [], []]
        sx = sy = 0
        for i in [n - 1..1] by -1
          sx -= pitch * Math.sin phi[i]
          sy += pitch * Math.cos phi[i]
          J[0][i - 1] = sx
          J[1][i - 1] = sy
          J[2][i - 1] = 1
        # the least bending th' with J th' = J th - g (the constraints, linearised here)
        b = for r in [0..2]
          v = -g[r]
          v += J[r][j] * th[j] for j in [0...m]
          v
        A = for r in [0..2]
          for c in [0..2]
            v = 0
            v += J[r][j] * J[c][j] for j in [0...m]
            v
        y = solve3 A, b
        continue unless y
        for j in [0...m]
          want = J[0][j] * y[0] + J[1][j] * y[1] + J[2][j] * y[2]
          th[j] = Math.max(-MAX_JOINT, Math.min(MAX_JOINT, th[j] + 0.8 * (want - th[j])))
    {pts} = shape [P[0][0] + shift[0], P[0][1] + shift[1]]
    pts[n] = qn                                 # held at the anchor (what the joints' limit left over is hidden
    @chainLast = [key, pts]                     # in the last link)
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
