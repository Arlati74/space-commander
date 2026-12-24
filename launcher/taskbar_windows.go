package main

import (
	"syscall"
	"unsafe"

	"golang.org/x/sys/windows"
)

var coCreateInstance = windows.NewLazySystemDLL("ole32.dll").NewProc("CoCreateInstance")

// Taskbar shows progress on the launcher's button in the taskbar. It belongs to
// the thread that made it.
type Taskbar struct {
	window      uintptr
	list        *struct{ methods *[11]uintptr } // ITaskbarList3
	done, total int64
}

func newTaskbar(window uintptr) *Taskbar {
	t := &Taskbar{window: window}
	windows.CoInitializeEx(0, windows.COINIT_APARTMENTTHREADED)
	class := windows.GUID{Data1: 0x56FDF344, Data2: 0xFD6D, Data3: 0x11d0, Data4: [8]byte{0x95, 0x8A, 0x00, 0x60, 0x97, 0xC9, 0xA0, 0x90}}
	kind := windows.GUID{Data1: 0xea1afb91, Data2: 0x9e28, Data3: 0x4b86, Data4: [8]byte{0x90, 0xe9, 0x9e, 0x9f, 0x8a, 0x5e, 0xef, 0xaf}}
	r, _, _ := coCreateInstance.Call(uintptr(unsafe.Pointer(&class)), 0, 1, uintptr(unsafe.Pointer(&kind)), uintptr(unsafe.Pointer(&t.list)))
	if r != 0 || t.list == nil {
		t.list = nil
		return t
	}
	syscall.SyscallN(t.list.methods[3], uintptr(unsafe.Pointer(t.list))) // HrInit
	return t
}

func (t *Taskbar) show(done, total int64) {
	if t.list == nil || done == t.done && total == t.total {
		return
	}
	self := uintptr(unsafe.Pointer(t.list))
	switch {
	case total == 0:
		syscall.SyscallN(t.list.methods[10], self, t.window, 0) // SetProgressState: none
	default:
		syscall.SyscallN(t.list.methods[9], self, t.window, uintptr(done), uintptr(total)) // SetProgressValue
	}
	t.done, t.total = done, total
}
