# player: runs an animation in an element, kindly.
# - frames only while the element is on screen (and the tab shown);
# - slow frames: the app's quality goes down a level at a time; still too slow at the lowest: it stops, leaving
#   the last frame, and a play button starts it again (then it keeps going, at the lowest level); fast frames for a
#   while: back up a level (not to one found too slow in the last 30 s);
# - its controls stay in sight: when the browser's bars cover the element's bottom (the visual viewport), they sit
#   higher (--hero-lift);
# - reduced motion asked for (or autoplay: false): it starts stopped, on the app's still frame;
# - a small play/pause button in the corner, always (moving content must be pausable).
#
#   app = {tick(dt), quality(level), levels, level?, still?()}    tick: advance by dt real seconds and draw; level:
#   where it starts (0 the best)
#   player = new Player el, app, {autoplay}

BUDGET = 1000 / 30 * 1.15                       # ms a frame may take, typically, before the quality goes down
FAST = 1000 / 60 * 1.12                         # ms: as fast as a 60 Hz screen shows, three times in a row: up a level
UP_AFTER = 30000                                # ms after a level was too slow before trying it again
GIVE_UP = 1000 / 16                             # ms a frame takes at the lowest level: then it stops
WARM = 12                                       # frames not counted after a start or a change
SAMPLES = 36

class Player
  constructor: (@el, @app, opts = {}) ->
    @level = @app.level ? 0
    @slowAt = {}
    @good = 0
    @visible = true
    @playing = false
    @button()
    @el.style.position = 'relative' if getComputedStyle(@el).position is 'static'
    if 'IntersectionObserver' of window
      new IntersectionObserver((entries) =>
        for e in entries
          @visible = e.isIntersecting
        @schedule()
      ).observe @el
    document.addEventListener 'visibilitychange', => @schedule()
    @lift()
    reduced = matchMedia?('(prefers-reduced-motion: reduce)').matches
    if reduced or opts.autoplay is false
      @app.still?()
      @poke()
      @stop 'still'
    else
      @play()

  play: (manual = false) ->
    @manual ||= manual
    @playing = true
    @last = null
    @samples = []
    @warm = if @started then WARM else WARM * 4   # the first frames compile shaders: not slowness
    @started = true
    @btn.textContent = '❚❚'
    @btn.title = @btn.ariaLabel = 'pause'
    @schedule()

  stop: (why) ->
    @playing = false
    @awake()
    @el.dataset.stopped = why
    @btn.textContent = '▶'
    @btn.title = @btn.ariaLabel = 'play'

  poke: ->                                      # one frame drawn while stopped (a turn by hand, a resize)
    return if @playing or @pending
    @pending = requestAnimationFrame =>
      @pending = null
      @app.tick 0

  awake: ->                                     # tells the app when its frames stop or come again (its sound goes
    going = @playing and @visible and not document.hidden   # with them: paused, a hidden tab, scrolled away; a window
    return if going is @going                   # behind another still plays)
    @going = going
    @app.running? going

  schedule: ->
    @awake()
    return if @raf or not @playing or not @visible or document.hidden
    @raf = requestAnimationFrame (now) => @frame now

  frame: (now) ->
    @raf = null
    return unless @playing and @visible and not document.hidden
    dt = if @last? then now - @last else 0
    @last = now
    try                                         # (a frame that throws is one frame lost, not the film stopped: the
      @app.tick Math.min(0.1, dt / 1000)       # error still shows in the console). A stall: the film just waits
      @measure dt if dt > 0
    finally
      @schedule()

  measure: (ms) ->
    return if ms > 400                          # back from elsewhere, not slowness
    if @warm > 0
      @warm -= 1
      return
    @samples.push ms
    return if @samples.length < SAMPLES
    med = @samples.slice().sort((a, b) -> a - b)[SAMPLES >> 1]
    @samples = []
    if med > BUDGET and @level < @app.levels - 1
      @slowAt[@level] = performance.now()
      @level += 1
      @app.quality @level
      @warm = WARM
      @good = 0
    else if med > GIVE_UP and @level >= @app.levels - 1 and not @manual
      @stop 'slow'
    else if med < FAST and @level > 0
      @good += 1
      if @good >= 3 and performance.now() - (@slowAt[@level - 1] ? -Infinity) > UP_AFTER
        @level -= 1
        @app.quality @level
        @warm = WARM
        @good = 0
    else
      @good = 0
    @el.dataset.quality = @level

  lift: ->                                      # the controls over what the browser's bars hide
    vv = window.visualViewport
    return unless vv
    fit = =>
      r = @el.getBoundingClientRect()
      hidden = r.bottom - (vv.offsetTop + vv.height)
      up = Math.max 0, Math.min(hidden, r.height - 90)
      @el.style.setProperty '--hero-lift', "#{Math.round up}px"
    vv.addEventListener e, fit for e in ['resize', 'scroll']
    window.addEventListener e, fit, {passive: true} for e in ['scroll', 'resize']
    fit()

  button: ->
    @btn = @addButton '❚❚', 'pause', =>
      if @playing then @stop 'paused' else @play true
    @btn.className = 'player-toggle'

  addButton: (text, title, onClick) ->          # a small round button in the bottom-left row
    @buttons ?= 0
    b = document.createElement 'button'
    b.type = 'button'
    b.textContent = text
    b.title = b.ariaLabel = title
    b.style.cssText = "position: absolute; left: #{10 + 38 * @buttons++}px; bottom: calc(10px + var(--hero-lift, 0px)); " +
      'z-index: 1; width: 30px; ' +
      'height: 30px; border: 1px solid rgba(0,0,0,0.25); border-radius: 50%; background: rgba(255,255,255,0.8); ' +
      'font: 11px/1 monospace; color: #333; cursor: pointer; opacity: 0.55; padding: 0'
    b.addEventListener 'mouseenter', -> b.style.opacity = 1
    b.addEventListener 'mouseleave', -> b.style.opacity = 0.55
    b.addEventListener 'click', onClick
    @el.appendChild b
    b

module.exports = {Player}
