# pens: the ones the CAD does not have. Tool 42's: a Staedtler Lumocolor permanent F, black, the pen that plotted the
# camera's board (the CAD's holder 42 has a Stabilo): drawn here on the Stabilo's axis, its tip at the same height.
# Methods of Hero.

{lathe, boxMesh} = require 'shapes'
{EXTRA_ID} = require 'paint'

HOLDER = /Tool 42:/                             # the marker's holder
ID = EXTRA_ID - 60                              # part ids
BLACK = [30, 30, 34]                            # the cap, the nose
BODY = [72, 75, 80]                             # the barrel: charcoal grey
FIBRE = [22, 22, 26]
# [colour, [mm over the tip, radius]...]: from the pens' photos (inbox 2026-12-16), sizes by eye
LUMOCOLOR = [
  [FIBRE, [[0, 0], [0, 0.25], [1.6, 0.45]]]                                            # the nib
  [BLACK, [[1.6, 0.45], [1.6, 0.95], [5.5, 1.25], [5.5, 1.9], [15, 3.5], [15, 4.1], [18, 4.1]]]   # sleeve, nose
  [BODY, [[18, 4.1], [18, 4.6], [101, 4.6]]]
  [BLACK, [[101, 4.6], [101, 5.6], [140, 5.6], [141, 5.0], [141, 0]]]                  # its cap, posted
]

module.exports =
  # the CAD's pen in the marker's holder: its records are kept (where its tip is), never drawn
  penReplaced: (label, p) -> not @probing and HOLDER.test(label) and /^PEN /.test p.n

  markerBuild: (meshes) ->
    return if @probing
    name = (n for n of meshes when HOLDER.test n)[0]
    pen = (p for p, k in @meta.parts when @groupOfPart[k] is name and /^PEN /.test p.n)
    return unless name and pen.length
    barrel = (p for p in pen when /barrel/.test p.n)[0] or pen[0]
    at = [(barrel.b[0] + barrel.b[3]) / 2, (barrel.b[1] + barrel.b[4]) / 2, Math.min((p.b[2] for p in pen)...)]
    m = meshes[name]
    lathe m, at, [0, 0, 1], prof, col, ID - k, 1.2, 28 for [col, prof], k in LUMOCOLOR
    # the cap's clip, toward the front
    boxMesh m, [at[0] - 1.6, at[1] + 5.2, at[2] + 104], [at[0] + 1.6, at[1] + 7.0, at[2] + 137], BLACK, ID - 3, 1.2
    return
