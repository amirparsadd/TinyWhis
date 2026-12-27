"""Focus identity and native text delivery. Never move focus or send Return."""

import os

if os.name == "nt":
    import ctypes
    from ctypes import wintypes as w

    import uiautomation as ui

    def focused():
        c = ui.GetFocusedControl()
        if c is None or c.IsPassword or not c.IsEnabled or not c.HasKeyboardFocus:
            return None
        if c.ControlType not in (
            ui.ControlType.EditControl,
            ui.ControlType.DocumentControl,
        ):
            return None
        return (c.ProcessId, tuple(c.GetRuntimeId()))

    def insert(target, text):
        if not target or target != focused():
            return False

        # INPUT's union must be aligned and sized for MOUSEINPUT even for keyboard events.
        class Key(ctypes.Structure):
            _fields_ = [
                ("vk", w.WORD),
                ("scan", w.WORD),
                ("flags", w.DWORD),
                ("time", w.DWORD),
                ("extra", ctypes.c_size_t),
            ]

        class Mouse(ctypes.Structure):
            _fields_ = [
                ("x", w.LONG),
                ("y", w.LONG),
                ("data", w.DWORD),
                ("flags", w.DWORD),
                ("time", w.DWORD),
                ("extra", ctypes.c_size_t),
            ]

        class Payload(ctypes.Union):
            _fields_ = [("key", Key), ("mouse", Mouse)]

        class Input(ctypes.Structure):
            _fields_ = [("kind", w.DWORD), ("event", Payload)]

        raw = text.encode("utf-16-le")
        units = (w.WORD * (len(raw) // 2)).from_buffer_copy(raw)
        events = (Input * (2 * len(units)))(
            *(Input(1, Payload(key=Key(0, c, f, 0, 0))) for c in units for f in (4, 6))
        )
        return ctypes.windll.user32.SendInput(
            len(events), events, ctypes.sizeof(Input)
        ) == len(events)
else:
    import pyatspi as at

    def focused():
        def visit(item, depth):
            if depth > 20:
                return None
            state = item.getState()
            if state.contains(at.STATE_FOCUSED):
                if item.getRole() == at.ROLE_PASSWORD_TEXT or not state.contains(
                    at.STATE_EDITABLE
                ):
                    return None
                text = item.queryText()
                if text.getNSelections() or text.caretOffset < 0:
                    return None
                return item, text.caretOffset
            for child in item:
                if child is not None:
                    found = visit(child, depth + 1)
                    if found:
                        return found

        for app in at.Registry.getDesktop(0):
            for window in app:
                if window.getState().contains(at.STATE_ACTIVE):
                    return visit(window, 0)
        return None

    def insert(target, text):
        if not target or target != focused():
            return False
        node, pos = target
        if pos < 0 or node.queryText().getNSelections():
            return False
        return node.queryEditableText().insertText(pos, text, len(text.encode()))
