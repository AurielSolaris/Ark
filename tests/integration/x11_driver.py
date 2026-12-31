"""Send X11 events to the test's own Ark window without moving the pointer."""

import ctypes as C
from ctypes.util import find_library


Window = C.c_ulong
Display = C.c_void_p


class Button(C.Structure):
    _fields_ = [
        ("type", C.c_int), ("serial", C.c_ulong), ("send_event", C.c_int),
        ("display", Display), ("window", Window), ("root", Window), ("subwindow", Window),
        ("time", C.c_ulong), ("x", C.c_int), ("y", C.c_int),
        ("x_root", C.c_int), ("y_root", C.c_int), ("state", C.c_uint),
        ("button", C.c_uint), ("same_screen", C.c_int),
    ]


class ClientMessage(C.Structure):
    _fields_ = [
        ("type", C.c_int), ("serial", C.c_ulong), ("send_event", C.c_int),
        ("display", Display), ("window", Window), ("message_type", C.c_ulong),
        ("format", C.c_int), ("data", C.c_long * 5),
    ]


class Event(C.Union):
    _fields_ = [("button", Button), ("message", ClientMessage), ("pad", C.c_long * 24)]


class X11:
    def __enter__(self):
        self.x11 = C.CDLL(find_library("X11") or "libX11.so.6")
        self.bind("XOpenDisplay", Display, C.c_char_p)
        self.bind("XDefaultRootWindow", Window, Display)
        self.bind("XCloseDisplay", C.c_int, Display)
        self.bind("XFree", C.c_int, C.c_void_p)
        self.bind("XQueryTree", C.c_int, Display, Window, C.POINTER(Window),
                  C.POINTER(Window), C.POINTER(C.POINTER(Window)), C.POINTER(C.c_uint))
        self.bind("XFetchName", C.c_int, Display, Window, C.POINTER(C.c_char_p))
        self.bind("XInternAtom", C.c_ulong, Display, C.c_char_p, C.c_int)
        self.bind("XSendEvent", C.c_int, Display, Window, C.c_int, C.c_long, C.POINTER(Event))
        self.bind("XFlush", C.c_int, Display)
        self.bind("XGetGeometry", C.c_int, Display, Window, C.POINTER(Window),
                  C.POINTER(C.c_int), C.POINTER(C.c_int), *[C.POINTER(C.c_uint)] * 4)
        self.bind("XGetImage", C.c_void_p, Display, Window, C.c_int, C.c_int, C.c_uint, C.c_uint,
                  C.c_ulong, C.c_int)
        self.bind("XGetPixel", C.c_ulong, C.c_void_p, C.c_int, C.c_int)
        self.bind("XDestroyImage", C.c_int, C.c_void_p)
        self.bind("XResizeWindow", C.c_int, Display, Window, C.c_uint, C.c_uint)
        self.bind("XStringToKeysym", C.c_ulong, C.c_char_p)
        self.bind("XKeysymToKeycode", C.c_ubyte, Display, C.c_ulong)
        self.display = self.x11.XOpenDisplay(None)
        if not self.display:
            raise RuntimeError("X11 display unavailable")
        self.root = self.x11.XDefaultRootWindow(self.display)
        return self

    def __exit__(self, *_):
        self.x11.XCloseDisplay(self.display)

    def bind(self, name, result, *arguments):
        function = getattr(self.x11, name)
        function.restype = result
        function.argtypes = arguments

    def windows(self, title=b"Ark"):
        return set(self._windows(self.root, title))

    def _windows(self, window, title):
        root, parent, count = Window(), Window(), C.c_uint()
        children = C.POINTER(Window)()
        if not self.x11.XQueryTree(self.display, window, C.byref(root), C.byref(parent),
                                   C.byref(children), C.byref(count)):
            return
        try:
            for index in range(count.value):
                child = children[index]
                name = C.c_char_p()
                if self.x11.XFetchName(self.display, child, C.byref(name)):
                    try:
                        if name.value == title:
                            yield child
                    finally:
                        self.x11.XFree(name)
                yield from self._windows(child, title)
        finally:
            if children:
                self.x11.XFree(children)

    def click(self, window, x, y):
        event = Event(button=Button(type=5, display=self.display, window=window, root=self.root,
                                    x=x, y=y, button=1, same_screen=1))
        self.send(window, 1 << 3, event)

    def key(self, window, name):
        keysym = self.x11.XStringToKeysym(name.encode())
        keycode = self.x11.XKeysymToKeycode(self.display, keysym)
        if not keycode:
            raise RuntimeError(f"unknown X11 key {name}")
        event = Event(button=Button(type=2, display=self.display, window=window, root=self.root,
                                    button=keycode, same_screen=1))
        self.send(window, 1, event)

    def size(self, window):
        root, x, y = Window(), C.c_int(), C.c_int()
        width, height, border, depth = (C.c_uint() for _ in range(4))
        result = self.x11.XGetGeometry(self.display, window, C.byref(root), C.byref(x), C.byref(y),
                                       C.byref(width), C.byref(height), C.byref(border), C.byref(depth))
        if not result:
            raise RuntimeError("could not read X11 window geometry")
        return width.value, height.value

    def resize(self, window, width, height):
        self.x11.XResizeWindow(self.display, window, width, height)
        self.x11.XFlush(self.display)

    def pixel(self, window, x, y):
        image = self.x11.XGetImage(self.display, window, x, y, 1, 1, 0xFFFFFFFF, 2)
        if not image:
            raise RuntimeError("could not read pixel from Ark window")
        try:
            return self.x11.XGetPixel(image, 0, 0) & 0xFFFFFF
        finally:
            self.x11.XDestroyImage(image)

    def close(self, window):
        protocols = self.x11.XInternAtom(self.display, b"WM_PROTOCOLS", 0)
        delete = self.x11.XInternAtom(self.display, b"WM_DELETE_WINDOW", 0)
        message = ClientMessage(type=33, display=self.display, window=window,
                                message_type=protocols, format=32)
        message.data[0] = delete
        self.send(window, 0, Event(message=message))

    def send(self, window, mask, event):
        if not self.x11.XSendEvent(self.display, window, 0, mask, C.byref(event)):
            raise RuntimeError("could not send X11 event")
        self.x11.XFlush(self.display)
