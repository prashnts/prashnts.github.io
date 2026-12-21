# mapplot: the aligned plot chapter. A sheet comes in with a map printed on it (inkjet colour; tools/mapplot.py in
# /models/cad/limn/hero -> mapplot.json); on a small screen over the film (limn's plot page, made simple) Scan is
# clicked: the tool camera goes over the sheet picture by picture, the pictures land in the screen (it grows) and are
# stitched; the drawing (the map's lines) is dragged over the scan and snaps into place; Plot: two pens draw it on the
# print, lined up with it (teal: the coast, the depth lines, the river's banks; black: the roads, the labels, the title
# last, in real time). Methods of Hero.

{lerp, smooth} = require 'vec'
{Mesh, upload} = require 'glmesh'
{triangulate} = require 'earcut'
{PAPER_T} = require 'paint'

TILE = 21                                       # mm between the camera's pictures (its field: 22 x 22)
FIELD = 22
INK_Z = 0.02                                    # the print over the paper (the pens' ink over it, at 0.04)
LAPSE_S = 4                                     # film seconds for each pen's time-lapse
HOP = 1.2                                       # mm a pen lifts between strokes
PAPER_RGB = [236, 231, 216]
PLACE_FROM = {du: -26, dv: 18, rot: -9}         # where the drawing starts when it is dragged in (mm, deg)

lens = (paths) ->                               # where each path starts along all of them, end to end (and the total)
  out = [0]
  for s in paths
    l = 0
    l += Math.hypot(s[i][0] - s[i - 1][0], s[i][1] - s[i - 1][1]) for i in [1...s.length]
    out.push out[out.length - 1] + l
  out

rnd = (k) ->                                    # a fixed jitter per picture, -1..1
  x = Math.sin(k * 12.9898 + 78.233) * 43758.5453
  2 * (x - Math.floor x) - 1

module.exports =
  mapInit: (data) ->
    @map = null
    return unless data?.print
    [x0, y0, x1, y1] = data.map                 # the map on the sheet (sheet mm)
    [W, H] = data.size                          # as read from the front: u right, v up (data.uv: sheet -> u, v)
    XW = x1 - x0
    YH = y1 - y0
    cols = Math.ceil XW / TILE
    rows = Math.ceil YH / TILE
    tiles = []
    for i in [0...cols]                         # from the low X side (the head comes from X0), each row back and
      js = [0...rows]                           # forth
      js.reverse() if i % 2
      for j in js
        X = x0 + (i + 0.5) * XW / cols
        Y = y0 + (j + 0.5) * YH / rows
        k = tiles.length
        tiles.push {X, Y, jx: 1.6 * rnd(k), jy: 1.6 * rnd(k + 50), jr: 1.2 * rnd(k + 99)}
    pens = {}
    pens[p] = data.pens[p] for p of data.pens
    uv = data.uv
    @map = {x0, y0, x1, y1, W, H, tiles, pens, lens: {}, rate: {},
            uv: (X, Y) -> [uv[0][0] * X + uv[0][1] * Y + uv[0][2], uv[1][0] * X + uv[1][1] * Y + uv[1][2]]}
    for p, S of pens
      @map.lens[p] = lens S
      ink = @map.lens[p][S.length]
      real = ink / 50 + S.length * (4 * HOP / 5 + 0.25)   # F3000, Z hops at 5 mm/s, travel
      @map.rate[p] = Math.max 2, Math.round(real / LAPSE_S)
    # the print: flat on the paper, under the ink; the sheet's own id (no outlines), drawn with the paper
    m = new Mesh
    z = @paperZ + PAPER_T + INK_Z
    n = [0, 0, 1]
    for poly in data.print
      rings = ((([w[0], w[1]] for w in (@worldOf(p[0], p[1]) for p in r))) for r in poly.rings)
      pts = [].concat rings...
      idx = triangulate rings
      for j in [0...idx.length] by 3
        a = pts[idx[j]]
        b = pts[idx[j + 1]]
        c = pts[idx[j + 2]]
        m.tri [a[0], a[1], z], [b[0], b[1], z], [c[0], c[1], z], n, n, n, poly.col, @paperId, 2.4
    @mapGl = upload @gl, m
    @insetInit data unless @probing

  mapDraw: (toon, T) -> toon.draw @mapGl, T.paper if @printOn and @mapGl

  mapBox: ->                                    # the map on the sheet, and a little above it
    M = @map
    a = @worldOf M.x0, M.y0
    b = @worldOf M.x1, M.y1
    z = @paperZ
    [[Math.min(a[0], b[0]), Math.min(a[1], b[1]), z], [Math.max(a[0], b[0]), Math.max(a[1], b[1]), z + 22]]

  mapTitleBox: ->                               # the title, close
    xs = []
    ys = []
    for s in @map.pens.title
      for p in s
        w = @worldOf p[0], p[1]
        xs.push w[0]
        ys.push w[1]
    z = @paperZ
    [[Math.min(xs...) - 4, Math.min(ys...) - 4, z], [Math.max(xs...) + 4, Math.max(ys...) + 4, z + 6]]

  # -- the steps ------------------------------------------------------------------------------------------------------
  mapScanSteps: (camAt) ->                      # the camera over each picture's middle, the picture taken
    steps = [['lamp', 1, 0.3]]
    for t, k in @map.tiles
      steps.push ['move', camAt([t.X, t.Y])], ['tile', k + 1]
    steps.concat [['lamp', 0, 0.3]]

  mapPlotSteps: (pen) ->                        # a pen's lines as a time-lapse
    S = @map.pens[pen]
    p = S[0][0]
    [['mpen', pen], ['move', {X: p[0], Y: p[1], pen: 3}], ['move', {pen: 0}], ['mlapse', 1, LAPSE_S],
     ['move', {pen: 6}]]

  mapTitleSteps: (speed) ->                     # the title, in real time
    steps = []
    for s in @map.pens.title
      steps.push ['move', {X: s[0][0], Y: s[0][1], pen: HOP}], ['move', {pen: 0}], ['line', s, speed],
        ['move', {pen: HOP}]
    steps.concat [['move', {pen: 8}]]

  mapJob: -> if @mapJobName is 'card' then @card else @map   # the job whose pen the time-lapse lays (the card's too)

  mapLapseTo: (v) ->
    J = @mapJob()
    @mapAt = @lapseAlong J.pens[@mapPen], J.lens[@mapPen], @mapAt, v

  mapLapseRate: -> @mapJob().rate[@mapPen] or 1

  # -- the screen: limn's plot page, made simple; drawn from the film's state (a seek lands on it) ------------------
  insetInit: (data) ->
    el = document.createElement 'div'
    el.className = 'hero-inset'
    el.setAttribute 'aria-hidden', 'true'
    el.style.cssText = 'position: absolute; right: 14px; top: 14px; z-index: 2; pointer-events: none; display: none; ' +
      'background: #fbfbfa; border: 1px solid rgba(0,0,0,0.3); border-radius: 7px; overflow: hidden; ' +
      'box-shadow: 0 8px 28px rgba(0,0,0,0.2); font: 11px/1.6 ui-monospace, SFMono-Regular, Menlo, monospace; ' +
      'color: #2a2d31; transform-origin: 100% 0'
    bar = document.createElement 'div'
    bar.style.cssText = 'display: flex; align-items: center; gap: 5px; padding: 4px 8px; background: #eceef1; ' +
      'border-bottom: 1px solid rgba(0,0,0,0.12)'
    for c in ['#ec6a5e', '#f4bf4f', '#61c554']
      d = document.createElement 'span'
      d.style.cssText = "width: 8px; height: 8px; border-radius: 50%; background: #{c}; display: inline-block"
      bar.appendChild d
    title = document.createElement 'span'
    title.textContent = 'limn · plot'
    title.style.cssText = 'margin-left: 8px; opacity: 0.7'
    bar.appendChild title
    tools = document.createElement 'div'
    tools.style.cssText = 'display: flex; align-items: center; gap: 6px; padding: 5px 8px'
    button = (text) ->
      b = document.createElement 'span'
      b.textContent = text
      b.style.cssText = 'padding: 1px 9px; border: 1px solid rgba(0,0,0,0.25); border-radius: 4px; background: #fff'
      tools.appendChild b
      b
    scan = button 'Scan'
    plot = button 'Plot'
    status = document.createElement 'span'
    status.style.cssText = 'margin-left: auto; opacity: 0.65'
    tools.appendChild status
    canvas = document.createElement 'canvas'
    canvas.style.cssText = 'display: block; width: 100%'
    cursor = document.createElementNS 'http://www.w3.org/2000/svg', 'svg'
    cursor.setAttribute 'viewBox', '0 0 12 18'
    cursor.style.cssText = 'position: absolute; left: 0; top: 0; width: 13px; height: 19px; overflow: visible'
    cursor.innerHTML = '<path d="M1 1 L1 14 L4.3 10.8 L6.6 16.4 L8.9 15.4 L6.6 9.9 L11 9.9 Z" fill="#111" ' +
      'stroke="#fff" stroke-width="1.1" stroke-linejoin="round"/>'
    el.appendChild bar
    el.appendChild tools
    el.appendChild canvas
    el.appendChild cursor
    @el.appendChild el
    @inset = {el, canvas, cursor, scan, plot, status, key: null, photo: @insetPhoto(data)}

  insetPhoto: (data) ->                         # the print as the camera would see it: the map at 6 px a mm
    M = @map
    S = 6
    c = document.createElement 'canvas'
    c.width = Math.round M.W * S
    c.height = Math.round M.H * S
    g = c.getContext '2d'
    g.fillStyle = "rgb(#{PAPER_RGB.join ','})"
    g.fillRect 0, 0, c.width, c.height
    P = (p) -> ([u, v] = M.uv(p[0], p[1]); [u * S, (M.H - v) * S])   # u right, v up (as read from the front)
    for poly in data.print
      g.beginPath()
      for r in poly.rings
        for p, i in r
          [x, y] = P p
          if i then g.lineTo(x, y) else g.moveTo(x, y)
        g.closePath()
      g.fillStyle = "rgb(#{poly.col.join ','})"
      g.fill 'evenodd'
    c

  insetPaths: (g, s, ox, oy, k) ->              # the drawing's lines, placed k of the way (0: where it is dragged from)
    M = @map
    e = 1 - smooth(k)
    du = PLACE_FROM.du * e
    dv = PLACE_FROM.dv * e
    rot = PLACE_FROM.rot * e * Math.PI / 180
    cu = M.W / 2
    cv = M.H / 2
    g.save()
    g.translate ox + (cu + du) * s, oy + (M.H - cv - dv) * s
    g.rotate -rot
    g.translate -cu * s, -(M.H - cv) * s
    for [pen, col, w] in [['43', '#1f8a8a', 1.1], ['42', '#1b1b1d', 1.0], ['title', '#1b1b1d', 1.0]]
      g.strokeStyle = col
      g.lineWidth = w
      g.lineJoin = g.lineCap = 'round'
      for p in M.pens[pen]
        g.beginPath()
        for q, i in p
          [u, v] = M.uv q[0], q[1]
          x = u * s
          y = (M.H - v) * s
          if i then g.lineTo(x, y) else g.moveTo(x, y)
        g.stroke()
    g.strokeStyle = if k >= 1 then '#2e9e5b' else '#3d74d8'   # its box: dashed while dragged, green when it fits
    g.lineWidth = 1.2
    g.setLineDash(if k >= 1 then [] else [4, 3])
    g.strokeRect -2, -2, M.W * s + 4, M.H * s + 4
    g.setLineDash []
    g.restore()
    {x: ox + (cu + du) * s, y: oy + (M.H - cv - dv) * s}   # where the cursor holds it

  insetUpdate: ->
    I = @inset
    return unless I and @map
    ui = @ui or 0
    if ui < 0.01
      I.el.style.display = 'none'
      I.key = null
      return
    M = @map
    n = M.tiles.length
    tiles = @tiles or 0
    hw = @el.clientWidth or 800
    base = Math.max 210, Math.min(380, 0.27 * hw)
    width = base * (1 + 0.22 * tiles / n + 0.5 * (@uiBig or 0))
    I.el.style.display = 'block'
    I.el.style.width = "#{Math.round width}px"
    I.el.style.opacity = smooth(ui)
    I.el.style.transform = "translateY(#{Math.round(-12 * (1 - smooth(ui)))}px)"
    pressed = (n) => (@clickN is n) and 0 <= (@filmT or 0) - (@clickT ? -9) < 0.3
    scanning = tiles > 0 and tiles < n
    I.scan.style.background = if pressed(1) then '#cfd8e6' else if scanning then '#e4ecf8' else '#fff'
    I.plot.style.background = if pressed(2) then '#cfd8e6' else '#fff'
    I.status.textContent = if (@place or 0) >= 1 then 'aligned ✓'
    else if (@place or 0) > 0 then 'placing…'
    else if (@stitch or 0) >= 1 then "stitched · #{n} pictures"
    else if (@stitch or 0) > 0 then 'stitching…'
    else if tiles > 0 then "scanning #{tiles}/#{n}"
    else 'ready'
    # the canvas: the bed's grid, the pictures so far (off a little till stitched), the camera's field, the drawing
    dpr = window.devicePixelRatio or 1
    pad = 10
    cw = Math.round width - 2
    s = (cw - 2 * pad) / M.W
    ch = Math.round M.H * s + 2 * pad
    I.canvas.style.height = "#{ch}px"
    W = Math.round cw * dpr
    Hc = Math.round ch * dpr
    if I.canvas.width isnt W or I.canvas.height isnt Hc
      I.canvas.width = W
      I.canvas.height = Hc
    g = I.canvas.getContext '2d'
    g.setTransform dpr, 0, 0, dpr, 0, 0
    g.fillStyle = '#e9edf1'
    g.fillRect 0, 0, cw, ch
    g.strokeStyle = 'rgba(40, 60, 90, 0.08)'
    g.lineWidth = 1
    for x in [pad...cw] by 10 * s
      g.beginPath()
      g.moveTo x, 0
      g.lineTo x, ch
      g.stroke()
    for y in [pad...ch] by 10 * s
      g.beginPath()
      g.moveTo 0, y
      g.lineTo cw, y
      g.stroke()
    st = smooth(@stitch or 0)
    S = I.photo.width / M.W
    for t, k in M.tiles when k < tiles
      [u, v] = M.uv t.X, t.Y
      loose = 1 - st
      cx = pad + (u + t.jx * loose) * s
      cy = pad + (M.H - v + t.jy * loose) * s
      half = FIELD / 2
      g.save()
      g.translate cx, cy
      g.rotate t.jr * loose * Math.PI / 180
      sx = Math.max 0, (u - half) * S
      sy = Math.max 0, (M.H - v - half) * S
      sw = Math.min(I.photo.width, (u + half) * S) - sx
      sh = Math.min(I.photo.height, (M.H - v + half) * S) - sy
      dx = sx / S - u
      dy = sy / S - (M.H - v)
      g.globalAlpha = 0.92 + 0.08 * st
      g.drawImage I.photo, sx, sy, sw, sh, dx * s, dy * s, sw / S * s, sh / S * s
      g.globalAlpha = 1
      if loose > 0.02                             # a picture's edge and its vignette, gone when stitched
        grad = g.createRadialGradient 0, 0, half * s * 0.4, 0, 0, half * s * 1.25
        grad.addColorStop 0, 'rgba(0,0,0,0)'
        grad.addColorStop 1, "rgba(0,0,0,#{0.22 * loose})"
        g.fillStyle = grad
        g.fillRect dx * s, dy * s, sw / S * s, sh / S * s
        g.strokeStyle = "rgba(255,255,255,#{0.8 * loose})"
        g.strokeRect dx * s, dy * s, sw / S * s, sh / S * s
      g.restore()
    if (@lamp or 0) > 0.01 and tiles < n        # the camera's field now
      L = @lensOff()
      [u, v] = M.uv @machine.X + L.X, @machine.Y + L.Y
      g.strokeStyle = "rgba(250, 160, 36, #{@lamp})"
      g.lineWidth = 1.5
      g.strokeRect pad + (u - FIELD / 2) * s, pad + (M.H - v - FIELD / 2) * s, FIELD * s, FIELD * s
    grab = null
    if (@uiBig or 0) > 0.01                     # the drawing comes in with the bigger screen, where it starts
      g.globalAlpha = Math.min 1, 1.6 * @uiBig
      grab = @insetPaths g, s, pad, pad, @place or 0
      g.globalAlpha = 1
    # the cursor: resting, on Scan, holding the drawing, on Plot
    top = I.canvas.offsetTop
    at = (b) -> {x: b.offsetLeft + b.offsetWidth * 0.55, y: b.offsetTop + b.offsetHeight * 0.6}
    rest = {x: cw * 0.7, y: top + ch * 0.75}
    hold = if grab then {x: grab.x, y: top + grab.y} else {x: cw * 0.4, y: top + ch * 0.4}
    pts = [rest, at(I.scan), hold, at(I.plot)]
    c = Math.max 0, Math.min(3, @cursor or 0)
    i = Math.min 2, Math.floor c
    f = smooth(c - i)
    x = lerp pts[i].x, pts[i + 1].x, f
    y = lerp pts[i].y, pts[i + 1].y, f
    I.cursor.style.transform = "translate(#{Math.round x}px, #{Math.round y}px)"
    return
