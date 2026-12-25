package main

import (
	"context"
	"math"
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
	validateRect       = user32.NewProc("ValidateRect")
	getDC              = user32.NewProc("GetDC")
	releaseDC          = user32.NewProc("ReleaseDC")
	getCursorPos       = user32.NewProc("GetCursorPos")
	screenToClient     = user32.NewProc("ScreenToClient")
	setCapture         = user32.NewProc("SetCapture")
	releaseCapture     = user32.NewProc("ReleaseCapture")
	isIconic           = user32.NewProc("IsIconic")
	getForeground      = user32.NewProc("GetForegroundWindow")
	flashWindow        = user32.NewProc("FlashWindowEx")
	enumWindows        = user32.NewProc("EnumWindows")
	isWindowVisible    = user32.NewProc("IsWindowVisible")
	getWindowThread    = user32.NewProc("GetWindowThreadProcessId")
	allowForeground    = user32.NewProc("AllowSetForegroundWindow")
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
	extendFrame        = dwmapi.NewProc("DwmExtendFrameIntoClientArea")
	getModuleHandle    = kernel32.NewProc("GetModuleHandleW")
)

const (
	wmDestroy       = 0x0002
	wmClose         = 0x0010
	wmPaint         = 0x000F
	wmEraseBkgnd    = 0x0014
	wmSetCursor     = 0x0020
	wmNcCalcSize    = 0x0083
	wmNcHitTest     = 0x0084
	wmNcActivate    = 0x0086
	wmKeyDown       = 0x0100
	wmMouseMove     = 0x0200
	wmLButtonDown   = 0x0201
	wmLButtonUp     = 0x0202
	wmMouseWheel    = 0x020A
	wmCaptureChange = 0x0215
	wmMouseLeave    = 0x02A3
	wmDpiChanged    = 0x02E0
	wmShow          = 0x8001 // from the drawing thread: there is something to see
	wmGone          = 0x8002 // and this: it has stopped

	// A title bar and a minimise button as far as Windows is concerned, which
	// brings the shadow and the usual animations. handle hides the bar.
	windowStyle = 0x00C00000 | 0x00080000 | 0x00020000

	swpNoMoveOrder = 0x0004 | 0x0010 | 0x0020 // keep z-order, don't activate, new frame
	className      = "SpaceCommanderLauncher"
	windowTitle    = "Space Commander"
)

type point struct{ x, y int32 }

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

type flash struct {
	size           uint32
	window         uintptr
	flags          uint32
	count, timeout uint32
}

// Window is the launcher on screen. Messages from Windows are handled on the
// main thread, and a thread of its own draws, so that nothing makes it stutter.
type Window struct {
	app    *App
	stage  *Stage
	handle uintptr
	self   string // the launcher's own file
	busy   atomic.Bool
	inside bool

	rescaled atomic.Bool // the pictures no longer fit the screen
	stop     atomic.Bool
	drawn    chan struct{} // closed when the drawing thread is done
}

var window *Window

func wide(s string) *uint16 {
	p, _ := windows.UTF16PtrFromString(s)
	return p
}

func complain(text string) {
	messageBox.Call(0, uintptr(unsafe.Pointer(wide(text))), uintptr(unsafe.Pointer(wide(windowTitle))), 0x10)
}

func (w *Window) changed() {
	w.stage.show(w.app.view())
}

func screenScale(window uintptr) float64 {
	if getDpiForWindow.Find() == nil {
		if dpi, _, _ := getDpiForWindow.Call(window); dpi > 0 {
			return float64(dpi) / 96
		}
	}
	return 1
}

// workArea is the screen without the taskbar.
func workArea() (r rect) {
	systemParameters.Call(0x30, 0, uintptr(unsafe.Pointer(&r)), 0)
	return r
}

// fitting is the scale for a window that also has room on a small laptop.
func fitting(window uintptr) float64 {
	scale, work := screenScale(window), workArea()
	if high, across := float64(work.bottom-work.top)-24, float64(work.right-work.left)-24; high > 200 && across > 200 {
		scale = min(scale, high/height, across/width)
	}
	return scale
}

// fit gives the window its size, in the middle of the screen or where Windows
// suggests.
func (w *Window) fit(suggested *rect) {
	wide, high := w.stage.size()
	work := workArea()
	x, y := (work.left+work.right-int32(wide))/2, (work.top+work.bottom-int32(high))/2
	if suggested != nil {
		x, y = suggested.left, suggested.top
	}
	setWindowPos.Call(w.handle, 0, uintptr(x), uintptr(y), uintptr(wide), uintptr(high), swpNoMoveOrder)
}

// blit draws without the graphics card.
type blit struct {
	Soft
	window uintptr
	pixels []byte
}

func (b *blit) draw(ops []Op, w, h int) {
	b.Soft.draw(ops, w, h)
	if len(b.pixels) != len(b.out.Pix) {
		b.pixels = make([]byte, len(b.out.Pix))
	}
	for i := 0; i+3 < len(b.pixels); i += 4 {
		b.pixels[i], b.pixels[i+1], b.pixels[i+2], b.pixels[i+3] = b.out.Pix[i+2], b.out.Pix[i+1], b.out.Pix[i], 255
	}
	info := bitmapInfo{size: 40, width: int32(w), height: -int32(h), planes: 1, bits: 32}
	dc, _, _ := getDC.Call(b.window)
	setDIBitsToDevice.Call(dc, 0, 0, uintptr(w), uintptr(h), 0, 0, 0, uintptr(h),
		uintptr(unsafe.Pointer(&b.pixels[0])), uintptr(unsafe.Pointer(&info)), 0)
	releaseDC.Call(b.window, dc)
}

// cardWorks tries the graphics card on a window nobody sees, because a window
// that was once set up for it can't go back.
func cardWorks(instance uintptr) bool {
	test, _, _ := createWindow.Call(0, uintptr(unsafe.Pointer(wide("STATIC"))), 0, 0, 0, 0, 16, 16, 0, 0, instance, 0)
	if test == 0 {
		return false
	}
	defer destroyWindow.Call(test)
	g, err := newGL(test)
	if err != nil {
		return false
	}
	g.close()
	return true
}

// paint draws frames until the window closes.
func (w *Window) paint(instance uintptr, soft bool, shown func()) {
	runtime.LockOSThread()
	defer close(w.drawn)
	// If the driver takes the launcher down, the next start does without it
	trying := filepath.Join(w.app.store.Root, "graphics.try")
	if _, err := os.Stat(trying); err == nil {
		soft = true
		os.Remove(trying)
	}
	var r Renderer
	pause := time.Second / 30
	if !soft {
		os.MkdirAll(w.app.store.Root, 0o755)
		os.WriteFile(trying, nil, 0o644)
		if cardWorks(instance) {
			if g, err := newGL(w.handle); err == nil {
				r, pause = g, time.Second/144
			}
		}
	}
	if r == nil {
		os.Remove(trying)
		r = &blit{window: w.handle}
	}
	defer r.close()
	bar := newTaskbar(w.handle)
	began, frames := time.Now(), 0
	for !w.stop.Load() {
		start := time.Now()
		if hidden, _, _ := isIconic.Call(w.handle); hidden != 0 {
			time.Sleep(100 * time.Millisecond)
			continue
		}
		if w.rescaled.Swap(false) {
			r.forget()
			go w.stage.loadScenes(func() {})
		}
		w.aim()
		ops := w.stage.frame(time.Since(began).Seconds())
		wide, high := w.stage.size()
		r.draw(ops, wide, high)
		bar.show(w.stage.loading())
		if frames++; frames == 2 {
			shown()
		} else if frames == 90 {
			os.Remove(trying)
		}
		least := pause
		if front, _, _ := getForeground.Call(); front != w.handle {
			least = max(least, time.Second/30) // easy on a game in front of it
		}
		if spare := least - time.Since(start); spare > 0 {
			time.Sleep(spare)
		}
	}
	os.Remove(trying)
}

// aim tells the stage where the pointer is, also when it is beside the window.
func (w *Window) aim() {
	var p point
	getCursorPos.Call(uintptr(unsafe.Pointer(&p)))
	screenToClient.Call(w.handle, uintptr(unsafe.Pointer(&p)))
	s := w.stage
	s.mu.Lock()
	defer s.mu.Unlock()
	wide, high := s.size()
	s.mouseX = math.Tanh((float64(p.x)/float64(wide) - 0.5) * 2)
	s.mouseY = math.Tanh((float64(p.y)/float64(high) - 0.5) * 2)
}

func (w *Window) do(what action) {
	switch what {
	case doInstall:
		go func() {
			w.app.install()
			w.call()
		}()
	case doCheck:
		go w.look(true, true)
	case doCancel:
		w.app.stop()
	case doPlay:
		go w.play()
	}
}

// call blinks in the taskbar when something is done and the player is elsewhere.
func (w *Window) call() {
	if front, _, _ := getForeground.Call(); front != w.handle {
		f := flash{window: w.handle, flags: 2 | 12, count: 3}
		f.size = uint32(unsafe.Sizeof(f))
		flashWindow.Call(uintptr(unsafe.Pointer(&f)))
	}
}

// play starts the game while the ships fly off, and goes once it is on screen.
func (w *Window) play() {
	if !w.busy.CompareAndSwap(false, true) {
		return
	}
	least := time.Duration(w.stage.play() * float64(time.Second))
	began := time.Now()
	allowForeground.Call(^uintptr(0))
	cmd, err := play(w.app.store)
	if err != nil {
		w.stage.back()
		w.busy.Store(false)
		w.look(false, false) // it may need installing again
		w.complain("The game could not be started.\n\n" + err.Error() + "\n\nIf your antivirus removed it, allow it there and install it again.")
		return
	}
	gone := make(chan struct{})
	go func() { cmd.Wait(); close(gone) }()
	for time.Since(began) < 25*time.Second && !hasWindow(uint32(cmd.Process.Pid)) {
		select {
		case <-gone:
			if time.Since(began) < 5*time.Second && !cmd.ProcessState.Success() {
				w.stage.back()
				w.busy.Store(false)
				w.complain("The game closed right after it started (" + cmd.ProcessState.String() + ").\n\nTry once more. If it keeps happening, updating your graphics driver may help.")
				return
			}
			began = began.Add(-time.Hour)
		case <-time.After(100 * time.Millisecond):
		}
	}
	time.Sleep(least - time.Since(began))
	postMessage.Call(w.handle, wmClose, 0, 0)
}

var findPid uint32
var findCallback = syscall.NewCallback(func(hwnd, found uintptr) uintptr {
	var pid uint32
	getWindowThread.Call(hwnd, uintptr(unsafe.Pointer(&pid)))
	if seen, _, _ := isWindowVisible.Call(hwnd); seen != 0 && pid == findPid {
		findPid = 0
		return 0
	}
	return 1
})

// hasWindow tells whether a program shows a window yet. Only play uses it.
func hasWindow(pid uint32) bool {
	findPid = pid
	enumWindows.Call(findCallback, 0)
	return findPid == 0
}

func (w *Window) complain(text string) {
	messageBox.Call(w.handle, uintptr(unsafe.Pointer(wide(text))), uintptr(unsafe.Pointer(wide(windowTitle))), 0x10)
}

// press acts on what was clicked.
func (w *Window) press(at int) {
	switch {
	case at == closing:
		postMessage.Call(w.handle, wmClose, 0, 0)
	case at == minimise:
		showWindow.Call(w.handle, 6)
	case at <= firstScene:
		w.stage.turnTo(firstScene - at)
	case at >= 0:
		if buttons := w.app.view().Buttons; at < len(buttons) {
			w.do(buttons[at].Do)
		}
	}
}

func (w *Window) key(code uintptr) {
	s := w.stage
	s.mu.Lock()
	buttons := s.view.Buttons
	act := none
	switch code {
	case 0x09, 0x27, 0x25: // Tab, right, left
		if n := len(buttons); n > 0 {
			step := 1
			if code == 0x25 {
				step = n - 1
			}
			if s.focus == nothing {
				s.focus = 0
			} else {
				s.focus = (s.focus + step) % n
			}
		}
	case 0x26: // up
		s.scrollTo -= 60
	case 0x28: // down
		s.scrollTo += 60
	case 0x0D, 0x20: // Enter, space
		if len(buttons) > 0 && s.launched == 0 {
			if b := buttons[max(s.focus, 0)]; b.Do != doCancel || s.focus >= 0 {
				act = b.Do
			}
		}
	case 0x1B:
		act = doCancel
	}
	s.mu.Unlock()
	w.do(act)
}

func (w *Window) point(at int) {
	w.stage.mu.Lock()
	defer w.stage.mu.Unlock()
	w.stage.hover = at
}

func handle(hwnd, id, wparam, lparam uintptr) uintptr {
	w := window
	x, y := int(int16(lparam)), int(int16(lparam>>16))
	pass := func() uintptr {
		r, _, _ := defWindowProc.Call(hwnd, id, wparam, lparam)
		return r
	}
	switch id {
	case wmNcCalcSize:
		if wparam != 0 {
			return 0 // the picture covers the title bar too
		}
	case wmNcActivate:
		r, _, _ := defWindowProc.Call(hwnd, id, wparam, ^uintptr(0)) // without drawing the bar
		return r
	case wmEraseBkgnd:
		return 1
	case wmPaint:
		validateRect.Call(hwnd, 0) // the drawing thread is always at it
		return 0
	}
	if w == nil || w.handle != hwnd {
		return pass()
	}
	switch id {
	case wmNcHitTest:
		p := point{int32(x), int32(y)}
		screenToClient.Call(hwnd, uintptr(unsafe.Pointer(&p)))
		if w.stage.under(int(p.x), int(p.y)) == nothing {
			return 2 // like a title bar: drags the window
		}
		return 1
	case wmMouseMove:
		if !w.inside {
			w.inside = true
			track := mouseTrack{flags: 2, window: hwnd}
			track.size = uint32(unsafe.Sizeof(track))
			trackMouseEvent.Call(uintptr(unsafe.Pointer(&track)))
		}
		w.point(w.stage.under(x, y))
		return 0
	case wmMouseLeave:
		w.inside = false
		w.point(nothing)
		return 0
	case wmMouseWheel:
		w.stage.wheel(-float64(int16(wparam>>16)) / 120 * 66)
		return 0
	case wmSetCursor:
		if uint16(lparam) == 1 || uint16(lparam) == 2 {
			shape := uintptr(32512)
			if uint16(lparam) == 1 {
				shape = 32649 // a hand over what can be pressed
			}
			cursor, _, _ := loadCursor.Call(0, shape)
			setCursor.Call(cursor)
			return 1
		}
	case wmLButtonDown:
		setCapture.Call(hwnd)
		at := w.stage.under(x, y)
		w.stage.mu.Lock()
		w.stage.pressed, w.stage.focus = at, nothing
		w.stage.mu.Unlock()
		return 0
	case wmLButtonUp:
		at := w.stage.under(x, y)
		w.stage.mu.Lock()
		same := at == w.stage.pressed
		w.stage.pressed = nothing
		w.stage.mu.Unlock()
		releaseCapture.Call()
		if same && at != nothing {
			w.press(at)
		}
		return 0
	case wmCaptureChange:
		w.stage.mu.Lock()
		w.stage.pressed = nothing
		w.stage.mu.Unlock()
		return 0
	case wmKeyDown:
		if lparam&(1<<30) == 0 { // not a repeat from holding it down
			w.key(wparam)
		}
		return 0
	case wmDpiChanged:
		w.stage.resize(fitting(hwnd))
		w.fit(*(**rect)(unsafe.Pointer(&lparam)))
		w.rescaled.Store(true)
		return 0
	case wmShow:
		showWindow.Call(hwnd, 5)
		setForeground.Call(hwnd)
		return 0
	case wmClose:
		w.app.stop() // what was downloaded is kept for next time
		if !w.stop.Swap(true) {
			showWindow.Call(hwnd, 0)
			// The drawing thread must finish first, and may need this one for it
			go func() {
				select {
				case <-w.drawn:
				case <-time.After(time.Second):
				}
				postMessage.Call(hwnd, wmGone, 0, 0)
			}()
		}
		return 0
	case wmGone:
		destroyWindow.Call(hwnd)
		return 0
	case wmDestroy:
		postQuitMessage.Call(0)
		return 0
	}
	return pass()
}

func play(s Store) (*exec.Cmd, error) {
	cmd := exec.Command(s.exe())
	cmd.Dir = s.game()
	return cmd, cmd.Start()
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
	w.changed()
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
	updated, soft := false, false
	for _, arg := range os.Args[1:] {
		updated = updated || arg == "--updated"
		soft = soft || arg == "--no-graphics-card"
	}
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
	app.have = app.store.installed()

	instance, _, _ := getModuleHandle.Call(0)
	icon := func(size uintptr) uintptr {
		h, _, _ := loadImage.Call(instance, 1, 1, size, size, 0)
		return h
	}
	arrow, _, _ := loadCursor.Call(0, 32512)
	class := wndClass{proc: syscall.NewCallback(handle), instance: instance, cursor: arrow, style: 0x20, // a drawing context of its own
		icon: icon(32), iconSmall: icon(16), name: wide(className)}
	class.size = uint32(unsafe.Sizeof(class))
	registerClass.Call(uintptr(unsafe.Pointer(&class)))
	hwnd, _, err := createWindow.Call(0, uintptr(unsafe.Pointer(wide(className))), uintptr(unsafe.Pointer(wide(windowTitle))),
		windowStyle, 100, 100, width, height, 0, 0, instance, 0)
	if hwnd == 0 {
		complain("The window could not be opened.\n\n" + err.Error())
		return
	}
	if setWindowAttribute.Find() == nil {
		yes, round := int32(1), int32(2)
		setWindowAttribute.Call(hwnd, 20, uintptr(unsafe.Pointer(&yes)), 4)   // dark
		setWindowAttribute.Call(hwnd, 33, uintptr(unsafe.Pointer(&round)), 4) // round corners, from Windows 11
		shadow := [4]int32{0, 0, 1, 0}
		extendFrame.Call(hwnd, uintptr(unsafe.Pointer(&shadow)))
	}
	w := &Window{app: app, handle: hwnd, self: self, drawn: make(chan struct{})}
	w.stage = newStage(fitting(hwnd))
	moves := int32(1)
	systemParameters.Call(0x1042, 0, uintptr(unsafe.Pointer(&moves)), 0)
	w.stage.still = moves == 0
	window = w
	app.changed = w.changed
	w.changed()
	w.fit(nil)
	first := make(chan struct{})
	go w.stage.loadScenes(func() {
		if first != nil {
			close(first)
			first = nil
		}
	})
	select { // open with the picture there, unless it takes long
	case <-first:
	case <-time.After(3 * time.Second):
	}
	go w.paint(instance, soft, func() {
		postMessage.Call(hwnd, wmShow, 0, 0)
	})
	go w.start(updated)
	go w.stage.watch(context.Background(), func() bool {
		hidden, _, _ := isIconic.Call(hwnd)
		front, _, _ := getForeground.Call()
		return hidden == 0 && front == hwnd
	})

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
