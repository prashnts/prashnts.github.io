# cadstream: the CAD model format hero_fc.py writes (/models/cad/limn/hero): <model>.json (parts, groups, palette,
# origin, q) + <model>.bin (gzipped int16 records). A record is a face: 1 flat (loops of lines and arcs, holes),
# 2 revolved (cylinder or cone patch), 3 mesh, 4 box, 5 grid (fillets); each with its palette index.
#
#   rd = new Reader stream, meta; rd.i = part.s; decodePart rd, part.e, sink, (sink, at) -> ...sink.t...

{sub, add, scale, dot, cross, length, unit, perp} = require 'vec'
{triangulate, area2} = require 'earcut'

class Sink                                      # one record's triangles, coloured once the record is read
  constructor: ->
    @t = []
  begin: (@pal) ->
    @t.length = 0
  tri: (a, b, c, na, nb, nc) ->
    @t.push a, b, c, na, nb, nc
  range: ->                                     # z extent and mean |normal z| (fills go by these)
    lo = Infinity
    hi = -Infinity
    nz = 0
    for j in [0...@t.length] by 6
      for p in [@t[j], @t[j + 1], @t[j + 2]]
        lo = Math.min lo, p[2]
        hi = Math.max hi, p[2]
      nz += Math.abs @t[j + 3][2]
    [lo, hi, nz / Math.max(1, @t.length / 6)]

arcStep = (r) ->                                # angle per segment for a radius (mm): chord error ~0.03 mm
  s = if r > 0.03 then 2 * Math.acos(1 - 0.03 / r) else 1
  Math.min(Math.max(s, 4 * Math.PI / 180), 20 * Math.PI / 180)

arcPoints = (a, m, b) ->                        # points after a, through m, to b (b included)
  u = sub m, a
  v = sub b, a
  w = cross u, v
  ww = dot w, w
  return [b] if ww < 1e-12
  c = add a, scale(add(scale(cross(v, w), dot(u, u)), scale(cross(w, u), dot(v, v))), 1 / (2 * ww))
  r = length sub a, c
  e1 = unit sub a, c
  e2 = cross unit(w), e1
  bb = sub b, c
  end = Math.atan2 dot(bb, e2), dot(bb, e1)
  end += 2 * Math.PI if end <= 0
  n = Math.max 1, Math.ceil(end / arcStep(r))
  for i in [1..n]
    t = end * i / n
    add c, add(scale(e1, r * Math.cos(t)), scale(e2, r * Math.sin(t)))

class Reader
  constructor: (@s, meta) ->
    @o = meta.origin
    @q = meta.q or 0.05                         # mm per unit
    @i = 0
  int: -> @s[@i++]
  pt: -> [@o[0] + @s[@i++] * @q, @o[1] + @s[@i++] * @q, @o[2] + @s[@i++] * @q]
  q3: -> [@s[@i++], @s[@i++], @s[@i++]]
  dir: -> unit [@s[@i++] / 32767, @s[@i++] / 32767, @s[@i++] / 32767]
  at: (q) -> [@o[0] + q[0] * @q, @o[1] + q[1] * @q, @o[2] + q[2] * @q]   # a point from integer units

partBox = (p) -> [p.b[0..2], p.b[3..5]]         # a part's box from its json entry

recordLength = (s, i) ->                        # int16s in the record at i (see hero_fc.py)
  switch s[i]
    when 1
      j = i + 5
      nl = s[j++]
      for l in [0...nl]
        ns = s[j]
        if ns is -1
          j += 5
          continue
        j += 4
        for k in [0...ns]
          j += if s[j] is 0 then 4 else 7
      j - i
    when 2 then 16
    when 3 then 4 + s[i + 2] * 3 + s[i + 3] * 3
    when 4 then 12
    when 5 then 4 + s[i + 2] * s[i + 3] * 3
    else throw new Error "record #{s[i]} at #{i}"

mainColour = (s, start, end, skip) ->           # the palette index most of a part's records use (skip: not this one)
  count = {}
  i = start
  while i < end
    count[s[i + 1]] = (count[s[i + 1]] or 0) + 1
    i += recordLength s, i
  best = null
  for k, n of count when +k isnt skip and (best is null or n > count[best])
    best = k
  +best

boxRecord = (rd, at) ->                         # a box record's centre, half sizes and axes
  rd.i = at + 2
  c = rd.pt()
  h = [rd.int() * rd.q, rd.int() * rd.q, rd.int() * rd.q]
  q = (rd.int() / 32767 for k in [0..3])
  {c, h, axes: ([[1, 0, 0], [0, 1, 0], [0, 0, 1]].map (v) -> quatRot q, v)}

quatRot = ([qx, qy, qz, qw], v) ->
  tx = 2 * (qy * v[2] - qz * v[1])
  ty = 2 * (qz * v[0] - qx * v[2])
  tz = 2 * (qx * v[1] - qy * v[0])
  [v[0] + qw * tx + (qy * tz - qz * ty), v[1] + qw * ty + (qz * tx - qx * tz), v[2] + qw * tz + (qx * ty - qy * tx)]

decodePart = (rd, end, sink, emit) ->
  while rd.i < end
    at = rd.i
    t = rd.int()
    sink.begin rd.int()
    switch t
      when 1 then plane rd, sink
      when 2 then revolved rd, sink
      when 3                                    # mesh
        nv = rd.int()
        nt = rd.int()
        q = [0, 0, 0]
        pts = for j in [0...nv]
          q = [q[0] + rd.int(), q[1] + rd.int(), q[2] + rd.int()]
          rd.at q
        nor = (([0, 0, 0]) for j in [0...nv])
        tris = for j in [0...nt]
          [rd.int(), rd.int(), rd.int()]
        for [a, b, c] in tris
          fn = cross sub(pts[b], pts[a]), sub(pts[c], pts[a])
          nor[a] = add nor[a], fn
          nor[b] = add nor[b], fn
          nor[c] = add nor[c], fn
        for [a, b, c] in tris
          sink.tri pts[a], pts[b], pts[c], unit(nor[a]), unit(nor[b]), unit(nor[c])
      when 4                                    # box
        c = rd.pt()
        h = [rd.int() * rd.q, rd.int() * rd.q, rd.int() * rd.q]
        qq = (rd.int() / 32767 for k in [0..3])
        corner = (d) -> add c, quatRot(qq, [d[0] * h[0], d[1] * h[1], d[2] * h[2]])
        for [ax, s] in [[0, 1], [0, -1], [1, 1], [1, -1], [2, 1], [2, -1]]
          nrm = [0, 0, 0]
          nrm[ax] = s
          nn = quatRot qq, nrm
          q4 = for [u, v] in [[-1, -1], [1, -1], [1, 1], [-1, 1]]
            d = [0, 0, 0]
            d[ax] = s
            d[(ax + 1) % 3] = u
            d[(ax + 2) % 3] = v
            corner d
          sink.tri q4[0], q4[1], q4[2], nn, nn, nn
          sink.tri q4[0], q4[2], q4[3], nn, nn, nn
      when 5                                    # grid
        nu = rd.int()
        nv = rd.int()
        q = [0, 0, 0]
        g = for a in [0...nu]
          for b in [0...nv]
            q = [q[0] + rd.int(), q[1] + rd.int(), q[2] + rd.int()]
            rd.at q
        nrm = (a, b) ->
          du = sub g[Math.min(a + 1, nu - 1)][b], g[Math.max(a - 1, 0)][b]
          dv = sub g[a][Math.min(b + 1, nv - 1)], g[a][Math.max(b - 1, 0)]
          unit cross du, dv
        N = (((nrm a, b) for b in [0...nv]) for a in [0...nu])
        for a in [0...nu - 1]
          for b in [0...nv - 1]
            sink.tri g[a][b], g[a + 1][b], g[a + 1][b + 1], N[a][b], N[a + 1][b], N[a + 1][b + 1]
            sink.tri g[a][b], g[a + 1][b + 1], g[a][b + 1], N[a][b], N[a + 1][b + 1], N[a][b + 1]
      else
        throw new Error "record #{t} at #{at}"
    emit sink, at
  return

plane = (rd, sink) ->
  n = rd.dir()
  nl = rd.int()
  loops = for l in [0...nl]
    ns = rd.int()
    if ns is -1
      c = rd.pt()
      r = rd.int() * rd.q
      e1 = perp n
      e2 = cross n, e1
      k = Math.max 8, Math.ceil(2 * Math.PI / arcStep(r))
      for j in [0...k]
        t = 2 * Math.PI * j / k
        add c, add(scale(e1, r * Math.cos(t)), scale(e2, r * Math.sin(t)))
    else
      q = rd.q3()
      cur = rd.at q
      pts = [cur]
      for s in [0...ns]
        if rd.int() is 0
          q = [q[0] + rd.int(), q[1] + rd.int(), q[2] + rd.int()]
          cur = rd.at q
          pts.push cur
        else
          m = [q[0] + rd.int(), q[1] + rd.int(), q[2] + rd.int()]
          q = [q[0] + rd.int(), q[1] + rd.int(), q[2] + rd.int()]
          nxt = rd.at q
          pts.push arcPoints(cur, rd.at(m), nxt)...
          cur = nxt
      d = sub pts[pts.length - 1], pts[0]
      pts.pop() if pts.length > 1 and dot(d, d) < 1e-8
      pts
  e1 = perp n
  e2 = cross n, e1
  rings = for l in loops
    for p in l
      [dot(p, e1), dot(p, e2)]
  big = 0                                       # the outline is the biggest ring
  for r, k in rings when Math.abs(area2 r) > Math.abs(area2 rings[big])
    big = k
  if big isnt 0
    [rings[0], rings[big]] = [rings[big], rings[0]]
    [loops[0], loops[big]] = [loops[big], loops[0]]
  flat = [].concat loops...
  idx = triangulate rings
  for j in [0...idx.length] by 3
    sink.tri flat[idx[j]], flat[idx[j + 1]], flat[idx[j + 2]], n, n, n
  return

revolved = (rd, sink) ->
  c0 = rd.pt()
  c1 = rd.pt()
  r0 = rd.int() * rd.q
  r1 = rd.int() * rd.q
  x = rd.dir()
  u0 = rd.int() / 32767 * 2 * Math.PI
  span = rd.int() / 32767 * 2 * Math.PI
  flags = rd.int()
  inward = (flags & 1) is 1
  ax = unit sub c1, c0
  y = cross ax, x
  y = scale y, -1 if flags & 2                  # a mirrored part: the angle turns the other way
  h = length sub c1, c0
  slope = (r0 - r1) / (h or 1)
  k = Math.max 1, Math.ceil(span / arcStep(Math.max r0, r1))
  ring0 = []
  ring1 = []
  nrm = []
  for j in [0..k]
    t = u0 + span * j / k
    d = add scale(x, Math.cos t), scale(y, Math.sin t)
    ring0.push add c0, scale(d, r0)
    ring1.push add c1, scale(d, r1)
    nn = unit add(d, scale(ax, slope))
    nrm.push if inward then scale(nn, -1) else nn
  for j in [0...k]
    sink.tri ring0[j], ring0[j + 1], ring1[j + 1], nrm[j], nrm[j + 1], nrm[j + 1]
    sink.tri ring0[j], ring1[j + 1], ring1[j], nrm[j], nrm[j + 1], nrm[j]
  return

module.exports = {Reader, Sink, decodePart, recordLength, mainColour, boxRecord, quatRot, partBox}
