#!/usr/bin/env python3
"""Botones de los audífonos Bluetooth (AVRCP): un solo reproductor anunciado a BlueZ, el activo del shell.

Los audífonos mandan play o pausa según el estado del reproductor que el equipo les anuncia; sin ninguno, después del
primer toque dejan de mandar el botón. mpris-proxy anunciaba todos los reproductores y los audífonos usaban el primero
(el navegador, aunque sonara Glassy). Este anuncia uno solo, con el estado que le pasa services/Media.qml:

  stdin   una línea por cambio: "Playing|Paused|Stopped<TAB>título<TAB>artista"
  stdout  lo que pidieron los audífonos: playPause | next | previous (Media.qml lo hace con su reproductor activo)

Termina cuando se cierra stdin (el shell se cerró o se recargó).
"""
import sys

import gi
gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib

PATH = "/org/shell/bluetooth/player"
IFACE = "org.mpris.MediaPlayer2.Player"
XML = f"""<node><interface name="{IFACE}">
  <method name="Play"/><method name="Pause"/><method name="PlayPause"/><method name="Stop"/>
  <method name="Next"/><method name="Previous"/>
  <property name="PlaybackStatus" type="s" access="read"/><property name="Metadata" type="a{{sv}}" access="read"/>
  <property name="Position" type="x" access="read"/><property name="CanControl" type="b" access="read"/>
  <property name="CanPlay" type="b" access="read"/><property name="CanPause" type="b" access="read"/>
  <property name="CanGoNext" type="b" access="read"/><property name="CanGoPrevious" type="b" access="read"/>
</interface></node>"""

state = {"status": "Stopped", "title": "", "artist": ""}
registered = set()
bus = Gio.bus_get_sync(Gio.BusType.SYSTEM)
loop = GLib.MainLoop()


def props():
    meta = {"mpris:trackid": GLib.Variant("o", "/org/shell/bluetooth/track"),
            "xesam:title": GLib.Variant("s", state["title"]),
            "xesam:artist": GLib.Variant("as", [state["artist"]] if state["artist"] else [])}
    return {"PlaybackStatus": GLib.Variant("s", state["status"]), "Metadata": GLib.Variant("a{sv}", meta),
            "Position": GLib.Variant("x", 0), "CanControl": GLib.Variant("b", True),
            "CanPlay": GLib.Variant("b", True), "CanPause": GLib.Variant("b", True),
            "CanGoNext": GLib.Variant("b", True), "CanGoPrevious": GLib.Variant("b", True)}


def send(cmd):
    print(cmd, flush=True)


def on_call(_conn, _sender, _path, _iface, method, _params, invocation):
    playing = state["status"] == "Playing"
    if method == "PlayPause" or (method == "Play" and not playing) or (method in ("Pause", "Stop") and playing):
        send("playPause")
    elif method == "Next":
        send("next")
    elif method == "Previous":
        send("previous")
    invocation.return_value(None)


def on_get(_conn, _sender, _path, _iface, name):
    return props().get(name)


def register(adapter):
    if adapter in registered:
        return
    registered.add(adapter)
    bus.call(
        "org.bluez", adapter, "org.bluez.Media1", "RegisterPlayer",
        GLib.Variant("(oa{sv})", (PATH, props())), None, Gio.DBusCallFlags.NONE, -1, None,
        lambda c, r: _done(c, r, adapter))


def _done(conn, res, adapter):
    try:
        conn.call_finish(res)
    except GLib.Error as e:
        registered.discard(adapter)
        print(f"bt-player: RegisterPlayer {adapter}: {e.message}", file=sys.stderr, flush=True)


def scan_adapters():
    try:
        objs = bus.call_sync("org.bluez", "/", "org.freedesktop.DBus.ObjectManager", "GetManagedObjects",
                             None, None, Gio.DBusCallFlags.NONE, -1, None).unpack()[0]
    except GLib.Error:
        return
    for path, ifaces in objs.items():
        if "org.bluez.Media1" in ifaces:
            register(path)


def on_ifaces_added(_conn, _sender, _path, _iface, _signal, params):
    path, ifaces = params.unpack()
    if "org.bluez.Media1" in ifaces:
        register(path)


def on_stdin(source, cond):
    line = source.readline()
    if not line:  # el shell se fue
        loop.quit()
        return False
    status, title, artist = (line.rstrip("\n").split("\t") + ["", "", ""])[:3]
    if status not in ("Playing", "Paused", "Stopped"):
        return True
    changed = (status, title, artist) != (state["status"], state["title"], state["artist"])
    state.update(status=status, title=title, artist=artist)
    if changed:
        p = props()
        bus.emit_signal(None, PATH, "org.freedesktop.DBus.Properties", "PropertiesChanged",
                        GLib.Variant("(sa{sv}as)", (IFACE, {"PlaybackStatus": p["PlaybackStatus"], "Metadata": p["Metadata"]}, [])))
    return True


bus.register_object(PATH, Gio.DBusNodeInfo.new_for_xml(XML).interfaces[0], on_call, on_get, None)
bus.signal_subscribe("org.bluez", "org.freedesktop.DBus.ObjectManager", "InterfacesAdded", "/", None,
                     Gio.DBusSignalFlags.NONE, on_ifaces_added)
# BlueZ reiniciado (p. ej. setup post): hay que anunciarse otra vez
Gio.bus_watch_name_on_connection(bus, "org.bluez", Gio.BusNameWatcherFlags.NONE,
                                 lambda *_: scan_adapters(), lambda *_: registered.clear())
GLib.io_add_watch(sys.stdin, GLib.IO_IN | GLib.IO_HUP, on_stdin)
loop.run()
