# story: the film limn plays (lib/film runs it), in chapters, faded from one to the next: pen touch (the load cell:
# cell.coffee; the vacuum's air at its end), toolhead camera (limn makes its own camera's board: pcb.coffee; the key,
# K, after the marker), the aligned plot (a print scanned, a drawing plotted over it, the pens' XY by the camera:
# mapplot.coffee), the card (a sheet goes down, a card is drawn with two pens, crosses first, then the camera finds
# them). The steps of its own kinds (move, line, pick, drop, focus, clear) are here; methods of Hero.

{lerp, smooth, snapIn} = require 'vec'
{plan, fit} = require 'motion'
{note} = require 'sound'

# limn's motion (klipper/printer.cfg, limn.cfg, plot/tools.py): moves at these speeds and accelerations, in real time
ACCEL = 3000                                    # mm/s2, XY
Z_V = 5                                         # mm/s, Z's most (and its moves)
Z_ACCEL = 100
TRAVEL = 100                                    # F6000: travel, the way to the dock
DOCK = 50                                       # F3000: into and out of a holder
SLIDE = [8.5, 10]                               # a pick's last 8.5 mm into the holder, F600
DRAW = 50                                       # F3000: a pen drawing
FADE = 0.5                                      # s: the film fading out at a chapter's end, and in at the next
FULL = 0.16                                     # mm a full step, A and B; Z's 0.0025
Z_FULL = 0.0025
BEAT = 0.16                                     # s, SING_MOVE's beat (motor_sing_beat)
PICK_SONG = 'Bb3:1,Eb4:1,G4:2'                  # the way to a holder sings (MOTOR_SING): up fetching, down putting away
RETURN_SONG = 'G4:1,Eb4:1,Bb3:2'
Z_SONG = 'Bb6:9'                                # dock Z at B6b's speed
TRAVEL_Z = 9.2                                  # _DOCK_TOOL's travel_z: Z goes no higher than 10 (position_max)
FRONT = 49.6                                    # mm a holder's door (front_x 125) is short of its seat (pick_x)
SWITCH = 1.8                                    # mm its switch (switch_x) is short of the seat
# K's switch on the head reads the rack (v3, 12-12): triggered at the open end, half way and at the lock end; its
# lever rides up there (mm of the drawn rack)
K_SWITCH = [[-1, 0.45], [3.2, 4.3], [7.1, 9]]
# LIT's piezo after K's strokes (klipper/limn.cfg, buzzer.cfg; M300: the tone, then as long a silence)
K_BEEPS =
  lock: [[1250, 50], [5100, 100]]               # _BUZZ_ACT, _BUZZ_K_LOCK
  open: [[1250, 50], [5100, 100], [5100, 100]]  # _BUZZ_ACT, _BUZZ_K_UNLOCK

# limn's bed mesh `plot` (its saved profile, 2026-12-20: X 22-70, Y 56-124, 4 x 5 points, mm), its mean taken off:
# Z follows it while a plot runs. Drawn on a flat sheet, so only the lead screw and Z's whine show it
MESH =
  x: [22, 70]
  y: [56, 124]
  z: [[-0.632, -0.704, -0.688, -0.672], [-0.325, -0.363, -0.395, -0.439], [-0.086, -0.12, -0.195, -0.281],
      [0.259, 0.225, 0.059, -0.147], [0.349, 0.315, 0.073, -0.158]]
do ->
  all = [].concat MESH.z...
  mean = all.reduce(((a, b) -> a + b), 0) / all.length
  MESH.z = (v - mean for v in row for row in MESH.z)

meshAt = (X, Y) ->                              # bilinear, held at the edges outside (as Klipper clamps)
  nx = MESH.z[0].length - 1
  ny = MESH.z.length - 1
  u = Math.max(0, Math.min(1, (X - MESH.x[0]) / (MESH.x[1] - MESH.x[0]))) * nx
  v = Math.max(0, Math.min(1, (Y - MESH.y[0]) / (MESH.y[1] - MESH.y[0]))) * ny
  i = Math.min nx - 1, Math.floor u
  j = Math.min ny - 1, Math.floor v
  fu = u - i
  fv = v - j
  r = MESH.z
  lerp(lerp(r[j][i], r[j][i + 1], fu), lerp(r[j + 1][i], r[j + 1][i + 1], fu), fv)

kLift = (k) ->                                  # K's switch lever: 1 where the rack holds it up, 0 between
  best = 0
  for [a, b] in K_SWITCH
    best = Math.max best, Math.min(smooth((k - a + 0.35) / 0.35), smooth((b + 0.35 - k) / 0.35))
  best

sung = (d, ux, uy, feed, text) ->               # SING_MOVE (ext/limn/motor_tune.py sing_points): the leg at feed,
  notes = for tok in text.split ','            # then the notes into its stop, each at the speed that runs the busier
    [name, beats] = tok.split ':'               # motor at its pitch; a leg the motif fills (80 %) is all motif
    [note(name), +beats]
  speeds = if ux? then (hz * FULL / Math.max(Math.abs(ux + uy), Math.abs(ux - uy)) for [hz] in notes)
  else (hz * Z_FULL for [hz] in notes)
  return [{len: d, v: feed}] if Math.max(speeds...) > (if ux? then Infinity else Z_V)
  lens = (speeds[i] * b * BEAT for [hz, b], i in notes)
  motif = lens.reduce ((a, b) -> a + b), 0
  if motif >= 0.8 * d
    ({len: l * d / motif, v: speeds[i]} for l, i in lens)
  else
    [{len: d - motif, v: feed}].concat({len: l, v: speeds[i]} for l, i in lens)

K_OPEN = 0                                      # the K rack's travel, mm: 0 = the key lines up with the keyhole
K_LOCK = 7.54                                   # the key a quarter turn on (the rack's pinion: 4.8 mm)
K_HALF = K_LOCK / 2                             # a pick's lock 1 stops here, on its middle detent (rack v3, 12-12)
TWEENS = ['mesh', 'ghost', 'vac', 'lid', 'a5', 'paper', 'air', 'lamp', 'scan', 'lock', 'cell',
          'lapse', 'etch', 'cut', 'parts', 'flyMain', 'flyHead', 'top21', 'mod', 'top242', 'coverSee', 'spot',  # (pcb)
          'kapton', 'klapse', 'peel', 'flat',
          'cellSee', 'gaugeSpot', 'bumperSee', 'press', 'cellSolo', 'found', 'kshow',
          'ui', 'uiBig', 'stitch', 'place', 'cursor', 'mlapse',                                     # (mapplot)
          'fade']                                                                                   # (between chapters)                                                             # (cell)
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

CREDITS =                                       # what a tune is, in the corner while it plays (the user's words)
  fmart: ['Taiwan FamilyMart jingle ©', 'music: Yasushi Inada (稲田康)', 'https://www.family.com.tw/Marketing/zh']
  fanfare: 'New Year fanfare'

module.exports =
  kLift: kLift

  filmOpts: -> {tweens: TWEENS, eases: EASES}

  still: -> @seek @film.timeOf('held') + 1.62     # when it doesn't play by itself: the card done, the frame off

  # -- the film: shots of moves --------------------------------------------------------------------------------------
  # A step: ['move', {X, Y, Z}] at limn's speeds and accelerations, in real time ({F: mm/s, sing: notes, slide:
  # [mm, mm/s] the last mm slower}; s instead: a move timed by hand, the probe's); `up`: Z only if higher; a move with `pen` (the tip's height over the paper, mm) is in the sheet's
  # coordinates: X, Y where the carried pen's tip lands, Z from its length (`top`: the tip's height over the A5
  # frame's top, strip.coffee; spec.say: a caption while it runs); ['line', [[x, y]...], mm/s] pen down
  # along a path (sheet coordinates); ['k', mm] K to there at K_LOCK's speed (K_OPEN, K_LOCK); ['drop', slot], ['pick', slot], ['ghost', 0..1, s],
  # ['cell', 0..1, s] (the load cell feels the touch), ['lamp' | 'scan' | 'lock', 0..1, s] (the tool camera),
  # ['wait', s], ['clear'], ['focus', slot] (the 'slot' camera's slot). Film (lib/film) plays the waits and the tweens.
  # A shot's label names it on the timeline (the same label twice in a row: one stretch).
  shots: ->                                    # the film: the shots, and what they need (@start, @crosses)
    s41 = @seat[0]
    s45 = @seat[4]                              # the last slot: its pick is seen from the dock's end
    back = (s) -> {X: s.X - 48, Y: s.Y, Z: TRAVEL_Z}  # clear of the tool it just left
    rest = (sec) => ['wait', sec * @pace]       # limn's G4s and checks, in real seconds
    # a time-lapse of limn's own steps (a tool change seen before, a plot): k of their real length, captioned
    paced = (k, steps) -> [['pace', k]].concat((if s[0] is 'wait' then ['wait', s[1] * k] else s) for s in steps).concat [['pace', 1]]
    # a tool change as limn's macros make it (klipper/limn.cfg _DOCK_TOOL, _DOCK_PICK_*, _DOCK_RETURN_*; the
    # holders' X from the live dock_slots: the seat = pick_x, the switch 1.8 short of it, front_x 49.6 out)
    # the way to a holder's door: Z to travel_z, X back to front_x if past it, the move along the dock singing
    # into the door, Z down singing (MOTOR_SING on)
    trip = (s, song) -> [['move', {Z: TRAVEL_Z}, {sing: Z_SONG}], ['move', {X: s.X - FRONT, past: true}],
                         ['move', {X: s.X - FRONT, Y: s.Y}, {sing: song}], ['move', {Z: s.Z}, {sing: Z_SONG}]]
    # a pick: K opens at the door (its stroke runs whole, open or not), in at F3000 then F600; lock 1 stops half
    # way on a tool, which comes out with the head: back 8.5 at F600, to the switch's at F1200; lock 2; out at F3000;
    # then X and Y home (G28 X Y: 65 mm/s, back 5, in again at half) and the chirps (done, picked)
    pickAt = (s, k) -> trip(s, PICK_SONG).concat [
      ['focus', k], ['k', K_OPEN], ['move', {X: s.X - 8.5}, {F: DOCK}], ['move', {X: s.X}, {F: 10}], rest(0.3),
      ['k', K_LOCK, K_HALF], ['pick', k], rest(0.3), ['move', {X: s.X - 8.5}, {F: 10}],
      ['move', {X: s.X - SWITCH - 11.8}, {F: 20}], rest(0.5), ['k', K_LOCK], rest(0.3),
      ['move', {X: s.X - FRONT}, {F: DOCK}], rest(0.8)]
    # G28 X Y as the desk's mic heard it (12-19, matrix.wav 76.7-80.7 s): each pass stops dead on its switch (a
    # knock), Klipper pauses ~0.4 s, backs off 5 and comes in again at half speed; ~0.5 s, then Y the same
    homed = [['move', {X: 0}, {F: 65, hit: true}], rest(0.4), ['move', {X: 5}, {F: 65}],
             ['move', {X: 0}, {F: 32.5, hit: true}], rest(0.5), ['move', {Y: 0}, {F: 65, hit: true}], rest(0.25),
             ['move', {Y: 5}, {F: 65}], ['move', {Y: 0}, {F: 32.5, hit: true}], rest(0.8),
             ['tune', 'done'], rest(0.1), ['tune', 'picked'], ['mesh', 1, 0.3]]
    # a return: the mesh off, the way in, in locked to 11.8 short of the switch, tare, K opens in the holder, the
    # tool pushed on past the switch (F1200, F600; its magnets pull it home), out at F3000, the chirp
    returnAt = (s, k) -> [['mesh', 0, 0.2]].concat trip(s, RETURN_SONG), [
      ['focus', k], ['move', {X: s.X - SWITCH - 11.8}, {F: DOCK}], rest(0.7), ['k', K_OPEN], rest(0.5),
      ['move', {X: s.X - SWITCH - 2}, {F: 20}], ['move', {X: s.X - SWITCH + 0.2}, {F: 10}], rest(0.3),
      ['drop', k, SWITCH - 0.2], rest(0.8), ['move', {X: s.X - FRONT}, {F: DOCK}], rest(0.3), ['tune', 'returned']]
    @start = {X: 0, Y: @pose.Y, Z: TRAVEL_Z}    # parked at the back, out of the frame's way
    # a card, as limn plots one: the first pen draws two registration crosses and its part (the petals); the
    # second pen's part (centre, stem, leaves) has to meet it, so the camera finds the crosses first
    # raw: drawn where the machine is sent, as a pen not yet measured draws (it lands off by its own offset)
    path = (pts, raw = false) -> [['move', {X: pts[0][0], Y: pts[0][1], pen: 3, raw}],
                                  ['move', {pen: 0, raw}], ['line', pts, DRAW, raw], ['move', {pen: 3, raw}]]
    crossAt = (x, y, s, raw) -> path([[x - s, y], [x + s, y]], raw).concat path([[x, y - s], [x, y + s]], raw)
    @crosses = [[14, 30], [104, 142]]
    # the second pen's offset, as limn measures it: it draws a cross of its own beside the first pen's, the camera
    # centres on each; the difference is where the new pen lands against the first
    @aims = [{at: [14, 30]}, {at: [14, 38], raw: true},   # (the card's)
             {at: [16, 146], raw: true}, {at: [16, 154], raw: true}]  # (the aligned plot's, in the margin past the map)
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
    red = crossAt(@crosses[0]..., 4).concat crossAt(@crosses[1]..., 4), path(petals)
    second = path(middle).concat path(stem), path(leaf(stemFrom + 22, F.Y + 2.6, 1)),
      path(leaf(stemFrom + 36, F.Y + 2.9, -1))
    lens = @lensOff()                            # the tool camera over a point of the sheet
    camAt = (c) -> {X: c[0] - lens.X, Y: c[1] - lens.Y, Z: TRAVEL_Z}
    sheetCam = {look: /^Composant5|Vacuum bed body/, yaw: 200, pitch: 40, fill: 0.84}
    dockCam = {look: /Dock-Item|DockBase|^Docked/, yaw: 72, pitch: 38, fill: 0.85}
    cladCam = {look: 'clad', yaw: 214, pitch: 64, fill: 0.95}
    s42 = @seat[1]                              # the black marker
    s44 = @seat[3]                              # the knife
    # the empty head: K as it is (the key turning in its keyhole), its motor in full (the FFC and its holder out of
    # the way), then see-through: Family Mart's chime, K on the bass (only with no tool on, the key open), the
    # melody shaken in place; it ends locked (in the toolhead camera chapter, after the marker's return)
    keyShot = (s) => {label: 'key ♪', cam: {look: /Limn-Toolchanger-Head|plot-lock|plot-linear-gear/, yaw: 62, pitch: 22, fill: 0.62, clip: 34}, steps: [
      ['move', back(s)], ['kshow', 1, 0.6], ['k', K_LOCK], ['wait', 0.3], ['k', K_OPEN], ['wait', 0.4],
      ['ghost', 0.86, 0.8], ['wait', 0.3], ['tune', 'fmart'], ['wait', 0.4], ['k', K_LOCK],
      ['wait', 0.2], ['ghost', 0, 0.7], ['kshow', 0, 0.6], ['move', @start]]}
    # the air's whole way, with the fan box's lid off: from under the paper through both blowers in series and out;
    # then the vacuum stops (the pen touch chapter's end)
    vacShot = {label: 'vacuum', cam: {look: /Vacuum fan box \(|Sunon|hose port/, yaw: 84, pitch: 24, fill: 0.86}, steps: [
      ['lid', 1, 1.4], ['air', 1, 0.3, 'all'], ['wait', 4.2], ['air', 0, 0.5], ['vac', 0, 0.8], ['lid', 0, 1.2]]}
    card = [
      # a sheet goes on the bed and the vacuum takes it (the air down through it); the A5 frame goes on top edge
      # first, then swings down and snaps
      {label: 'sheet', chapter: 'card', cam: sheetCam, steps: [
        ['chapter', 'card'], ['wait', 0.4], ['paper', 0, 2.0], ['vac', 1, 0.5], ['a5', 0, 2.2, 'frame'], ['wait', 0.3]]}
      # pick 41, from home (the empty head's key open since its last return); after it a plot loads its bed mesh:
      # from then on Z follows the sheet's surface (lead screw, Z's whine)
      {label: 'pick', cam: dockCam, steps: pickAt(s41, 0)}
      {label: 'draw', cam: {look: 'sheet', yaw: 112, pitch: 50, fill: 0.95, sway: 5}, steps: homed.concat red}
      # 41 back: the way along the dock, then in close
      {label: 'return', cam: dockCam, steps: returnAt(s41, 0)[...6]}
      {label: 'return', cam: {look: 'slot', yaw: 48, pitch: 32, fill: 0.6}, steps: returnAt(s41, 0)[6..]}
      # pick 45, seen side-on from the end of the dock; then home, wide
      {label: 'pick', cam: {look: 'slot', yaw: 182, pitch: 16, fill: 0.55, clip: 34}, steps: [['focus', 4]].concat pickAt(s45, 4)}
      {label: 'home', cam: {look: 'machine', yaw: 150, pitch: 46, fill: 0.92}, steps: homed}
      # the new pen's height: it comes down on the paper until the load cell in the head feels it
      {label: 'touch', cam: {look: 'touch', yaw: 150, pitch: 18, fill: 0.8, clip: 95}, steps: [
        ['move', {X: 18, Y: 146, pen: 6}], ['move', {pen: 1.2}], ['move', {pen: 0}, 1.1], ['cell', 1, 0.2],
        ['wait', 0.7], ['cell', 0, 0.3], ['move', {pen: 4}]]}
      # where it lands: it draws a cross of its own beside the first pen's, the camera centres on each
      {label: 'cross', cam: {look: 'lens', yaw: 90, pitch: 30, fill: 0.75, clip: 40}, steps: crossAt(14, 38, 4, true)}
      # as limn does it: the camera over one cross, found; over the other, found (its LEDs light the paper)
      {label: 'camera', cam: {look: 'field', yaw: 90, pitch: 26, fill: 0.8, clip: 40}, steps: [
        ['move', camAt(@crosses[0])], ['lamp', 1, 0.4], ['aim', 0, true], ['scan', 1, 0.9], ['lock', 1, 0.15],
        ['wait', 0.6], ['lock', 0, 0.01], ['scan', 0, 0.25], ['aim', 1, true], ['move', camAt([14, 38])],
        ['scan', 1, 0.9], ['lock', 1, 0.15], ['wait', 0.9], ['lamp', 0, 0.4], ['lock', 0, 0.01], ['scan', 0, 0.01],
        ['aim', 0, true]]}
      # the card is done: limn plays its New Year fanfare on the X/Y motors (each note a move at its speed)
      {label: 'draw ♪', cam: {look: 'sheet', yaw: 136, pitch: 54, fill: 0.9, sway: 5}, steps: second.concat [
        ['move', {pen: 8}], ['wait', 1.5], ['tune', 'fanfare'], ['wait', 0.4]]}
      # 45 back in its slot: in locked, open, out
      {label: 'return', cam: {look: /Dock-Item|DockBase|^Docked/, yaw: 84, pitch: 38, fill: 0.85}, steps: returnAt(s45, 4).concat [
        ['move', @start]]}
      # the frame comes off; the sheet is still held by the vacuum
      {label: 'frame off', name: 'held', cam: sheetCam, steps: [['a5', 1, 1.6], ['wait', 0.8]]}
      {label: 'sheet out', cam: sheetCam, steps: [
        ['vac', 0, 0.8], ['paper', -1, 2.0], ['clear'], ['paper', 1, 0.01]]}
    ]
    # toolhead camera (pcb.coffee): before the camera, limn 2.1's top on the head (as in pen touch, before it); limn
    # draws the camera's board on a copper clad with the black marker (42, its XY by the strip: no camera yet), the
    # clad is etched; Kapton over both boards, the knife (44) cuts its windows in place (a drag knife: the blade turns
    # to trail), the excess peeled off; the boards are cut out, the parts go on; the main board into the head's top,
    # the LED board and the camera tip under the carriage
    first = @firstCut?()
    knifeAt = if first then @knifePath(first) else null
    # the aligned plot (mapplot.coffee): a sheet with a map printed on it; on a screen over the film, Scan: the tool
    # camera takes the sheet picture by picture, the screen stitches them; the drawing goes over the scan; Plot: the
    # teal Posca (43), then the black marker (42) draw it on the print, lined up; tool changes and plots time-lapsed
    s43 = @seat[2]
    mapCam = {look: 'map', yaw: 96, pitch: 56, fill: 0.9, clip: 75}   # from the front (the map reads from there)
    scanCam = {look: 'map', yaw: 100, pitch: 52, fill: 0.62, clip: 75}
    frontSheet = {look: /^Composant5|Vacuum bed body/, yaw: 96, pitch: 68, fill: 0.84}   # over the dock, its pens
    crossCam = {look: 'lens', yaw: 96, pitch: 30, fill: 0.75, clip: 40}
    findCam = {look: 'field', yaw: 96, pitch: 26, fill: 0.8, clip: 40}
    camFind = (k) => [                          # the camera over a pen's cross, its LEDs on, the crosshair finds it
      ['move', camAt(@aims[k].at)], ['lamp', 1, 0.4], ['aim', k, true], ['scan', 1, 0.9], ['lock', 1, 0.15],
      ['wait', 0.7], ['lamp', 0, 0.4], ['lock', 0, 0.01], ['scan', 0, 0.01], ['aim', 0, true]]
    aligned = if not @map then [] else [
      {label: 'sheet', chapter: 'aligned plot', cam: frontSheet, steps: [
        ['chapter', 'map'], ['print'], ['wait', 0.3], ['paper', 0, 1.8], ['vac', 1, 0.4], ['a5', 0, 2.0, 'frame'],
        ['wait', 0.2]]}
      {label: 'scan', cam: scanCam, steps: [['ui', 1, 0.4], ['cursor', 1, 0.5], ['click', 1], ['wait', 0.25]].concat(
        paced(0.25, @mapScanSteps(camAt)), [['wait', 0.2]])}
      {label: 'place', cam: scanCam, steps: [
        ['stitch', 1, 0.7], ['wait', 0.3], ['uiBig', 1, 0.5], ['cursor', 2, 0.45], ['place', 1, 1.1], ['wait', 0.4],
        ['cursor', 3, 0.45], ['click', 2], ['wait', 0.3], ['ui', 0, 0.4], ['uiBig', 0, 0.01], ['place', 0, 0.01],
        ['cursor', 0, 0.01]]}
      {label: 'pick', cam: dockCam, steps: [['focus', 2]].concat paced(1 / 3, pickAt(s43, 2))}
      # each pen against the camera that scanned the print: its cross in the margin as sent, the camera over it,
      # found; then its lines where they belong on the print
      {label: 'cross', cam: crossCam, steps: paced(1 / 3, homed).concat crossAt(@aims[2].at..., 3, true)}
      {label: 'camera', cam: findCam, steps: camFind(2)}
      {label: 'plot', cam: mapCam, steps: @mapPlotSteps('43')}
      {label: 'swap', cam: dockCam, steps: paced(1 / 3, returnAt(s43, 2).concat [['focus', 1]], pickAt(s42, 1))}
      {label: 'cross', cam: crossCam, steps: paced(1 / 3, homed).concat crossAt(@aims[3].at..., 3, true)}
      {label: 'camera', cam: findCam, steps: camFind(3)}
      {label: 'plot', cam: mapCam, steps: @mapPlotSteps('42')}
      {label: 'write', cam: {look: 'maptitle', yaw: 96, pitch: 44, fill: 0.8, clip: 60}, steps: @mapTitleSteps(DRAW)}
      {label: 'return', cam: dockCam, steps: paced(1 / 3, returnAt(s42, 1).concat [['move', @start]])}
      {label: 'sheet out', cam: frontSheet, steps: [
        ['a5', 1, 1.6], ['vac', 0, 0.8], ['paper', -1, 2.0], ['clear'], ['paper', 1, 0.01]]}
    ]
    board = if not @pcbGl then [] else [
      # the clad in a window cut in a sheet, its edges taped to it: it comes down with the sheet; no vacuum yet
      # then: the A5 frame holds the sheet flat
      {label: 'clad', chapter: 'toolhead camera', cam: sheetCam, steps: [
        ['chapter', 'board'], ['clad'], ['paper', 0, 2.0], ['wait', 0.6], ['a5', 0, 2.2, 'frame'], ['flat', 1, 0.3], ['wait', 0.3]]}
      {label: 'pick', cam: dockCam, steps: [['focus', 1]].concat paced(1 / 3, pickAt(s42, 1).concat homed)}
      # no camera on the head yet: the marker's XY by the strip on the A5 frame (strip.coffee), as the knife's later
      {label: 'strip', cam: {look: 'strip', yaw: 230, pitch: 30, fill: 0.8, clip: 20}, steps: @stripSteps(rest, false)}
      # a few strokes as limn makes them, then the rest as a time-lapse
      {label: 'plot', cam: {look: 'clad', yaw: 204, pitch: 56, fill: 0.92, sway: 4}, steps: [['found', 0, 0.3], ['rim', 0]].concat @pcbReal(), [
        ['lapse', 1, 9], ['move', {pen: 8}]]}
      {label: 'return', cam: dockCam, steps: paced(1 / 3, returnAt(s42, 1))}
      keyShot s42
      {label: 'etch', cam: cladCam, steps: [['resist'], ['wait', 0.4], ['etch', 1, 2.8], ['wait', 0.5]]}
      # Kapton over both boards: a strip across the LED board, two across the main board, their ends taped down
      # past the clad
      {label: 'kapton', cam: cladCam, steps: [['kapton', 1, 2.4], ['wait', 0.5]]}
      {label: 'pick', cam: dockCam, steps: [['focus', 3]].concat paced(1 / 3, pickAt(s44, 3))}
      # the knife: home; where it lands, by the XY strip on the A5 frame (strip.coffee); then the first window in
      # real time, close (the blade turns at each corner), the rest as a time-lapse
      {label: 'cut', cam: {look: 'clad', yaw: 204, pitch: 56, fill: 0.92}, steps: homed}
      {label: 'strip', cam: {look: 'strip', yaw: 230, pitch: 30, fill: 0.8, clip: 20}, steps: @stripSteps(rest, true, true)}
      {label: 'cut', cam: {look: 'clad', yaw: 204, pitch: 56, fill: 0.92}, steps: [['found', 0, 0.3], ['rim', 0]].concat(
        if knifeAt then [['move', {X: knifeAt[0][0], Y: knifeAt[0][1], pen: 3}]] else [])}
      {label: 'cut', cam: {look: 'knife', yaw: 230, pitch: 34, fill: 0.85, clip: 30}, steps: (if knifeAt then [
        ['blade', first[0], first[1]], ['move', {pen: 0}], ['line', knifeAt, 2], ['move', {pen: 1.2}]] else [])}
      {label: 'cut', cam: {look: 'clad', yaw: 204, pitch: 56, fill: 0.92, sway: 4}, steps: [
        ['klapse', 1, 6], ['move', {pen: 8}]]}
      {label: 'return', cam: dockCam, steps: paced(1 / 3, returnAt(s44, 3).concat [['move', @start]])}
      # the excess peeled off by hand: the windows come off, the pads show; then the boards are cut out, the parts go on
      {label: 'peel', cam: cladCam, steps: [
        ['wipe'], ['peel', 1, 2.4], ['wait', 0.3], ['cut', 1, 1.0], ['parts', 1, 2.6], ['wait', 0.8]]}
      # limn 2.1's top goes up and away, the camera's parts come down, the main board goes in its tray, today's top
      # comes down over it
      {label: 'install', cam: {look: /Head top v3 - Tray|Top Cover \(limn 2\.1\)|Limn-Z42-Motor-Base/, yaw: 206, pitch: 62, fill: 0.55}, steps: [
        ['top21', 0, 1.0], ['mod', 1, 0.9], ['flyMain', 1, 2.2], ['wait', 0.6], ['top242', 1, 1.1], ['wait', 0.6]]}
      # the LED board and the camera under the carriage, in its mount: the camera is the small black tip; its four
      # LEDs light
      {label: 'camera', cam: {look: 'tip', yaw: 150, pitch: -32, fill: 0.7, clip: 12}, steps: [
        ['flyHead', 1, 2.4], ['spot', 1, 0.4], ['wait', 1.8], ['lamp', 1, 0.4], ['wait', 1.0], ['lamp', 0, 0.4],
        ['spot', 0, 0.3]]}
      {label: 'sheet out', cam: sheetCam, steps: [
        ['a5', 1, 1.6], ['paper', -1, 2.0], ['clear'], ['paper', 1, 0.01]]}
    ]
    # pen touch, the load cell (cell.coffee): its gauges, a pen's weight, a touch as LIT reads it (its pixel), touches over the
    # sheet
    touches = [[30, 60], [70, 60], [70, 120], [30, 120]]
    tap = (x, y) -> [['move', {X: x, Y: y, pen: 1.5}], ['move', {pen: 0}, 0.75], ['cell', 1, 0.15], ['wait', 0.25],
                     ['cell', 0, 0.2], ['move', {pen: 1.5}]]
    cell = [
      {label: 'sheet', chapter: 'pen touch', cam: sheetCam, steps: [
        ['chapter', 'cell'], ['wait', 0.3], ['paper', 0, 1.8], ['vac', 1, 0.5], ['air', 1, 0.4, 'paper'], ['wait', 0.6],
        ['air', 0, 0.4], ['a5', 0, 2.2, 'frame'], ['wait', 0.3]]}
      # how it works: pushed, the free end rises and the beams bend into an S; the gauges at their ends stretch or
      # squeeze
      {label: 'gauges', cam: {look: 'cell', yaw: 64, pitch: 16, fill: 0.82}, steps: [
        ['cellSolo', 1, 0.8], ['gaugeSpot', 1, 0.4], ['wait', 1.4], ['gaugeSpot', 0, 0.4],
        ['press', 1, 0.9], ['wait', 0.7], ['press', 0, 0.9], ['wait', 0.3], ['press', 1, 0.9], ['wait', 0.7],
        ['press', 0, 0.9], ['wait', 0.3], ['cellSolo', 0, 0.6]]}
      {label: 'pick', cam: dockCam, steps: pickAt(s41, 0)}
      {label: 'home', cam: {look: 'machine', yaw: 150, pitch: 46, fill: 0.92}, steps: homed}
      # a touch: the pen comes down until the cell feels it (its gauges); LIT, on the front under the bumper, reads it
      # (its pixel) while the pen stays down; then touches over the sheet, both in view
      {label: 'touch', cam: {look: 'touch', yaw: 64, pitch: 8, fill: 0.8}, steps: [
        ['cellSolo', 1, 0.6],
        ['move', {X: 40, Y: 30, pen: 6}], ['move', {pen: 1.2}], ['move', {pen: 0}, 1.1], ['cell', 1, 0.2], ['wait', 1.6]]}
      {label: 'touch', cam: {look: 'tip+lit', yaw: 150, pitch: 40, fill: 0.8}, steps: [
        ['cellSolo', 0, 0.4], ['bumperSee', 1, 0.3], ['wait', 1.5], ['cell', 0, 0.3], ['wait', 0.5],
        ['move', {pen: 2}], ['ghost', 0.86, 0.4], ['cellSee', 1, 0.3]]}
      {label: 'touch', cam: {look: 'cell+lit', yaw: 120, pitch: 34, fill: 0.86}, steps: [].concat(
        (tap(x, y) for [x, y] in touches)..., [['move', {pen: 6}], ['cellSee', 0, 0.3], ['ghost', 0, 0.4],
        ['bumperSee', 0, 0.5]])}
      {label: 'return', cam: dockCam, steps: returnAt(s41, 0).concat [['move', @start]]}
      {label: 'frame off', cam: sheetCam, steps: [['a5', 1, 1.6], ['air', 1, 0.5, 'paper'], ['wait', 1.0]]}
      vacShot
      {label: 'sheet out', cam: sheetCam, steps: [['paper', -1, 2.0], ['clear'], ['paper', 1, 0.01]]}
    ]
    # between chapters: each one's last shot fades the film out, the next fades it in, its camera cut straight to
    # its first shot (the card at the film's start begins as it is: its first frame is the page's baked one)
    chapters = (c for c in [cell, board, aligned, card] when c.length)   # (user: pen touch first, the card
    for c, i in chapters                                                # last; the aligned plot scans with the
                                                                        # camera the board chapter made)
      last = c[c.length - 1]
      last.steps = last.steps.concat [['fade', 1, FADE]]
      continue if i is 0
      S = c[0].steps
      k = 0
      k += 1 while S[k]?[0] in ['chapter', 'print', 'clad']   # (what the chapter starts with, there as it fades in)
      c[0].steps = S[...k].concat [['fade', 0, FADE]], S[k..]
      c[0].cut = true
    [].concat chapters...

  chapters: ->                                  # [{name, t}]: where each chapter starts
    starts = @film.starts()
    ({name: s.chapter, t: starts[i]} for s, i in @film.shots when s.chapter)

  chapterNow: ->                                # the chapter playing
    name = null
    for s, i in @film.shots
      name = s.chapter if s.chapter
      return name if i is @film.shot
    name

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
    @atStop = {X: @machine.X <= 0.02, Y: @machine.Y <= 0.02}   # parked at X0: its switch already pressed
    @k = K_OPEN                                 # the empty head: its key open since its last return
    @kDrive = false
    @ghost = 0
    @paper = @a5 = 1                            # the sheet above the bed, the frame lifted
    @air = @vac = @lid = @lamp = @scan = @lock = @cell = 0
    @cellSee = @gaugeSpot = @bumperSee = @press = @cellSolo = 0
    @found = @stripHits = @kshow = 0
    @inLine = false
    @fade = 0                                   # the film faded out (1) between chapters
    @printOn = @ui = @uiBig = @stitch = @place = @cursor = @mlapse = @tiles = @clickN = 0   # (mapplot)
    @clickT = -9
    @mapPen = null
    @mapAt = [0, 0]
    @paceK = 1                                  # a time-lapse of limn's own steps (`pace`): their lengths times this
    @paceSay = null
    @aim = 0
    @aimFrom = null
    @tuneSound = null
    @mesh = 0
    @flat = 0
    @sucked = false
    @fanAngle = 0
    @runT = 0
    @lineClear()
    @ledArt?.fill 0
    @chapterState 'cell'                        # (the film starts with pen touch)

  before: (t) ->
    @fanAngle += Math.max(0, t - (@runT or 0)) * 2 * Math.PI * 0.8 * @vac     # the blowers, slowed for the eye
    @runT = t
    @filmT = t
    @tuneSound = null                           # a tune in place sets its notes again while it plays
    @credit = @caption = null
    @lapsing = false

  after: ->
    @zMesh = (@mesh or 0) * meshAt(@machine.X, @machine.Y)
    @caption = @paceSay if @paceSay and not @caption
    @caption = c if (c = @flexCaption())       # what LIT reads, and how much the bend is drawn bigger
    for a in ['X', 'Y']                         # the X and Y endstops (micro switches at 0): pressed, let go
      was = @atStop?[a] ? false
      now = @machine[a] <= 0.02
      @sfx 'click', (if now then 0.7 else 0.3) if now isnt was
      (@atStop ?= {})[a] = now
    @trace()

  stepBegin: (step) -> (@stepLength(step) or 0) * (@paceK or 1)   # (paced: a time-lapse of them)

  stepLength: (step) ->                         # a step of limn's own starts: its length, s
    @from = {X: @machine.X, Y: @machine.Y, Z: @machine.Z}
    switch step[0]
      when 'move'                               # where it goes; a pen move is in the sheet's coordinates
        to = step[1]
        sh = if (to.pen? or to.top?) and not to.raw then @tipOff else {X: 0, Y: 0}
        @to =
          X: if to.X? then to.X - sh.X else @machine.X
          Y: if to.Y? then to.Y - sh.Y else @machine.Y
          Z: if to.pen? then @zFor(to.pen) else if to.top? then @zTop(to.top) else (to.Z ? @machine.Z)
        @to.Z = Math.max @to.Z, @machine.Z if to.up
        @to.X = @machine.X if to.past and @machine.X <= @to.X   # only back to there if past it
        @plan = @movePlan @from, @to, step[2]
        @plan.length * @pace
      when 'k'                                  # K_LOCK / K_UNLOCK: always the whole stroke (16 units at 8 u/s,
        @kFrom = @kWas = @k                     # 2 s); the rack goes as far as it can (step[2]: where it stops)
        @kTo = step[2] ? step[1]
        K_LOCK / @kSpeed * @pace
      when 'tune'
        @tuneBase = {X: @machine.X, Y: @machine.Y, Z: @machine.Z}
        @tuneLength step[1]
      when 'rewind' then 1.6 * @pace
      when 'line'
        pts = step[1]
        dist = [0]
        for i in [1...pts.length]
          dist.push dist[i - 1] + Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1])
        @lineDist = dist
        @lineDone = 0                           # how far along it the ink is laid
        @plan = plan [{len: dist[dist.length - 1], v: step[2]}], ACCEL
        @plan.length * @pace
      else 0

  movePlan: (a, b, spec) ->                     # a move from a to b as limn makes it (or in `spec` s, by hand) ->
    dxy = Math.hypot b.X - a.X, b.Y - a.Y         # {length, pos(t) -> [XY's part of the way, Z's]}
    dz = b.Z - a.Z
    if typeof spec isnt 'number' and dxy > 0.5 and Math.abs(dz) > 0.05   # Z on its own, as limn's moves go: up
      mid = if dz > 0 then {X: a.X, Y: a.Y, Z: b.Z} else {X: b.X, Y: b.Y, Z: a.Z}   # first, or down last
      p1 = @movePlan a, mid, spec
      p2 = @movePlan mid, b, spec
      zFirst = dz > 0
      return
        length: p1.length + p2.length
        pos: (t) ->
          [x1, z1] = p1.pos t
          [x2, z2] = p2.pos t - p1.length
          if zFirst then [x2, z1] else [x1, z2]
    @leg a, b, spec

  leg: (a, b, spec) ->
    dx = b.X - a.X
    dy = b.Y - a.Y
    dz = b.Z - a.Z
    dxy = Math.hypot dx, dy
    len = Math.hypot dxy, dz
    accel = ACCEL
    cap = Infinity
    if Math.abs(dz) > 1e-6                      # Z in it: Z's limits, along the whole move
      accel = Math.min accel, Z_ACCEL * len / Math.abs(dz)
      cap = Z_V * len / Math.abs(dz)
    if typeof spec is 'number'
      p = fit len, spec, accel
    else
      spec ?= {}
      feed = Math.min(spec.F ? TRAVEL, cap)
      legs = if spec.sing and len > 1e-6 and (dxy < 1e-6 or Math.abs(dz) < 1e-6)
        if dxy > 1e-6 then sung(len, dx / dxy, dy / dxy, feed, spec.sing) else sung(len, null, null, feed, spec.sing)
      else if spec.slide and len > spec.slide[0]
        [{len: len - spec.slide[0], v: feed}, {len: spec.slide[0], v: spec.slide[1]}]
      else
        [{len, v: feed}]
      p = plan legs, accel, {hit: spec.hit}
    p.pos = (t) -> if len > 0 then (e = p.at(t) / len; [e, e]) else [0, 0]
    p

  step: (step, u) ->
    f = @from
    switch step[0]
      when 'move'
        [exy, ez] = @plan.pos u * @plan.length
        @machine.X = lerp f.X, @to.X, exy
        @machine.Y = lerp f.Y, @to.Y, exy
        @machine.Z = lerp f.Z, @to.Z, ez
        @sfx 'knock', 0.4 * step[2].F / 65 if u >= 1 and step[2]?.hit   # a homing pass stopped dead on its switch
        @caption = step[2].say if u < 1 and step[2]?.say
                                                # (~12 dB over the move, the desk's mic; the slow pass softer)
      when 'line'
        pts = step[1]
        d = @plan.at u * @plan.length
        i = 1
        i += 1 while i < pts.length - 1 and @lineDist[i] < d
        a = pts[i - 1]
        b = pts[i]
        w = (d - @lineDist[i - 1]) / ((@lineDist[i] - @lineDist[i - 1]) or 1)
        sh = if step[3] then {X: 0, Y: 0} else @tipOff   # raw: as sent
        @machine.X = lerp(a[0], b[0], w) - sh.X
        @machine.Y = lerp(a[1], b[1], w) - sh.Y
        @machine.Z = @zFor 0
        @inLine = u < 1 and not @carried?.knife # a pen: its ink laid along the path itself, however few the frames
        @lineInk pts, @lineDist, d, step[3] unless @carried?.knife   # (the knife's point trails: traced)
      when 'k'                                  # K: one speed, no ramp (K_LOCK's ACCEL 0); past its stop the motor
        run = u * K_LOCK                        # turns on (slips), its note goes on
        @k = if @kTo > @kFrom then Math.min(@kTo, @kFrom + run) else Math.max(@kTo, @kFrom - run)
        @kDrive = u < 1
        a = kLift @kWas
        b = kLift @k
        @sfx 'click', 0.6 if a < 0.5 <= b       # its switch: pressed (and a softer let go)
        @sfx 'click', 0.3 if b < 0.5 <= a
        @kWas = @k
        @beeps K_BEEPS[if step[1] is K_LOCK then 'lock' else 'open'] if u >= 1
      when 'drop'
        if u >= 1 and @carried
          @drop step[1], step[2] or 0
          @sfx 'clack'                          # CLACK: the tool goes into its holder
      when 'pick'
        if u >= 1 and not @carried
          @pick step[1]
          @sfx 'snap'                           # the head's magnets seat the plate
      when 'tune'                               # a tune played as moves (sounds.coffee)
        @credit = CREDITS[step[1]] if u < 1
        @tuneBase ?= {X: @machine.X, Y: @machine.Y, Z: @machine.Z}
        @tuneAt step[1], u, @tuneBase
        @tuneBase = null if u >= 1
      when 'focus' then @focusSlot = step[1]
      when 'rim' then @stripHits = step[1]      # the XY strip: rims touched so far (0: none shown)
      when 'chapter' then @chapterState step[1]
      when 'rewind' then @rewind u
      when 'blade' then @bladeAim step[1], step[2] if u >= 1   # the knife's blade along its first side
      when 'wipe' then @lineClear() if u >= 1   # the knife's cuts: they go with the windows
      when 'clad' then @cladOn = 1              # the sheet that comes in carries the clad
      when 'resist'                             # the etch: the marker's lines are the resist from here
        if u >= 1
          @lineClear()
          @resistOn = true
      when 'aim'                                # the crosshair turns to another cross, from where it is
        if step[2] then @aimFrom = null
        else if @aim isnt step[1]
          l = @lensNow()
          @aimFrom = if @lamp > 0.01 then @crosshair(l, 0)[0..1] else null
        @aim = step[1]
      when 'print' then @printOn = 1            # the sheet that comes in has a map printed on it (mapplot)
      when 'tile' then @tiles = step[1]         # the camera's pictures so far
      when 'click'                              # a button on the screen: 1 Scan, 2 Plot
        @clickN = step[1]
        @clickT = @filmT
      when 'mpen'                               # the pen whose lines the time-lapse lays
        @mapPen = step[1]
        @mapAt = [0, 0]
        @mlapse = 0
      when 'pace'                               # limn's own steps faster from here (1: real time again)
        @paceK = step[1]
        @paceSay = if step[1] < 1 then "time-lapse ×#{Math.round 1 / step[1]}" else null
      when 'clear'
        if u >= 1
          @sucked = false                       # a new sheet: not flattened yet
          @flat = 0
          @cladOn = 0                           # (the clad goes with its sheet, and so does a print)
          @printOn = @tiles = 0
          @lineClear()
          @ledArt?.fill 0
    return

  tweened: (step, u) ->
    @airMode = step[3] if step[0] is 'air' and step[3]
    if step[0] is 'lapse'
      @lapsing = u < 1
      @lapseTo @lapse
      @caption = "time-lapse ×#{@lapseRate}" if u < 1
    if step[0] is 'klapse'
      @lapsing = u < 1
      @cutTo @klapse
      @caption = "time-lapse ×#{@cutRate}" if u < 1
    if step[0] is 'mlapse' and @mapPen          # the map's lines (mapplot)
      @lapsing = u < 1
      @mapLapseTo @mlapse
      @caption = "time-lapse ×#{@mapLapseRate()}" if u < 1
    @sucked = true if step[0] in ['vac', 'flat'] and step[1] is 1 and u >= 1    # flat from now on, held or not
    return unless u >= 1 and @live             # a tween's end, played: what it sounds like
    switch step[0]
      when 'a5' then @sfx (if step[1] is 0 then 'snap' else 'tick')
      when 'lid' then @sfx 'thud', 0.7
      when 'cell' then @sfx 'tick' if step[1] > 0
      when 'paper' then @sfx 'swish' if step[1] is 0
