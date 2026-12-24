package main

import "image"

// Rect is a place in the window, in pixels.
type Rect struct{ X, Y, W, H float64 }

func (r Rect) grown(by float64) Rect { return Rect{r.X - by, r.Y - by, r.W + 2*by, r.H + 2*by} }
func (r Rect) holds(x, y float64) bool {
	return x >= r.X && x < r.X+r.W && y >= r.Y && y < r.Y+r.H
}

// Color is red, green, blue and opacity, 0 to 1, not multiplied together.
type Color [4]float64

func (c Color) fade(by float64) Color { c[3] *= by; return c }

func mix(a, b Color, t float64) Color {
	for i := range a {
		a[i] += (b[i] - a[i]) * t
	}
	return a
}

// Tex is a picture that a renderer may keep on the graphics card. Its colours
// are multiplied by their opacity.
type Tex struct {
	*image.RGBA
	keep bool // not a passing text: stays on the card until forget
}

// Op is one thing to draw. With a Tex it is that picture, tinted; without, it is
// a rounded box. A frame is a list of these, so that the graphics card and the
// processor can both draw it.
type Op struct {
	At    Rect
	Tex   *Tex
	Turn  float64 // radians, about the middle; pictures only
	Add   bool    // light that is added to what is behind
	Color Color

	// Boxes only
	Color2 Color   // at the right end; Color is at the left
	Round  float64 // radius of the corners
	Lean   float64 // how far the top is shifted to the right, per pixel of height
	Soft   float64 // width of the edge: 1 is crisp, more is a glow
	Line   float64 // when set, only an outline this wide
}

// reach is how far a box is drawn beyond its frame.
func (o *Op) reach() (x, y float64) {
	y = o.Soft + o.Line + 1
	x = y
	if o.Lean > 0 {
		x += o.Lean * (o.At.H/2 + y)
	}
	return x, y
}

// Renderer puts frames on screen.
type Renderer interface {
	draw(ops []Op, w, h int)
	// forget frees what is no longer needed, after a change of size.
	forget()
	close()
}
