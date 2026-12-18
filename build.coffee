# noop.pw: riptide/ -> public/
#   coffee build.coffee            build once
#   coffee build.coffee --serve    build, serve on :4282 (PORT),
#                                  rebuild + reload on changes
#
# markup/*.pug -> <name>.html (with the vitae from demi), styles -> css/app.css,
# riptide/*.coffee -> js/app.js, assets/ copied as they are.

fs = require 'fs'
path = require 'path'
http = require 'http'
coffee = require 'coffeescript'
pug = require 'pug'
stylus = require 'stylus'
typeset = require 'typeset'
moment = require 'moment'

SRC = 'riptide'
OUT = 'public'
SERVE = '--serve' in process.argv

{renderVita} = require './demi'

pages = (locals) ->
  for f in fs.readdirSync "#{SRC}/markup" when f.endsWith '.pug'
    html = pug.renderFile "#{SRC}/markup/#{f}", locals
    html = typeset html, disable: ['hyphenate', 'ligatures']
    fs.writeFileSync "#{OUT}/#{path.basename f, '.pug'}.html", html

styles = ->
  # normalize, then plain .css (fontello), then each .styl not starting with _
  css = fs.readFileSync require.resolve('normalize.css'), 'utf8'
  files = fs.readdirSync("#{SRC}/styles").sort()
  for f in files when f.endsWith '.css'
    css += fs.readFileSync "#{SRC}/styles/#{f}", 'utf8'
  for f in files when f.endsWith('.styl') and not f.startsWith('_')
    file = "#{SRC}/styles/#{f}"
    css += stylus fs.readFileSync(file, 'utf8')
      .set 'filename', file
      .set 'compress', not SERVE
      .use require('jeet')()
      .use require('axis')()
      .render()
  fs.mkdirSync "#{OUT}/css", recursive: yes
  fs.writeFileSync "#{OUT}/css/app.css", css

scripts = ->
  # each riptide/*.coffee is a module: require('app').init() in the pages
  mods = for f in fs.readdirSync(SRC) when f.endsWith '.coffee'
    js = coffee.compile fs.readFileSync("#{SRC}/#{f}", 'utf8'), bare: yes
    """
    _m[#{JSON.stringify path.basename f, '.coffee'}] = function (module) {
    #{js}
    };
    """
  fs.mkdirSync "#{OUT}/js", recursive: yes
  fs.writeFileSync "#{OUT}/js/app.js", """
    (function () {
    var _m = {}, _done = {};
    window.require = function (name) {
      if (!(name in _done)) {
        var module = {exports: {}};
        _m[name](module);
        _done[name] = module.exports;
      }
      return _done[name];
    };
    #{mods.join '\n'}
    })();
    """

build = ->
  t = Date.now()
  fs.rmSync OUT, recursive: yes, force: yes
  fs.cpSync "#{SRC}/assets", OUT, recursive: yes
  pages
    vita: renderVita "#{SRC}/vita-fr.yaml", 'fr'
    vita_en: renderVita "#{SRC}/vita.yaml", 'en'
    _now: moment()
    DEBUG: SERVE
  styles()
  scripts()
  console.log "built #{OUT}/ in #{Date.now() - t} ms"

build()
return unless SERVE

# --- dev server: static public/; /__reload is an event stream
# that says "reload" after each rebuild.

clients = []
TYPES =
  '.html': 'text/html; charset=utf-8', '.css': 'text/css'
  '.js': 'text/javascript', '.json': 'application/json'
  '.svg': 'image/svg+xml', '.png': 'image/png', '.jpg': 'image/jpeg'
  '.webp': 'image/webp', '.ico': 'image/x-icon', '.txt': 'text/plain'
  '.pdf': 'application/pdf', '.woff': 'font/woff', '.woff2': 'font/woff2'
  '.ttf': 'font/ttf', '.eot': 'application/vnd.ms-fontobject'

server = http.createServer (req, res) ->
  url = decodeURIComponent req.url.split('?')[0]
  if url is '/__reload'
    res.writeHead 200,
      'content-type': 'text/event-stream', 'cache-control': 'no-cache'
    res.write ':\n\n'
    clients.push res
    req.on 'close', -> clients = (c for c in clients when c isnt res)
    return
  file = path.join OUT, path.normalize(url).replace(/^(\.\.[\/\\])+/, '')
  if fs.existsSync(file) and fs.statSync(file).isDirectory()
    file = path.join file, 'index.html'
  # /resume -> resume.html, as on Netlify
  file += '.html' if not fs.existsSync(file) and fs.existsSync(file + '.html')
  fs.readFile file, (err, data) ->
    if err
      res.writeHead 404, 'content-type': 'text/plain'
      return res.end 'not found'
    res.writeHead 200,
      'content-type': TYPES[path.extname file] or 'application/octet-stream'
      'cache-control': 'no-store'
    res.end data

port = process.env.PORT or 4282
server.listen port, -> console.log "serving http://localhost:#{port}"

timer = null
rebuild = ->
  clearTimeout timer
  timer = setTimeout ->
    try
      demi = "#{path.sep}demi#{path.sep}"
      delete require.cache[k] for k of require.cache when k.includes demi
      {renderVita} = require './demi'
      build()
      c.write 'data: reload\n\n' for c in clients
    catch err
      console.error err.message
  , 100

for dir in [SRC, 'demi']
  fs.watch dir, recursive: yes, rebuild
