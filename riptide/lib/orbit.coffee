# orbit: a visitor's drag turns a camera ({yaw, pitch}, degrees) within limits, on top of whatever moves it, and
# eases back a while after letting go. Sideways on a phone; up/down there still scrolls the page.
#
#   orbit = new Orbit canvas, {yaw: 50, pitch: [-12, 32]}; every frame: orbit.apply cam, dt

class Orbit
  constructor: (@el, opts = {}) ->
    @maxYaw = opts.yaw ? 50
    @pitchRange = opts.pitch or [-12, 32]
    @rest = opts.rest ? 3                       # s after letting go before it eases back
    @yaw = @pitch = 0
    @held = false
    @idle = 0
    @el.style.cursor = 'grab'
    @el.style.touchAction = 'pan-y'
    @el.addEventListener 'pointerdown', (e) =>
      @held = true
      @x = e.clientX
      @y = e.clientY
      @el.setPointerCapture e.pointerId
      @el.style.cursor = 'grabbing'
    @el.addEventListener 'pointermove', (e) =>
      return unless @held
      dx = e.clientX - @x
      dy = e.clientY - @y
      @x = e.clientX
      @y = e.clientY
      @yaw = Math.max(-@maxYaw, Math.min(@maxYaw, @yaw - dx * 0.35))
      if e.pointerType is 'mouse'
        @pitch = Math.max(@pitchRange[0], Math.min(@pitchRange[1], @pitch + dy * 0.25))
      @idle = 0
      @onMove?()
    release = =>
      @held = false
      @el.style.cursor = 'grab'
    @el.addEventListener 'pointerup', release
    @el.addEventListener 'pointercancel', release

  apply: (cam, dt) ->
    unless @held
      @idle += dt
      if @idle > @rest
        k = Math.exp(-dt / 1.1)
        @yaw *= k
        @pitch *= k
    cam.yaw += @yaw
    cam.pitch = Math.max(2, Math.min(86, cam.pitch + @pitch))
    cam

module.exports = {Orbit}
