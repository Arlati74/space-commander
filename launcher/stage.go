package main

import (
	"fmt"
	"math"
	"sync"
)

// The window, in points. Everything is drawn at the screen's own scale.
const (
	width  = 1200
	height = 675
	margin = 60.0
	slant  = 0.16 // the game's menus lean by this much

	zoomed    = 1.10 // how much larger than the window a place is at most
	sceneTime = 14.0 // seconds
	sceneFade = 1.4
	liftOff   = 1.7 // seconds from pressing PLAY to black

	newsTop    = 296.0
	newsBottom = 498.0
	newsWidth  = 440.0
	statusLine = 548.0
	buttonTop  = 572.0
	buttonTall = 60.0
)

var (
	ink    = rgb(0x0b1226)
	navy   = rgb(0x1b2a4d)
	ice    = rgb(0x9fe6f2)
	dim    = rgb(0xa9bdd2)
	white  = rgb(0xf4fafc)
	orange = rgb(0xff7a1f)
	amber  = rgb(0xffab3d)
	red    = rgb(0xff8d99)
	green  = rgb(0x6fe3a1)
	black  = rgb(0x000000)

	titleType  = Type{title, 92, 0}
	buttonType = Type{strong, 28, 0.6}
	smallType  = Type{strong, 21, 0.6}
	bodyType   = Type{text, 20, 0}
	labelType  = Type{strong, 15, 2.2}
	headType   = Type{title, 25, 0}
	tinyType   = Type{text, 14, 0.4}
	percent    = Type{title, 54, 0}
)

func rgb(c int) Color {
	return Color{float64(c>>16) / 255, float64(c>>8&255) / 255, float64(c&255) / 255, 1}
}

// Things in the window that react to the pointer, besides the buttons, which
// are 0 and up.
const (
	nothing    = -1
	minimise   = -2
	closing    = -3
	firstScene = -10 // and down
)

// Stage turns what the launcher is doing into frames. The window's thread
// tells it about the player, and the drawing thread asks for frames.
type Stage struct {
	mu     sync.Mutex
	view   View
	still  bool // Windows is set to show no animations
	scale  float64
	scenes []*Scene

	hover, focus, pressed int
	mouseX, mouseY        float64 // -1 to 1 from the middle
	scroll, scrollTo      float64
	launched              float64 // when PLAY was pressed, or 0

	letters *Letters
	shade   *Tex
	icons   map[string]*Tex

	now, began float64
	scene      int
	before     int // the scene that is fading out, or -1
	since      float64
	glow       map[int]float64 // how far each thing is lit, 0 to 1
	eyeX, eyeY float64
	filled     float64 // progress as shown
	status     string
	statusAt   float64
	phase      phase
	online     *Online // nil when not known
	onlineAt   float64 // when that last changed
	phaseAt    float64
	ops        []Op
}

func newStage(scale float64) *Stage {
	s := &Stage{hover: nothing, focus: nothing, pressed: nothing, before: -1, scene: -1,
		glow: map[int]float64{}, scenes: newScenes(), began: -1}
	s.resize(scale)
	return s
}

func (s *Stage) size() (w, h int) {
	return int(width*s.scale + 0.5), int(height*s.scale + 0.5)
}

// resize gets ready for a screen of another scale.
func (s *Stage) resize(scale float64) {
	letters := newLetters(scale)
	w, h := int(width*scale+0.5), int(height*scale+0.5)
	dark := shade(w, h)
	icons := map[string]*Tex{
		"minimise": icon(scale, [4]float64{3, 8.5, 13, 8.5}),
		"close":    icon(scale, [4]float64{3.5, 3.5, 12.5, 12.5}, [4]float64{12.5, 3.5, 3.5, 12.5}),
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	s.scale, s.letters, s.shade, s.icons = scale, letters, dark, icons
}

// loadScenes reads the pictures one after the other, and calls ready after each.
func (s *Stage) loadScenes(ready func()) error {
	s.mu.Lock()
	w, _ := s.size()
	s.mu.Unlock()
	for i, blank := range newScenes() {
		if err := blank.load(w); err != nil {
			return err
		}
		s.mu.Lock()
		s.scenes[i] = blank
		if s.scene < 0 {
			s.scene, s.since = 0, s.now
		}
		s.mu.Unlock()
		ready()
	}
	return nil
}

func (s *Stage) show(v View) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.focus >= len(v.Buttons) {
		s.focus = nothing
	}
	s.view = v
}

// place gives the frame of button i, in points.
func (s *Stage) place(i int) Rect {
	x := margin + 5
	for n, b := range s.view.Buttons {
		w := s.letters.width(smallType, b.Text) + 56
		if b.Main {
			w = 236
		}
		if b.Do == doCancel {
			// On the far side, so that a double click on INSTALL doesn't cancel
			return Rect{width - margin - w, buttonTop - 12, w, 48}
		}
		if n == i {
			return Rect{x, buttonTop, w, buttonTall}
		}
		x += w + 16
	}
	return Rect{}
}

func dot(i int) Rect {
	return Rect{width - margin - float64(5-i)*34 + 6, 622, 28, 3}
}

// under finds what is at a pixel of the window.
func (s *Stage) under(px, py int) int {
	s.mu.Lock()
	defer s.mu.Unlock()
	x, y := float64(px)/s.scale, float64(py)/s.scale
	switch {
	case s.launched > 0:
		return nothing
	case y < 44 && x >= width-52:
		return closing
	case y < 44 && x >= width-104:
		return minimise
	}
	for i := range s.view.Buttons {
		if s.place(i).holds(x, y) {
			return i
		}
	}
	for i := range s.scenes {
		if r := dot(i); s.browsing() && (Rect{r.X - 3, r.Y - 14, 34, 30}).holds(x, y) {
			return firstScene - i
		}
	}
	return nothing
}

// browsing is false while the lower right shows progress instead of scenes.
func (s *Stage) browsing() bool {
	return s.view.Phase != downloading && s.view.Phase != unpacking
}

// loading is how far a download is, for the taskbar. Without one, total is 0.
func (s *Stage) loading() (done, total int64) {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.view.Done, s.view.Total
}

// turnTo shows another scene.
func (s *Stage) turnTo(i int) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if i != s.scene && s.scene >= 0 && s.scenes[i].place != nil {
		s.before, s.scene, s.since = s.scene, i, s.now
	}
}

// wheel scrolls the news by this many points.
func (s *Stage) wheel(by float64) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.scrollTo += by
}

// play starts the launch, and tells how many seconds it takes.
func (s *Stage) play() float64 {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.launched = s.now
	if s.still {
		return 0.3
	}
	return liftOff
}

// back undoes play, when the game would not start.
func (s *Stage) back() {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.launched = 0
}

func easeOut(t float64) float64 {
	t = 1 - min(max(t, 0), 1)
	return 1 - t*t*t
}

// near moves a towards b, quickly at first, the same at any frame rate.
func near(a, b, speed, dt float64) float64 {
	return b + (a-b)*math.Exp(-speed*dt)
}

// frame draws the window as it is at a time in seconds. The list is only good
// until the next call.
func (s *Stage) frame(now float64) []Op {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.began < 0 {
		s.began, s.now = now, now
	}
	dt := min(now-s.now, 0.1)
	s.now = now
	s.ops = s.ops[:0]
	s.letters.tidy()
	if s.view.Phase != s.phase {
		if s.view.Phase == downloading {
			s.filled = 0
		}
		s.phase, s.phaseAt = s.view.Phase, now
	}

	leaving := 0.0
	if s.launched > 0 {
		leaving = (now - s.launched) / liftOff
		if s.still {
			leaving = (now - s.launched) / 0.3
		}
	}
	s.drawScenes(dt, leaving)
	s.words(dt, 1-smooth(leaving*3.2))
	// Out of black when it opens, and into it when the game takes over
	dark := max(1-easeOut((now-s.began)/0.7), smooth((leaving-0.62)/0.38))
	w, h := s.size()
	s.ops = append(s.ops, Op{At: Rect{0, 0, float64(w), float64(h)}, Color: black.fade(dark), Color2: black.fade(dark), Soft: 1})
	if leaving > 1 { // until the game has its own window
		a := smooth((leaving - 1) * 1.5)
		if !s.still {
			a *= 0.65 + 0.35*math.Sin(now*3)
		}
		words := "STARTING"
		s.write(labelType, (width-s.letters.width(labelType, words))/2, height/2+5, ice.fade(a), words)
	}
	return s.ops
}

func (s *Stage) drawScenes(dt, leaving float64) {
	if s.scene < 0 {
		return
	}
	if s.now-s.since > sceneTime && s.launched == 0 && !s.still {
		for step := 1; step < len(s.scenes); step++ {
			if next := (s.scene + step) % len(s.scenes); s.scenes[next].place != nil {
				s.before, s.scene, s.since = s.scene, next, s.now
				break
			}
		}
	}
	if !s.still {
		s.eyeX, s.eyeY = near(s.eyeX, s.mouseX, 3, dt), near(s.eyeY, s.mouseY, 3, dt)
	}
	seen := smooth((s.now - s.since) / sceneFade)
	if s.before >= 0 && seen < 1 {
		s.drawScene(s.scenes[s.before], sceneTime+s.now-s.since, 1, leaving)
	}
	s.drawScene(s.scenes[s.scene], s.now-s.since, seen, leaving)
	w, h := s.size()
	white := Color{1, 1, 1, 1 - 0.75*smooth(leaving*2)}
	s.ops = append(s.ops, Op{At: Rect{0, 0, float64(w), float64(h)}, Tex: s.shade, Color: white})
}

// drawScene draws a place and its ships, that long after it came on.
func (s *Stage) drawScene(scene *Scene, age, seen, leaving float64) {
	if scene.place == nil {
		return
	}
	w, h := s.size()
	W, H := float64(w), float64(h)
	t := s.now
	if s.still {
		t, age, leaving = 0, 0, 0
	}
	leaving = min(leaving, 1)
	rush := leaving * leaving
	zoom := 1.03 + (zoomed-1.03)*min(age/(sceneTime+sceneFade), 1) + 0.22*rush
	// Where the ships are heading, about which everything grows
	aimX, aimY := 0.52, 0.44
	x := W*aimX - W*zoom*aimX - s.eyeX*5*s.scale
	y := H*aimY - H*zoom*aimY - s.eyeY*3*s.scale
	x, y = min(max(x, W-W*zoom), 0), min(max(y, H-H*zoom), 0)
	tint := Color{1, 1, 1, seen}
	s.ops = append(s.ops, Op{At: Rect{x, y, W * zoom, H * zoom}, Tex: scene.place, Color: tint})
	s.dust(t, seen, rush)

	for i := 1; i >= 0; i-- { // far one first
		ship := &scene.ships[i]
		if ship.hull == nil {
			continue
		}
		sway, lean, close := 5.0, 0.012, 20.0
		if i == 1 {
			sway, lean, close = 2.2, 0.02, 9
		}
		phase := float64(i) * 2.1
		bobX := (math.Sin(t*0.53+phase) + 0.5*math.Sin(t*1.13+phase*2)) * sway * s.scale
		bobY := (math.Sin(t*0.71+phase+1) + 0.4*math.Sin(t*1.37+phase)) * sway * 0.8 * s.scale
		turn := math.Sin(t*0.47+phase) * lean
		// Arrives from behind the camera, a little late
		in := 1 - easeOut((age-0.1-0.15*float64(1-i))/2.2)
		size := 1.02 + 0.01*math.Sin(t*0.37+phase)
		size *= 1 + 0.22*in
		// And flies off towards the middle of the picture
		gone := smooth(leaving * 1.25)
		size *= 1 - 0.93*gone
		cx := (ship.at[0] + ship.at[2]/2) * W
		cy := (ship.at[1] + ship.at[3]/2) * H
		cx += in * 0.12 * W * float64(1-i)
		cy += in * 0.10 * H * float64(1-i)
		cx += (W*aimX-cx)*gone + bobX*(1-gone) - s.eyeX*close*s.scale
		cy += (H*(aimY-0.02)-cy)*gone + bobY*(1-gone) - s.eyeY*close*0.6*s.scale
		pw, ph := ship.at[2]*W*size, ship.at[3]*H*size
		at := Rect{cx - pw/2, cy - ph/2, pw, ph}
		fade := tint.fade(1 - smooth((leaving-0.7)/0.15))
		s.ops = append(s.ops, Op{At: at, Tex: ship.hull, Turn: turn, Color: fade})
		// Engines never burn quite evenly, and roar when leaving or loading
		power := 0.80 + 0.07*math.Sin(t*23+phase) + 0.05*math.Sin(t*37.7) + 0.05*math.Sin(t*9.1+phase)
		if s.view.Phase == downloading {
			power += 0.15
		}
		power += 1.2 * smooth(leaving*5)
		for power > 0.01 {
			s.ops = append(s.ops, Op{At: at, Tex: ship.flame, Turn: turn, Add: true, Color: fade.fade(min(power, 1))})
			power--
		}
	}
}

// dust drifts past the camera, and streams past on the way out.
func (s *Stage) dust(t, seen, rush float64) {
	w, h := s.size()
	for i := range 46 {
		f := func(k float64) float64 { // the same every time for each speck
			v := math.Sin(float64(i)*k) * 43758.5453
			return v - math.Floor(v)
		}
		life := t*(0.035+0.05*f(12.9898)) + rush*2.2 + f(78.233)
		life -= math.Floor(life)
		far := life * life
		angle := f(39.425) * 2 * math.Pi
		x := (0.52 + math.Cos(angle)*(0.08+far*0.85)) * float64(w)
		y := (0.44 + math.Sin(angle)*(0.08+far*0.85)) * float64(h)
		size := (0.6 + 2.6*far) * s.scale
		c := mix(ice, white, f(4.1)).fade(seen * (0.55*far + 0.6*rush*far) * smooth((1-life)/0.15))
		s.ops = append(s.ops, Op{At: Rect{x - size/2, y - size/2, size, size}, Color: c, Color2: c, Round: size / 2, Soft: 2.5 * s.scale, Add: true})
	}
}

// Everything below places things in points.

func (s *Stage) box(r Rect, o Op) {
	k := s.scale
	o.At = Rect{r.X * k, r.Y * k, r.W * k, r.H * k}
	o.Round *= k
	o.Line *= k
	o.Soft = max(o.Soft*k, 1)
	if o.Color2 == (Color{}) {
		o.Color2 = o.Color
	}
	s.ops = append(s.ops, o)
}

func (s *Stage) write(t Type, x, y float64, c Color, words string) {
	if words == "" || c[3] <= 0.001 {
		return
	}
	tex, up := s.letters.picture(t, words)
	at := Rect{math.Round(x*s.scale) - pad, math.Round(y*s.scale) - float64(up), float64(tex.Rect.Dx()), float64(tex.Rect.Dy())}
	s.ops = append(s.ops, Op{At: at, Tex: tex, Color: c})
}

func (s *Stage) mark(name string, x, y float64, c Color) {
	tex := s.icons[name]
	at := Rect{math.Round(x*s.scale) - float64(tex.Rect.Dx()/2), math.Round(y*s.scale) - float64(tex.Rect.Dy()/2), float64(tex.Rect.Dx()), float64(tex.Rect.Dy())}
	s.ops = append(s.ops, Op{At: at, Tex: tex, Color: c})
}

// words draws everything that isn't the picture, this visible.
func (s *Stage) words(dt, seen float64) {
	age := s.now - s.began
	if s.still {
		age = 100
	}
	// Each part slides in a little after the one before
	arrive := func(n float64) (x, a float64) {
		t := easeOut((age - 0.25 - n*0.09) / 0.8)
		return -28 * (1 - t), t * seen
	}
	for id := range s.glow {
		if id != s.hover {
			s.glow[id] = near(s.glow[id], 0, 12, dt)
		}
	}
	s.glow[s.hover] = near(s.glow[s.hover], 1, 18, dt)

	s.windowMarks(seen)

	x, a := arrive(0)
	s.write(titleType, margin-3+x, 138, white.fade(a), "SPACE")
	x, a = arrive(1)
	s.write(titleType, margin-3+x, 218, white.fade(a), "COMMANDER")
	x, a = arrive(2)
	s.box(Rect{margin + 2 + x, 239, 54 * a, 4}, Op{Color: orange.fade(a), Color2: amber.fade(a), Lean: slant})

	x, a = arrive(3)
	s.news(dt, margin+x, a)

	x, a = arrive(4)
	if s.browsing() {
		s.statusText(margin+x, a)
	}
	x, a = arrive(5)
	for i, b := range s.view.Buttons {
		s.button(i, b, x, a)
	}
	x, a = arrive(6)
	s.players(-x, a)
	if s.browsing() {
		s.sceneNames(-x, a*smooth((s.now-s.phaseAt)/0.4))
	} else {
		s.progress(dt, a*smooth((s.now-s.phaseAt)/0.35))
	}
}

func (s *Stage) windowMarks(seen float64) {
	for _, m := range []struct {
		id   int
		name string
		x    float64
		c    Color
	}{{minimise, "minimise", width - 78, navy}, {closing, "close", width - 26, rgb(0xd8363f)}} {
		lit := s.glow[m.id]
		s.box(Rect{m.x - 26, 0, 52, 40}, Op{Color: m.c.fade(0.9 * lit * seen)})
		s.mark(m.name, m.x, 20, mix(dim, white, lit).fade(seen))
	}
}

type newsLine struct {
	y     float64
	words string
	head  bool
	first bool // of a note
	fresh bool
}

func (s *Stage) news(dt, x, seen float64) {
	var lines []newsLine
	y := 0.0
	for i, n := range s.view.News {
		if i > 0 {
			y += 16
		}
		y += 22
		lines = append(lines, newsLine{y: y, words: "VERSION " + n.Version, head: true, fresh: n.Fresh})
		y += 8
		for _, note := range n.Notes {
			for j, words := range s.letters.wrap(bodyType, note, newsWidth-20) {
				y += 25
				lines = append(lines, newsLine{y: y, words: words, first: j == 0, fresh: n.Fresh || i == 0})
			}
			y += 3
		}
	}
	most := max(y+10-(newsBottom-newsTop), 0)
	s.scrollTo = min(max(s.scrollTo, 0), most)
	s.scroll = near(s.scroll, s.scrollTo, 14, dt)
	if s.still {
		s.scroll = s.scrollTo
	}
	for _, l := range lines {
		at := newsTop + l.y - s.scroll
		// Fades away at the top and the bottom of its space
		a := seen * smooth((at-newsTop-2)/18) * smooth((newsBottom+14-at)/30)
		if a <= 0 {
			continue
		}
		if l.head {
			c := dim
			if l.fresh || l.y < 30 {
				c = orange
			}
			s.write(headType, x, at, c.fade(a), l.words)
			if l.fresh {
				w := s.letters.width(headType, l.words)
				chip := s.letters.width(tinyType, "NEW")
				s.box(Rect{x + w + 14, at - 17, chip + 14, 18}, Op{Color: orange.fade(a), Color2: amber.fade(a), Lean: slant, Round: 2})
				s.write(tinyType, x+w+21, at-3, ink.fade(a), "NEW")
			}
			continue
		}
		c := dim
		if l.fresh {
			c = white
		}
		if l.first {
			s.box(Rect{x + 2, at - 9, 6, 6}, Op{Color: ice.fade(a * 0.9), Lean: slant})
		}
		s.write(bodyType, x+20, at, c.fade(a), l.words)
	}
	if most > 0 {
		tall := newsBottom - newsTop - 10
		part := tall * tall / (tall + most)
		s.box(Rect{x + newsWidth + 14, newsTop + 10, 2, tall}, Op{Color: white.fade(0.10 * seen), Round: 1})
		s.box(Rect{x + newsWidth + 14, newsTop + 10 + (tall-part)*s.scroll/most, 2, part}, Op{Color: ice.fade(0.75 * seen), Round: 1})
	}
}

func (s *Stage) statusText(x, seen float64) {
	v := &s.view
	if v.Status != s.status {
		s.status, s.statusAt = v.Status, s.now
	}
	seen *= smooth((s.now - s.statusAt) / 0.3)
	c, words := map[tone]Color{plain: dim, good: green, fresh: orange, bad: red}[v.Tone], white
	if v.Tone == bad {
		words = red
	}
	beat := 1.0
	busy := v.Phase == checking || v.Phase == launcherUpdate
	if busy && !s.still {
		c, beat = ice, 0.55+0.45*math.Sin(s.now*7)
	}
	s.box(Rect{x + 3, statusLine - 11, 8, 8}, Op{Color: c.fade(0.55 * seen * beat), Round: 4, Soft: 12, Add: true})
	s.box(Rect{x + 3, statusLine - 11, 8, 8}, Op{Color: c.fade(seen * beat), Round: 4})
	s.write(bodyType, x+22, statusLine, words.fade(seen), v.Status)
}

func (s *Stage) button(i int, b Button, x, seen float64) {
	r := s.place(i)
	if b.Do != doCancel {
		r.X += x
	}
	lit := s.glow[i]
	if s.pressed == i && s.hover == i {
		r.Y += 2
	}
	kind, words := smallType, white
	if b.Main {
		kind, words = buttonType, ink
		// A warm light on the ground around it
		breath := 0.0
		if !s.still {
			breath = 0.05 * math.Sin(s.now*1.8)
		}
		s.box(r, Op{Color: orange.fade((0.24 + breath + 0.30*lit) * seen), Color2: amber.fade((0.24 + breath + 0.30*lit) * seen), Lean: slant, Round: 4, Soft: 46, Add: true})
		s.box(r, Op{Color: mix(orange, rgb(0xff8c3a), lit).fade(seen), Color2: mix(rgb(0xff9630), rgb(0xffb95c), lit).fade(seen), Lean: slant, Round: 4})
		s.box(Rect{r.X + slant*r.H/2, r.Y + 1, r.W - 4, 1.2}, Op{Color: white.fade(0.35 * seen), Round: 0.6})
		// A gleam runs over it now and then, and when pointed at
		if !s.still {
			t := math.Mod(s.now-s.began, 6) / 1.1
			if t < 1 {
				at := smooth(t)
				wide := 46.0
				gx := r.X + 14 + at*(r.W-wide-28)
				a := 0.34 * math.Sin(math.Pi*t) * seen
				s.box(Rect{gx, r.Y + 1, wide / 2, r.H - 2}, Op{Color: white.fade(0), Color2: white.fade(a), Lean: slant})
				s.box(Rect{gx + wide/2, r.Y + 1, wide / 2, r.H - 2}, Op{Color: white.fade(a), Color2: white.fade(0), Lean: slant})
			}
		}
	} else {
		s.box(r, Op{Color: mix(ink, navy, 0.4+0.6*lit).fade((0.62 + 0.3*lit) * seen), Lean: slant, Round: 4})
		s.box(r, Op{Color: mix(dim, ice, lit).fade((0.38 + 0.5*lit) * seen), Lean: slant, Round: 4, Line: 1.2})
	}
	if i == s.focus {
		s.box(r.grown(4), Op{Color: ice.fade(seen), Lean: slant, Round: 6, Line: 2})
	}
	w := s.letters.width(kind, b.Text)
	s.write(kind, r.X+(r.W-w)/2, r.Y+r.H/2+kind.size*0.35, words.fade(seen), b.Text)
}

func (s *Stage) sceneNames(x, seen float64) {
	if s.scene < 0 {
		return
	}
	right := width - margin + x
	scene := s.scenes[s.scene]
	in := smooth((s.now - s.since - 0.2) / 0.7)
	s.write(headType, right-s.letters.width(headType, scene.Name), 584, white.fade(seen*in), scene.Name)
	s.write(labelType, right-s.letters.width(labelType, scene.Kind), 604, ice.fade(0.9*seen*in), scene.Kind)
	for i := range s.scenes {
		r := dot(i)
		r.X += x
		lit := s.glow[firstScene-i]
		s.box(r, Op{Color: white.fade((0.22 + 0.5*lit) * seen), Round: 1.5})
		if i == s.scene {
			done := 1.0
			if !s.still {
				done = min((s.now-s.since)/sceneTime, 1)
			}
			r.W = max(r.W*done, 3)
			s.box(r, Op{Color: ice.fade(seen), Round: 1.5})
		}
	}
	mark := "Launcher " + version
	s.write(tinyType, right-s.letters.width(tinyType, mark), 652, dim.fade(0.6*seen), mark)
}

func (s *Stage) progress(dt, seen float64) {
	v := &s.view
	part := 0.0
	if v.Total > 0 {
		part = float64(v.Done) / float64(v.Total)
	}
	s.filled = near(s.filled, part, 9, dt)
	if s.still || part >= 1 && s.filled > 0.998 {
		s.filled = part
	}
	x := margin
	if v.Phase == downloading {
		words := fmt.Sprintf("%.0f%%", math.Floor(s.filled*100+0.001))
		s.write(percent, x-2, 598, white.fade(seen), words)
		x += s.letters.width(percent, "100%") + 26
	}
	s.write(smallType, x, 575, white.fade(seen), v.Status)
	detail := "Almost there"
	if v.Phase == downloading {
		detail = mb(v.Done) + " of " + mb(v.Total) + " MB"
		if v.Rate > 0 {
			detail += fmt.Sprintf("   %.1f MB/s", v.Rate/1e6)
			if left := timeLeft(v.Total-v.Done, v.Rate); left != "" {
				detail += "   " + left
			}
		}
	}
	s.write(bodyType, x, 599, dim.fade(seen), detail)
	bar := Rect{margin, 624, width - 2*margin, 6}
	s.box(bar, Op{Color: white.fade(0.14 * seen), Round: 3})
	full := bar
	full.W = max(bar.W*s.filled, 6)
	s.box(full, Op{Color: orange.fade(0.5 * seen), Color2: amber.fade(0.6 * seen), Round: 3, Soft: 18, Add: true})
	s.box(full, Op{Color: orange.fade(seen), Color2: rgb(0xffc068).fade(seen), Round: 3})
	if s.still {
		return
	}
	// Light runs along it, so that it never looks stuck
	t := math.Mod(s.now, 1.6) / 1.6
	wide := min(160, full.W/2)
	gx := full.X + t*(full.W-wide)
	a := 0.55 * math.Sin(math.Pi*t) * seen
	s.box(Rect{gx, full.Y, wide / 2, full.H}, Op{Color: white.fade(0), Color2: white.fade(a)})
	s.box(Rect{gx + wide/2, full.Y, wide / 2, full.H}, Op{Color: white.fade(a), Color2: white.fade(0)})
	head := full.X + full.W
	s.box(Rect{head - 5, full.Y - 2, 10, 10}, Op{Color: white.fade(0.8 * seen), Round: 5, Soft: 16, Add: true})
}
