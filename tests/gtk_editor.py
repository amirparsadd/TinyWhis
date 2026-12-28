"""Disposable editor on the isolated Linux runner."""

import gi

gi.require_version("Gtk", "3.0")
from gi.repository import Gtk  # noqa: E402

window = Gtk.Window(title="TinyWhis test editor")
field = Gtk.Entry()
field.get_accessible().set_name("TinyWhis test input")
window.add(field)
window.show_all()
window.present()
field.grab_focus()
Gtk.main()
