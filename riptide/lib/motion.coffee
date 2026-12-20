# motion: moves as a motion controller makes them (Klipper's way, simplified): a path of legs, each at its own top
# speed, speeding up and slowing down at one acceleration, from rest and back to rest; two legs meet at the lower of
# their speeds (or less, if the acceleration can't make it in time).
#
#   p = plan [{len, v}...], accel        p.length (s); p.at(t) -> mm along the path
#   plan legs, accel, {hit: true}        not slowing at the end: stopped dead there (a homing move's switch)
#   p = fit len, seconds, accel          one leg that takes `seconds`: its top speed solved (a triangle, faster
#                                        accelerating, if it can't be done at `accel`)

plan = (legs, accel, opts = {}) ->
  legs = (l for l in legs when l.len > 1e-9 and l.v > 0)
  n = legs.length
  vj = (0 for i in [0..n])                      # the speeds where legs meet: at rest at both ends
  vj[i] = Math.min legs[i - 1].v, legs[i].v for i in [1...n] by 1
  vj[n] = legs[n - 1].v if opts.hit and n      # stopped dead at the end, at speed till then
  for i in [n - 1..0] by -1 when n                # what slowing down in time allows, then speeding up
    vj[i] = Math.min vj[i], Math.sqrt(vj[i + 1] ** 2 + 2 * accel * legs[i].len)
  for i in [0...n] by 1
    vj[i + 1] = Math.min vj[i + 1], Math.sqrt(vj[i] ** 2 + 2 * accel * legs[i].len)
  segs = []
  t = d = 0
  push = (dur, v0, a, dist) ->
    return unless dur > 1e-9
    segs.push {t0: t, d0: d, v0, a, dur}
    t += dur
    d += dist
  for leg, i in legs
    a0 = vj[i]
    a1 = vj[i + 1]
    peak = Math.min leg.v, Math.sqrt((2 * accel * leg.len + a0 * a0 + a1 * a1) / 2)
    up = (peak * peak - a0 * a0) / (2 * accel)
    down = (peak * peak - a1 * a1) / (2 * accel)
    push (peak - a0) / accel, a0, accel, up
    push Math.max(0, leg.len - up - down) / peak, peak, 0, Math.max(0, leg.len - up - down)
    push (peak - a1) / accel, peak, -accel, down
  total = d
  length: t
  at: (tt) ->
    return 0 if tt <= 0 or not segs.length
    return total if tt >= t
    s = segs[0]
    for g in segs when g.t0 <= tt
      s = g
    dt = tt - s.t0
    Math.min total, s.d0 + s.v0 * dt + s.a * dt * dt / 2

fit = (len, seconds, accel) ->
  if len < 1e-9
    return {length: seconds, at: -> 0}
  disc = (accel * seconds) ** 2 - 4 * accel * len
  if disc >= 0
    plan [{len, v: (accel * seconds - Math.sqrt disc) / 2}], accel
  else
    plan [{len, v: Infinity}], 4 * len / (seconds * seconds)

module.exports = {plan, fit}
