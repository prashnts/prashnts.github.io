# glmesh: triangles built on the CPU, then handed to WebGL2. Every vertex carries a position, a normal, a colour
# (bytes), a part id (outlines are drawn where it changes) and two extras: a depth bias (coplanar faces: the larger
# bias wins) and an effect number for the shader (0 plain, 1 glows, 2 + k takes light k (0..4),
# 8 sanded copper, 9 less so).
#
#   m = new Mesh; m.tri a, b, c, na, nb, nc, colour, part; d = upload gl, m     -> {vao, count, colours}
#   dyn = new Dyn gl; dyn.set m                                                   (rebuilt every frame)

LAYOUT = [['p', 3], ['n', 3], ['c', 3], ['k', 1], ['x', 2]]   # attribute locations 0..4, in this order

class Mesh                                      # typed arrays that double when full: no garbage of JS numbers
  constructor: (cap = 256) ->
    @count = 0                                  # vertices
    @grow cap

  grow: (cap) ->
    old = @a
    @cap = cap
    @a =
      p: new Float32Array cap * 3
      n: new Float32Array cap * 3
      c: new Uint8Array cap * 3
      k: new Float32Array cap
      x: new Float32Array cap * 2
    if old
      @a[key].set arr for key, arr of old
    return

  vert: (p, nr, col, part, bias, fx) ->
    @grow @cap * 2 if @count >= @cap
    i = @count++
    {p: P, n: N, c: C, k: K, x: X} = @a
    P[i * 3] = p[0]
    P[i * 3 + 1] = p[1]
    P[i * 3 + 2] = p[2]
    N[i * 3] = nr[0]
    N[i * 3 + 1] = nr[1]
    N[i * 3 + 2] = nr[2]
    C[i * 3] = col[0]
    C[i * 3 + 1] = col[1]
    C[i * 3 + 2] = col[2]
    K[i] = part
    X[i * 2] = bias
    X[i * 2 + 1] = fx
    return

  tri: (a, b, c, na, nb, nc, col, part, bias = 0, fx = 0) ->
    @vert a, na, col, part, bias, fx
    @vert b, nb, col, part, bias, fx
    @vert c, nc, col, part, bias, fx

  triC: (a, b, c, n, ca, cb, cc, part, bias = 0, fx = 0) ->   # a colour per corner (glows: bright middle, dark rim)
    @vert a, n, ca, part, bias, fx
    @vert b, n, cb, part, bias, fx
    @vert c, n, cc, part, bias, fx

  view: (key) ->                                # the used part of one array
    size = {p: 3, n: 3, c: 3, k: 1, x: 2}[key]
    @a[key].subarray 0, @count * size

attrs = (gl, buffers) ->                        # a VAO over one buffer per attribute
  vao = gl.createVertexArray()
  gl.bindVertexArray vao
  for [key, size], loc in LAYOUT
    gl.bindBuffer gl.ARRAY_BUFFER, buffers[loc]
    gl.enableVertexAttribArray loc
    if key is 'c' then gl.vertexAttribPointer loc, size, gl.UNSIGNED_BYTE, true, 0, 0
    else gl.vertexAttribPointer loc, size, gl.FLOAT, false, 0, 0
  gl.bindVertexArray null
  vao

upload = (gl, mesh, dynamicColour = false) ->   # once: the mesh's arrays can be dropped after this
  buffers = for [key], loc in LAYOUT
    b = gl.createBuffer()
    gl.bindBuffer gl.ARRAY_BUFFER, b
    gl.bufferData gl.ARRAY_BUFFER, mesh.view(key), (if dynamicColour and key is 'c' then gl.DYNAMIC_DRAW else gl.STATIC_DRAW)
    b
  {vao: attrs(gl, buffers), count: mesh.count, colours: buffers[2]}

class Dyn                                       # triangles made anew each frame
  constructor: (@gl) ->
    gl = @gl
    @buffers = (gl.createBuffer() for l in LAYOUT)
    @vao = attrs gl, @buffers
    @count = 0
  set: (m) ->
    gl = @gl
    for [key], loc in LAYOUT
      gl.bindBuffer gl.ARRAY_BUFFER, @buffers[loc]
      gl.bufferData gl.ARRAY_BUFFER, m.view(key), gl.DYNAMIC_DRAW
    @count = m.count
    this

compile = (gl, vs, fs) ->                       # a program and its uniforms' locations by name
  prog = gl.createProgram()
  for [type, src] in [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs]]
    sh = gl.createShader type
    gl.shaderSource sh, src
    gl.compileShader sh
    throw new Error gl.getShaderInfoLog(sh) unless gl.getShaderParameter sh, gl.COMPILE_STATUS
    gl.attachShader prog, sh
  gl.linkProgram prog
  throw new Error gl.getProgramInfoLog(prog) unless gl.getProgramParameter prog, gl.LINK_STATUS
  u = {}
  for i in [0...gl.getProgramParameter(prog, gl.ACTIVE_UNIFORMS)]
    name = gl.getActiveUniform(prog, i).name.replace /\[0\]$/, ''
    u[name] = gl.getUniformLocation prog, name
  {prog, u}

module.exports = {Mesh, Dyn, upload, compile}
