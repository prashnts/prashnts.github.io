# film: a little film as shots (a camera and steps), played by time and the same every time: seek(t) replays it.
#
# A step is [kind, ...]. The film plays two kinds itself:
#   ['wait', s]
#   [key, to, s, ease]   for key in opts.tweens: host[key] goes from where it is to `to` (ease: a name in opts.eases)
# and hands every other kind to the host:
#   host.stepBegin(step) -> s       at the step's start: its length in seconds (0: at once)
#   host.step(step, u)              u from 0 to 1 along it
#   host.camFor(cam, t) -> camera   what the shot's camera wants, t s into the shot ({at, yaw, pitch, zoom, clip})
#   host.reset()                    the state at t = 0
#   host.tweened?(step, u)          after a tween moved (side effects)
#   host.before?(t), host.after?(t) round each run

{lerp, smooth, easeOut} = require 'vec'

class Film
  constructor: (@host, @shots, opts = {}) ->
    @tweens = opts.tweens or []
    @eases = opts.eases or {}
    @swing = opts.swing ? 1.6                   # s from one shot's camera to the next
    @reset()

  reset: ->
    @host.reset()
    @shot = 0
    @stepAt = 0
    @shotT0 = 0
    @fromCam = null
    @t = 0
    @begin 0

  length: ->                                    # seconds, once through
    @reset()
    t = 0
    for shot, si in @shots
      for step, j in shot.steps
        @shot = si
        @stepAt = j
        @begin t
        t += Math.max(0, @stepLen)
        @act step, 1
    @reset()
    t

  timeOf: (name) ->                             # when the shot with this name starts (shots may have a name)
    @reset()
    t = 0
    for shot, si in @shots
      if shot.name is name
        @reset()
        return t
      for step, j in shot.steps
        @shot = si
        @stepAt = j
        @begin t
        t += Math.max(0, @stepLen)
        @act step, 1
    @reset()
    null

  starts: ->                                    # when each shot starts (s), once through
    @reset()
    t = 0
    out = []
    for shot, si in @shots
      out.push t
      for step, j in shot.steps
        @shot = si
        @stepAt = j
        @begin t
        t += Math.max(0, @stepLen)
        @act step, 1
    @reset()
    out

  seek: (t) ->                                  # the film at time t, replayed in 1/20 s steps (on from where it
    i = 0                                       # is, if that is before t)
    if t >= @t and @t > 0
      i = Math.floor(@t * 20) + 1
    else
      @reset()
    @run i / 20, true for i in [i...Math.floor(t * 20)]
    @run t

  begin: (now) ->                               # the current step starts
    @stepT0 = now
    step = @shots[@shot].steps[@stepAt]
    @from = {}
    @from[key] = @host[key] for key in @tweens
    @stepLen = switch
      when step[0] is 'wait' then step[1]
      when step[0] in @tweens then step[2]
      else @host.stepBegin(step) or 0

  act: (step, u) ->
    if step[0] is 'wait'
      return
    if step[0] in @tweens
      key = step[0]
      e = (@eases[step[3]] or smooth) u
      @host[key] = lerp @from[key], step[1], e
      @host.tweened? step, u
    else
      @host.step step, u

  run: (t, quick = false) ->                    # the film at time t (forward from the last run); sets @cam (quick:
    @host.before? t                             # a seek's replay, no camera but the one each next shot swings from)
    @t = t
    shot = @shots[@shot]
    loop
      step = shot.steps[@stepAt]
      u = if @stepLen > 0 then (t - @stepT0) / @stepLen else 1
      @act step, Math.min(1, u)
      break if u < 1
      @stepAt += 1
      if @stepAt >= shot.steps.length
        @cam = @camOf shot, t if quick
        @stepAt = 0
        @shot = (@shot + 1) % @shots.length
        shot = @shots[@shot]
        @fromCam = @cam
        @shotT0 = t
      @begin @stepT0 + Math.max(@stepLen, 0)
      @stepT0 = Math.min(@stepT0, t)
    @cam = @camOf shot, t unless quick
    @host.after? t
    @cam

  camOf: (shot, t) ->                           # the shot's camera at t: swinging from the last shot's, then its own
    local = t - @shotT0                         # (shot.cut: straight to its own, as after a fade)
    want = @host.camFor shot.cam, local
    from = (if shot.cut then null else @fromCam) or want
    k = easeOut(local / @swing)                 # angles swing a little past; place and size just ease
    s = smooth(local / @swing)
    at: [0, 1, 2].map (a) -> lerp from.at[a], want.at[a], s
    yaw: lerp from.yaw, want.yaw, k
    pitch: lerp from.pitch, want.pitch, k
    zoom: lerp from.zoom, want.zoom, s
    # a close-up cuts away what is in front of it: the cut stays where the close-up wants it, and what it cuts
    # fades out (or back in) while the camera swings (see toon)
    clip: want.clip or from.clip or 0
    cf: lerp (from.cf ? (if from.clip then 1 else 0)), (if want.clip then 1 else 0), s

module.exports = {Film}
