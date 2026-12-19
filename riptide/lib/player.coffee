# player: runs an animation in an element, kindly.
# - frames only while the element is on screen (and the tab shown);
# - slow frames: the app's quality goes down a level at a time; still too slow at the lowest: it stops, leaving
#   the last frame, and a play button starts it again (then it keeps going, at the lowest level);
# - reduced motion asked for (or autoplay: false): it starts stopped, on the app's still frame;
# - a small play/pause button in the corner, always (moving content must be pausable).
#
#   app = {tick(dt), quality(level), levels, still?()}    tick: advance by dt real seconds and draw
#   player = new Player el, app, {autoplay}

BUDGET = 1000 / 30 * 1.15                       # ms a frame may take, typically, before the quality goes down
GIVE_UP = 1000 / 16                             # ms a frame takes at the lowest level: then it stops
WARM = 12                                       # frames not counted after a start or a change
SAMPLES = 36

class Player
  constructor: (@el, @app, opts = {}) ->
    @level = 0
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
    @warm = WARM
    @btn.textContent = '❚❚'
    @btn.title = @btn.ariaLabel = 'pause'
    @schedule()

  stop: (why) ->
    @playing = false
    @el.dataset.stopped = why
    @btn.textContent = '▶'
    @btn.title = @btn.ariaLabel = 'play'

  poke: ->                                      # one frame drawn while stopped (a turn by hand, a resize)
    return if @playing or @pending
    @pending = requestAnimationFrame =>
      @pending = null
      @app.tick 0

  schedule: ->
    return if @raf or not @playing or not @visible or document.hidden
    @raf = requestAnimationFrame (now) => @frame now

  frame: (now) ->
    @raf = null
    return unless @playing and @visible and not document.hidden
    dt = if @last? then now - @last else 0
    @last = now
    @app.tick Math.min(0.1, dt / 1000)         # a stall: the film just waits
    @measure dt if dt > 0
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
      @level += 1
      @app.quality @level
      @warm = WARM
    else if med > GIVE_UP and @level >= @app.levels - 1 and not @manual
      @stop 'slow'
    @el.dataset.quality = @level

  button: ->
    @btn = document.createElement 'button'
    @btn.className = 'player-toggle'
    @btn.type = 'button'
    @btn.style.cssText = 'position: absolute; left: 10px; bottom: 10px; z-index: 1; width: 30px; height: 30px; ' +
      'border: 1px solid rgba(0,0,0,0.25); border-radius: 50%; background: rgba(255,255,255,0.8); ' +
      'font: 11px/1 monospace; color: #333; cursor: pointer; opacity: 0.55; padding: 0'
    @btn.addEventListener 'mouseenter', => @btn.style.opacity = 1
    @btn.addEventListener 'mouseleave', => @btn.style.opacity = 0.55
    @btn.addEventListener 'click', =>
      if @playing then @stop 'paused' else @play true
    @el.appendChild @btn

module.exports = {Player}
