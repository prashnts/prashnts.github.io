# wires: the camera's two boards wired as the user's are: the 5-way black ribbon from the main board's FETs to the LED
# board, the bare GND wire over the FETs' sources, the camera's own thin yellow cable, split into its cores at its
# pads. Two ways they lie: on the bench, and on the head. Methods of Hero.

{IDENT, add, sub, scale, dot, cross, length, unit, smooth, xf} = require 'vec'
{Mesh, Dyn} = require 'glmesh'
{catmull, frames, lathe} = require 'shapes'
{TIN, WIRE_BLACK, WIRE_YELLOW, WIRE_WHITE, WIRE_GREEN} = require 'paint'

FACE = 0.835                                    # the copper's face over a board's bottom (pcb's TOP)
WIRE_ID = 49060                                 # part ids: each wire its own (outlined)
MAIN_PADS = ([171.6, -y] for y in [116.2, 112.4, 108.6, 104.8, 101.0])   # J1106: +5V, S, E, N, W
HEAD_PADS = ([x, -122.5] for x in [110.1, 111.6, 113.1, 114.6, 116.1])   # J1105, the same
SOURCES = ([161.5, -y] for y in [101.95, 105.75, 109.55, 113.35])        # the FETs' GND
CORES = [[133.5, WIRE_WHITE], [132.0, WIRE_GREEN], [129.0, WIRE_BLACK], [127.5, TIN]]   # J1103 (y 118): D-, D+, the
                                                # camera's GND, its shield
PITCH = 0.86                                    # mm from wire to wire in the ribbon
SPLIT = [128.6, -122.6, FACE + 0.7]             # K: where the yellow cable's jacket ends

# K (x, -KiCad y, z over the board's bottom); `head`: the carriage's frame at the model's pose, out through the cover's
# notch, down in the pocket beside the carriage's body (behind it, the parked head comes close to the electronics), in
# through the camera mount's clamp
RIBBON =
  bench: [[171.6, -108.6, 1.2], [175.4, -108.8, 2.6], [179.5, -113, 0], [179, -125, -5.4], [170, -133.5, -5.6], [152, -137, -5.6],
          [132, -137.5, -5.6], [118.5, -135, -4.4], [113.6, -129, 0.6], [113.1, -124.6, 1.9], [113.1, -122.5, 1.2]]
  head: [[40.4, -114.7, 106.9], [39.6, -120, 107.9], [37.1, -122.7, 107.4], [34, -123.3, 103.7],
         [34.5, -120.5, 97], [38, -113.5, 88], [40, -110, 76], [40, -109.5, 60], [40.5, -109.5, 44], [45, -110, 33],
         [54, -110.5, 24.5], [62, -109.5, 21], [66.7, -106, 20.14], [66.6, -102, 20.14], [66.5, -98, 20.1], [65.3, -87.5, 19.7],
         [64.99, -79.93, 19.4]]
CABLE =                                         # from the split to the camera's back
  bench: [SPLIT, [126.4, -125.2, 1.6], [123.4, -129.5, -2], [119, -133, -5.2], [108, -133, -5.6], [100, -127, -5.6],
          [101, -117, -5.6], [106.5, -111.5, -5.4], [110, -110, -4.2]]
  head: [[76, -86.8, 107.2], [71.4, -86.8, 107.2], [55.3, -92.4, 107.1], [40.3, -97.9, 107.2],
         [35, -102.6, 108], [37.5, -113.1, 108.2], [38.5, -119.4, 108.3], [36.1, -121.5, 108.3],
         [32.3, -122.7, 104.7], [32.4, -123.5, 97], [34, -117, 87], [35.8, -112.5, 76], [35.8, -112, 60],
         [36.3, -113, 44], [41, -114.5, 32], [53, -115, 23.5], [63, -113.8, 21.5], [70.4, -107.5, 20.14], [71, -104, 20.14],
         [70.9, -100, 20.12], [70.8, -97, 20.12], [69.9, -87, 21.2], [69, -77, 21.25], [68.7, -72.4, 21.4], [68.5, -70.2, 22.8],
         [68.3, -69.3, 25.4], [68.15, -68.3, 26.1], [68.09, -67.43, 25]]

flatAlong = (C, a, b) ->                        # which way the ribbon lies along C ({c, T}): across it, from a (its pads'
  square = (v, T) -> unit sub(v, scale(T, dot(v, T)))   # row at the start) to b (at the end), carried along without
  acr = square a, C[0].T                        # a twist of its own; what is missing to b is a twist over its middle
  for f in C
    f.side = acr = square acr, f.T
    f.up = cross f.side, f.T
  z = C[C.length - 1]
  w = square b, z.T
  twist = Math.atan2 dot(w, z.up), dot(w, z.side)
  for f, i in C
    th = twist * smooth((i / (C.length - 1) - 0.24) / 0.34)
    [s, u] = [f.side, f.up]
    f.side = add scale(s, Math.cos th), scale(u, Math.sin th)
    f.up = add scale(u, Math.cos th), scale(s, -Math.sin th)
  C

SIDES = 7
RING = ([Math.cos(2 * Math.PI * j / SIDES), Math.sin(2 * Math.PI * j / SIDES)] for j in [0...SIDES])

cord = (m, line, F, r, col, id, u = 1) ->       # a round wire along the points, u of the way (0..1), its rings turned
  n = Math.max 0, Math.min(line.length, Math.ceil(u * line.length))   # as the frames F are: made anew each frame
  last = null                                   # while it moves, so with as few arrays as it can. (u < 0: not yet;
                                                # [0...n] would count down from 0 for a negative n)
  for i in [0...n]
    p = line[i]
    {side: s, up: v} = F[i]
    now = for [a, b] in RING
      nr = [a * s[0] + b * v[0], a * s[1] + b * v[1], a * s[2] + b * v[2]]
      [[p[0] + r * nr[0], p[1] + r * nr[1], p[2] + r * nr[2]], nr]
    if last
      for [A, na], j in last
        k = (j + 1) % SIDES
        [B, nb] = last[k]
        [C, nc] = now[k]
        [D, nd] = now[j]
        m.tri A, B, C, na, nb, nc, col, id, 1.7
        m.tri A, C, D, na, nc, nd, col, id, 1.7
    last = now
  return

module.exports =
  wiresInit: (@wiresMain, @wiresHead) ->        # where the boards sit on the head
    @wiresGl = {dyn: new Dyn(@gl), key: null}
    return

  # @wires 0..1: soldered on, one after the other. On the bench and on the head only: while the boards are carried from
  # one to the other they are left out (@wireSee fades them)
  wiresDraw: (toon, T) ->
    G = @wiresGl
    return unless G and (@wires or 0) > 0.001
    home = @flyMain >= 1 and @flyHead >= 1
    return unless home or (@flyMain <= 0 and @flyHead <= 0)
    key = "#{home} #{Math.round @wires * 300}"
    if key isnt G.key                           # built once where it lies, moved with the carriage, or the sheet
      G.key = key
      m = new Mesh
      if home then @wiresBuild m, @wiresMain, @wiresHead, true else @wiresBuild m, IDENT, IDENT, false
      G.dyn.set m
    toon.draw G.dyn, (if home then T.camY else @boardM('main', T))
    return

  wiresBuild: (m, Mm, Mh, home) ->              # (the bench: both boards in one frame, K)
    at = (run) -> if home then run.head else run.bench
    part = (a, b) => Math.max 0, Math.min(1, (@wires - a) / (b - a))
    blob = (M, p, r = 0.62) ->                  # solder on a pad
      n = sub xf(M, [0, 0, 1]), xf(M, [0, 0, 0])
      lathe m, xf(M, [p[0], p[1], FACE]), n, [[0, r * 1.15], [0.3 * r, r], [0.75 * r, 0.55 * r], [0.9 * r, 0]], TIN, WIRE_ID, 1.8, 9
    # the GND wire: from source to source, a loop up between them
    u = part 0, 0.2
    if u > 0
      pts = []
      for p, i in SOURCES
        pts.push [p[0], p[1], FACE + 0.5]
        q = SOURCES[i + 1]
        pts.push [p[0] - 0.9, (p[1] + q[1]) / 2, FACE + 1.7] if q
      line = (xf(Mm, p) for p in catmull(pts, 6))
      cord m, line, frames(line), 0.26, TIN, WIRE_ID + 1, u
      blob Mm, p for p, i in SOURCES when u >= i / 3
    # the ribbon: flat from board to board, twisted once on its way (flatAlong), its wires spread to their pads
    u = part 0.15, 0.68
    if u > 0
      C = frames catmull(at(RIBBON), 5)
      pad = (M, list, w) -> xf M, [list[w]..., 1.2]
      flatAlong C, sub(pad(Mm, MAIN_PADS, 0), pad(Mm, MAIN_PADS, 4)), sub(pad(Mh, HEAD_PADS, 0), pad(Mh, HEAD_PADS, 4))
      along = [0]
      along.push along[i - 1] + length(sub C[i].c, C[i - 1].c) for i in [1...C.length]
      all = along[along.length - 1]
      for w in [0...5]
        wide = PITCH * (2 - w)                  # wire 0 on the side of its pad
        da = sub pad(Mm, MAIN_PADS, w), C[0].c
        db = sub pad(Mh, HEAD_PADS, w), C[C.length - 1].c
        line = for f, i in C
          ka = 1 - smooth(along[i] / 3.8)
          kb = 1 - smooth((all - along[i]) / 6)
          add f.c, add(scale(f.side, wide * (1 - ka) * (1 - kb)), add(scale(da, ka), scale(db, kb)))
        cord m, line, C, 0.41, WIRE_BLACK, WIRE_ID + 2 + w, u
        blob Mm, MAIN_PADS[w], 0.8
        blob Mh, HEAD_PADS[w] if u >= 1
    # the camera's cable: its cores on their pads, then the yellow jacket to the camera
    u = part 0.6, 1
    if u > 0
      for [x, col], i in CORES
        shield = col is TIN
        pts = [[x, -118, FACE + 0.5], [x + (if shield then 0 else 0.8 + 0.5 * i), -120.2 - 0.2 * i, FACE + (if shield then 0.6 else 1.5)], SPLIT]
        line = (xf(Mm, p) for p in catmull(pts, 7))
        cord m, line, frames(line), (if shield then 0.3 else 0.2), col, WIRE_ID + 8 + i, u * 4
        blob Mm, [x, -118]
      blob Mm, [130.5, -118]
      line = catmull at(CABLE), 5
      cord m, line, frames(line), 0.38, WIRE_YELLOW, WIRE_ID + 13, (u - 0.2) / 0.8
    return
