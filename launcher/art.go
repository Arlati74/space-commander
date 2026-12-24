package main

import (
	"embed"
	"encoding/json"
	"image"
	"image/color"
	"image/draw"
	"math"
	"math/rand"
	"runtime"

	xdraw "golang.org/x/image/draw"
	"golang.org/x/image/font"
	"golang.org/x/image/font/opentype"
	"golang.org/x/image/math/fixed"
	"golang.org/x/image/vector"
	"golang.org/x/image/webp"
)

// tools/make_launcher_scenes.gd and pack_launcher_scenes.py make these.
//
//go:embed art/*.webp art/scenes.json fonts/*.ttf
var files embed.FS

// Scene is a place in the game with two ships flying through it.
type Scene struct {
	Name, Kind string
	file       string
	dark       float64 // how much darker behind the text; bright places need more
	place      *Tex
	ships      [2]Flyer // the near one first
}

// Flyer is a ship cut out of its picture, and the light of its engines.
type Flyer struct {
	at          [4]float64 // as parts of the picture
	hull, flame *Tex
}

func newScenes() []*Scene {
	return []*Scene{
		{Name: "RINGED RELAY", Kind: "DUELS", file: "relay", dark: 0.80},
		{Name: "VIOLET DUSK", Kind: "LOW FLYING", file: "dusk", dark: 0.92},
		{Name: "FALLEN TITAN", Kind: "DUELS", file: "titan", dark: 0.80},
		{Name: "FROST PEAKS", Kind: "LOW FLYING", file: "frost", dark: 0.95},
		{Name: "DEATH STAR", Kind: "LOW FLYING", file: "station", dark: 0.80},
	}
}

// load reads the scene's pictures and fits them to a window this many pixels
// wide. It takes a moment, so it runs beside the window.
func (s *Scene) load(width int) error {
	data, err := files.ReadFile("art/scenes.json")
	if err != nil {
		return err
	}
	var places map[string][][4]float64
	if err := json.Unmarshal(data, &places); err != nil {
		return err
	}
	var size image.Point
	read := func(name string) (*Tex, error) {
		f, err := files.Open("art/" + name + ".webp")
		if err != nil {
			return nil, err
		}
		defer f.Close()
		picture, err := webp.Decode(f)
		if err != nil {
			return nil, err
		}
		stretch(picture)
		if size.X == 0 {
			size = picture.Bounds().Size()
		}
		// Made for a window of about this size, a little larger for the zoom
		by := min(float64(width)*zoomed/float64(size.X), 1)
		b := picture.Bounds()
		out := image.NewRGBA(image.Rect(0, 0, int(float64(b.Dx())*by+0.5), int(float64(b.Dy())*by+0.5)))
		if by == 1 {
			draw.Draw(out, out.Rect, picture, b.Min, draw.Src)
		} else {
			whole := image.NewRGBA(b) // much faster to scale from
			draw.Draw(whole, b, picture, b.Min, draw.Src)
			xdraw.CatmullRom.Scale(out, out.Rect, whole, b, draw.Src, nil)
		}
		return &Tex{out, true}, nil
	}
	place, err := read(s.file)
	if err != nil {
		return err
	}
	for i := range s.ships {
		name := s.file + "_" + string(rune('0'+i))
		ship := &s.ships[i]
		ship.at = places[s.file][i]
		if ship.hull, err = read(name); err != nil {
			return err
		}
		if ship.flame, err = read(name + "f"); err != nil {
			return err
		}
		// Compression leaves black a little grey, which would show as a frame
		for p, v := range ship.flame.Pix {
			ship.flame.Pix[p] = uint8(max(int(v)-5, 0) * 255 / 250)
		}
	}
	runtime.GC() // the full pictures are large
	s.place = place
	return nil
}

// stretch corrects the colours of a decoded picture in place: WebP keeps them
// in the narrow range of video, and Go's package takes them for the full one.
func stretch(picture image.Image) {
	var ycc *image.YCbCr
	switch p := picture.(type) {
	case *image.YCbCr:
		ycc = p
	case *image.NYCbCrA:
		ycc = &p.YCbCr
	default:
		return
	}
	var light, tint [256]uint8
	for i := range light {
		light[i] = uint8(min(max((float64(i)-16)*255/219+0.5, 0), 255))
		tint[i] = uint8(min(max((float64(i)-128)*255/224+128.5, 0), 255))
	}
	for i, v := range ycc.Y {
		ycc.Y[i] = light[v]
	}
	for i := range ycc.Cb {
		ycc.Cb[i], ycc.Cr[i] = tint[ycc.Cb[i]], tint[ycc.Cr[i]]
	}
}

type fontKind int

const (
	text fontKind = iota
	strong
	title
)

var fonts [3]*opentype.Font

func init() {
	for i, name := range []string{"text", "strong", "title"} {
		data, err := files.ReadFile("fonts/" + name + ".ttf")
		if err == nil {
			fonts[i], err = opentype.Parse(data)
		}
		if err != nil {
			panic(err)
		}
	}
}

// Type is a font at a size, with extra room between letters, in points.
type Type struct {
	kind  fontKind
	size  float64
	apart float64
}

type written struct {
	Type
	words string
}

// Letters turns words into pictures, and remembers them.
type Letters struct {
	scale float64
	faces map[Type]font.Face
	known map[written]*Tex
	used  map[written]int
	lines map[written][]string // by the words before breaking
	round int
}

func newLetters(scale float64) *Letters {
	return &Letters{scale: scale, faces: map[Type]font.Face{}, known: map[written]*Tex{}, used: map[written]int{}, lines: map[written][]string{}}
}

func (l *Letters) face(t Type) font.Face {
	t.apart = 0
	f, ok := l.faces[t]
	if !ok {
		var err error
		f, err = opentype.NewFace(fonts[t.kind], &opentype.FaceOptions{Size: t.size * l.scale, DPI: 72, Hinting: font.HintingNone})
		if err != nil {
			panic(err)
		}
		l.faces[t] = f
	}
	return f
}

// width is in points.
func (l *Letters) width(t Type, words string) float64 {
	w := float64(font.MeasureString(l.face(t), words))/64/l.scale + t.apart*float64(len([]rune(words))-1)
	return max(w, 0)
}

const pad = 3 // pixels around words, for letters that lean out

// picture is white words. The baseline is at up pixels from its top.
func (l *Letters) picture(t Type, words string) (tex *Tex, up int) {
	face := l.face(t)
	m := face.Metrics()
	up = m.Ascent.Ceil() + pad
	key := written{t, words}
	l.used[key] = l.round
	if tex, ok := l.known[key]; ok {
		return tex, up
	}
	w := int(math.Ceil(l.width(t, words)*l.scale)) + 2*pad + int(t.size*l.scale/5)
	out := image.NewRGBA(image.Rect(0, 0, max(w, 1), up+m.Descent.Ceil()+pad))
	d := font.Drawer{Dst: out, Src: image.White, Face: face, Dot: fixed.P(pad, up)}
	if t.apart == 0 {
		d.DrawString(words)
	} else {
		before := rune(-1)
		for _, r := range words {
			if before >= 0 {
				d.Dot.X += face.Kern(before, r) + fixed.Int26_6(t.apart*l.scale*64)
			}
			d.DrawString(string(r))
			before = r
		}
	}
	tex = &Tex{out, false}
	l.known[key] = tex
	return tex, up
}

// tidy forgets words that have not been shown for a while.
func (l *Letters) tidy() {
	if l.round++; l.round%240 != 0 {
		return
	}
	for key, last := range l.used {
		if l.round-last > 240 {
			delete(l.used, key)
			delete(l.known, key)
		}
	}
}

// wrap breaks words into lines no wider than most, which is the same each time.
func (l *Letters) wrap(t Type, words string, most float64) []string {
	key := written{t, words}
	if lines, ok := l.lines[key]; ok {
		return lines
	}
	var lines []string
	line, start := "", 0
	add := func(word string) {
		longer := word
		if line != "" {
			longer = line + " " + word
		}
		if line != "" && l.width(t, longer) > most {
			lines = append(lines, line)
			longer = word
		}
		line = longer
	}
	for i := 0; i <= len(words); i++ {
		if i == len(words) || words[i] == ' ' {
			if i > start {
				add(words[start:i])
			}
			start = i + 1
		}
	}
	l.lines[key] = append(lines, line)
	return l.lines[key]
}

// icon draws lines, given in points on a square of 16, as a white picture.
func icon(scale float64, lines ...[4]float64) *Tex {
	size := int(math.Ceil(16 * scale))
	out := image.NewRGBA(image.Rect(0, 0, size, size))
	r := vector.NewRasterizer(size, size)
	for _, l := range lines {
		dx, dy := l[2]-l[0], l[3]-l[1]
		by := 0.75 / math.Hypot(dx, dy) // half the width of a line
		nx, ny := -dy*by, dx*by
		p := func(x, y float64) (float32, float32) { return float32(x * scale), float32(y * scale) }
		r.MoveTo(p(l[0]+nx, l[1]+ny))
		r.LineTo(p(l[2]+nx, l[3]+ny))
		r.LineTo(p(l[2]-nx, l[3]-ny))
		r.LineTo(p(l[0]-nx, l[1]-ny))
		r.ClosePath()
	}
	r.Draw(out, out.Rect, image.White, image.Point{})
	return &Tex{out, true}
}

// shade is the dark that lies over the picture where the text goes, with a
// little noise so that no steps show in it.
func shade(w, h int) *Tex {
	out := image.NewRGBA(image.Rect(0, 0, w, h))
	noise := rand.New(rand.NewSource(1))
	for y := range h {
		v := (float64(y) + 0.5) / float64(h)
		low := 0.92 * smooth((v-0.60)/0.42)
		high := 0.35 * smooth((0.16-v)/0.16)
		for x := range w {
			u := (float64(x) + 0.5) / float64(w)
			left := 0.97 * smooth((0.61-u)/0.50)
			right := 0.25 * smooth((u-0.8)/0.2)
			dark := 1 - (1-left)*(1-low)*(1-high)*(1-right)
			a := dark*255 + noise.Float64() - 0.5
			put := func(c uint8) uint8 { return uint8(min(max(float64(c)*a/255+noise.Float64(), 0), 255)) }
			c := color.RGBA{put(0x06), put(0x0a), put(0x18), uint8(min(max(a+0.5, 0), 255))}
			c.R, c.G, c.B = min(c.R, c.A), min(c.G, c.A), min(c.B, c.A)
			out.SetRGBA(x, y, c)
		}
	}
	return &Tex{out, true}
}

func smooth(t float64) float64 {
	t = min(max(t, 0), 1)
	return t * t * (3 - 2*t)
}
