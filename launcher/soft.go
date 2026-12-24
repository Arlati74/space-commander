package main

import (
	"image"
	"math"
	"runtime"
	"sync"
)

// Soft draws frames without a graphics card. Tests use it, and computers
// whose driver can't do what gl_windows.go needs.
type Soft struct{ out *image.RGBA }

func (s *Soft) forget() {}
func (s *Soft) close()  {}

func (s *Soft) draw(ops []Op, w, h int) {
	if s.out == nil || s.out.Rect.Dx() != w || s.out.Rect.Dy() != h {
		s.out = image.NewRGBA(image.Rect(0, 0, w, h))
	}
	// In bands, one for each processor
	bands := runtime.NumCPU()
	var wait sync.WaitGroup
	for b := range bands {
		wait.Add(1)
		go func() {
			defer wait.Done()
			top, bottom := h*b/bands, h*(b+1)/bands
			row := s.out.Pix[top*s.out.Stride : bottom*s.out.Stride]
			for i := range row {
				row[i] = 0
				if i&3 == 3 {
					row[i] = 255
				}
			}
			for i := range ops {
				if ops[i].Color[3] <= 0.001 && ops[i].Color2[3] <= 0.001 {
					continue
				}
				if ops[i].Tex != nil {
					s.picture(&ops[i], top, bottom)
				} else {
					s.box(&ops[i], top, bottom)
				}
			}
		}()
	}
	wait.Wait()
}

// blend puts a colour, already multiplied by its opacity, over a pixel.
func blend(p []uint8, r, g, b, a float64) {
	k := 1 - a
	p[0] = uint8(min(float64(p[0])*k+r*255+0.5, 255))
	p[1] = uint8(min(float64(p[1])*k+g*255+0.5, 255))
	p[2] = uint8(min(float64(p[2])*k+b*255+0.5, 255))
}

func (s *Soft) picture(o *Op, top, bottom int) {
	size := o.Tex.Rect
	tw, th := size.Dx(), size.Dy()
	w := s.out.Rect.Dx()
	a := o.At
	cx, cy := a.X+a.W/2, a.Y+a.H/2
	sin, cos := math.Sincos(o.Turn)
	ex := (math.Abs(cos)*a.W + math.Abs(sin)*a.H) / 2
	ey := (math.Abs(sin)*a.W + math.Abs(cos)*a.H) / 2
	x0, x1 := max(int(cx-ex), 0), min(int(cx+ex)+1, w)
	y0, y1 := max(int(cy-ey), top), min(int(cy+ey)+1, bottom)
	tr, tg, tb, ta := o.Color[0]*o.Color[3]/255, o.Color[1]*o.Color[3]/255, o.Color[2]*o.Color[3]/255, o.Color[3]/255
	if o.Add {
		ta = 0
	}
	exact := o.Turn == 0 && a.W == float64(tw) && a.H == float64(th) && a.X == math.Floor(a.X) && a.Y == math.Floor(a.Y)
	pix, stride := o.Tex.Pix, o.Tex.Stride
	for y := y0; y < y1; y++ {
		out := s.out.Pix[y*s.out.Stride:]
		for x := x0; x < x1; x++ {
			var c [4]float64
			if exact {
				u, v := x-int(a.X), y-int(a.Y)
				if u < 0 || v < 0 || u >= tw || v >= th {
					continue
				}
				t := pix[v*stride+u*4:]
				if t[3] == 0 && !o.Add {
					continue
				}
				c = [4]float64{float64(t[0]), float64(t[1]), float64(t[2]), float64(t[3])}
			} else {
				dx, dy := float64(x)+0.5-cx, float64(y)+0.5-cy
				u := ((dx*cos+dy*sin)/a.W + 0.5) * float64(tw)
				v := ((dy*cos-dx*sin)/a.H + 0.5) * float64(th)
				if u < 0 || v < 0 || u >= float64(tw) || v >= float64(th) {
					continue
				}
				u, v = max(u-0.5, 0), max(v-0.5, 0)
				u0, v0 := int(u), int(v)
				fu, fv := u-float64(u0), v-float64(v0)
				u1, v1 := min(u0+1, tw-1), min(v0+1, th-1)
				p, q := pix[v0*stride+u0*4:], pix[v0*stride+u1*4:]
				r, t := pix[v1*stride+u0*4:], pix[v1*stride+u1*4:]
				for i := range c {
					c[i] = (float64(p[i])*(1-fu)+float64(q[i])*fu)*(1-fv) + (float64(r[i])*(1-fu)+float64(t[i])*fu)*fv
				}
			}
			blend(out[x*4:], c[0]*tr, c[1]*tg, c[2]*tb, c[3]*ta)
		}
	}
}

func (s *Soft) box(o *Op, top, bottom int) {
	a := o.At
	rx, ry := o.reach()
	x0, x1 := max(int(a.X-rx), 0), min(int(a.X+a.W+rx)+1, s.out.Rect.Dx())
	y0, y1 := max(int(a.Y-ry), top), min(int(a.Y+a.H+ry)+1, bottom)
	hw, hh := a.W/2, a.H/2
	for y := y0; y < y1; y++ {
		out := s.out.Pix[y*s.out.Stride:]
		py := float64(y) + 0.5 - a.Y - hh
		for x := x0; x < x1; x++ {
			px := float64(x) + 0.5 - a.X - hw + py*o.Lean
			qx, qy := math.Abs(px)-hw+o.Round, math.Abs(py)-hh+o.Round
			d := math.Hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - o.Round
			if o.Line > 0 {
				d = math.Abs(d) - o.Line/2
			}
			cover := min(max(0.5-d/o.Soft, 0), 1)
			if o.Soft > 1.5 {
				cover *= cover
			}
			if cover <= 0 {
				continue
			}
			c := mix(o.Color, o.Color2, min(max(px/a.W+0.5, 0), 1))
			k := c[3] * cover
			keep := k
			if o.Add {
				keep = 0
			}
			blend(out[x*4:], c[0]*k, c[1]*k, c[2]*k, keep)
		}
	}
}
