# kisscut: one long cut followed closely: a 7 mm side of the LED connector's window, straight over five copper traces.
# Beside the film a panel shows the same cut from the side (the knife through the Kapton, its point on the copper and
# the board, not in them) and the force under it: limn's load cell as recorded on that very cut (camboard.json
# kapton.ride, tools/kissride.py). Methods of Hero; the panel's state is the film's: @kiss (shown), @kissD (mm cut).

{lerp, smooth, xf} = require 'vec'
{KAPTON, COPPER, FR4} = require 'paint'

FILM = 0.025                                    # mm: the Kapton, its glue, the copper; the board goes on below
GLUE = 0.035
CU = 0.035
HIGH = 8                                        # heights drawn this much bigger than lengths
MARGIN = 0.3                                    # mm of board shown past either end of the cut
MOST = 32                                       # g: the force's axis
INK = '#2a2d31'
SOFT = '#6b7078'
LINE = '#2f66c9'                                # the force
css = (c, a = 1) -> "rgba(#{c.join ', '}, #{a})"

module.exports =
  kissInit: (ride) ->
    return unless ride
    @ride = ride
    el = document.createElement 'div'
    el.className = 'hero-inset'
    el.setAttribute 'aria-hidden', 'true'
    el.style.cssText = 'position: absolute; right: 14px; top: 14px; z-index: 2; pointer-events: none; display: none; ' +
      'background: #fbfbfa; border: 1px solid rgba(0,0,0,0.3); border-radius: 7px; overflow: hidden; ' +
      "box-shadow: 0 8px 28px rgba(0,0,0,0.2); font: 11px/1.5 ui-monospace, SFMono-Regular, Menlo, monospace; color: #{INK}"
    row = (style) ->
      r = document.createElement 'div'
      r.style.cssText = "display: flex; align-items: center; gap: 4px 10px; #{style}"
      el.appendChild r
      r
    text = (r, t, style = '') ->
      s = document.createElement 'span'
      s.textContent = t
      s.style.cssText = "white-space: nowrap; #{style}"
      r.appendChild s
      s
    canvas = ->
      c = document.createElement 'canvas'
      c.style.cssText = 'display: block; width: 100%'
      el.appendChild c
      c
    head = row 'padding: 4px 9px; background: #eceef1; border-bottom: 1px solid rgba(0,0,0,0.12)'
    text head, 'kiss cut, from the side'
    side = canvas()
    key = row "padding: 5px 9px 6px; flex-wrap: wrap; color: #{SOFT}; border-bottom: 1px solid rgba(0,0,0,0.1)"
    for [name, col] in [['Kapton', KAPTON], ['copper', COPPER], ['FR4', FR4]]
      s = text key, name
      dot = document.createElement 'i'
      dot.style.cssText = "display: inline-block; width: 8px; height: 8px; border-radius: 2px; margin-right: 5px; background: #{css col}"
      s.insertBefore dot, s.firstChild
    text key, "heights ×#{HIGH}", 'margin-left: auto'
    line = row 'padding: 5px 9px 0'
    text line, 'load cell, as recorded'
    grams = text line, '', 'margin-left: auto; font-weight: 600; font-size: 14px; line-height: 16px'
    force = canvas()
    @el.appendChild el
    @kissEl = {el, side, force, grams}

  kissBox: ->                                   # what the camera frames: the cut and the knife over it
    r = @ride
    a = xf @benchM, [r.x0, -r.y, 0]
    b = xf @benchM, [r.x1, -r.y, 0]
    [[Math.min(a[0], b[0]) - 5, Math.min(a[1], b[1]) - 5, a[2]], [Math.max(a[0], b[0]) + 5, Math.max(a[1], b[1]) + 5, a[2] + 9]]

  kissUpdate: ->
    P = @kissEl
    return unless P
    k = smooth(@kiss or 0)
    if k < 0.01
      P.el.style.display = 'none' unless P.off
      P.off = true
      return
    P.off = false
    width = Math.round Math.max(218, Math.min(430, 0.31 * (@el.clientWidth or 800)))
    P.el.style.display = 'block'
    P.el.style.width = "#{width}px"
    P.el.style.opacity = k
    P.el.style.transform = "translateY(#{Math.round(-12 * (1 - k))}px)"
    w = width - 2
    r = @ride
    L = Math.abs r.x1 - r.x0
    d = Math.max 0, Math.min(L, @kissD or 0)
    left = 26                                   # both share the lengths' axis, the force's numbers left of it
    s = (w - left - 10) / (L + 2 * MARGIN)
    X = (mm) -> left + (mm + MARGIN) * s
    @kissSide P.side, w, s, X, d, L
    @kissForce P.force, w, X, d, L
    n = Math.round d / r.step                   # its number: over the last third of a mm (it can be read)
    near = (g for g in r.g[Math.max(0, n - 5)..n] when g?)
    P.grams.textContent = if near.length and @penIsDown() then "#{Math.round near.reduce(((a, b) -> a + b), 0) / near.length} g" else '– g'
    return

  kissCanvas: (c, w, h) ->                      # sized for the screen, cleared -> its context, in css px
    dpr = window.devicePixelRatio or 1
    [W, H] = [Math.round(w * dpr), Math.round(h * dpr)]
    if c.width isnt W or c.height isnt H
      c.width = W
      c.height = H
      c.style.height = "#{h}px"
    g = c.getContext '2d'
    g.setTransform dpr, 0, 0, dpr, 0, 0
    g.clearRect 0, 0, w, h
    g.lineJoin = g.lineCap = 'round'
    g

  kissSide: (c, w, s, X, d, L) ->               # the section along the cut
    v = s * HIGH                                # px a mm, up
    over = 58                                   # px of the knife shown over the film
    deep = 20                                   # px of the board
    top = over + (FILM + GLUE + CU) * v         # the board's face
    h = Math.round top + deep
    g = @kissCanvas c, w, h
    [a, b] = [-MARGIN, L + MARGIN]
    cu = ([@ride.x0 - p, @ride.x0 - q] for [p, q] in @ride.cu)   # the traces, mm along the cut
    lift = (x) ->                               # the film's bottom over the board: over a trace it lies up on it
      up = 0
      up = Math.max up, Math.min(smooth((x - p) / 0.16 + 1), smooth((q - x) / 0.16 + 1)) for [p, q] in cu
      up * CU
    g.fillStyle = css FR4
    g.fillRect X(a), top, X(b) - X(a), deep
    g.fillStyle = css COPPER
    g.fillRect X(p), top - CU * v, X(q) - X(p), CU * v + 0.5 for [p, q] in cu
    layer = (x0, x1, lo, hi, col) ->            # a band lying on the lift, lo..hi mm over it
      return if x1 - x0 < 1e-3
      n = Math.max 2, Math.ceil((x1 - x0) / 0.04)
      g.beginPath()
      g.lineTo X(lerp x0, x1, i / n), top - (lift(lerp x0, x1, i / n) + hi) * v for i in [0..n]
      g.lineTo X(lerp x0, x1, i / n), top - (lift(lerp x0, x1, i / n) + lo) * v for i in [n..0]
      g.closePath()
      g.fillStyle = col
      g.fill()
    film = (x0, x1, k) ->
      layer x0, x1, 0, GLUE, css(KAPTON, 0.35 * k)
      layer x0, x1, GLUE, GLUE + FILM, css(KAPTON, k)
    cut = @penIsDown() or d > 0
    film a, 0, 1
    film 0, d, 0.3 if cut                       # cut: through the film and its glue, no further
    film (if cut then d else 0), b, 1
    if d > 0.9                                  # said where it is
      g.fillStyle = SOFT
      g.font = '10px ui-monospace, SFMono-Regular, Menlo, monospace'
      g.fillText 'cut', X(0), top - (CU + GLUE + FILM) * v - 5
    # the blade: 45 deg up ahead of its point, 70 deg behind (so steep, as the heights are drawn), Ø2 further up
    up = if @penIsDown() then 0 else Math.min 0.12, Math.max(0, @machine.Z - @zFor(0))
    y = top - (lift(d) + up) * v
    rise = y + 4
    g.beginPath()
    g.moveTo X(d), y
    g.lineTo X(d) + rise / HIGH, y - rise
    g.lineTo X(d) - rise / HIGH / Math.tan(70 * Math.PI / 180), y - rise
    g.closePath()
    g.fillStyle = '#aeb4bd'
    g.strokeStyle = '#4a4f57'
    g.lineWidth = 1
    g.fill()
    g.stroke()
    return

  kissForce: (c, w, X, d, L) ->                 # the force along it so far
    [t, h] = [8, 74]
    g = @kissCanvas c, w, t + h + 8
    Y = (v) -> t + h * (1 - v / MOST)
    r = @ride
    [x0, x1] = [X(0), X(L)]
    g.fillStyle = 'rgba(40, 60, 90, 0.08)'      # what limn let it be
    g.fillRect x0, Y(r.band[1]), x1 - x0, Y(r.band[0]) - Y(r.band[1])
    g.font = '10px ui-monospace, SFMono-Regular, Menlo, monospace'
    g.textBaseline = 'middle'
    for v in [0, 10, 20, 30]
      g.strokeStyle = 'rgba(40, 60, 90, 0.14)'
      g.lineWidth = 1
      g.beginPath()
      g.moveTo x0, Math.round(Y v) + 0.5
      g.lineTo x1, Math.round(Y v) + 0.5
      g.stroke()
      g.fillStyle = SOFT
      g.textAlign = 'right'
      g.fillText "#{v}", x0 - 6, Y v
    g.strokeStyle = SOFT                        # what it asked for
    g.lineWidth = 1.5
    g.setLineDash [6, 4]
    g.beginPath()
    g.moveTo x0, Y r.press
    g.lineTo x1, Y r.press
    g.stroke()
    g.setLineDash []
    g.fillStyle = INK
    g.fillText "asked #{r.press} g", x1 - 2, Y(5)
    g.strokeStyle = LINE
    g.lineWidth = 2
    g.beginPath()
    last = null
    for v, i in r.g when v? and i * r.step <= d
      last = [X(i * r.step), Y v]
      g.lineTo last...
    g.stroke()
    if last
      g.beginPath()
      g.arc last[0], last[1], 4, 0, 2 * Math.PI
      g.fillStyle = LINE
      g.strokeStyle = '#fbfbfa'
      g.fill()
      g.stroke()
    return
