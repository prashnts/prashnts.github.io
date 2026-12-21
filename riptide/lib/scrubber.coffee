# scrubber: a thin timeline over a film, in the player's row: where the film is, a tick where each shot starts; drag
# it (or click, or the arrow keys) to go anywhere. The film waits while it is held.
#
#   s = new Scrubber el, {length, now: (-> t), seek: ((t) ->), hold: ((held) ->), marks: [t...], labels: [name...],
#                         chapters: [t...], left: px, pace}
#   (chapters: where each starts; the track shows the one playing, end to end, its shots' ticks and names)
#   (labels: each mark's stretch's name, over the track: those that fit, and always the one playing; the same name
#   twice in a row is one stretch. Narrow (< 560 px): the track gets a row of its own over the buttons. The whole row
#   sits --hero-lift px higher when the browser's bars cover the element's bottom (lib/player))
#   (pace: the film's seconds a real second, for what a screen reader says)
#   s.update()                                  every frame (and it updates itself after a seek)
#   rate: {set: ((r) ->), min, max, value}     a speed slider at the row's end too (0.5: half speed)

clamp = (v, a, b) -> Math.max(a, Math.min(b, v))
mmss = (t) -> "#{Math.floor t / 60}:#{String(Math.floor t % 60).padStart 2, '0'}"

# a small labelled range input in the player's row: {side: 'left'|'right', at: px, min, max, step, value, label,
# text: (v) -> what it shows, icon: a clickable mark before it (click: onIcon), set: (v) ->}
control = (el, o) ->
  box = document.createElement 'label'
  box.style.cssText = "position: absolute; #{o.side ? 'left'}: #{o.at}px; bottom: calc(10px + var(--hero-lift, 0px)); " +
    'height: 30px; z-index: 1; ' +
    'display: flex; align-items: center; gap: 6px; font: 11px/1 monospace; color: #333; opacity: 0.55; cursor: pointer'
  if o.icon
    mark = document.createElement 'span'
    mark.textContent = o.icon
    mark.style.cssText = 'font-size: 13px; width: 14px; text-align: center'
    mark.addEventListener 'click', (e) ->
      e.preventDefault()
      o.onIcon?()
    box.appendChild mark
  input = document.createElement 'input'
  input.type = 'range'
  input.min = o.min
  input.max = o.max
  input.step = o.step ? 0.05
  input.value = o.value
  input.setAttribute 'aria-label', o.label
  input.style.cssText = 'width: 56px; margin: 0; accent-color: #333; cursor: pointer'
  text = document.createElement 'span'
  show = -> text.textContent = o.text?(+input.value) ? ''
  show()
  input.addEventListener 'input', ->
    show()
    o.set +input.value
  for [ev, op] in [['mouseenter', 1], ['mouseleave', 0.55], ['focusin', 1], ['focusout', 0.55]]
    do (op) -> box.addEventListener ev, -> box.style.opacity = op
  box.addEventListener 'pointerdown', (e) -> e.stopPropagation()
  box.appendChild input
  box.appendChild text if o.text
  el.appendChild box
  box.value = (v) ->                            # set from outside (no set() called)
    input.value = v
    show()
  box

class Scrubber
  constructor: (@el, @o) ->
    @length = @o.length
    @bar = bar = document.createElement 'div'
    bar.tabIndex = 0
    bar.setAttribute 'role', 'slider'
    bar.setAttribute 'aria-label', 'film'
    bar.setAttribute 'aria-valuemin', 0
    bar.setAttribute 'aria-valuemax', Math.round @length
    bar.style.cssText = 'position: absolute; height: 30px; z-index: 1; cursor: pointer; touch-action: none; ' +
      'opacity: 0.55; outline: none'
    @track = @div bar, 'left: 0; right: 0; top: 18px; height: 2px; background: rgba(0,0,0,0.18); border-radius: 1px'
    @fill = @div @track, 'left: 0; top: 0; height: 2px; width: 0; background: #333; border-radius: 1px'
    # the stretches: [start, end, label], one per run of the same label
    marks = @o.marks or [0]
    @spans = []
    for m, i in marks
      label = @o.labels?[i] or ''
      last = @spans[@spans.length - 1]
      if last and last[2] is label then last[1] = marks[i + 1] ? @length
      else @spans.push [m, marks[i + 1] ? @length, label]
    @ticks = for [a] in @spans when a > 0
      [a, @div(@track, 'top: -3px; width: 1px; height: 8px; background: rgba(0,0,0,0.3)')]
    starts = @o.chapters or [0]
    @wins = ([a, starts[i + 1] ? @length] for a, i in starts)
    @win = null
    @names = for [a, b, label] in @spans
      @div bar, 'top: 2px; font: 9px/12px monospace; color: #333; white-space: nowrap; transform: translateX(-50%); ' +
        'padding: 0 3px; border-radius: 6px; display: none'
    n.textContent = @spans[i][2] for n, i in @names
    @knob = @div @track, 'left: 0; top: -5px; width: 10px; height: 10px; margin-left: -6px; border-radius: 50%; ' +
      'background: rgba(255,255,255,0.9); border: 1px solid rgba(0,0,0,0.45)'
    show = (lit) => => bar.style.opacity = if lit or @dragging then 1 else 0.55
    bar.addEventListener 'mouseenter', show true
    bar.addEventListener 'mouseleave', show false
    bar.addEventListener 'focus', show true
    bar.addEventListener 'blur', show false
    bar.addEventListener 'pointerdown', (e) =>
      return unless e.button is 0
      e.preventDefault()
      e.stopPropagation()
      bar.setPointerCapture e.pointerId
      bar.focus()
      @dragging = true
      @o.hold? true
      @to e
    bar.addEventListener 'pointermove', (e) => @to e if @dragging
    end = (e) =>
      return unless @dragging
      @dragging = false
      @o.hold? false
      show(false)() unless bar.matches ':hover'
    bar.addEventListener 'pointerup', end
    bar.addEventListener 'pointercancel', end
    bar.addEventListener 'keydown', (e) =>
      t = @now()
      to = switch e.key
        when 'ArrowLeft', 'ArrowDown' then t - (if e.shiftKey then 1 else 5)
        when 'ArrowRight', 'ArrowUp' then t + (if e.shiftKey then 1 else 5)
        when 'Home' then @win[0]
        when 'End' then @win[1] - 0.05
        when 'PageUp' then @mark t, -1
        when 'PageDown' then @mark t, 1
        else null
      return unless to?
      e.preventDefault()
      @go clamp(to, 0, @length - 0.05)
    @el.appendChild bar
    @speed @o.rate if @o.rate
    @layout()
    new ResizeObserver(=> @layout()).observe @el if window.ResizeObserver
    @update()

  layout: ->                                    # one row, or (narrow) the track over the buttons; then the labels
    narrow = @el.clientWidth < 560
    b = @bar.style
    b.left = "#{if narrow then 10 else @o.left ? 10}px"
    b.right = "#{if narrow then 12 else (if @o.rate then 112 else 14)}px"
    b.bottom = "calc(#{if narrow then 44 else 10}px + var(--hero-lift, 0px))"
    @shown = null
    @labels()

  winAt: (t) ->                                 # the chapter t is in: [start, end]
    for w in @wins
      return w if t < w[1]
    @wins[@wins.length - 1]

  frac: (t) -> (t - @win[0]) / ((@win[1] - @win[0]) or 1)   # where t is along the chapter's track (0..1)

  windowTo: (t) ->                              # the track shows t's chapter: its ticks only
    w = @winAt t
    return if w is @win
    @win = w
    @shown = null
    for [a, d] in @ticks
      inside = w[0] < a < w[1]
      d.style.display = if inside then 'block' else 'none'
      d.style.left = "#{100 * @frac a}%" if inside
    return

  labels: (t = @now()) ->                       # the names that fit their stretch, and the one playing (the
    @windowTo t                                 # width read only when that changes: a read every frame is a
    cur = @spanAt t                             # layout every frame)
    return if @shown is cur
    w = @bar.clientWidth
    return unless w
    @shown = cur
    char = 5.5                                  # px a character, 9 px monospace
    want = for [a, b, label], i in @spans
      x0 = w * Math.max(0, @frac a)
      x1 = w * Math.min(1, @frac b)
      size = label.length * char + 6
      {i, x: (x0 + x1) / 2, size, fits: label and x1 > x0 and size < x1 - x0 - 2, out: x1 <= x0}
    keep = want[cur]
    for q in want
      n = @names[q.i]
      show = (q.fits or q.i is cur) and not q.out
      if q.i isnt cur and keep and Math.abs(q.x - keep.x) < (q.size + keep.size) / 2 + 2
        show = false                            # under the playing one's name
      n.style.display = if show and @spans[q.i][2] then 'block' else 'none'
      x = if q.i is cur then clamp(q.x, q.size / 2, w - q.size / 2) else q.x
      n.style.left = "#{x}px"
      n.style.fontWeight = if q.i is cur then '700' else '400'
      n.style.background = if q.i is cur then 'rgba(255,255,255,0.9)' else 'rgba(255,255,255,0.6)'   # readable over the film
    return

  spanAt: (t) ->
    for [a, b], i in @spans
      return i if t < b
    @spans.length - 1

  speed: (r) ->                                 # the film's speed ("0.5×"), at the row's end
    control @el, {side: 'right', at: 12, min: r.min ? 0.25, max: r.max ? 1, value: r.value ? 1, label: 'speed',
      text: ((v) -> "#{+v.toFixed 2}×"), set: r.set}

  div: (parent, css) ->
    d = document.createElement 'div'
    d.style.cssText = 'position: absolute; pointer-events: none; ' + css
    parent.appendChild d
    d

  now: -> ((@o.now() % @length) + @length) % @length     # the film loops: its clock runs on

  mark: (t, dir) ->                             # the next shot's start, or the one before (from just after it)
    marks = @o.marks or [0]
    if dir > 0
      (m for m in marks when m > t + 0.05)[0] ? @length - 0.05
    else
      (m for m in marks when m < t - 0.5).pop() ? 0

  to: (e) ->                                    # the pointer's place on the track -> a time (in the chapter)
    r = @track.getBoundingClientRect()
    @windowTo @now() unless @win
    @go @win[0] + clamp((e.clientX - r.left) / (r.width or 1), 0, 0.9995) * (@win[1] - @win[0])

  go: (t) ->                                    # one seek a frame at most, the latest asked
    @want = t
    @set t
    return if @raf
    @raf = requestAnimationFrame =>
      @raf = null
      @o.seek @want
      @update()

  set: (t) ->
    @windowTo t
    p = "#{100 * clamp(@frac(t), 0, 1)}%"
    @fill.style.width = p
    @knob.style.left = p
    @bar.setAttribute 'aria-valuenow', Math.round t
    k = @o.pace or 1
    @bar.setAttribute 'aria-valuetext', "#{mmss (t - @win[0]) / k} of #{mmss (@win[1] - @win[0]) / k}"

  update: ->
    t = if @dragging or @raf then @want else @now()
    @set t
    @labels t

module.exports = {Scrubber, control}
