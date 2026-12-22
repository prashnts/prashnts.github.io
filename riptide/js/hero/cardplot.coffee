# cardplot: the card chapter: limn's "Joyeux Noël" ring card, as filmed for YouTube (tools/cardplot.py in
# /models/cad/limn/hero -> cardplot.json): a dark inkjet print with four ArUco marks the tool camera finds first, a
# dark patch in the margin for each pen's check cross, and seven Poscas: five in the dock (tool 43, its holder and
# its Posca, drawn in every slot), the last two put into the first holders by hand once those are
# done (filmed, the pens went one at a time: the wind dried them). Each pen's cap in its colour. Methods of Hero.

{sub, add, M4} = require 'vec'
{Mesh, Dyn, upload} = require 'glmesh'
{strip, lathe} = require 'shapes'
{PAPER_T, EXTRA_ID} = require 'paint'

INK_Z = 0.02                                    # the print over the paper (the pens' ink over it, at 0.04)
HOP = 1.2                                       # mm a pen lifts between strokes
MARK_INK = [18, 18, 20]
FOUND = [60, 196, 104]                          # a mark the camera found
HAND_UP = 46                                    # mm a pen goes up out of its holder, by hand

lens = (paths) ->                               # where each path starts along all of them, end to end (and the total)
  out = [0]
  for s in paths
    l = 0
    l += Math.hypot(s[i][0] - s[i - 1][0], s[i][1] - s[i - 1][1]) for i in [1...s.length]
    out.push out[out.length - 1] + l
  out

module.exports =
  cardInit: (data) ->
    @card = null
    return unless data?.pens and not @probing
    [CW, CH] = data.card.size
    [XC, YC] = data.card.at
    sheet = (u, v) -> [XC - (v - CH / 2), YC + (u - CW / 2)]   # card mm (u right, v up, read from the front) -> sheet
    z = @paperZ + PAPER_T + INK_Z
    n = [0, 0, 1]
    W = (p) => (w = @worldOf(p[0], p[1]); [w[0], w[1], z])
    m = new Mesh
    P = data.print                              # the print: colours on a grid, rows from the card's top, each from
    raw = atob P.rgb                            # its left
    col = (i, j) ->
      k = 3 * (j * P.nx + i)
      [raw.charCodeAt(k), raw.charCodeAt(k + 1), raw.charCodeAt(k + 2)]
    at = (i, j) -> W sheet(Math.min(CW, i * P.step), CH - Math.min(CH, j * P.step))
    for j in [0...P.ny - 1]
      for i in [0...P.nx - 1]
        [a, b, c, d] = [at(i, j), at(i + 1, j), at(i + 1, j + 1), at(i, j + 1)]
        m.triC a, b, c, n, col(i, j), col(i + 1, j), col(i + 1, j + 1), @paperId, 2.4
        m.triC a, c, d, n, col(i, j), col(i + 1, j + 1), col(i, j + 1), @paperId, 2.4
    quad = (x0, y0, x1, y1, rgb) =>             # a printed rectangle (sheet mm)
      [A, B, C, D] = [W([x0, y0]), W([x1, y0]), W([x1, y1]), W([x0, y1])]
      m.tri A, B, C, n, n, n, rgb, @paperId, 2.4
      m.tri A, C, D, n, n, n, rgb, @paperId, 2.4
    [x0, y0, x1, y1] = data.patch.box           # the dark patch for the check crosses
    quad x0, y0, x1, y1, data.patch.rgb
    for mk in data.marks                        # the ArUco marks: their black cells (the paper is their white); a
      s = mk.size / 6                           # cell's row runs down the card (+X), its column right (+Y)
      [X, Y] = [mk.at[0] - mk.size / 2, mk.at[1] - mk.size / 2]
      for j in [0...6]
        for i in [0...6] when mk.bits[j * 6 + i] is '0'
          quad X + j * s, Y + i * s, X + (j + 1) * s, Y + (i + 1) * s, MARK_INK
    @cardGl = upload @gl, m
    ends = (sheet(u, v) for [u, v] in [[0, 0], [CW, CH]])
    @card = {pens: {}, lens: {}, rate: {}, cols: (p.col for p in data.pens), marks: (mk.at for mk in data.marks),
             patch: data.patch.box, ends}
    @card.pens['c' + k] = p.paths for p, k in data.pens
    @cardClone()

  # the card's pens are Poscas, all of them: tool 43 (its holder, its Posca) drawn in the dock's other slots too
  cardClone: ->
    t43 = (t for t in @tools when /Tool 43/.test t.name)[0]
    g43 = (g for g in @groups when g.name is t43?.name)[0]
    return unless t43 and g43 and @dock[4] and @dock[2]
    @cardTools = for c, k in @dock
      if k is 2 then t43
      else
        base = sub c, @dock[2]
        t = Object.assign {}, t43, {name: "tool:card #{41 + k}", label: "card #{41 + k}", base, at: base.slice(),
                                    rel: [0, 0, 0], carried: false, home: false}
        @tools.push t
        @groups.push {name: t.name, draw: g43.draw}
        t
    @capOf = {}                                 # each pen's cap (posted on its back): it wears the pen's colour
    for t in @tools when t.th7 or t.carried
      caps = (p for p, k in @meta.parts when @groupOfPart[k] is t.name and /: cap/.test p.n)
      continue unless caps.length
      lo = [Infinity, Infinity, Infinity]
      hi = [-Infinity, -Infinity, -Infinity]
      for p in caps
        for a in [0..2]
          lo[a] = Math.min lo[a], p.b[a]
          hi[a] = Math.max hi[a], p.b[a + 3]
      @capOf[t.name] = {lo, hi}
    @capOf[t.name] = @capOf[t43.name] for t in @cardTools
    @capGl = {}

  cardReset: ->                                 # the film's start: no card, the dock's own tools
    @cardOn = @cardPrint = @marksFound = @hand = 0
    @penCol = @handTool = null
    for t in @cardTools or [] when t.base
      t.at = t.base.slice()
      t.rel = [0, 0, 0]
      t.carried = false
    return

  cardChapter: (name) ->                        # the card's chapter: five Poscas in the dock
    @cardOn = if name is 'card' and @cardTools then 1 else 0
    return unless @cardOn
    @slot = @cardTools.slice()
    @penCol = {}
    @penCol[t.name] = @card.cols[i] for t, i in @slot when t

  inkOf: (t) -> @penCol?[t.name] or t.ink

  # -- by hand: a holder's pen pulled up and out, the next one pushed in (its colour from half way) -----------------
  handStart: (slot, pen) ->
    @handTool = @slot[slot]
    @handPen = pen
    @hand = 0

  handAt: (u) ->
    return unless @handTool and @penCol
    @penCol[@handTool.name] = @card.cols[@handPen] if u >= 0.5

  cardT: (T) ->                                 # (transforms: after the tools)
    t = @handTool
    return unless t and 0 < @hand < 1 and not t.carried
    T[t.name] = M4.translate add(t.at, [0, 0, HAND_UP * Math.sin(Math.PI * @hand)])

  cardSeeing: (s) ->
    return unless @cardTools
    for t in @tools                             # the dock's own tools, or the card's
      theirs = t in @cardTools
      if (if @cardOn then not theirs else t.base) then s[t.name] = 0
    s.blade = 0 if @cardOn
    return

  cardDraw: (toon, T) ->                        # the print with the sheet; the caps in their pens' colours
    return unless @card
    toon.draw @cardGl, T.paper if @cardPrint
    return unless @cardOn and @penCol
    for t, i in @tools when (c = @penCol[t.name]) and (cap = @capOf[t.name]) and T[t.name] and not @leftOut(@hiding, t.name)
      G = @capGl[t.name] ?= {dyn: new Dyn(@gl), key: null}
      key = c.join ','
      if G.key isnt key                         # a cylinder round the cap, a hair over it
        G.key = key
        m = new Mesh
        r = Math.max(cap.hi[0] - cap.lo[0], cap.hi[1] - cap.lo[1]) / 2 + 0.2
        base = [(cap.lo[0] + cap.hi[0]) / 2, (cap.lo[1] + cap.hi[1]) / 2, cap.lo[2] - 0.15]
        h = cap.hi[2] - cap.lo[2] + 0.3
        lathe m, base, [0, 0, 1], [[0, 0], [0, r], [h, r], [h, 0]], c, EXTRA_ID - 40 - i, 3, 24
        G.dyn.set m
      toon.draw G.dyn, T[t.name]
    return

  cardBox: (what) ->                            # the card on the sheet (and its patch); 'marks': the marks too
    pts = @card.ends.concat [[@card.patch[0], @card.patch[1]], [@card.patch[2], @card.patch[3]]]
    pts = pts.concat @card.marks if what is 'marks'
    xs = (@worldOf(p...)[0] for p in pts)
    ys = (@worldOf(p...)[1] for p in pts)
    [[Math.min(xs...) - 3, Math.min(ys...) - 3, @paperZ], [Math.max(xs...) + 3, Math.max(ys...) + 3, @paperZ + 22]]

  # -- the steps ------------------------------------------------------------------------------------------------------
  cardMarkSteps: (camAt) ->                     # the camera over each mark: found (limn's Find marks)
    steps = [['lamp', 1, 0.3]]
    for p, k in @card.marks
      steps.push ['move', camAt(p), {say: "ArUco marks: #{k} of 4"}], ['wait', 0.15], ['mark', k + 1], ['wait', 0.3]
    steps.concat [['lamp', 0, 0.3], ['wait', 0.4]]

  cardRealSteps: (pen, n, speed) ->             # a pen's first n strokes as limn draws them
    steps = []
    for s in @card.pens['c' + pen][...n]
      steps.push ['move', {X: s[0][0], Y: s[0][1], pen: HOP}], ['move', {pen: 0}], ['line', s, speed],
        ['move', {pen: HOP}]
    steps

  cardLapseSteps: (pen, secs, skip = 0) ->      # the rest of a pen's strokes as a time-lapse
    key = 'c' + pen + (if skip then '+' + skip else '')
    unless @card.lens[key]
      S = @card.pens[key] = @card.pens['c' + pen][skip..]
      L = @card.lens[key] = lens S
      real = L[S.length] / 50 + S.length * (4 * HOP / 5 + 0.25)   # F3000, Z hops at 5 mm/s, travel
      @card.rate[key] = Math.max 2, Math.round(real / secs)
    p = @card.pens[key][0][0]
    [['mpen', key, 'card'], ['move', {X: p[0], Y: p[1], pen: 3}], ['move', {pen: 0}], ['mlapse', 1, secs],
     ['move', {pen: 5}]]

  cardMarksBuild: (m) ->                        # what the camera found: a square round each mark
    z = @paperZ + PAPER_T + 0.12
    for p, k in @card.marks when k < @marksFound
      c = ((w = @worldOf(p[0] + dx * 3.6, p[1] + dy * 3.6); [w[0], w[1], z]) for [dx, dy] in [[-1, -1], [1, -1], [1, 1], [-1, 1]])
      strip m, c[i], c[(i + 1) % 4], 0.4, FOUND, z for i in [0...4]
    return
