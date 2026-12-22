# boards: the bought boards, motors and switches. The model has them as plain boxes, so the first view comes soon;
# boards.json + .bin (boards_fc.py, from the limn 2.4 assembly) then bring them in full, and the boxes go. Methods
# of Hero.

{Mesh, upload} = require 'glmesh'
{Reader, Sink, decodePart} = require 'cadstream'

BOXED = /Raspberry Pi 4 Model B|limn-lit-pcb|melzi-base|4798N11|Dongnan KW4A|ffc-to-idc-20 FFC Conn/
FIRST_ID = 40000                                # part ids: over the model's, under the extras'

module.exports =
  boxedAs: (p, g) ->                            # the group a box goes to until its board comes
    if p.k is 'box' and BOXED.test(p.p) then "box:#{g}" else g

  boardsIn: (meta, stream) ->                   # a few ms at a time: the film goes on meanwhile
    rd = new Reader stream, meta
    sink = new Sink
    meshes = {}
    t = performance.now()
    for p, k in meta.parts
      if performance.now() - t > 6
        await new Promise (done) -> setTimeout done, 0
        t = performance.now()
      mesh = meshes[p.g] ?= new Mesh
      bias = 0.5 + (k % 13) * 0.02 + (if p.top then 1 else 0)
      rd.i = p.s
      decodePart rd, p.e, sink, (s) ->
        col = meta.palette[s.pal]
        for j in [0...s.t.length] by 6
          mesh.tri s.t[j], s.t[j + 1], s.t[j + 2], s.t[j + 3], s.t[j + 4], s.t[j + 5], col, FIRST_ID + k, bias, 0
        return
    if meshes.zero                              # the camera board's own (pcb draws it with that board)
      @pcbGl?.zero = upload @gl, meshes.zero
      delete meshes.zero
    full = ({name: "full:#{g}", draw: upload(@gl, m)} for g, m of meshes)
    @groups = (g for g in @groups when not g.name.startsWith 'box:').concat full
    @player?.poke()
