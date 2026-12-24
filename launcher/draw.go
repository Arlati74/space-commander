package main

import (
	"bytes"
	_ "embed"
	"image"
	"image/color"
	"image/draw"
	_ "image/jpeg"

	xdraw "golang.org/x/image/draw"
	"golang.org/x/image/font"
	"golang.org/x/image/font/opentype"
	"golang.org/x/image/math/fixed"
	"golang.org/x/image/vector"
)

// The window, in points. Everything is drawn at the screen's own scale.
const (
	width  = 960
	height = 540
	margin = 48
	slant  = 0.16 // the game's menus lean by this much
)

var (
	ink    = color.NRGBA{0x0b, 0x12, 0x26, 0xff}
	panel  = color.NRGBA{0x21, 0x33, 0x5c, 0xe0}
	hover  = color.NRGBA{0x35, 0x50, 0x88, 0xff}
	ice    = color.NRGBA{0x9f, 0xe6, 0xf2, 0xff}
	dim    = color.NRGBA{0xb4, 0xc8, 0xda, 0xff}
	white  = color.NRGBA{0xf4, 0xfa, 0xfc, 0xff}
	orange = color.NRGBA{0xff, 0x7a, 0x1f, 0xff}
	bright = color.NRGBA{0xff, 0x9a, 0x4d, 0xff}
	red    = color.NRGBA{0xff, 0x8d, 0x99, 0xff}
)

//go:embed art/hero.jpg
var heroData []byte

//go:embed fonts/text.ttf
var textData []byte

//go:embed fonts/strong.ttf
var strongData []byte

//go:embed fonts/title.ttf
var titleData []byte

// Painter draws the window for one screen scale.
type Painter struct {
	scale                               float64
	back                                *image.RGBA
	canvas                              *image.RGBA
	title, heading, body, button, small font.Face
}

func newPainter(scale float64) *Painter {
	p := &Painter{scale: scale}
	face := func(data []byte, size float64) font.Face {
		f, err := opentype.Parse(data)
		if err != nil {
			panic(err)
		}
		face, err := opentype.NewFace(f, &opentype.FaceOptions{Size: size * scale, DPI: 72, Hinting: font.HintingNone})
		if err != nil {
			panic(err)
		}
		return face
	}
	p.title = face(titleData, 76)
	p.heading = face(strongData, 20)
	p.body = face(textData, 21)
	p.button = face(strongData, 28)
	p.small = face(textData, 15)

	size := image.Rect(0, 0, p.px(width), p.px(height))
	hero, _, err := image.Decode(bytes.NewReader(heroData))
	if err != nil {
		panic(err)
	}
	p.back = image.NewRGBA(size)
	p.canvas = image.NewRGBA(size)
	xdraw.CatmullRom.Scale(p.back, size, hero, hero.Bounds(), draw.Src, nil)
	p.shade()
	p.write(p.back, p.title, margin-2, 104, white, "SPACE COMMANDER")
	return p
}

// shade darkens the left and the bottom of the picture, where the text goes.
func (p *Painter) shade() {
	b := p.back.Bounds()
	for y := 0; y < b.Dy(); y++ {
		v := float64(y) / float64(b.Dy())
		low := smooth((v - 0.62) / 0.3)
		for x := 0; x < b.Dx(); x++ {
			left := 1 - smooth((float64(x)/float64(b.Dx())-0.12)/0.48)
			dark := 1 - (1-0.86*left)*(1-0.86*low)
			i := p.back.PixOffset(x, y)
			for c, to := range [3]uint8{ink.R, ink.G, ink.B} {
				at := float64(p.back.Pix[i+c])
				p.back.Pix[i+c] = uint8(at + (float64(to)-at)*dark + 0.5)
			}
		}
	}
}

func smooth(t float64) float64 {
	t = min(max(t, 0), 1)
	return t * t * (3 - 2*t)
}

func (p *Painter) px(points float64) int { return int(points*p.scale + 0.5) }

func (p *Painter) write(on *image.RGBA, face font.Face, x, y float64, c color.Color, text string) {
	d := font.Drawer{Dst: on, Src: image.NewUniform(c), Face: face,
		Dot: fixed.Point26_6{X: fixed.Int26_6(x * p.scale * 64), Y: fixed.Int26_6(y * p.scale * 64)}}
	d.DrawString(text)
}

func (p *Painter) measure(face font.Face, text string) float64 {
	return float64(font.MeasureString(face, text)) / 64 / p.scale
}

// wrap breaks text into lines no wider than most.
func (p *Painter) wrap(face font.Face, text string, most float64) []string {
	var lines []string
	line := ""
	for _, word := range bytes.Fields([]byte(text)) {
		longer := string(word)
		if line != "" {
			longer = line + " " + longer
		}
		if line != "" && p.measure(face, longer) > most {
			lines = append(lines, line)
			longer = string(word)
		}
		line = longer
	}
	return append(lines, line)
}

// box fills a leaning panel, as in the game's menus.
func (p *Painter) box(x, y, w, h float64, c color.Color) {
	b := p.canvas.Bounds()
	r := vector.NewRasterizer(b.Dx(), b.Dy())
	lean := h * slant / 2
	at := func(x, y float64) (float32, float32) { return float32(x * p.scale), float32(y * p.scale) }
	r.MoveTo(at(x+lean, y))
	r.LineTo(at(x+w+lean, y))
	r.LineTo(at(x+w-lean, y+h))
	r.LineTo(at(x-lean, y+h))
	r.ClosePath()
	r.Draw(p.canvas, b, image.NewUniform(c), image.Point{})
}

const (
	buttonTop    = 440.0
	buttonHeight = 58.0
	mainWidth    = 220.0
	otherWidth   = 176.0
	longWidth    = 236.0 // for more than longText letters
	longText     = 12
	buttonGap    = 16.0
)

// place gives the frame of button i, in points.
func place(buttons []Button, i int) (x, y, w, h float64) {
	x = margin + buttonHeight*slant/2
	for n, b := range buttons {
		w = otherWidth
		if b.Do == doCancel {
			// On the far side, so that a double click on INSTALL doesn't cancel
			return width - x - w, buttonTop, w, buttonHeight
		}
		if b.Main {
			w = mainWidth
		} else if len(b.Text) > longText {
			w = longWidth
		}
		if n == i {
			break
		}
		x += w + buttonGap
	}
	return x, buttonTop, w, buttonHeight
}

// hit finds the button at a pixel of the window, or -1.
func (p *Painter) hit(buttons []Button, px, py int) int {
	for i := range buttons {
		x, y, w, h := place(buttons, i)
		at, down := float64(px)/p.scale, float64(py)/p.scale
		if at >= x && at < x+w && down >= y && down < y+h {
			return i
		}
	}
	return -1
}

func (p *Painter) paint(v View) *image.RGBA {
	copy(p.canvas.Pix, p.back.Pix)
	y := 166.0
	if v.Heading != "" && len(v.Notes) > 0 {
		p.write(p.canvas, p.heading, margin, y, orange, v.Heading)
		y += 32
	notes:
		for _, note := range v.Notes {
			for i, line := range p.wrap(p.body, note, 372) {
				if y > 360 {
					break notes // keep clear of the status line
				}
				if i == 0 {
					p.box(margin+3, y-9, 6, 6, ice)
				}
				p.write(p.canvas, p.body, margin+20, y, white, line)
				y += 26
			}
			y += 6
		}
	}
	status := white
	if v.Bad {
		status = red
	}
	p.write(p.canvas, p.body, margin, 418, status, v.Status)
	for i, b := range v.Buttons {
		x, y, w, h := place(v.Buttons, i)
		fill, text := panel, white
		switch {
		case b.Main && i == v.Hover:
			fill, text = bright, ink
		case b.Main:
			fill, text = orange, ink
		case i == v.Hover:
			fill = hover
		}
		if i == v.Focus {
			p.box(x-3, y-3, w+6, h+6, ice)
			if !b.Main {
				fill.A = 0xff
			}
		}
		p.box(x, y, w, h, fill)
		p.write(p.canvas, p.button, x+(w-p.measure(p.button, b.Text))/2, y+39, text, b.Text)
	}
	if v.Total > 0 {
		x, end := margin+2.0, width-margin-2.0
		if len(v.Buttons) > 0 {
			cancel, _, _, _ := place(v.Buttons, 0)
			end = cancel - 24
		}
		room := end - x
		p.box(x, buttonTop+22, room, 14, panel)
		if done := room * float64(v.Done) / float64(v.Total); done > 0 {
			p.box(x, buttonTop+22, done, 14, orange)
		}
	}
	mark := "Launcher " + version
	p.write(p.canvas, p.small, width-20-p.measure(p.small, mark), 526, dim, mark)
	return p.canvas
}
