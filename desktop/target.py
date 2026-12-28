"""Focus identity and native text delivery. Never move focus or send Return."""

import os


def matches_insertion(now, target, text):
    def normalized(value):
        return value.replace("\r\n", "\n")

    return (
        not now[3]
        and normalized(now[2]) == normalized(target[2] + text)
        and normalized(now[4]) == normalized(target[4])
    )


if os.name == "nt":
    import ctypes
    import time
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
        pattern = c.GetTextPattern()
        if not pattern:
            return None
        ranges = pattern.GetSelection()
        if len(ranges) != 1:
            return None
        selection = ranges[0]
        before = pattern.DocumentRange.Clone()
        after = pattern.DocumentRange.Clone()
        endpoint = ui.TextPatternRangeEndpoint
        if not before.MoveEndpointByRange(endpoint.End, selection, endpoint.Start, 0):
            return None
        if not after.MoveEndpointByRange(endpoint.Start, selection, endpoint.End, 0):
            return None
        return (
            c.ProcessId,
            tuple(c.GetRuntimeId()),
            before.GetText(),
            selection.GetText(),
            after.GetText(),
        )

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
        if target != focused():
            return False
        sent = ctypes.windll.user32.SendInput(len(events), events, ctypes.sizeof(Input))
        if sent != len(events):
            return False
        for _ in range(12):
            time.sleep(0.025)
            now = focused()
            if not now or target[:2] != now[:2]:
                return False
            if matches_insertion(now, target, text):
                return True
        return False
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
