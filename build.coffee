# noop.pw: riptide/ -> public/
#   coffee build.coffee            build once
#   coffee build.coffee --serve    build, serve on :4282 (PORT),
#                                  rebuild + reload on changes
#   LIMN_TUNE=<file> ... --serve   with a tune of one's own on /limn (as limn-tune.json,
#                                  js/hero/index.coffee); a plain build never takes it
#
# markup/*.pug -> <name>.html (with the vitae from demi), styles -> css/app.css,
# riptide/*.coffee -> js/app.js, riptide/js/*.coffee -> js/<name>.js, riptide/js/<name>/
# (modules, with the riptide/lib/ ones they require) -> js/<name>.js,
# assets/ copied as they are.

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
TUNE = if SERVE and process.env.LIMN_TUNE and fs.existsSync process.env.LIMN_TUNE then process.env.LIMN_TUNE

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

bundle = (files, main) ->
  # modules (name -> file) in one script, each loaded by require(name); window.require
  # for app.js, a require of its own (run on main) for a page script
  mods = for name, file of files
    js = coffee.compile fs.readFileSync(file, 'utf8'), bare: yes, filename: file
    """
    _m[#{JSON.stringify name}] = function (module, require) {
    #{js}
    };
    """
  """
  (function () {
  var _m = {}, _done = {};
  var require = function (name) {
    if (!(name in _done)) {
      if (!(name in _m)) throw new Error('no module ' + name);
      var module = {exports: {}};
      _done[name] = module.exports;
      _m[name](module, require);
      _done[name] = module.exports;
    }
    return _done[name];
  };
  #{if main then '' else 'window.require = require;'}
  #{mods.join '\n'}
  #{if main then "require(#{JSON.stringify main});" else ''}
  })();
  """

scripts = ->
  # each riptide/*.coffee is a module: require('app').init() in the pages
  files = {}
  for f in fs.readdirSync(SRC) when f.endsWith '.coffee'
    files[path.basename f, '.coffee'] = "#{SRC}/#{f}"
  fs.mkdirSync "#{OUT}/js", recursive: yes
  fs.writeFileSync "#{OUT}/js/app.js", bundle files

LIB = "#{SRC}/lib"

pageScripts = ->
  # riptide/js/*.coffee: one script per page that wants it, js/<name>.js;
  # riptide/js/<name>/: the same made of modules, index.coffee first, with the
  # riptide/lib/ modules they require (reusable: nothing page-specific in lib)
  dir = "#{SRC}/js"
  return unless fs.existsSync dir
  for f in fs.readdirSync(dir)
    full = "#{dir}/#{f}"
    if f.endsWith '.coffee'
      js = coffee.compile fs.readFileSync(full, 'utf8')
      fs.writeFileSync "#{OUT}/js/#{path.basename f, '.coffee'}.js", js
    else if fs.statSync(full).isDirectory()
      files = {}
      for m in fs.readdirSync(full) when m.endsWith '.coffee'
        files[path.basename m, '.coffee'] = "#{full}/#{m}"
      want = Object.keys files
      while want.length                           # the lib modules required, and theirs
        src = fs.readFileSync files[want.pop()], 'utf8'
        for [_, name] from src.matchAll /require[ (]+['"]([\w-]+)['"]/g
          continue if name of files or not fs.existsSync "#{LIB}/#{name}.coffee"
          files[name] = "#{LIB}/#{name}.coffee"
          want.push name
      fs.writeFileSync "#{OUT}/js/#{f}.js", bundle(files, 'index')

build = ->
  t = Date.now()
  fs.rmSync OUT, recursive: yes, force: yes
  fs.cpSync "#{SRC}/assets", OUT, recursive: yes
  fs.copyFileSync TUNE, "#{OUT}/etc/limn-hero/tune.json" if TUNE
  pages
    tune: if TUNE then '/etc/limn-hero/tune.json'
    vita: renderVita "#{SRC}/vita-fr.yaml", 'fr'
    vita_en: renderVita "#{SRC}/vita.yaml", 'en'
    _now: moment()
    DEBUG: SERVE
  styles()
  scripts()
  pageScripts()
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

# what changed: every file's mtime and size, checked twice a second
# (fs.watch's recursive mode on Linux can stop without a word;
# 80 files are nothing to stat)
stamp = ->
  walk = (dir) ->
    out = []
    for e in fs.readdirSync dir, withFileTypes: yes
      f = path.join dir, e.name
      if e.isDirectory() then out.push walk(f)... else
        st = fs.statSync f
        out.push "#{f}:#{st.mtimeMs}:#{st.size}"
    out
  [walk(SRC)..., walk('demi')...].join '\n'

last = stamp()
setInterval ->
  now = try stamp() catch then last
  if now isnt last
    last = now
    rebuild()
, 500
