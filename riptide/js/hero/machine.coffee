# machine: limn as parts that move (stages, key, rack, tools, chain, fans, lid, A5 frame, sheet), built from the
# CAD stream (cadstream) and drawn by toon; the film (story) moves it. The page object: window.limnHero.

{IDENT, sub, add, scale, dot, cross, length, unit, smooth, M4, boxOfPoints, centre, union, span, basis} = require 'vec'
{Mesh, Dyn, upload} = require 'glmesh'
{Reader, Sink, decodePart, mainColour, partBox} = require 'cadstream'
{Toon} = require 'toon'
{Film} = require 'film'
{GREEN, STEEL, KEEP, NOT_PLASTIC, PAINT, FILLS, INKS, GHOST, CELL, EXTRA_ID, PAPER_T, CLAD_TOP,
 BLADE_DOWN, BEND, KSHOW, MARK_INK, MARKS, MATCH} = require 'paint'

SWITCH_LIFT = 22 * Math.PI / 180                # K's switch lever, up on the rack (its proven climb, 12-12)
WIDE = {look: 'machine', yaw: 118, pitch: 50, fill: 0.96}   # the visitor's wide view, and s to get there
WIDE_S = 1.2
LIFT = 220                                      # mm a head top (or the camera's parts) goes up, out of the shot, to
                                                # come off or go on: solid all the way, no fade
RACK_LOCKED = 7.54                              # K (mm, story's K_LOCK) at the STEP's rack: its -X end, the only way it
                                                # goes is +X (its teeth, the rider at the end of its rails), and that
                                                # end is locked (user 12-21: on screen right locks, left opens); the
                                                # STEP's key lies along the slot, open: its angle is k = 0's
# the dock: its base, holders, LED bar and multiplexer, the fan box on it; and its own screws and magnets (extras)
DOCK = /_Tool-Dock \/ (Plot-Tool-Dock-Item|Plot-Dock-Base|MCP23017)|_Tool-Dock$|Limn-(LEDs|NFC)|Vacuum fan parts/
DOCK_FIX = /foot->|plate->unit|splice \d|holder SOLID0|^SOLID0(05|0[789]|10)$|^Limn-Tool-Dock-Holder|^DockBase2mm|^GY-BME280/
PACE = 0.65                                     # film seconds per real second for the steps timed by hand (camera,
                                                # key, vacuum: calm); moves and tunes run in real time (their lengths
                                                # are real seconds * pace)
HURRY = 6                                       # times: a tool change the visitor asked for fast
# the player's levels, best first (ss 0: 2 unless high-DPI); it starts at START and goes up (a phone's 3x screen,
# sharp) or down by how fast frames come
LED_TIP = 1.6                                   # mm: the dock LED bar's raised tips (the light pipes)
QUALITY = [{dpr: 3, ss: 0}, {dpr: 2, ss: 0}, {dpr: 2, ss: 1}, {dpr: 1.5, ss: 1}, {dpr: 1, ss: 1}, {dpr: 0.75, ss: 1}]
START = 1

class Hero
  constructor: (@el, @meta, stream, opts = {}) ->
    @probing = opts.probe or false
    @marks = opts.marks or []
    @see = opts.see
    @canvas = document.createElement 'canvas'
    @canvas.style.cssText = 'width: 100%; height: 100%; display: block; opacity: 0; transition: opacity 0.35s'
    @el.appendChild @canvas
    @gl = @canvas.getContext 'webgl2', {antialias: false, alpha: true, premultipliedAlpha: false}
    throw new Error 'no WebGL2' unless @gl
    @s = stream
    @palette = @meta.palette.map (c) -> (m[1] for m in MATCH when String(m[0]) is String(c))[0] or c
    @axes = @meta.axes
    @pose = @meta.pose
    @machine = {X: @pose.X, Y: @pose.Y, Z: @pose.Z}
    @k = 0                                      # the K rack's travel, mm
    @mod = @top242 = 1                          # the head as it is now (the first chapter starts before the camera)
    @top21 = @coverSee = @cladOn = 0
    @parts()
    @lineInit()
    @toon = new Toon @gl, probe: @probing
    @setup()
    @hat() unless @probing
    @pcbInit opts.pcb                           # the first chapter's boards (camboard.json), if loaded
    @mapInit opts.map                           # the aligned plot's map (mapplot.json), if loaded
    @cardInit opts.card                         # the card's print and its pens' strokes (cardplot.json), if loaded
    @s = @meshes = null                         # all on the GPU now: the stream and the CPU's triangles can go
    @ghost = 0
    @highlight = -1
    @cam = {at: centre(@world), yaw: 112, pitch: 44, zoom: @size * 0.4}
    @level = START
    @wideAt = 0                                 # 1: the visitor's wide view
    @clock = 0
    @pace = PACE
    @hurry = false                              # the visitor's 'fast': this tool change only (story's `after`)
    @hurryRate = HURRY
    @rate = 1                                   # the visitor's speed: 1 real time (moves as limn makes them), 0.5 half
    @resize()
    window.addEventListener 'resize', => @resize()
    @ownTune opts.tune if opts.tune             # a tune of the visitor's own, in the key's shot
    @film = new Film this, @shots(), @filmOpts()
    @filmLen = @film.length()
    @panelInit opts.panel                       # what the Pi's LED panel shows along the film (panel.bin), if loaded

  # -- the player's side (lib/player) ----------------------------------------------------------------------------------
  levels: QUALITY.length
  level: START

  quality: (level) ->
    @level = level
    @resize()

  tick: (dt) ->                                 # dt real seconds: the film on, a visitor's turn, a frame
    if @paused
      @cam = Object.assign {}, @camBase
    else if @hold                               # held on a frame (the scrubber dragged): the film waits, silent
      @tuneSound = null
      @cam = Object.assign {}, @film.cam
    else
      @clock += dt * PACE * @rate * (if @hurry then HURRY else 1)
      if @clock >= @filmLen                     # the end: again from a fresh start (the film alone would go on from
        @clock -= @filmLen                      # the card's last state), faded in; no sound from the jump back
        @film.reset()
        @fade = 1
        @heard = null
      @snd?.at = @snd.ctx.currentTime + 0.03   # the sounds a little ahead: scheduled, they don't stutter
      @live = true                              # one-shot sounds only from the film playing (not seeks)
      @cam = @film.run @clock
      @live = false
    @hear (if @paused then 0 else dt)
    @widen dt
    @orbit?.apply @cam, dt
    @draw()
    @onTick?()
    @shown()
    @el.dataset.ready ?= 1

  # the visitor's wide view: the whole machine from one place, whatever the shots do (nothing left out of it)
  setWide: (on_) ->
    @wideOn = on_
    @orbit?.stay = on_                          # there a turn by hand stays
    @player?.poke()

  widen: (dt) ->
    to = if @wideOn then 1 else 0
    @wideAt = if dt > 0 then @wideAt + Math.max(-dt / WIDE_S, Math.min(dt / WIDE_S, to - @wideAt)) else to
    return unless @wideAt > 0
    w = smooth @wideAt
    c = @target WIDE, 0
    turn = ((c.yaw - @cam.yaw + 180) % 360 + 360) % 360 - 180   # the short way round
    @cam =
      at: [0, 1, 2].map (a) => @cam.at[a] + (c.at[a] - @cam.at[a]) * w
      yaw: @cam.yaw + turn * w
      pitch: @cam.pitch + (c.pitch - @cam.pitch) * w
      zoom: @cam.zoom + (c.zoom - @cam.zoom) * w
      hide: if w < 1 then @cam.hide else null
      cf: (@cam.cf ? 1) * (1 - w)

  shown: (now = false) ->                       # the first frame drawn: the canvas fades in over the page's baked
    return if @isShown                          # first frame, which then goes (it would show through the canvas)
    @isShown = true
    @canvas.style.transition = 'none' if now
    @canvas.style.opacity = 1
    setTimeout (=>
      @el.style.backgroundImage = 'none'
      @canvas.style.transition = 'none'         # from now the film sets it (fades between chapters)
    ), (if now then 0 else 400)

  seek: (t, pause = false) ->                   # the film at time t (s)
    @hurry = false
    @film.seek t
    @heard = null                               # a jump, not a move: no sound from it
    @cam = @film.cam
    @paused = pause
    @camBase = Object.assign {}, @cam
    @clock = t

  filmLength: -> @filmLen

  camFor: (cam, t) -> @target cam, t            # for the film: what a shot's camera wants

  resize: ->
    css = @el.getBoundingClientRect()
    q = QUALITY[@level]
    dpr = Math.min(window.devicePixelRatio or 1, q.dpr)
    @cw = Math.max 1, Math.round(css.width * dpr)
    @ch = Math.max 1, Math.round(css.height * dpr)
    @canvas.width = @cw
    @canvas.height = @ch
    ss = q.ss or (if dpr >= 2 then 1 else 2)    # high-DPI screens are sharp enough as they are
    ss = 1 if @cw * @ch * 4 > 9e6
    @toon.resize @cw, @ch, ss
    @toon.grainPx = 1                           # a grain a pixel (the device's, at full quality)
    @player?.poke()

  # -- a frame ---------------------------------------------------------------------------------------------------------
  draw: ->
    solo = @cellSolo
    @cellSolo = solo * (1 - @wideAt) if solo    # (the wide view: the load cell shown in its place, not alone)
    try @frameDraw() finally @cellSolo = solo

  frameDraw: ->
    T = @transforms()
    @ledsTick() unless @probing
    toon = @toon
    for k in [0...5]                            # the dock's LEDs: lit in the ink of the tool in the slot
      t = @slot?[k]
      c = if t then @inkOf(t).map((v) -> Math.min(1, v / 255 * 1.4 + 0.15)) else [0.08, 0.09, 0.1]
      toon.lamps.set c, k * 3
    toon.hi = if (f = @flexNow?() or 0) > 0.01 and @cellPart >= 0   # the load cell, blue while it bends
      {part: @cellPart, col: BEND.map((v) -> v / 255), amt: 0.5 * f}
    else
      {part: @highlight, col: [1, 0.85, 0.3], amt: 0.45}
    w = @world                                  # the ground shadow: an ellipse under the machine
    ground = {at: [(w[0][0] + w[1][0]) / 2, (w[0][1] + w[1][1]) / 2, w[0][2]],
              r: [(w[1][0] - w[0][0]) * 0.62, (w[1][1] - w[0][1]) * 0.62]}
    toon.frame @cam, @size, ((tn, without) => @scene tn, T, (if without then @cam.hide else null)), ground
    @insetUpdate() unless @probing              # the aligned plot's screen, over the film
    @kissUpdate() unless @probing               # the kiss cut's panel
    if @isShown                                 # between chapters: the film fades out to the page and back
      o = Math.round(1000 * (1 - smooth(@fade or 0))) / 1000
      @canvas.style.opacity = o if o isnt @shownOpacity
      @shownOpacity = o

  # what a shot leaves out (its cam's `hide`): 'dock': the dock, its tools, tag reader and fan box (they stand
  # in front of the sheet, seen from the front); 'under': all but the gantry (the head seen from below)
  leftOut: (hide, name) ->
    return false unless hide
    n = name.replace /^(see|k|box|full):/, ''
    return true if n in ['dock', 'lid', 'fan:1', 'fan:2', 'nfc']
    return true if n.startsWith('tool:') and n isnt @carried?.name
    return true if n is 'blade' and not @carried?.knife
    hide is 'under' and (n in ['frame', 'a5', 'paper', 'bumper'] or n.startsWith 'chain:')

  scene: (toon, T, hide = null) ->
    @hiding = hide                              # (the chapters' own drawing asks it too)
    ghosting = @ghost > 0.01 and not @probing
    wave = if @probing or @sucked or @cladOn or @printOn or @cardPrint then null else @waveBuild(1 - Math.max(@vac or 0, @flat or 0))   # the
                                                # sheet till the vacuum takes it (before the vacuum, the frame
                                                # presses it); with a clad taped in it, it hangs flat
    seeing = @seeing()
    flexing = @flexNow() > 0.002
    for g in @groups when not ((ghosting or @hideGhost) and g.name is 'ghost') and not g.name.startsWith('see:')
      continue if wave and g.name is 'paper'
      continue if flexing and g.name is 'cell'   # drawn bent instead (cell.coffee)
      continue if g.name of seeing or @leftOut hide, g.name
      toon.draw g.draw, T[g.name] or IDENT
    toon.draw wave, T.paper if wave and hide isnt 'under'
    @pcbDraw toon, T unless @probing
    @mapDraw toon, T unless @probing
    @cardDraw toon, T unless @probing
    @cellDraw toon, T unless @probing
    unless @cellSolo > 0.5                      # (gone with the rest when the load cell is shown alone)
      toon.draw @ffcBuild(), T.camY if @ffc and (@kshow or 0) < 0.01 and (@mod ? 1) >= 0.001   # (the camera's
                                                # ribbon: up and away with it)
      toon.draw cb if hide isnt 'under' and (cb = @cablesBuild())
      toon.draw @hatDraw if @hatDraw and hide isnt 'under'
    @inkDraw toon, T unless hide is 'under'
    @overlays toon unless @probing
    clear = (g for g in @groups when not @leftOut(hide, g.name) and ((ghosting and g.name is 'ghost') or g.name.startsWith('see:') or
      seeing[g.name] > 0.01))
    return if @hideGhost
    toon.clear =>                               # see-through bodies: colour only, no outlines
      for g in clear
        toon.alpha (if g.name is 'ghost' then 1 - @ghost else seeing[g.name] ? 0.28)
        toon.draw g.draw, T[g.name]
      @pcbClear toon, T
      @cellClear toon, T
      if @ffc and 0.01 <= (@kshow or 0) < 0.99 and (@mod ? 1) >= 0.001   # the ribbon fading with the parts round it
        toon.alpha 1 - @kshow
        toon.draw @ffcBuild(), T.camY
    return

  seeing: ->                                    # groups drawn see-through now (and how much), or not at all (0)
    s = {}
    s.camY = 0 if (@mod ? 1) < 0.001             # away (up out of the shot): not drawn; on their way: solid
    s.top21 = 0 if (@top21 ? 1) < 0.001
    if (@top242 ? 1) < 0.001 then s.top242 = 0
    else if @coverSee > 0.01 then s.top242 = 1 - 0.78 * @coverSee
    s.bumper = 1 - 0.8 * @bumperSee if @bumperSee > 0.01
    if (@kshow or 0) > 0.01                     # K shown: what hides its motor fades out (0: not drawn at all)
      s[g.name] = 1 - @kshow for g in @groups when g.name.startsWith 'k:'
    if (@mod ? 1) < 0.001 then s[n] = 0 for n in ['camZ', 'k:camZ']   # (the FFC holder: K's shot hides it too)
    @cardSeeing s                               # the card's fifth pen in the knife's slot (cardplot)
    if @cellSolo > 0.01                         # the load cell alone: all else fades away (the pen on the head and
      a = 1 - @cellSolo                         # the sheet stay, the pen see-through)
      s[g.name] = Math.min(s[g.name] ? 1, a) for g in @groups when g.name not in ['cell', 'paper']
      s[@carried.name] = 1 - 0.7 * @cellSolo if @carried
    for g in @groups when (m = g.name.match /^(box|full):(.*)$/) and s[m[2]]?
      s[g.name] = s[m[2]]                       # (the boards go with the group they are on)
    s

  # -- tooling (tools/probe.py): every record seen in these views, with its most pixels in any one view -------------
  probe: (views) ->
    seen = {}
    @tools ?= []
    read = =>
      for id, n of @toon.seen()
        seen[id] = Math.max(seen[id] or 0, n)
    for v in views
      if v.film?                                # a frame of the film, as the page shows it (+ a visitor's turn)
        @seek v.film, true
        @cam.yaw += v.dyaw or 0
        @cam.pitch = Math.max(2, Math.min(86, @cam.pitch + (v.dpitch or 0)))
      else
        @machine = {X: v.X ? @pose.X, Y: v.Y ? @pose.Y, Z: v.Z ? @pose.Z}
        @paper = @a5 = @lid = 0
        shot = {look: (if v.look is 'machine' or not v.look then 'machine' else new RegExp(v.look)),
                yaw: v.yaw, pitch: v.pitch, fill: v.fill or 0.95}
        @cam = @target shot, 0
        @ghost = 0
      @draw()
      read()
      if @ghost > 0.01                          # what the see-through body shows: drawn without it
        @hideGhost = true
        @draw()
        read()
        @hideGhost = false
    seen

  # -- the model, sorted into the groups that move --------------------------------------------------------------------
  groupOf: (label, p) ->
    switch
      when /6485K23/.test(p.n) and p.k is 'box' and @meta.extras then null           # boxes in the CAD: drawn as bearings
      when /Key_Post|key-post/.test("#{p.p} #{p.n}") then null      # the key posts: taken off the machine
      when /^Ref FFC/.test p.n then null                  # drawn as a rolling loop (ffcBuild): its bend is not in the CAD
      when /Vacuum fan box lid|lid->box/.test p.n then 'lid'
      when /fan 1 \(bed\) - Impeller/.test p.n then 'fan:1'
      when /fan 2 \(exhaust\) - Impeller/.test p.n then 'fan:2'
      when /Limn-A5-Paper-Frame-Base/.test(p.p) then 'a5'          # the frame and its pogo connector, one piece
      when /Ref - Camera main board/.test p.p then null        # the user's ref boxes: drawn as the real board (pcb)
      when /limn-head-camera-v1 -- mod/.test(p.p) and /^Stage Y/.test(label) then 'camY'   # the camera's mod: tray,
      when /Head top cover \(calque 1\)/.test p.p then 'top242'                           # mount, clamps; today's top
      when /Head top \(limn 2\.1\)/.test p.p then 'top21'                                  # the top before the camera
      when /limn-head-camera-v1 -- mod/.test p.p then 'camZ'   # its FFC holder + lid, on the head: the camera's
      when /^Limn-Bumper-Middle/.test p.n then 'bumper'   # over LIT: see-through when the load cell's chapter shows it
      when /^Chain link/.test label then (if @meta.joints?.chain then 'chain:' + p.n else null)
      when /^Stage X/.test label then 'X'
      when /^Stage Y/.test label then 'Y'
      when /^Stage Z/.test(label) and /micro-limit-sw-inline v3/.test(p.p) and /^nub/.test(p.n) then 'kswitch'
      when /^Stage Z/.test(label) and /^PrintedCell$/.test(p.n) then 'cell'   # the load cell: drawn bent (cell.coffee)
      when /^Stage Z/.test(label) and /Limn-Z-Axis-Rider-HS/.test(p.p) then 'Zfix'   # the rider: the cell's fixed end
      when /^Stage Z/.test label then (if GHOST.test(p.n) then 'ghost' else 'Z')
      when /^Key/.test label then 'key'
      when /^K rack/.test label then 'rack'
      when /^Pogo/.test label then 'Z'
      when /^Z lead screw/.test label then 'screw'
      when /^NFC/.test label then 'nfc'
      when /Cutter/.test(label) and /^Cutter Tool v003$/.test(p.n) then 'blade'   # the knife's blade: it turns
      when /^(Tool on the head|Docked: )/.test label then 'tool:' + label
      when DOCK.test(p.p) or DOCK_FIX.test(p.n) then 'dock'   # and what is fixed to it: left out of the close-ups
      else 'frame'

  parts: ->
    rd = new Reader @s, @meta
    sink = new Sink
    meshes = {}
    @groupOfPart = []
    @inkPal = @palette.findIndex (c) -> String(c) is String(MARK_INK)    # shallow engravings (hero_fc.py's markings)
    @dockItems = {}
    for p, k in @meta.parts
      label = @meta.groups[p.g]
      g = @groupOf label, p
      continue unless g
      g = 'k:' + g if KSHOW.test p.n           # (kshow: faded out, K's motor in full behind them)
      full = "#{label} / #{p.p} / #{p.n}"
      mark = (m for m in @marks when m[0].test full)[0]
      g = 'see:' + g if (@see?.test(full) and not mark) or mark?[2]     # marked parts stay solid unless ~see
      @groupOfPart[k] = g
      if @penReplaced label, p                  # (another pen in its place: pens.coffee)
        meshes[g] ?= new Mesh
        continue
      mesh = meshes[if @probing then g else @boxedAs p, g] ?= new Mesh
      name = "#{label} / #{p.p} / #{p.n}"
      diag = length sub(p.b[3..5], p.b[0..2])
      # coplanar faces of two parts: the smaller part wins, and every part a little differently, so one always does
      bias = Math.min(1, Math.max(0, 1 - Math.log(Math.max(diag, 1)) / Math.log(400))) + (k % 13) * 0.02
      main = mainColour @s, p.s, p.e, @inkPal
      mc = @palette[main] or [0, 0, 0]
      white = Math.min(mc...) >= 232 and Math.max(mc...) - Math.min(mc...) <= 16
      paint = null
      whole = false                             # repaint every face, not just the main colour's
      if white and p.k isnt 'box' and not KEEP.test("#{p.p} / #{p.n}")
        paint = if not NOT_PLASTIC.test(p.n) then GREEN else if /[Pp]ulley|Idler/.test(p.n) then STEEL else null
      for [re, c] in PAINT when re.test name
        paint = c
      for [re, c] in @marks when re.test name   # inspection: marked parts in their colour (glowing if solid)
        paint = c
        whole = true
      ink = scale (paint or mc), 0.3            # its markings: as dark as the outlines (toon's ink), or their own
      for [re, c] in MARKS when re.test p.n
        ink = c
      fill = null
      for [re, c, depth] in FILLS when re.test p.n
        fill = {c, depth}
      fx = if /Tool-LED-Indicators|Led-diffuser/.test(p.n) then 'slot' else if /^LED - THT/.test(p.n) then 1 else 0
      if whole and not g.startsWith 'see:'
        fx = 1
        bias += 2
      top = p.b[5]
      emit = (sink, at) =>
        col = @palette[sink.pal]
        col = paint if paint and (whole or sink.pal is main)
        col = ink if sink.pal is @inkPal
        if fill
          [lo, hi, nz] = sink.range()
          if hi <= top + 0.03 and lo >= top - fill.depth and (hi <= top - 0.03 or nz < 0.3)
            col = fill.c
        id = if @probing then at + 1 else k
        t = sink.t
        for j in [0...t.length] by 6
          f = fx
          if fx is 'slot'                       # which slot's LED: the nearest dock item along the dock; only the
            hi = Math.max t[j][2], t[j + 1][2], t[j + 2][2]   # printed bar's raised tips light up
            f = if hi > top - LED_TIP then 2 + @slotAt(add(t[j], t[j + 1])) else 0
          mesh.tri t[j], t[j + 1], t[j + 2], t[j + 3], t[j + 4], t[j + 5], col, id, bias, f
        return
      if fx is 'slot' and not @slotsAlong
        @findDock()
      rd.i = p.s
      decodePart rd, p.e, sink, emit
    @extrasBuild meshes
    @markerBuild meshes                         # tool 42: the black marker
    @meshes = meshes
    @boxes = {}
    for name, m of meshes
      @boxes[name] = boxOfPoints m.view('p')
    @world = union (b for n, b of @boxes when n isnt 'hat')
    @size = length sub(@world[1], @world[0])

  findDock: ->                                  # the five dock items, along the dock (41..45)
    items = {}
    for p in @meta.parts
      m = p.p.match /Plot-Tool-Dock-Item\d*/
      continue unless m and /^SOLID/.test p.n
      (items[m[0]] ?= []).push partBox(p)
    @dock = (centre(union b) for n, b of items)
    @dock.sort (a, b) => dot(a, @axes.Y) - dot(b, @axes.Y)
    @slotsAlong = (dot(c, @axes.Y) for c in @dock)

  slotAt: (p) ->                                # p: a point summed twice (centroid trick), the nearest slot
    y = dot(scale(p, 0.5), @axes.Y)
    best = 0
    for v, k in @slotsAlong when Math.abs(v - y) < Math.abs(@slotsAlong[best] - y)
      best = k
    best

  # -- joints, tools, slots -------------------------------------------------------------------------------------------
  setup: ->
    gl = @gl
    @findDock() unless @dock
    @bladeFind @meshes.blade                    # where the knife's point is on its blade (the CAD's)
    @meshes.blade = @bladeBuild @meshes.blade if @meshes.blade   # then a 45 deg blade there (the CAD's: a stand-in)
    @groups = ({name, draw: upload(gl, m)} for name, m of @meshes)
    @flexInit @meshes.cell unless @probing      # the load cell's mesh, kept to be bent
    J = @meta.joints or {}
    @keyAt = J.key?[0]
    @keyDir = J.key?[1]
    @rackDir = scale(J.rack?[1] or [1, 0, 0], -1)   # the rails' axis is +X; locking slides the rack to -X
    @screwAt = J.screw?[0]
    if J.chain                                  # the drag chain: pins in order, carriage end first
      P = J.chain.pins
      n = P.length - 1
      @chain = {P, n, pitch: J.chain.pitch, order: J.chain.order,
                t0: unit([P[1][0] - P[0][0], P[1][1] - P[0][1], 0]),
                tn: unit([P[n][0] - P[n - 1][0], P[n][1] - P[n - 1][1], 0])}
    @nfcDir = J.nfc?[1] or @axes.X
    if @keyAt and @boxes.rack                   # which way the gear turns as the rack slides
      r = sub centre(@boxes.rack), @keyAt
      r = sub r, scale(@keyDir, dot(r, @keyDir))
      @keySign = if dot(@rackDir, cross(@keyDir, unit r)) >= 0 then 1 else -1
    # the RFID slide rests until the gantry reaches it, then rides along on its dowels (25 mm)
    if @boxes.nfc
      nb = @boxes.nfc
      across = [@axes.Y, @axes.Z]
      fronts = for p, k in @meta.parts when @groupOfPart[k] is 'X'
        b = partBox p
        hit = across.every (d) ->
          [a0, a1] = span b, d
          [b0, b1] = span nb, d
          a0 < b1 and b0 < a1
        continue unless hit
        span(b, @axes.X)[1]
      @nfcGap = if fronts.length then span(nb, @axes.X)[0] - Math.max(fronts...) else Infinity
    # tools
    @tools = []
    for name, m of @meshes when name.replace(/^see:/, '').startsWith 'tool:'
      label = name.replace(/^(see:)?tool:/, '')
      parts = (p for p, k in @meta.parts when @groupOfPart[k] is name)
      holder = (partBox(p) for p in parts when /holder body/.test p.n)
      pens = (partBox(p) for p in parts when /^PEN /.test p.n)
      ink = [60, 60, 70]
      names = label + ' ' + (p.n for p in parts).join(' ')
      for [re, c] in INKS when re.test names
        ink = c
      tip = null
      knife = /Cutter/.test label
      low = null
      if pens.length
        low = pens.reduce (a, b) -> if b[0][2] < a[0][2] then b else a
      else if knife                             # the knife: its blade (its own group, it turns), its point the tip
        low = partBox (q for q in @meta.parts when /^Cutter Tool v003$/.test q.n)[0]
      if low
        tip = [(low[0][0] + low[1][0]) / 2, (low[0][1] + low[1][1]) / 2, low[0][2] - (if knife then BLADE_DOWN else 0)]
      tool = {name, label, ink, carried: /^Tool on the head/.test(label), at: [0, 0, 0], rel: [0, 0, 0], tip, knife,
              th7: holder.length > 0, holder: (if holder.length then centre(union holder) else centre(@boxes[name]))}
      tool.tip = @meta.tip if tool.carried and @meta.tip
      @tools.push tool
    @carried = (t for t in @tools when t.carried)[0]
    t.home = t.carried for t in @tools
    # which slot each docked tool is in; where the head stands to seat a tool in each slot
    @slot = (null for c in @dock)
    for t in @tools when not t.carried
      y = dot(t.holder, @axes.Y)
      best = 0
      for v, k in @slotsAlong when Math.abs(v - y) < Math.abs(@slotsAlong[best] - y)
        best = k
      @slot[best] = t
    ref = (t for t in @tools when not t.carried and t.th7)[0] or (t for t in @tools when not t.carried)[0]
    refSlot = @slot.indexOf ref
    @homeSlots = @slot.slice()
    rel = sub ref.holder, @dock[refSlot]        # a docked tool against its dock item
    @seat = for c in @dock
      d = sub add(c, rel), @carried.holder      # the head's shift that puts its tool there
      {X: @pose.X + dot(d, @axes.X), Y: @pose.Y + dot(d, @axes.Y), Z: @pose.Z + dot(d, @axes.Z)}
    # the paper and the pen's height on it
    bed = (p for p in @meta.parts when /Vacuum bed body|Cutting Mat/.test p.n)[0]
    @paperPart = if bed then @meta.parts.indexOf(bed) else 0
    @paperZ = if bed then bed.b[5] else @world[0][2]
    @tipOff = {X: 0, Y: 0}
    @cellPart = if @probing then -1 else @meta.parts.findIndex (p) -> /PrintedCell/.test p.n
    @paperId ?= 0
    @ink = @carried.ink
    # the vacuum: the fans turn on their axles (along y); the fan box's lid lifts off; the A5 frame snaps on
    @fans = ({name, c: centre(@boxes[name])} for name in ['fan:1', 'fan:2'] when @boxes[name])
    @a5Centre = if @boxes.a5 then centre(@boxes.a5) else [0, 0, 0]
    @paperAt ?= [0, 0, @paperZ]
    # the tool camera, under the carriage: 29.6 mm behind the pen and 5.05 to its side (lens.json), 14.4 over the paper
    tip = @meta.tip or @carried.tip
    @lens0 = add tip, add(scale(@axes.X, -29.6), scale(@axes.Y, 5.05))
    @lens0[2] = @paperZ + 14.4
    @air = @vac = @lid = @lamp = @scan = @lock = 0
    @a5 = @paper = 0
    @fanAngle = 0
    @airMode = 'paper'
    @airPaths()
    # (the culled model has no records of the cable left, so its width and colour are kept here)
    @ffc = {col: [242, 217, 140], x0: 68.7, x1: 79.2, id: (if @probing then 0 else EXTRA_ID - 3), dyn: new Dyn(@gl), key: null}

  # -- where everything is now ----------------------------------------------------------------------------------------
  offsets: ->                                   # the stages' shifts from the STEP pose, mm
    o = {frame: [0, 0, 0]}
    o.X = scale @axes.X, @machine.X - @pose.X
    o.Y = add o.X, scale(@axes.Y, @machine.Y - @pose.Y)
    o.Z = add o.Y, scale(@axes.Z, @machine.Z - @pose.Z)
    o

  transforms: ->
    o = @offsets()
    T = {frame: IDENT, X: M4.translate(o.X), Y: M4.translate(o.Y), Z: M4.translate(o.Z), hat: IDENT}
    T.ghost = T.Z
    T.cell = T.Z
    T.Zfix = M4.translate add(o.Z, [0, 0, -@zDip()])   # a touch: Z goes on down past the pen (drawn bigger)
    up = (v) -> [0, 0, LIFT * (1 - smooth(v ? 1))]   # 1: in place, 0: up and away
    T.camY = M4.translate add(o.Y, up(@mod))    # the camera's parts (and its boards, pcb)
    T.camZ = M4.translate add(o.Z, up(@mod))    # (its FFC holder on the head, with them)
    T.top21 = M4.translate add(o.Y, up(@top21)) # limn 2.1's top
    T.top242 = M4.translate add(o.Y, up(@top242))   # today's
    T.rack = M4.translate add(o.Z, scale(@rackDir, @k - RACK_LOCKED))
    # K's switch: its lever (the nub) tips up about its top end where the rack holds it (story's kLift)
    b = @boxes.kswitch
    T.kswitch = if b then M4.mul(T.Z, M4.about([b[1][0], (b[0][1] + b[1][1]) / 2, b[1][2]], [0, 1, 0],
      SWITCH_LIFT * @kLift(@k))) else T.Z
    T.key = if @keyAt then M4.mul(T.Z, M4.about(@keyAt, @keyDir, (@keySign or 1) * @k / 4.8)) else T.Z
    turns = (@machine.Z + (@zMesh or 0) - @pose.Z) / 0.5 * 2 * Math.PI   # M3 lead screw, 0.5 mm a turn (the bed
                                                # mesh's part too)
    T.screw = if @screwAt then M4.mul(T.Y, M4.about(@screwAt, [0, 0, 1], turns)) else T.Y
    push = Math.min(25, Math.max(0, (@machine.X - @pose.X) - (@nfcGap ? Infinity)))
    T.nfc = M4.translate scale(@nfcDir, push)
    T.lid = M4.translate [0, 10 * @lid, 96 * @lid]
    for f in @fans or []
      T[f.name] = M4.about f.c, [0, 1, 0], @fanAngle
    T.a5 = @a5Matrix()
    T.paper = @paperMatrix()
    for t in @tools
      t.at = add(o.Z, t.rel) if t.carried
      T[t.name] = M4.translate t.at
    @cardT T                                    # (a pen by hand, out of its holder and back: cardplot)
    T.blade = @bladeMatrix T
    if @chain                                   # each link turned about z and moved onto its new pins
      pins = @chainShape o.Y
      P = @chain.P
      for i in [1..@chain.n]
        a0 = Math.atan2 P[i][1] - P[i - 1][1], P[i][0] - P[i - 1][0]
        a1 = Math.atan2 pins[i][1] - pins[i - 1][1], pins[i][0] - pins[i - 1][0]
        T['chain:' + @chain.order[i]] = M4.mul M4.translate([pins[i - 1][0], pins[i - 1][1], 0]),
          M4.mul(M4.rotate([0, 0, 1], a1 - a0), M4.translate([-P[i - 1][0], -P[i - 1][1], 0]))
    for g in @groups when g.name.startsWith('see:') and not T[g.name]
      T[g.name] = T[g.name[4..]] or IDENT
    for g in @groups when not T[g.name] and (m = g.name.match /^(k|box|full):(.*)$/)
      T[g.name] = T[m[2]] or IDENT
    T

  paperMatrix: ->                               # 1: above, on its way down; 0: on the bed; -1: taken away
    u = @paper or 0
    return IDENT if Math.abs(u) < 1e-4
    c = @paperAt
    if u > 0
      M4.mul M4.translate([0, 0, 150 * u]), M4.about(c, [0, 0, 1], 0.2 * u)
    else                                        # up over the rails first, then off to the side
      v = -u
      M4.mul M4.translate([-400 * smooth((v - 0.3) / 0.7), 0, 125 * smooth(v / 0.4)]), M4.about(c, [0, 0, 1], -0.2 * v)

  # the A5 frame: 1 = held high over the bed, tilted, its top (back) edge low; 0.5 = that edge set down on the bed; 0 = swung
  # down onto its magnets
  a5Matrix: ->
    u = @a5 or 0
    return IDENT if Math.abs(u) < 1e-4 or not @boxes.a5
    b = @boxes.a5
    hinge = [0, b[0][1], b[0][2]]
    tilt = 34 * Math.PI / 180
    if u > 0.5
      v = (u - 0.5) / 0.5
      M4.mul M4.translate([0, 24 * v, 240 * v]), M4.about(hinge, [1, 0, 0], tilt)   # from high up, clear of the dock
    else
      M4.about hinge, [1, 0, 0], tilt * u / 0.5

  worldOf: (X, Y) ->                            # where the pen's tip is over the paper for machine X, Y
    add @meta.tip, add(scale(@axes.X, X - @pose.X), scale(@axes.Y, Y - @pose.Y))

  lensNow: -> add @lens0, @offsets().Y

  lensOff: ->                                   # the tool camera against the first pen's tip, in X and Y
    d = sub @lens0, (@meta.tip or @carried.tip)
    {X: dot(d, @axes.X), Y: dot(d, @axes.Y)}

  pick: (k) ->
    t = @slot[k]
    return unless t
    t.rel = sub t.at, @offsets().Z
    t.carried = true
    @slot[k] = null
    @carried = t
    @ink = @inkOf t                             # (the card's pens: their colours)
    @tipOff = {X: 0, Y: 0}                      # where its tip is against the first pen's: drawings line up
    if t.tip and @meta.tip
      d = sub add(t.tip, t.rel), @meta.tip
      @tipOff = {X: dot(d, @axes.X), Y: dot(d, @axes.Y)}

  drop: (k, home = 0) ->                        # home: mm the holder's magnets pull it on, into its seat
    t = @carried
    return unless t
    t.at = add add(@offsets().Z, t.rel), scale(@axes.X, home)   # where it is now (a frame may not have drawn it)
    t.carried = false
    @slot[k] = t
    @carried = null

  zFor: (h) ->                                  # the head's Z that holds the carried pen's tip h mm over the paper
    t = @carried
    return @machine.Z unless t?.tip
    @pose.Z + (@paperZ + PAPER_T + (if @cladOn then CLAD_TOP else 0) + h) - (t.tip[2] + t.rel[2])

  penIsDown: -> @carried?.tip? and @machine.Z <= @zFor(0) + 0.01

  tip: ->                                       # the carried pen's tip, now
    t = @carried
    return null unless t?.tip
    add t.tip, @toolAt(t)

  toolAt: (t) ->                                # a tool's shift now: a carried one's from the head's place (t.at is
    if t.carried then add(@offsets().Z, t.rel) else t.at   # set when a frame is drawn: a seek's replay draws none)

  boxOf: (look) ->                              # what a shot frames, where it is now (corners moved by each group)
    T = @transforms()
    lo = [Infinity, Infinity, Infinity]
    hi = [-Infinity, -Infinity, -Infinity]
    grow = (b, m) ->
      for x in [b[0][0], b[1][0]]
        for y in [b[0][1], b[1][1]]
          for z in [b[0][2], b[1][2]]
            q = [m[0] * x + m[4] * y + m[8] * z + m[12], m[1] * x + m[5] * y + m[9] * z + m[13],
                 m[2] * x + m[6] * y + m[10] * z + m[14]]
            for a in [0..2]
              lo[a] = Math.min lo[a], q[a]
              hi[a] = Math.max hi[a], q[a]
      return
    switch
      when look is 'machine' then return @world
      when look is 'head'
        for n in ['Z', 'Zfix', 'ghost', 'key', 'rack', 'cell'] when @boxes[n]
          grow @boxes[n], T[n] or IDENT
      when look is 'slot'
        c = @dock[@focusSlot ? 0]
        return [sub(c, [30, 30, 25]), add(c, [30, 30, 45])]
      when look is 'sheet'                      # the sheet on the bed, and the pen's height over it
        return [sub(@paperAt, [108, 76, 0]), add(@paperAt, [108, 76, 36])]
      when look is 'clad' then return @pcbBox 'clad'
      when look is 'tip' then return @pcbBox 'tip'
      when look is 'kiss' then return @kissBox()     # the knife's long cut over the traces
      when look is 'boards' then return @pcbBox 'boards'   # both boards, wired
      when look is 'strokes' then return @strokesBox()   # the marker's first strokes on the clad
      when look is 'strip' then return @stripBox()   # the XY strip's square A on the A5 frame
      when look is 'map' then return @mapBox()       # the aligned plot's map on the sheet
      when look in ['card', 'marks'] then return @cardBox look   # the card (and its marks) on the sheet
      when look is 'maptitle' then return @mapTitleBox()   # its title, written last
      when look is 'knife'                      # the knife's point on the clad, close
        t = @carried
        p = (if t?.knife then @bladeFollow() else null) or @tip() or @lensNow()
        return [[p[0] - 9, p[1] - 9, p[2]], [p[0] + 9, p[1] + 9, p[2] + 9]]
      when look in ['cell', 'lit', 'cell+lit', 'tip+lit'] then return @cellBox look
      when look is 'touch'                      # the pen's tip on the paper and the head above it, up to the cell
        p = @tip() or @lensNow()
        return [[p[0] - 24, p[1] - 24, @paperZ], [p[0] + 24, p[1] + 24, p[2] + 62]]
      when look is 'field'                      # what the tool camera sees, and the camera over it
        l = @lensNow()
        return [[l[0] - 14, l[1] - 14, @paperZ], [l[0] + 14, l[1] + 14, l[2] + 8]]
      when look is 'lens'                       # the tool camera, the paper under it and the pen beside it
        l = @lensNow()
        p = @tip() or l
        return [[Math.min(l[0], p[0]) - 22, Math.min(l[1], p[1]) - 22, @paperZ],
                [Math.max(l[0], p[0]) + 22, Math.max(l[1], p[1]) + 22, l[2] + 16]]
      else
        for p, k in @meta.parts when @groupOfPart[k] and look.test("#{@meta.groups[p.g]} / #{p.p} / #{p.n}")
          g = @groupOfPart[k]                   # (a top up and away, or the camera's parts: framed where they sit)
          grow partBox(p), (if g in ['top21', 'top242', 'camY'] then T.Y else if g in ['camZ', 'k:camZ'] then T.Z
          else T[g]) or IDENT
    [lo, hi]

  target: (shot, t) ->                          # the camera a shot wants at its time t
    [lo, hi] = @boxOf shot.look
    yaw = shot.yaw + (shot.sway or 0) * Math.sin(t * 0.35)
    pitch = shot.pitch
    {right, up} = basis yaw, pitch
    w = h = r = 0
    mid = scale add(lo, hi), 0.5
    for x in [lo[0], hi[0]]
      for y in [lo[1], hi[1]]
        for z in [lo[2], hi[2]]
          c = sub [x, y, z], mid
          w = Math.max w, Math.abs dot(c, right)
          h = Math.max h, Math.abs dot(c, up)
          r = Math.max r, length c
    aspect = (@cw or 16) / (@ch or 9)
    zoom = Math.max(h, w / aspect) / (shot.fill or 0.9)
    {at: mid, yaw, pitch, zoom, hide: shot.hide or null}   # hide: what stands in front, left out (leftOut)

Object.defineProperties Hero::,                 # where the film is (tools read these)
  shot: get: -> @film.shot
  stepAt: get: -> @film.stepAt

for name in ['story', 'extras', 'chain', 'hat', 'effects', 'ink', 'sounds', 'pcb', 'kisscut', 'peel', 'wires', 'cell', 'strip', 'mapplot', 'cardplot', 'pens', 'touches', 'boards']
  Object.assign Hero::, require(name)

module.exports = {Hero}
