# the limn hero on a page (riptide/js/hero/ -> js/hero.js):
#
#   <div class="limn-hero" data-model="/etc/limn-hero/limn242b" data-poster="/etc/limn-hero/poster.webp"
#        data-alt="limn, a pen plotter, drawing a card"></div>   (data-autoplay="false": starts on a still)
#
# The machine is built from its CAD (/models/cad/limn/hero: hero_fc.py, merge, probe, cull) and plays a film. A browser
# without WebGL2 or gzip streams gets the poster. Inspection and tooling: ?model= ?mark=regex~rrggbb[~see] ?see=regex
# ?still=s ?probe ?fixed (and any automated browser): no player, the page is driven frame by frame; ?play: the
# player all the same.

poster = (el, why) ->
  el.dataset.error = why
  return unless el.dataset.poster and not el.querySelector 'img'
  img = document.createElement 'img'
  img.src = el.dataset.poster
  img.alt = el.dataset.alt or ''
  img.style.cssText = 'width: 100%; height: 100%; object-fit: contain; display: block'
  el.appendChild img

# a tune of the visitor's own: five quick taps on the page's title (.hero-name) ask for its file ({shake, shakeOct,
# bass, credit}, notes as limn's macros write them); it stays in that browser, nothing is sent; five more: off, on
OWN = 'limn-tune'
ownStored = -> try JSON.parse localStorage.getItem OWN catch then null
ownTaps = (el, hero) ->
  return unless (title = el.querySelector '.hero-name')
  again = (d) ->                                # the film built again, from the key's shot if the tune is on
    localStorage.setItem OWN, JSON.stringify d
    sessionStorage.setItem OWN, 1 if d.on
    location.reload()
  file = document.createElement 'input'
  file.type = 'file'
  file.accept = '.json,application/json'
  file.addEventListener 'change', ->
    return unless file.files[0]
    try
      tune = JSON.parse await file.files[0].text()
      hero.ownTune tune                         # throws if it can't be played: not kept
      again {on: true, tune}
    catch e then console.warn 'own tune:', e
    file.value = ''
  taps = []
  title.addEventListener 'click', ->
    now = performance.now()
    taps = (t for t in taps when now - t < 2500).concat now
    return if taps.length < 5
    taps = []
    d = ownStored()
    if d?.tune then again {on: not d.on, tune: d.tune} else file.click()

load = (el) ->
  {Hero} = require 'machine'                    # in here: a module that fails gives the poster too
  {Orbit} = require 'orbit'
  {Player} = require 'player'
  {Scrubber, control} = require 'scrubber'
  q = new URLSearchParams location.search
  return poster el, 'unsupported' unless window.DecompressionStream and window.WebGL2RenderingContext
  base = if q.get('model') then "/etc/limn-hero/#{q.get 'model'}" else el.dataset.model
  marks = for m in q.getAll 'mark'
    [re, hex, how] = m.split '~'
    [new RegExp(re), [parseInt(hex[0..1], 16), parseInt(hex[2..3], 16), parseInt(hex[4..5], 16)], how is 'see']
  opts = {probe: q.has('probe'), marks, see: (if q.get('see') then new RegExp(q.get 'see'))}
  # the first chapter's boards (the camera board, from limn's KiCad): without them the film is the card alone
  pcb = if el.dataset.pcb and not opts.probe then fetch(el.dataset.pcb).then((r) -> r.json()).catch(-> null) else null
  map = if el.dataset.map and not opts.probe then fetch(el.dataset.map).then((r) -> r.json()).catch(-> null) else null
  card = if el.dataset.card and not opts.probe then fetch(el.dataset.card).then((r) -> r.json()).catch(-> null) else null
  tune = if el.dataset.tune then fetch(el.dataset.tune).then((r) -> r.json()).catch(-> null) else null   # (build.coffee)
  unzip = (r) -> new Response(r.body.pipeThrough(new DecompressionStream 'gzip')).arrayBuffer()
  panel = if el.dataset.panel and not opts.probe then fetch(el.dataset.panel).then(unzip).catch(-> null) else null   # (hat)
  meta = await (await fetch base + '.json').json()
  res = await fetch base + '.bin'
  buf = await unzip res
  t = performance.now()
  opts.pcb = await pcb
  opts.map = await map
  opts.card = await card
  opts.panel = await panel
  own = ownStored()
  opts.tune = if own?.on then own.tune else await tune
  hero = new Hero el, meta, new Int16Array(buf), opts
  boards = ->                                   # the boards in full (without them: boxes)
    return unless el.dataset.boards
    Promise.all([fetch(el.dataset.boards + '.json').then((r) -> r.json()),
                 fetch(el.dataset.boards + '.bin').then(unzip)])
      .then(([m, b]) -> hero.boardsIn m, new Int16Array(b)).then(-> el.dataset.full = 1).catch (e) -> console.warn e
  el.dataset.built = Math.round(performance.now() - t)
  window.limnHero = hero
  toolMode = (q.has('fixed') or q.has('still') or navigator.webdriver) and not q.has('play')
  document.body.classList.add 'hero-tool' if hero.probing or toolMode   # the tools see the machine only
  if hero.probing
    hero.shown true
    el.dataset.ready ?= 0
    return
  if toolMode
    await boards()
    hero.seek (parseFloat(q.get 'still') or 0), true
    hero.draw()
    hero.shown true
    el.dataset.ready = 1
    return
  hero.orbit = new Orbit hero.canvas, {free: true}   # the page's model has every side (limn242b, not culled)
  hero.player = new Player el, hero, {autoplay: el.dataset.autoplay isnt 'false'}
  hero.orbit.onMove = -> hero.player.poke()
  # the whole machine all the while, instead of the shots' close-ups; kept for the next visit
  wide = hero.player.addButton '', 'whole machine', -> setWide not hero.wideOn
  wide.className = 'hero-wide'
  wide.innerHTML = '<svg viewBox="0 0 16 16" width="16" height="16" fill="none" stroke="currentColor" ' +
    'stroke-width="1.5" style="display: block; margin: auto"><path d="M2 5.5V2h3.5M10.5 2H14v3.5M14 10.5V14h-3.5M5.5 14H2v-3.5"/>' +
    '<rect x="5.5" y="6" width="5" height="4"/></svg>'
  setWide = (on_) ->
    hero.setWide on_
    wide.setAttribute 'aria-pressed', on_
    wide.title = wide.ariaLabel = if on_ then 'follow the film' else 'whole machine'
    wide.style.background = if on_ then '#333' else 'rgba(255,255,255,0.8)'
    wide.style.color = if on_ then '#fff' else '#333'
    try localStorage.setItem 'limn-wide', if on_ then 1 else 0 catch then null
  setWide (try localStorage.getItem('limn-wide') catch then null) is '1'
  # the sound: off until asked (browsers start sound only from a click or a drag); 0 is off; ♪ toggles
  last = 0.6
  volume = (v) ->
    if v > 0
      last = v
      hero.soundOn new AudioContext() unless hero.snd
      hero.setVolume v
    else if hero.snd
      hero.soundOff()
  vol = control el,
    side: 'left', at: 10 + 38 * hero.player.buttons, min: 0, max: 1, value: 0, label: 'sound', icon: '♪'
    set: volume
    onIcon: ->
      v = if hero.snd then 0 else last
      vol.value v
      volume v
  scrub = new Scrubber el,
    length: hero.filmLength()
    marks: hero.film.starts()
    labels: (s.label for s in hero.film.shots)
    chapters: (c.t for c in hero.chapters())    # the track: the chapter playing
    pace: hero.pace
    left: 10 + 38 * hero.player.buttons + 92
    now: -> hero.clock
    hold: (held) -> hero.hold = held
    rate: {value: 1, min: 0.25, max: 1, set: (r) -> hero.rate = r}
    seek: (t) ->
      hero.seek t
      hero.player.poke()                        # stopped: the frame drawn all the same
  ownTaps el, hero
  if hero.own and sessionStorage.getItem OWN    # just turned on: from the key's shot
    sessionStorage.removeItem OWN
    hero.seek hero.film.timeOf 'key'
  # a tune's credit, while it plays: in the page's .hero-credit if it has one (under its logo), else top left
  credit = el.querySelector('.hero-credit') or el.appendChild document.createElement('div')
  credit.setAttribute 'aria-live', 'polite'
  credit.style.cssText = (if credit.classList.contains('hero-credit') then 'display: inline-block; margin-top: 10px; '
  else 'position: absolute; left: 14px; top: 12px; z-index: 1; ') + 'font: 11px/1.5 monospace; ' +
    'color: #333; background: rgba(255,255,255,0.8); border: 1px solid rgba(0,0,0,0.2); border-radius: 10px; ' +
    'padding: 3px 9px; opacity: 0; transition: opacity 0.6s; pointer-events: none'
  # the chapters ("demos"), in the page's .hero-demos if it has one: each starts the film there; the one playing marked
  demos = el.querySelector '.hero-demos'
  if demos
    chapters = hero.chapters()
    demos.textContent = ''
    links = for c in chapters
      do (c) ->
        a = document.createElement 'a'
        a.href = '#' + c.name.replace /\s+/g, '-'
        a.textContent = c.name
        a.addEventListener 'click', (e) ->
          e.preventDefault()
          hero.seek c.t
          hero.player.play true
          hero.player.poke()
        demos.appendChild a
        a
    demos.hidden = chapters.length < 2
  # over the controls while a tool change runs: 'fast' hurries that one, then real time again
  fast = document.createElement 'button'
  fast.type = 'button'
  fast.className = 'hero-fast'
  fast.title = 'this tool change faster'
  fast.addEventListener 'click', ->
    hero.hurry = not hero.hurry
    hero.player.play true if hero.hurry and not hero.player.playing
    fastShow()
  fastShow = ->
    fast.classList.toggle 'on', !!hero.changing
    if fast.dataset.hurry isnt String(!!hero.hurry)
      fast.dataset.hurry = !!hero.hurry
      fast.setAttribute 'aria-pressed', !!hero.hurry
      fast.textContent = if hero.hurry then 'real time' else "fast ×#{hero.hurryRate}"
  fastShow()
  el.appendChild fast
  hero.onTick = ->
    if el.dataset.ready and not el.dataset.full?   # after the first view
      el.dataset.full = 0
      boards()
    scrub.update()
    fastShow()
    if demos
      now = hero.chapterNow()
      a.classList.toggle 'on', a.textContent is now for a in links
    if hero.credit or hero.caption              # a tune: 'name' or [name, second line, link]; a caption: plain
      c = [].concat(hero.credit or hero.caption)
      tune = !!hero.credit
      if credit.dataset.for isnt c[0]
        credit.dataset.for = c[0]
        credit.textContent = ''
        line = document.createElement(if c[2] then 'a' else 'span')
        line.textContent = (if tune then '♪ ' else '') + c[0]
        if c[2]
          line.href = c[2]
          line.target = '_blank'
          line.rel = 'noopener'
          line.style.cssText = 'color: inherit'
        credit.appendChild line
        if c[1]
          sub = document.createElement 'div'
          sub.textContent = c[1]
          sub.style.cssText = 'opacity: 0.75; padding-left: 1.4em'
          credit.appendChild sub
      credit.style.opacity = 0.85
      credit.style.pointerEvents = 'auto'
    else
      credit.style.opacity = 0
      credit.style.pointerEvents = 'none'

for el in document.querySelectorAll '.limn-hero'
  do (el) ->
    load(el).catch (err) ->
      console.error err
      poster el, err.message
