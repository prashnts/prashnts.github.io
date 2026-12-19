# story: the film limn plays (lib/film runs it): a sheet goes down, a card is drawn with two pens (crosses first,
# then the camera finds them), the key, the load cell, the vacuum. The steps of its own kinds (move, line, pick,
# drop, focus, clear) are here; methods of Hero.

{lerp, smooth, snapIn} = require 'vec'

K_OPEN = 0                                      # the K rack's travel, mm: 0 = the key lines up with the keyhole
K_LOCK = 7.54                                   # the key a quarter turn on (the rack's pinion: 4.8 mm)
TWEENS = ['k', 'ghost', 'vac', 'lid', 'a5', 'paper', 'air', 'lamp', 'scan', 'lock', 'cell']
EASES =
  frame: (u) ->                                 # the A5 frame set down on its top edge, then swung down: a snap
    if u < 0.45 then 0.5 * smooth(u / 0.45) else 0.5 + 0.5 * snapIn((u - 0.45) / 0.55)

flower = (cx, cy, r0, r1, petals, n = 220) ->   # petals round (cx, cy); a valley between two of them on +x
  for i in [0..n]
    a = 2 * Math.PI * i / n
    r = r0 + r1 * Math.sin(petals * a - Math.PI / 2)
    [cx + r * Math.cos(a), cy + r * Math.sin(a)]

ring = (cx, cy, r, n = 40) ->
  for i in [0..n]
    a = 2 * Math.PI * i / n
    [cx + r * Math.cos(a), cy + r * Math.sin(a)]

module.exports =
  filmOpts: -> {tweens: TWEENS, eases: EASES}

  still: -> @seek @film.timeOf('held') + 1.62     # when it doesn't play by itself: the card done, the frame off

  # -- the film: shots of moves --------------------------------------------------------------------------------------
  # A step: ['move', {X, Y, Z}, s] eased; a move with `pen` (the tip's height over the paper, mm) is in the sheet's
  # coordinates: X, Y where the carried pen's tip lands, Z from its length; ['line', [[x, y]...], mm/s] pen down
  # along a path (sheet coordinates); ['k', mm, s] (K_OPEN, K_LOCK); ['drop', slot], ['pick', slot], ['ghost', 0..1, s],
  # ['cell', 0..1, s] (the load cell feels the touch), ['lamp' | 'scan' | 'lock', 0..1, s] (the tool camera),
  # ['wait', s], ['clear'], ['focus', slot] (the 'slot' camera's slot). Film (lib/film) plays the waits and the tweens.
  shots: ->                                    # the film: the shots, and what they need (@start, @crosses)
    s41 = @seat[0]
    s45 = @seat[4]                              # the last slot: its pick is seen from the dock's end
    out = (s) -> {X: s.X - 32, Y: s.Y, Z: s.Z}
    back = (s) -> {X: s.X - 48, Y: s.Y, Z: s.Z + 4}  # clear of the tool it just left
    @start = {X: 0, Y: @pose.Y, Z: @pose.Z + 14}    # parked at the back, out of the frame's way
    # a card, as limn plots one: the first pen draws two registration crosses and its part (the petals); the
    # second pen's part (centre, stem, leaves) has to meet it, so the camera finds the crosses first
    # raw: drawn where the machine is sent, as a pen not yet measured draws (it lands off by its own offset)
    path = (pts, speed, raw = false) -> [['move', {X: pts[0][0], Y: pts[0][1], pen: 3, raw}, 0.9],
                                         ['move', {pen: 0, raw}, 0.3], ['line', pts, speed, raw], ['move', {pen: 3, raw}, 0.3]]
    crossAt = (x, y, s, raw) -> path([[x - s, y], [x + s, y]], 24, raw).concat path([[x, y - s], [x, y + s]], 24, raw)
    @crosses = [[14, 30], [104, 142]]
    # the second pen's offset, as limn measures it: it draws a cross of its own beside the first pen's, the camera
    # centres on each; the difference is where the new pen lands against the first
    @aims = [{at: [14, 30]}, {at: [14, 38], raw: true}]
    F = {X: 54, Y: 94, r0: 28, r1: 11}           # the flower: a valley between two petals points down the card (+X)
    petals = flower F.X, F.Y, F.r0, F.r1, 5
    stemFrom = F.X + F.r0 - F.r1
    middle = ring F.X, F.Y, 8, 48
    stem = ([stemFrom + i * 4, F.Y + 3 * Math.sin(i / 14 * Math.PI)] for i in [0..14])
    leaf = (x, y, side) ->                      # a leaf off the stem: a lens 15 long, 40 deg down the card
      th = 40 * Math.PI / 180
      d = [Math.cos(th), side * Math.sin(th)]
      n = [-d[1], d[0]]
      edge = (k) -> for i in [0..12]
        u = if k > 0 then i / 12 else 1 - i / 12
        w = k * 4.2 * Math.sin(Math.PI * u)
        [x + d[0] * 15 * u + n[0] * w, y + d[1] * 15 * u + n[1] * w]
      edge(1).concat edge(-1)
    red = crossAt(@crosses[0]..., 4).concat crossAt(@crosses[1]..., 4), path(petals, 34)
    second = path(middle, 26).concat path(stem, 26), path(leaf(stemFrom + 22, F.Y + 2.6, 1), 26),
      path(leaf(stemFrom + 36, F.Y + 2.9, -1), 26)
    camAt = (c) -> {X: c[0] + 29.6, Y: c[1] - 5.05, Z: @pose.Z + 6}   # the tool camera over a point of the sheet
    camAt = camAt.bind this
    [
      # a sheet goes on the bed and the vacuum takes it (the air down through it); the A5 frame goes on top edge
      # first, then swings down and snaps
      {cam: {look: /^Composant5|Vacuum bed body/, yaw: 200, pitch: 40, fill: 0.84}, steps: [
        ['wait', 0.4], ['paper', 0, 2.0], ['vac', 1, 0.5], ['air', 1, 0.5, 'paper'], ['wait', 1.4], ['air', 0, 0.5],
        ['a5', 0, 2.2, 'frame'], ['wait', 0.3]]}
      # pick 41: the key opens before the head goes in, locks once it is there
      {cam: {look: /Dock-Item|DockBase|^Docked/, yaw: 72, pitch: 38, fill: 0.85}, steps: [
        ['move', out(s41), 1.8], ['focus', 0], ['k', K_OPEN, 0.7], ['move', s41, 1.1], ['k', K_LOCK, 0.8],
        ['pick', 0], ['wait', 0.2], ['move', out(s41), 1.0]]}
      {cam: {look: 'sheet', yaw: 112, pitch: 50, fill: 0.95, sway: 5}, steps: red}
      {cam: {look: /Dock-Item|DockBase|^Docked/, yaw: 72, pitch: 38, fill: 0.85}, steps: [
        ['move', out(s41), 1.8], ['focus', 0]]}
      {cam: {look: 'slot', yaw: 48, pitch: 32, fill: 0.6}, steps: [
        ['move', s41, 1.3], ['k', K_OPEN, 0.8], ['drop', 0], ['wait', 0.3], ['move', out(s41), 1.0]]}
      # the empty head: K as it is (the key turning in its keyhole), then see-through; it ends locked
      {cam: {look: /Limn-Toolchanger-Head|plot-lock|plot-linear-gear/, yaw: 62, pitch: 22, fill: 0.62, clip: 34}, steps: [
        ['move', back(s41), 1.0], ['k', K_LOCK, 1.1], ['wait', 0.3], ['k', K_OPEN, 1.1], ['wait', 0.4],
        ['ghost', 0.86, 0.8], ['k', K_LOCK, 1.0], ['wait', 0.3], ['k', K_OPEN, 1.0], ['wait', 0.3], ['k', K_LOCK, 1.0],
        ['wait', 0.2], ['ghost', 0, 0.7]]}
      # pick 45, seen side-on from the end of the dock: open at the door, in, lock
      {cam: {look: 'slot', yaw: 182, pitch: 16, fill: 0.55, clip: 34}, steps: [
        ['focus', 4], ['move', out(s45), 1.8], ['k', K_OPEN, 0.8], ['move', s45, 1.2], ['k', K_LOCK, 0.8],
        ['pick', 4], ['wait', 0.3], ['move', out(s45), 1.0]]}
      # the new pen's height: it comes down on the paper until the load cell in the head feels it
      {cam: {look: 'touch', yaw: 150, pitch: 18, fill: 0.8, clip: 95}, steps: [
        ['move', {X: 18, Y: 146, pen: 6}, 1.6], ['move', {pen: 1.2}, 0.5], ['move', {pen: 0}, 1.1], ['cell', 1, 0.2],
        ['wait', 0.7], ['cell', 0, 0.3], ['move', {pen: 4}, 0.4]]}
      # where it lands: it draws a cross of its own beside the first pen's, the camera centres on each
      {cam: {look: 'lens', yaw: 90, pitch: 30, fill: 0.75, clip: 40}, steps: crossAt(14, 38, 4, true)}
      {cam: {look: 'field', yaw: 90, pitch: 26, fill: 0.8, clip: 40}, steps: [
        ['move', camAt([14, 34]), 1.4], ['lamp', 1, 0.4], ['aim', 0], ['scan', 1, 1.0], ['lock', 1, 0.15],
        ['wait', 0.6], ['aim', 1], ['lock', 0, 0.01], ['scan', 0, 0.01], ['scan', 1, 1.1], ['lock', 1, 0.15],
        ['wait', 0.9], ['lamp', 0, 0.4], ['lock', 0, 0.01], ['scan', 0, 0.01], ['aim', 0, true]]}
      {cam: {look: 'sheet', yaw: 136, pitch: 54, fill: 0.9, sway: 5}, steps: second}
      # 45 back in its slot: in locked, open, out
      {cam: {look: /Dock-Item|DockBase|^Docked/, yaw: 84, pitch: 38, fill: 0.85}, steps: [
        ['move', out(s45), 1.4], ['focus', 4], ['move', s45, 0.8], ['k', K_OPEN, 0.5], ['drop', 4],
        ['move', out(s45), 0.7], ['move', @start, 1.4], ['k', K_LOCK, 0.6]]}
      # the frame comes off; the sheet is still held by the vacuum
      {name: 'held', cam: {look: /^Composant5|Vacuum bed body/, yaw: 200, pitch: 40, fill: 0.84}, steps: [
        ['a5', 1, 1.6], ['air', 1, 0.5, 'paper'], ['wait', 1.0]]}
      # the air's whole way, with the fan box's lid off: from under the paper through both blowers in series and
      # out; then the vacuum stops
      {cam: {look: /Vacuum fan box \(|Sunon|hose port/, yaw: 84, pitch: 24, fill: 0.86}, steps: [
        ['lid', 1, 1.4], ['air', 1, 0.3, 'all'], ['wait', 4.2], ['air', 0, 0.5], ['vac', 0, 0.8], ['lid', 0, 1.2]]}
      {cam: {look: /^Composant5|Vacuum bed body/, yaw: 200, pitch: 40, fill: 0.84}, steps: [
        ['paper', -1, 2.0], ['clear'], ['paper', 1, 0.01]]}
    ]

  reset: ->                                     # the film's first frame: tools home, line wiped
    for t in @tools
      t.carried = t.home
      t.at = [0, 0, 0]
      t.rel = [0, 0, 0]
    @carried = (t for t in @tools when t.carried)[0]
    @slot = @homeSlots.slice()
    @machine = Object.assign {}, @seat[0]       # the film starts with the head empty: its tool in the first slot
    @drop 0
    @ink = @slot[0].ink
    @machine = Object.assign {}, @start
    @k = K_LOCK                                 # the empty head rests with its key turned
    @ghost = 0
    @paper = @a5 = 1                            # the sheet above the bed, the frame lifted
    @air = @vac = @lid = @lamp = @scan = @lock = @cell = 0
    @aim = 0
    @aimFrom = null
    @fanAngle = 0
    @runT = 0
    @lineClear()
    @ledArt?.fill 0

  before: (t) ->
    @fanAngle += Math.max(0, t - (@runT or 0)) * 2 * Math.PI * 0.8 * @vac     # the blowers, slowed for the eye
    @runT = t
    @filmT = t

  after: -> @trace()

  stepBegin: (step) ->                          # a step of limn's own starts: its length, s
    @from = {X: @machine.X, Y: @machine.Y, Z: @machine.Z}
    switch step[0]
      when 'move'                               # where it goes; a pen move is in the sheet's coordinates
        to = step[1]
        sh = if to.pen? and not to.raw then @tipOff else {X: 0, Y: 0}
        @to =
          X: if to.X? then to.X - sh.X else @machine.X
          Y: if to.Y? then to.Y - sh.Y else @machine.Y
          Z: if to.pen? then @zFor(to.pen) else (to.Z ? @machine.Z)
        step[2]
      when 'line'
        pts = step[1]
        dist = [0]
        for i in [1...pts.length]
          dist.push dist[i - 1] + Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1])
        @lineDist = dist
        dist[dist.length - 1] / step[2]
      else 0

  step: (step, u) ->
    f = @from
    switch step[0]
      when 'move'
        e = smooth u
        @machine.X = lerp f.X, @to.X, e
        @machine.Y = lerp f.Y, @to.Y, e
        @machine.Z = lerp f.Z, @to.Z, e
      when 'line'
        pts = step[1]
        d = u * @lineDist[@lineDist.length - 1]
        i = 1
        i += 1 while i < pts.length - 1 and @lineDist[i] < d
        a = pts[i - 1]
        b = pts[i]
        w = (d - @lineDist[i - 1]) / ((@lineDist[i] - @lineDist[i - 1]) or 1)
        sh = if step[3] then {X: 0, Y: 0} else @tipOff   # raw: as sent
        @machine.X = lerp(a[0], b[0], w) - sh.X
        @machine.Y = lerp(a[1], b[1], w) - sh.Y
        @machine.Z = @zFor 0
      when 'drop' then @drop step[1] if u >= 1 and @carried
      when 'pick' then @pick step[1] if u >= 1 and not @carried
      when 'focus' then @focusSlot = step[1]
      when 'aim'                                # the crosshair turns to another cross, from where it is
        if step[2] then @aimFrom = null
        else if @aim isnt step[1]
          l = @lensNow()
          @aimFrom = if @lamp > 0.01 then @crosshair(l, 0)[0..1] else null
        @aim = step[1]
      when 'clear'
        if u >= 1
          @lineClear()
          @ledArt?.fill 0
    return

  tweened: (step) ->
    @airMode = step[3] if step[0] is 'air' and step[3]
