# the limn hero on a page (riptide/js/hero/ -> js/hero.js):
#
#   <div class="limn-hero" data-model="/etc/limn-hero/limn242c" data-poster="/etc/limn-hero/poster.webp"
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

load = (el) ->
  {Hero} = require 'machine'                    # in here: a module that fails gives the poster too
  {Orbit} = require 'orbit'
  {Player} = require 'player'
  q = new URLSearchParams location.search
  return poster el, 'unsupported' unless window.DecompressionStream and window.WebGL2RenderingContext
  base = if q.get('model') then "/etc/limn-hero/#{q.get 'model'}" else el.dataset.model
  marks = for m in q.getAll 'mark'
    [re, hex, how] = m.split '~'
    [new RegExp(re), [parseInt(hex[0..1], 16), parseInt(hex[2..3], 16), parseInt(hex[4..5], 16)], how is 'see']
  opts = {probe: q.has('probe'), marks, see: (if q.get('see') then new RegExp(q.get 'see'))}
  meta = await (await fetch base + '.json').json()
  res = await fetch base + '.bin'
  buf = await new Response(res.body.pipeThrough(new DecompressionStream 'gzip')).arrayBuffer()
  t = performance.now()
  hero = new Hero el, meta, new Int16Array(buf), opts
  el.dataset.built = Math.round(performance.now() - t)
  window.limnHero = hero
  if hero.probing
    el.dataset.ready ?= 0
    return
  if (q.has('fixed') or q.has('still') or navigator.webdriver) and not q.has('play')
    hero.seek (parseFloat(q.get 'still') or 0), true
    hero.draw()
    el.dataset.ready = 1
    return
  hero.orbit = new Orbit hero.canvas, {yaw: 50, pitch: [-12, 32]}   # the data has what the film sees from there
  hero.player = new Player el, hero, {autoplay: el.dataset.autoplay isnt 'false'}
  hero.orbit.onMove = -> hero.player.poke()

for el in document.querySelectorAll '.limn-hero'
  do (el) ->
    load(el).catch (err) ->
      console.error err
      poster el, err.message
