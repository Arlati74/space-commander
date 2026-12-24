package main

import (
	"context"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"sync/atomic"
	"syscall"
	"time"
	"unsafe"

	"golang.org/x/sys/windows"
)

var (
	user32   = windows.NewLazySystemDLL("user32.dll")
	gdi32    = windows.NewLazySystemDLL("gdi32.dll")
	dwmapi   = windows.NewLazySystemDLL("dwmapi.dll")
	kernel32 = windows.NewLazySystemDLL("kernel32.dll")

	registerClass      = user32.NewProc("RegisterClassExW")
	createWindow       = user32.NewProc("CreateWindowExW")
	defWindowProc      = user32.NewProc("DefWindowProcW")
	destroyWindow      = user32.NewProc("DestroyWindow")
	showWindow         = user32.NewProc("ShowWindow")
	getMessage         = user32.NewProc("GetMessageW")
	translateMessage   = user32.NewProc("TranslateMessage")
	dispatchMessage    = user32.NewProc("DispatchMessageW")
	postMessage        = user32.NewProc("PostMessageW")
	postQuitMessage    = user32.NewProc("PostQuitMessage")
	invalidateRect     = user32.NewProc("InvalidateRect")
	beginPaint         = user32.NewProc("BeginPaint")
	endPaint           = user32.NewProc("EndPaint")
	getClientRect      = user32.NewProc("GetClientRect")
	getWindowRect      = user32.NewProc("GetWindowRect")
	setWindowPos       = user32.NewProc("SetWindowPos")
	loadCursor         = user32.NewProc("LoadCursorW")
	setCursor          = user32.NewProc("SetCursor")
	loadImage          = user32.NewProc("LoadImageW")
	trackMouseEvent    = user32.NewProc("TrackMouseEvent")
	systemParameters   = user32.NewProc("SystemParametersInfoW")
	getDpiForWindow    = user32.NewProc("GetDpiForWindow") // Windows 10 and later
	messageBox         = user32.NewProc("MessageBoxW")
	findWindow         = user32.NewProc("FindWindowW")
	setForeground      = user32.NewProc("SetForegroundWindow")
	setDIBitsToDevice  = gdi32.NewProc("SetDIBitsToDevice")
	setWindowAttribute = dwmapi.NewProc("DwmSetWindowAttribute")
	getModuleHandle    = kernel32.NewProc("GetModuleHandleW")
)

const (
	wmDestroy    = 0x0002
	wmPaint      = 0x000F
	wmEraseBkgnd = 0x0014
	wmSetCursor  = 0x0020
	wmKeyDown    = 0x0100
	wmMouseMove  = 0x0200
	wmLButtonUp  = 0x0202
	wmMouseLeave = 0x02A3
	wmDpiChanged = 0x02E0
	wmClose      = 0x0010
	wmRedraw     = 0x8001

	// Title bar, menu and minimise button, but no resizing
	windowStyle = 0x00C00000 | 0x00080000 | 0x00020000

	swpNoMoveOrder = 0x0004 | 0x0010 // keep z-order, don't activate
	className      = "SpaceCommanderLauncher"
	windowTitle    = "Space Commander"
)

type rect struct{ left, top, right, bottom int32 }

type wndClass struct {
	size, style                        uint32
	proc                               uintptr
	clsExtra, wndExtra                 int32
	instance, icon, cursor, background uintptr
	menu, name                         *uint16
	iconSmall                          uintptr
}

type message struct {
	window  uintptr
	id      uint32
	wparam  uintptr
	lparam  uintptr
	time    uint32
	x, y    int32
	private uint32
}

type paintStruct struct {
	dc       uintptr
	erase    int32
	area     rect
	restore  int32
	update   int32
	reserved [32]byte
}

type bitmapInfo struct {
	size                 uint32
	width, height        int32
	planes, bits         uint16
	compression, imgSize uint32
	xppm, yppm           int32
	used, important      uint32
	colors               [4]byte
}

type mouseTrack struct {
	size, flags uint32
	window      uintptr
	hoverTime   uint32
}

// Window is the launcher on screen. All of it runs on the main thread, apart
// from redraw.
type Window struct {
	app     *App
	handle  uintptr
	painter *Painter
	pixels  []byte
	hover   int
	focus   int // -1 until the keyboard is used
	inside  bool
	self    string // the launcher's own file
	busy    atomic.Bool
}

var window *Window

func wide(s string) *uint16 {
	p, _ := windows.UTF16PtrFromString(s)
	return p
}

func complain(text string) {
	messageBox.Call(0, uintptr(unsafe.Pointer(wide(text))), uintptr(unsafe.Pointer(wide(windowTitle))), 0x10)
}

func (w *Window) redraw() {
	postMessage.Call(w.handle, wmRedraw, 0, 0)
}

func (w *Window) scale() float64 {
	if getDpiForWindow.Find() == nil {
		if dpi, _, _ := getDpiForWindow.Call(w.handle); dpi > 0 {
			return float64(dpi) / 96
		}
	}
	return 1
}

// fit sizes the window so that the picture fills it, in the middle of the
// screen or where Windows suggests.
func (w *Window) fit(suggested *rect) {
	scale := w.scale()
	var work rect
	systemParameters.Call(0x30, 0, uintptr(unsafe.Pointer(&work)), 0)
	if high := float64(work.bottom-work.top) - 40; suggested == nil && high > 200 {
		scale = min(scale, high/height) // small laptop, large scale
	}
	w.painter = newPainter(scale)
	var outer, inner rect
	getWindowRect.Call(w.handle, uintptr(unsafe.Pointer(&outer)))
	getClientRect.Call(w.handle, uintptr(unsafe.Pointer(&inner)))
	size := w.painter.canvas.Bounds()
	wide := int32(size.Dx()) + outer.right - outer.left - inner.right
	high := int32(size.Dy()) + outer.bottom - outer.top - inner.bottom
	x, y := work.left+(work.right-work.left-wide)/2, work.top+(work.bottom-work.top-high)/2
	if suggested != nil {
		x, y = suggested.left, suggested.top
	}
	setWindowPos.Call(w.handle, 0, uintptr(x), uintptr(y), uintptr(wide), uintptr(high), swpNoMoveOrder)
}

func (w *Window) view() View {
	v := w.app.view()
	if w.focus >= len(v.Buttons) {
		w.focus = 0
	}
	v.Hover, v.Focus = w.hover, w.focus
	return v
}

func (w *Window) paint() {
	var ps paintStruct
	dc, _, _ := beginPaint.Call(w.handle, uintptr(unsafe.Pointer(&ps)))
	picture := w.painter.paint(w.view())
	if len(w.pixels) != len(picture.Pix) {
		w.pixels = make([]byte, len(picture.Pix))
	}
	for i := 0; i < len(picture.Pix); i += 4 {
		w.pixels[i], w.pixels[i+1], w.pixels[i+2] = picture.Pix[i+2], picture.Pix[i+1], picture.Pix[i]
	}
	size := picture.Bounds()
	info := bitmapInfo{size: 40, width: int32(size.Dx()), height: -int32(size.Dy()), planes: 1, bits: 32}
	setDIBitsToDevice.Call(dc, 0, 0, uintptr(size.Dx()), uintptr(size.Dy()), 0, 0, 0, uintptr(size.Dy()),
		uintptr(unsafe.Pointer(&w.pixels[0])), uintptr(unsafe.Pointer(&info)), 0)
	endPaint.Call(w.handle, uintptr(unsafe.Pointer(&ps)))
}

func (w *Window) press(b Button) {
	switch b.Do {
	case doInstall:
		go w.app.install()
	case doCheck:
		go w.look(true, true)
	case doCancel:
		w.app.stop()
	case doPlay:
		if err := play(w.app.store); err != nil {
			go w.look(false, false) // it may need installing again
			complain("The game could not be started.\n\n" + err.Error() + "\n\nIf your antivirus removed it, allow it there and install it again.")
			return
		}
		destroyWindow.Call(w.handle)
	}
}

func (w *Window) key(code uintptr) {
	buttons := w.app.view().Buttons
	switch code {
	case 0x09, 0x27, 0x25: // Tab, right, left
		if len(buttons) > 0 {
			step := 1
			if code == 0x25 {
				step = len(buttons) - 1
			}
			w.focus = (max(w.focus, 0) + step) % len(buttons)
			if len(buttons) == 1 {
				w.focus = 0
			}
			w.redraw()
		}
	case 0x0D, 0x20: // Enter, space
		if len(buttons) > 0 {
			if b := buttons[min(max(w.focus, 0), len(buttons)-1)]; b.Do != doCancel {
				w.press(b)
			}
		}
	case 0x1B:
		w.app.stop()
	}
}

func handle(hwnd, id, wparam, lparam uintptr) uintptr {
	w := window
	x, y := int(int16(lparam)), int(int16(lparam>>16))
	if w == nil || w.painter == nil {
		r, _, _ := defWindowProc.Call(hwnd, id, wparam, lparam)
		return r
	}
	switch id {
	case wmPaint:
		w.paint()
		return 0
	case wmEraseBkgnd:
		return 1
	case wmRedraw:
		invalidateRect.Call(hwnd, 0, 0)
		return 0
	case wmMouseMove:
		if !w.inside {
			w.inside = true
			track := mouseTrack{flags: 2, window: hwnd}
			track.size = uint32(unsafe.Sizeof(track))
			trackMouseEvent.Call(uintptr(unsafe.Pointer(&track)))
		}
		if at := w.painter.hit(w.app.view().Buttons, x, y); at != w.hover {
			w.hover = at
			invalidateRect.Call(hwnd, 0, 0)
		}
		return 0
	case wmMouseLeave:
		w.inside, w.hover = false, -1
		invalidateRect.Call(hwnd, 0, 0)
		return 0
	case wmSetCursor:
		if uint16(lparam) == 1 { // over the picture, not the frame
			shape := uintptr(32512)
			if w.hover >= 0 {
				shape = 32649
			}
			cursor, _, _ := loadCursor.Call(0, shape)
			setCursor.Call(cursor)
			return 1
		}
	case wmLButtonUp:
		buttons := w.app.view().Buttons
		if at := w.painter.hit(buttons, x, y); at >= 0 {
			w.focus = -1
			w.press(buttons[at])
		}
		return 0
	case wmKeyDown:
		if lparam&(1<<30) == 0 { // not a repeat from holding it down
			w.key(wparam)
		}
		return 0
	case wmDpiChanged:
		w.fit(*(**rect)(unsafe.Pointer(&lparam)))
		invalidateRect.Call(hwnd, 0, 0)
		return 0
	case wmClose:
		w.app.stop() // what was downloaded is kept for next time
		destroyWindow.Call(hwnd)
		return 0
	case wmDestroy:
		postQuitMessage.Call(0)
		return 0
	}
	r, _, _ := defWindowProc.Call(hwnd, id, wparam, lparam)
	return r
}

func play(s Store) error {
	cmd := exec.Command(s.exe())
	cmd.Dir = s.game()
	if err := cmd.Start(); err != nil {
		return err
	}
	return cmd.Process.Release()
}

// only makes sure one launcher runs at a time. After replacing itself, the new
// launcher waits for the old one to go.
func only(wait bool) bool {
	for tries := 0; ; tries++ {
		h, err := windows.CreateMutex(nil, false, wide(className))
		if err == nil {
			return true // held until the program ends
		}
		if h != 0 {
			windows.CloseHandle(h)
		}
		if !wait || tries > 50 {
			return false
		}
		time.Sleep(100 * time.Millisecond)
	}
}

// start tidies up after a launcher update and looks for new versions.
func (w *Window) start(updated bool) {
	if w.self != "" {
		for i := 0; i < 20 && os.Remove(w.self+".old") != nil && updated; i++ {
			time.Sleep(100 * time.Millisecond)
		}
	}
	// A launcher that has just replaced itself must not do so again by itself,
	// whatever version.json says
	w.look(!updated, false)
}

// look looks for a new game, and for a new launcher too if replace is set.
// When the player asked, the search stays on screen long enough to be seen.
func (w *Window) look(replace, asked bool) {
	if !w.busy.CompareAndSwap(false, true) {
		return
	}
	defer w.busy.Store(false)
	ctx, self := context.Background(), w.self
	least := time.Duration(0)
	if asked {
		least = 600 * time.Millisecond
	}
	m := w.app.check(ctx, least)
	if m == nil || m.Launcher == nil || !replace || self == "" || !newer(m.Launcher.Version, version) {
		return
	}
	w.app.mu.Lock()
	free := w.app.phase == ready
	if free {
		w.app.phase = launcherUpdate
	}
	w.app.mu.Unlock()
	if !free {
		return // the player was quicker: next time
	}
	w.redraw()
	limited, cancel := context.WithTimeout(ctx, time.Minute)
	defer cancel()
	if replaceSelf(limited, m.Launcher, self) == nil && exec.Command(self, "--updated").Start() == nil {
		postMessage.Call(w.handle, wmClose, 0, 0)
		return
	}
	w.app.set(func() { w.app.phase = ready }) // carry on with this one
}

func main() {
	runtime.LockOSThread()
	updated := len(os.Args) > 1 && os.Args[1] == "--updated"
	if !only(updated) {
		if other, _, _ := findWindow.Call(uintptr(unsafe.Pointer(wide(className))), 0); other != 0 {
			showWindow.Call(other, 9)
			setForeground.Call(other)
		}
		return
	}
	local, err := os.UserCacheDir() // %LocalAppData%
	if err != nil {
		complain("Windows did not say where programs may keep their files.\n\n" + err.Error())
		return
	}
	self, _ := os.Executable()
	app := &App{store: Store{filepath.Join(local, "SpaceCommander")}, changed: func() {}}
	window = &Window{app: app, hover: -1, focus: -1, self: self}

	instance, _, _ := getModuleHandle.Call(0)
	icon := func(size uintptr) uintptr {
		h, _, _ := loadImage.Call(instance, 1, 1, size, size, 0)
		return h
	}
	arrow, _, _ := loadCursor.Call(0, 32512)
	class := wndClass{proc: syscall.NewCallback(handle), instance: instance, cursor: arrow,
		icon: icon(32), iconSmall: icon(16), name: wide(className)}
	class.size = uint32(unsafe.Sizeof(class))
	registerClass.Call(uintptr(unsafe.Pointer(&class)))
	hwnd, _, err := createWindow.Call(0, uintptr(unsafe.Pointer(wide(className))), uintptr(unsafe.Pointer(wide(windowTitle))),
		windowStyle, 100, 100, width, height, 0, 0, instance, 0)
	if hwnd == 0 {
		complain("The window could not be opened.\n\n" + err.Error())
		return
	}
	window.handle = hwnd
	yes := int32(1)
	if setWindowAttribute.Find() == nil {
		setWindowAttribute.Call(hwnd, 20, uintptr(unsafe.Pointer(&yes)), 4) // dark title bar
	}
	window.fit(nil)
	app.changed = window.redraw
	app.have = app.store.installed()
	showWindow.Call(hwnd, 5)
	setForeground.Call(hwnd)
	go window.start(updated)

	var msg message
	for {
		r, _, _ := getMessage.Call(uintptr(unsafe.Pointer(&msg)), 0, 0, 0)
		if int32(r) <= 0 {
			break
		}
		translateMessage.Call(uintptr(unsafe.Pointer(&msg)))
		dispatchMessage.Call(uintptr(unsafe.Pointer(&msg)))
	}
	runtime.KeepAlive(versionMark)
}
