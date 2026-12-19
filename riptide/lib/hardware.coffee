# hardware: socket-head screws, GT2 pulleys, linear bearings, drawn as simple solids (lots of them stay cheap).

{sub, unit, length} = require 'vec'
{lathe, prism} = require 'shapes'

# head Ø, height, hex key across flats, mm
SCREW = {'BT2': [3.6, 1.2, 1.5], 'BT2.5': [4.6, 1.6, 2.0], 'BT3': [5.5, 1.9, 2.5], 'M2': [4.8, 2.4, 2.0],
         'M3': [5.4, 2.8, 2.5]}
DARK = [40, 42, 48]                             # black-oxide screws
HEX = [10, 10, 12]
SEAL = [26, 26, 30]
ALU = [196, 199, 206]
STEEL = [176, 178, 184]

socketHead = (mesh, s, id, bias) ->             # a socket head screw: head on `at`, its axis out along d
  [D, H, k] = SCREW[s.size] or SCREW['BT2.5']
  R = D / 2
  c = Math.min(0.35, R * 0.15)
  d = unit s.d
  if s.size is 'M2'                             # the coupling's shoulder screws: the shoulder shows (Ø2.5 x 6)
    lathe mesh, s.at, d, [[-6, 0], [-6, 1.25], [0, 1.25]], DARK, id, bias, 12
  lathe mesh, s.at, d, [[0, 0], [0, R], [H - c, R], [H, R - c], [H, 0]], DARK, id, bias, 16
  hex = for j in [0...6]
    a = Math.PI / 3 * j + Math.PI / 6
    [k / Math.sqrt(3) * Math.cos(a), k / Math.sqrt(3) * Math.sin(a)]
  prism mesh, s.at, d, hex, H - 0.02, H + 0.03, HEX, id + 1, bias + 0.5

gt2Pulley = (mesh, s, id, bias) ->              # 20 teeth on the belt's band, flanges each side, the hub below
  a = s.a
  d = unit sub(s.b, s.a)
  L = length sub(s.b, s.a)
  lathe mesh, a, d, [[-7, 2.5], [-7, 8], [0, 8], [0, 2.5]], ALU, id, bias, 24
  lathe mesh, a, d, [[0, 2.5], [0, 8], [1, 8], [1, s.r]], ALU, id, bias, 24
  lathe mesh, a, d, [[L - 1, s.r], [L - 1, 8], [L, 8], [L, 2.5]], ALU, id, bias, 24
  teeth = for j in [0...40]
    r = if j % 2 then s.r - 0.75 else s.r
    a2 = Math.PI * j / 20
    [r * Math.cos(a2), r * Math.sin(a2)]
  prism mesh, a, d, teeth, 1, L - 1, ALU, id, bias

bearing = (mesh, s, id, bias) ->                # a plain steel sleeve with its seals
  d = unit sub(s.b, s.a)
  L = length sub(s.b, s.a)
  R = s.r
  lathe mesh, s.a, d, [[0, s.bore], [0, R], [L, R], [L, s.bore]], STEEL, id, bias, 24
  for t in [-0.04, L + 0.04]
    lathe mesh, s.a, d, [[t, 0.62 * R], [t, 0.86 * R]], SEAL, id + 1, bias + 0.5, 24
  return

module.exports = {SCREW, socketHead, gt2Pulley, bearing}
