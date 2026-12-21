# ink: the pen's line on the paper, in fixed buffers; new segments are written in place. Methods of Hero.

{IDENT, lerp} = require 'vec'
{PAPER_T, CLAD_TOP} = require 'paint'

LINE_CAP = 20000                                # segments kept on the paper

module.exports =
  # -- the pen's line: fixed buffers, new segments written in place ---------------------------------------------------
  lineInit: ->
    gl = @gl
    cap = LINE_CAP
    @line = {pts: [], n: 0, sent: 0, pos: new Float32Array(cap * 18), col: new Uint8Array(cap * 18),
             vao: gl.createVertexArray(), bp: gl.createBuffer(), bc: gl.createBuffer()}
    gl.bindVertexArray @line.vao
    gl.bindBuffer gl.ARRAY_BUFFER, @line.bp
    gl.bufferData gl.ARRAY_BUFFER, @line.pos.byteLength, gl.DYNAMIC_DRAW
    gl.enableVertexAttribArray 0
    gl.vertexAttribPointer 0, 3, gl.FLOAT, false, 0, 0
    gl.bindBuffer gl.ARRAY_BUFFER, @line.bc
    gl.bufferData gl.ARRAY_BUFFER, @line.col.byteLength, gl.DYNAMIC_DRAW
    gl.enableVertexAttribArray 2
    gl.vertexAttribPointer 2, 3, gl.UNSIGNED_BYTE, true, 0, 0
    gl.bindVertexArray null

  lineClear: ->
    @line.pts = []
    @line.n = @line.sent = 0

  segment: (a, b) ->                            # one quad on the paper from a to b
    L = @line
    return if L.n >= LINE_CAP
    z = @paperZ + PAPER_T + 0.04 + (if @cladOn then CLAD_TOP else 0)   # on the clad, if there is one
    z += 0.08 if @cladOn and @kapton > 0        # and on the Kapton
    w = if @carried?.knife then 0.05 else if @cladOn then 0.2 else if @printOn then 0.3 else if @cardPrint then 0.35
    else 0.6                                    # half-width, mm: pens bolder than they are (it reads at hero size); the
                                                # marker on copper as it is, its lines meet; the knife's cut a hairline;
                                                # on a print, a map's lines; on the card, a Posca PC-1MR's 0.7
    dx = b[0] - a[0]
    dy = b[1] - a[1]
    l = Math.hypot(dx, dy) or 1
    nx = -dy / l * w
    ny = dx / l * w
    ex = dx / l * w * 0.8                        # each end runs on a little under the next: no gaps at the bends
    ey = dy / l * w * 0.8
    q = [a[0] - ex + nx, a[1] - ey + ny, a[0] - ex - nx, a[1] - ey - ny, b[0] + ex - nx, b[1] + ey - ny,
         b[0] + ex + nx, b[1] + ey + ny]
    o = L.n * 18
    for k, j in [0, 1, 2, 0, 2, 3]
      L.pos[o + j * 3] = q[k * 2]
      L.pos[o + j * 3 + 1] = q[k * 2 + 1]
      L.pos[o + j * 3 + 2] = z
      L.col[o + j * 3] = @ink[0]
      L.col[o + j * 3 + 1] = @ink[1]
      L.col[o + j * 3 + 2] = @ink[2]
    L.n += 1

  lineInk: (pts, dist, d, raw) ->               # a pen's line step: its ink along the path up to d mm, exactly (a
    from = @lineDone or 0                       # short stroke can be over between two frames, a seek's replay too)
    return if d <= from + 1e-6
    sh = if raw then @tipOff else {X: 0, Y: 0}  # raw: the pen lands off by its own offset
    W = (p) => @worldOf p[0] + sh.X, p[1] + sh.Y
    at = (x) ->                                 # the point x mm along
      i = 1
      i += 1 while i < pts.length - 1 and dist[i] < x
      w = (x - dist[i - 1]) / ((dist[i] - dist[i - 1]) or 1)
      [lerp(pts[i - 1][0], pts[i][0], w), lerp(pts[i - 1][1], pts[i][1], w)]
    a = at from
    for k in [1...pts.length] when dist[k] > from and dist[k] < d   # through each corner on the way
      @segment W(a), W(pts[k])
      a = pts[k]
    @segment W(a), W(at d)
    @lineDone = d
    @line.pts.push W(at d)                      # the tracer goes on from here
    @line.pts.shift() if @line.pts.length > 64
    return

  dot: (p) ->                                   # a round dot of ink: short quads turned 30 deg apart
    for a in [0...6].map((i) -> i * Math.PI / 6)
      @segment p, [p[0] + 0.05 * Math.cos(a), p[1] + 0.05 * Math.sin(a)]
    return

  trace: ->                                     # the pen's line on the paper (a time-lapse lays its own, a pen's
    return if @lapsing or @inLine               # line step too)
    down = @penIsDown()
    unless down
      @line.pts.push null if @line.pts.length and @line.pts[@line.pts.length - 1]
      return
    p = if @carried.knife then @bladeFollow() else @tip()   # the knife cuts where its point is dragged
    k = @ledOf()
    @ledArt?.set @ink, k * 3 if k >= 0 and not @carried.knife
    last = @line.pts[@line.pts.length - 1]
    @dot p unless last                          # where the pen comes down it leaves a dot (a touch leaves only that)
    return if last and (p[0] - last[0]) ** 2 + (p[1] - last[1]) ** 2 < 0.25
    @segment last, p if last
    @line.pts.push p
    @line.pts.shift() if @line.pts.length > 64

  inkDraw: (toon, T) ->                         # new segments to the GPU, then the line, as part of the sheet
    gl = @gl
    L = @line
    if L.n > L.sent
      gl.bindBuffer gl.ARRAY_BUFFER, L.bp
      gl.bufferSubData gl.ARRAY_BUFFER, L.sent * 72, L.pos, L.sent * 18, (L.n - L.sent) * 18
      gl.bindBuffer gl.ARRAY_BUFFER, L.bc
      gl.bufferSubData gl.ARRAY_BUFFER, L.sent * 18, L.col, L.sent * 18, (L.n - L.sent) * 18
      L.sent = L.n
    return unless L.n
    gl.vertexAttrib3f 1, 0, 0, 1                # constant normal, part and extra for the line
    gl.vertexAttrib1f 3, @paperId               # the sheet's own id: ink is no other part, so no outline
    gl.vertexAttrib2f 4, 2.6, 0
    toon.draw {vao: L.vao, count: L.n * 6}, T.paper or IDENT
