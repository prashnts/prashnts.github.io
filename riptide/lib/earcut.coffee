# earcut: a polygon with holes -> triangles.
#
# Rings of [x, y]: the first is the outline, the rest holes. Ear clipping after earcut (Mapbox, ISC licence, by
# Vladimir Agafonkin): each hole is joined to the outline by a bridge found with a ray to its left, duplicate and
# collinear points are dropped, and a polygon that has no ear left is mended (crossed edges) or split in two.

area2 = (r) ->
  s = 0
  for p, i in r
    q = r[(i + 1) % r.length]
    s += p[0] * q[1] - q[0] * p[1]
  s

class EarNode
  constructor: (@i, @x, @y) ->
    @prev = @next = null
    @steiner = false

turn = (p, q, r) -> (q.y - p.y) * (r.x - q.x) - (q.x - p.x) * (r.y - q.y)   # < 0: a left turn (earcut's sign)
same = (a, b) -> a.x is b.x and a.y is b.y
sign = (v) -> if v > 0 then 1 else if v < 0 then -1 else 0

earInsert = (i, x, y, last) ->
  p = new EarNode i, x, y
  if last
    p.next = last.next
    p.prev = last
    last.next.prev = p
    last.next = p
  else
    p.prev = p.next = p
  p

earRemove = (p) ->
  p.next.prev = p.prev
  p.prev.next = p.next

earList = (r, at, clockwise) ->                 # a ring as a linked list, turning the way asked
  last = null
  order = if clockwise is (area2(r) > 0) then [0...r.length] else [r.length - 1..0]
  for j in order
    last = earInsert at + j, r[j][0], r[j][1], last
  if last and same(last, last.next)
    earRemove last
    last = last.next
  last

filterPoints = (start, end) ->                  # drop repeated and collinear points
  return start unless start
  end ?= start
  p = start
  loop
    again = false
    if not p.steiner and (same(p, p.next) or turn(p.prev, p, p.next) is 0)
      earRemove p
      p = end = p.prev
      break if p is p.next
      again = true
    else
      p = p.next
    break unless again or p isnt end
  end

inTriangle = (ax, ay, bx, b_y, cx, cy, px, py) ->
  (cx - px) * (ay - py) >= (ax - px) * (cy - py) and (ax - px) * (b_y - py) >= (bx - px) * (ay - py) and
    (bx - px) * (cy - py) >= (cx - px) * (b_y - py)

isEar = (ear) ->
  a = ear.prev
  b = ear
  c = ear.next
  return false if turn(a, b, c) >= 0          # reflex
  x0 = Math.min a.x, b.x, c.x
  y0 = Math.min a.y, b.y, c.y
  x1 = Math.max a.x, b.x, c.x
  y1 = Math.max a.y, b.y, c.y
  p = c.next
  while p isnt a
    if x0 <= p.x <= x1 and y0 <= p.y <= y1 and inTriangle(a.x, a.y, b.x, b.y, c.x, c.y, p.x, p.y) and
        turn(p.prev, p, p.next) >= 0
      return false
    p = p.next
  true

onSegment = (p, q, r) ->
  Math.min(p.x, r.x) <= q.x <= Math.max(p.x, r.x) and Math.min(p.y, r.y) <= q.y <= Math.max(p.y, r.y)

intersects = (p1, q1, p2, q2) ->
  o1 = sign turn(p1, q1, p2)
  o2 = sign turn(p1, q1, q2)
  o3 = sign turn(p2, q2, p1)
  o4 = sign turn(p2, q2, q1)
  (o1 isnt o2 and o3 isnt o4) or (o1 is 0 and onSegment(p1, p2, q1)) or (o2 is 0 and onSegment(p1, q2, q1)) or
    (o3 is 0 and onSegment(p2, p1, q2)) or (o4 is 0 and onSegment(p2, q1, q2))

intersectsPolygon = (a, b) ->
  p = a
  loop
    if p.i isnt a.i and p.next.i isnt a.i and p.i isnt b.i and p.next.i isnt b.i and intersects(p, p.next, a, b)
      return true
    p = p.next
    break if p is a
  false

locallyInside = (a, b) ->                      # does the diagonal a-b start inside the polygon at a?
  if turn(a.prev, a, a.next) < 0
    turn(a, b, a.next) >= 0 and turn(a, a.prev, b) >= 0
  else
    turn(a, b, a.prev) < 0 or turn(a, a.next, b) < 0

middleInside = (a, b) ->
  p = a
  inside = false
  px = (a.x + b.x) / 2
  py = (a.y + b.y) / 2
  loop
    if (p.y > py) isnt (p.next.y > py) and p.next.y isnt p.y and px < (p.next.x - p.x) * (py - p.y) / (p.next.y - p.y) + p.x
      inside = not inside
    p = p.next
    break if p is a
  inside

validDiagonal = (a, b) ->
  a.next.i isnt b.i and a.prev.i isnt b.i and not intersectsPolygon(a, b) and
    ((locallyInside(a, b) and locallyInside(b, a) and middleInside(a, b) and
      (turn(a.prev, a, b.prev) or turn(a, b.prev, b))) or
     (same(a, b) and turn(a.prev, a, a.next) > 0 and turn(b.prev, b, b.next) > 0))

splitPolygon = (a, b) ->                        # join a and b by two edges; returns the new b
  a2 = new EarNode a.i, a.x, a.y
  b2 = new EarNode b.i, b.x, b.y
  an = a.next
  bp = b.prev
  a.next = b
  b.prev = a
  a2.next = an
  an.prev = a2
  b2.next = a2
  a2.prev = b2
  bp.next = b2
  b2.prev = bp
  b2

holeBridge = (hole, outer) ->                   # the outline's point the hole's leftmost point is joined to
  p = outer
  hx = hole.x
  hy = hole.y
  qx = -Infinity
  m = null
  loop                                          # the nearest edge to the left, along a ray from the hole
    if hy <= p.y and hy >= p.next.y and p.next.y isnt p.y
      x = p.x + (hy - p.y) * (p.next.x - p.x) / (p.next.y - p.y)
      if x <= hx and x > qx
        qx = x
        m = if p.x < p.next.x then p else p.next
        return m if x is hx
    p = p.next
    break if p is outer
  return null unless m
  stop = m                                      # a reflex point inside the triangle hole-ray-m may be nearer
  mx = m.x
  my = m.y
  tanMin = Infinity
  p = m
  loop
    if hx >= p.x and p.x >= mx and hx isnt p.x and
        inTriangle((if hy < my then hx else qx), hy, mx, my, (if hy < my then qx else hx), hy, p.x, p.y)
      tan = Math.abs(hy - p.y) / (hx - p.x)
      if locallyInside(p, hole) and (tan < tanMin or (tan is tanMin and (p.x > m.x or
          (p.x is m.x and turn(m.prev, m, p.prev) < 0 and turn(p.next, m, m.next) < 0))))
        m = p
        tanMin = tan
    p = p.next
    break if p is stop
  m

cureLocal = (start, tris) ->                    # two crossing edges in a row: cut the small triangle off
  p = start
  loop
    a = p.prev
    b = p.next.next
    if not same(a, b) and intersects(a, p, p.next, b) and locallyInside(a, b) and locallyInside(b, a)
      tris.push a.i, p.i, b.i
      earRemove p
      earRemove p.next
      p = start = b
    p = p.next
    break if p is start
  filterPoints p

splitEarcut = (start, tris) ->                  # no ear at all: split along a valid diagonal, each half again
  a = start
  loop
    b = a.next.next
    while b isnt a.prev
      if a.i isnt b.i and validDiagonal(a, b)
        c = splitPolygon a, b
        a = filterPoints a, a.next
        c = filterPoints c, c.next
        earcut a, tris, 0
        earcut c, tris, 0
        return
      b = b.next
    a = a.next
    break if a is start
  return

earcut = (ear, tris, pass) ->
  return unless ear
  stop = ear
  while ear.prev isnt ear.next
    prev = ear.prev
    next = ear.next
    if isEar ear
      tris.push prev.i, ear.i, next.i
      earRemove ear
      ear = stop = next.next
      continue
    ear = next
    if ear is stop
      if pass is 0 then earcut filterPoints(ear), tris, 1
      else if pass is 1 then earcut cureLocal(filterPoints(ear), tris), tris, 2
      else splitEarcut ear, tris
      break
  return

triangulate = (rings) ->                        # indices into the rings' points, one after another
  return [] unless rings.length and rings[0].length >= 3
  outer = earList rings[0], 0, true
  return [] if not outer or outer.next is outer.prev
  at = rings[0].length
  holes = []
  for r in rings[1..]
    if r.length >= 3
      h = earList r, at, false
      if h
        h.steiner = true if h is h.next
        left = h                                # its leftmost point
        p = h.next
        while p isnt h
          left = p if p.x < left.x or (p.x is left.x and p.y < left.y)
          p = p.next
        holes.push left
    at += r.length
  holes.sort (a, b) -> a.x - b.x
  for h in holes
    m = holeBridge h, outer
    continue unless m
    back = splitPolygon m, h
    filterPoints back, back.next
    outer = filterPoints m, m.next
  tris = []
  earcut outer, tris, 0
  tris


module.exports = {triangulate, area2}
