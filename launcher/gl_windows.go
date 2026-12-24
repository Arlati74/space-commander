package main

import (
	"errors"
	"math"
	"syscall"
	"unsafe"

	"golang.org/x/sys/windows"
)

var (
	opengl32 = windows.NewLazySystemDLL("opengl32.dll")

	wglCreateContext  = opengl32.NewProc("wglCreateContext")
	wglDeleteContext  = opengl32.NewProc("wglDeleteContext")
	wglMakeCurrent    = opengl32.NewProc("wglMakeCurrent")
	wglGetProcAddress = opengl32.NewProc("wglGetProcAddress")
	choosePixelFormat = gdi32.NewProc("ChoosePixelFormat")
	setPixelFormat    = gdi32.NewProc("SetPixelFormat")
	swapBuffers       = gdi32.NewProc("SwapBuffers")

	glViewport       = opengl32.NewProc("glViewport")
	glClear          = opengl32.NewProc("glClear")
	glClearColor     = opengl32.NewProc("glClearColor")
	glEnable         = opengl32.NewProc("glEnable")
	glBlendFunc      = opengl32.NewProc("glBlendFunc")
	glGenTextures    = opengl32.NewProc("glGenTextures")
	glDeleteTextures = opengl32.NewProc("glDeleteTextures")
	glBindTexture    = opengl32.NewProc("glBindTexture")
	glTexParameteri  = opengl32.NewProc("glTexParameteri")
	glTexImage2D     = opengl32.NewProc("glTexImage2D")
	glPixelStorei    = opengl32.NewProc("glPixelStorei")
	glDrawArrays     = opengl32.NewProc("glDrawArrays")
	glGetError       = opengl32.NewProc("glGetError")
)

type pixelFormat struct {
	size, version                                                      uint16
	flags                                                              uint32
	kind, color, r, rs, g, gs, b, bs, alpha, as, accum, ar, ag, ab, aa uint8
	depth, stencil, aux, layer, reserved                               uint8
	layerMask, visibleMask, damageMask                                 uint32
}

// Each corner of an op carries all of it, so that one buffer draws one op.
const vertexShader = `#version 120
attribute vec2 corner; // 0 to 1
uniform vec2 screen;
uniform vec4 frame;    // place, with the room a glow needs
uniform vec2 turn;     // cosine and sine
varying vec2 at;       // pixels from the middle
varying vec2 uv;
void main() {
	at = (corner - 0.5) * frame.zw;
	uv = corner;
	vec2 p = vec2(at.x * turn.x - at.y * turn.y, at.x * turn.y + at.y * turn.x) + frame.xy + frame.zw * 0.5;
	gl_Position = vec4(p.x / screen.x * 2.0 - 1.0, 1.0 - p.y / screen.y * 2.0, 0.0, 1.0);
}`

const fragmentShader = `#version 120
varying vec2 at;
varying vec2 uv;
uniform sampler2D picture;
uniform vec4 color;
uniform vec4 color2;
uniform vec4 box;    // half width, half height, corner radius, lean
uniform vec4 kind;   // is a picture, is light, edge, line
void main() {
	if (kind.x > 0.5) {
		vec4 c = texture2D(picture, uv) * vec4(color.rgb * color.a, color.a);
		gl_FragColor = kind.y > 0.5 ? vec4(c.rgb, 0.0) : c;
		return;
	}
	vec2 p = vec2(at.x + at.y * box.w, at.y);
	vec2 q = abs(p) - box.xy + box.z;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - box.z;
	if (kind.w > 0.0) d = abs(d) - kind.w * 0.5;
	float cover = clamp(0.5 - d / kind.z, 0.0, 1.0);
	if (kind.z > 1.5) cover *= cover;
	vec4 c = mix(color, color2, clamp(p.x / (2.0 * box.x) + 0.5, 0.0, 1.0));
	c.a *= cover;
	gl_FragColor = vec4(c.rgb * c.a, kind.y > 0.5 ? 0.0 : c.a);
}`

// GL draws with the graphics card, through what every OpenGL 2 driver has. It
// belongs to the thread that made it.
type GL struct {
	window, dc, context uintptr
	proc                map[string]uintptr
	uniform             map[string]uintptr
	pictures            map[*Tex]*loaded
	frames              int
}

// loaded is a picture on the card, and the last frame that showed it.
type loaded struct {
	id   uint32
	last int
}

func (g *GL) call(name string, args ...uintptr) uintptr {
	r, _, _ := syscall.SyscallN(g.proc[name], args...)
	return r
}

func newGL(window uintptr) (*GL, error) {
	g := &GL{window: window, proc: map[string]uintptr{}, uniform: map[string]uintptr{}, pictures: map[*Tex]*loaded{}}
	if err := opengl32.Load(); err != nil {
		return nil, err
	}
	g.dc, _, _ = getDC.Call(window)
	// Window, OpenGL, double buffer
	format := pixelFormat{version: 1, flags: 4 | 0x20 | 1, color: 32}
	format.size = uint16(unsafe.Sizeof(format))
	n, _, _ := choosePixelFormat.Call(g.dc, uintptr(unsafe.Pointer(&format)))
	if ok, _, err := setPixelFormat.Call(g.dc, n, uintptr(unsafe.Pointer(&format))); n == 0 || ok == 0 {
		g.close()
		return nil, err
	}
	g.context, _, _ = wglCreateContext.Call(g.dc)
	if ok, _, err := wglMakeCurrent.Call(g.dc, g.context); g.context == 0 || ok == 0 {
		g.close()
		return nil, err
	}
	for _, name := range []string{"glCreateShader", "glShaderSource", "glCompileShader", "glGetShaderiv", "glCreateProgram",
		"glAttachShader", "glLinkProgram", "glGetProgramiv", "glUseProgram", "glGetUniformLocation", "glBindAttribLocation",
		"glUniform2fv", "glUniform4fv", "glUniform1i", "glGenBuffers", "glBindBuffer", "glBufferData",
		"glEnableVertexAttribArray", "glVertexAttribPointer"} {
		text := append([]byte(name), 0)
		p, _, _ := wglGetProcAddress.Call(uintptr(unsafe.Pointer(&text[0])))
		if p <= 3 || p == ^uintptr(0) {
			g.close()
			return nil, errors.New("the graphics driver is too old: no " + name)
		}
		g.proc[name] = p
	}
	if err := g.prepare(); err != nil {
		g.close()
		return nil, err
	}
	return g, nil
}

func (g *GL) prepare() error {
	program := g.call("glCreateProgram")
	for kind, source := range map[uintptr]string{0x8B31: vertexShader, 0x8B30: fragmentShader} {
		shader := g.call("glCreateShader", kind)
		text := append([]byte(source), 0)
		start := &text[0]
		g.call("glShaderSource", shader, 1, uintptr(unsafe.Pointer(&start)), 0)
		g.call("glCompileShader", shader)
		var ok int32
		g.call("glGetShaderiv", shader, 0x8B81, uintptr(unsafe.Pointer(&ok)))
		if ok == 0 {
			return errors.New("the graphics driver refused a shader")
		}
		g.call("glAttachShader", program, shader)
	}
	corner := []byte("corner\x00")
	g.call("glBindAttribLocation", program, 0, uintptr(unsafe.Pointer(&corner[0])))
	g.call("glLinkProgram", program)
	var ok int32
	g.call("glGetProgramiv", program, 0x8B82, uintptr(unsafe.Pointer(&ok)))
	if ok == 0 {
		return errors.New("the graphics driver refused the shaders")
	}
	g.call("glUseProgram", program)
	for _, name := range []string{"screen", "frame", "turn", "picture", "color", "color2", "box", "kind"} {
		text := append([]byte(name), 0)
		g.uniform[name] = g.call("glGetUniformLocation", program, uintptr(unsafe.Pointer(&text[0])))
	}
	g.call("glUniform1i", g.uniform["picture"], 0)
	corners := [8]float32{0, 0, 1, 0, 0, 1, 1, 1}
	var buffer uint32
	g.call("glGenBuffers", 1, uintptr(unsafe.Pointer(&buffer)))
	g.call("glBindBuffer", 0x8892, uintptr(buffer))
	g.call("glBufferData", 0x8892, unsafe.Sizeof(corners), uintptr(unsafe.Pointer(&corners)), 0x88E4)
	g.call("glEnableVertexAttribArray", 0)
	g.call("glVertexAttribPointer", 0, 2, 0x1406, 0, 0, 0)
	glEnable.Call(0x0BE2)
	glBlendFunc.Call(1, 0x0303)
	glPixelStorei.Call(0x0CF5, 1)
	glClearColor.Call(0, 0, 0, uintptr(math.Float32bits(1)))
	if e, _, _ := glGetError.Call(); e != 0 {
		return errors.New("the graphics driver reported an error")
	}
	// Wait for the screen, where the driver can: smooth, and no wasted frames
	swap := []byte("wglSwapIntervalEXT\x00")
	if p, _, _ := wglGetProcAddress.Call(uintptr(unsafe.Pointer(&swap[0]))); p > 3 && p != ^uintptr(0) {
		syscall.SyscallN(p, 1)
	}
	return nil
}

func (g *GL) set(name string, values ...float64) {
	var v [4]float32
	for i, x := range values {
		v[i] = float32(x)
	}
	if len(values) == 2 {
		g.call("glUniform2fv", g.uniform[name], 1, uintptr(unsafe.Pointer(&v)))
	} else {
		g.call("glUniform4fv", g.uniform[name], 1, uintptr(unsafe.Pointer(&v)))
	}
}

func (g *GL) use(t *Tex) {
	if l, ok := g.pictures[t]; ok {
		l.last = g.frames
		glBindTexture.Call(0x0DE1, uintptr(l.id))
		return
	}
	var id uint32
	glGenTextures.Call(1, uintptr(unsafe.Pointer(&id)))
	glBindTexture.Call(0x0DE1, uintptr(id))
	for _, p := range [][2]uintptr{{0x2800, 0x2601}, {0x2801, 0x2601}, {0x2802, 0x812F}, {0x2803, 0x812F}} {
		glTexParameteri.Call(0x0DE1, p[0], p[1])
	}
	size := t.Rect
	glTexImage2D.Call(0x0DE1, 0, 0x8058, uintptr(size.Dx()), uintptr(size.Dy()), 0, 0x1908, 0x1401, uintptr(unsafe.Pointer(&t.Pix[0])))
	g.pictures[t] = &loaded{id, g.frames}
}

func (g *GL) draw(ops []Op, w, h int) {
	glViewport.Call(0, 0, uintptr(w), uintptr(h))
	glClear.Call(0x4000)
	g.set("screen", float64(w), float64(h))
	for i := range ops {
		o := &ops[i]
		if o.Color[3] <= 0.001 && o.Color2[3] <= 0.001 {
			continue
		}
		a, light := o.At, 0.0
		if o.Add {
			light = 1
		}
		g.set("color", o.Color[:]...)
		if o.Tex != nil {
			g.use(o.Tex)
			g.set("frame", a.X, a.Y, a.W, a.H)
			g.set("turn", math.Cos(o.Turn), math.Sin(o.Turn))
			g.set("kind", 1, light, 0, 0)
		} else {
			rx, ry := o.reach()
			g.set("frame", a.X-rx, a.Y-ry, a.W+2*rx, a.H+2*ry)
			g.set("turn", 1, 0)
			g.set("color2", o.Color2[:]...)
			g.set("box", a.W/2, a.H/2, o.Round, o.Lean)
			g.set("kind", 0, light, o.Soft, o.Line)
		}
		glDrawArrays.Call(5, 0, 4)
	}
	swapBuffers.Call(g.dc)
	if g.frames++; g.frames%120 == 0 {
		for t, l := range g.pictures {
			if idle := g.frames - l.last; idle > 120 && !t.keep || idle > 20000 {
				g.drop(t, l)
			}
		}
	}
}

func (g *GL) forget() {
	for t, l := range g.pictures {
		g.drop(t, l)
	}
}

func (g *GL) drop(t *Tex, l *loaded) {
	glDeleteTextures.Call(1, uintptr(unsafe.Pointer(&l.id)))
	delete(g.pictures, t)
}

func (g *GL) close() {
	if g.context != 0 {
		wglMakeCurrent.Call(0, 0)
		wglDeleteContext.Call(g.context)
		g.context = 0
	}
	if g.dc != 0 {
		releaseDC.Call(g.window, g.dc)
		g.dc = 0
	}
}
