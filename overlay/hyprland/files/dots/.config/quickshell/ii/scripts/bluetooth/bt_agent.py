#!/usr/bin/env python3
"""Agente de emparejamiento Bluetooth para Settings → Network → Bluetooth.

Quickshell empareja (device.pair()) pero no registra un agente de BlueZ, y sin agente los dispositivos que
piden confirmar un código (teclados, teléfonos) fallan. Este proceso se registra como agente por defecto
mientras la pestaña Bluetooth está abierta y pasa cada pedido a la interfaz:

  stdout (una línea JSON por evento): {"id", "event", "address", "passkey"?}
      event: confirm (¿coincide el código?), authorize (¿permitir?), pin / passkey (escribir un código),
             display (mostrar el código a teclear en el dispositivo), cancel, ready
  stdin  (una línea por respuesta):   "<id> yes" | "<id> no" | "<id> <código>"
"""
import json
import sys

from gi.repository import Gio, GLib

AGENT_PATH = "/org/dotfiles/bluetooth_agent"
CAPABILITY = "KeyboardDisplay"
INTROSPECTION = """
<node>
  <interface name="org.bluez.Agent1">
    <method name="Release"/>
    <method name="RequestPinCode"><arg type="o" direction="in"/><arg type="s" direction="out"/></method>
    <method name="DisplayPinCode"><arg type="o" direction="in"/><arg type="s" direction="in"/></method>
    <method name="RequestPasskey"><arg type="o" direction="in"/><arg type="u" direction="out"/></method>
    <method name="DisplayPasskey"><arg type="o" direction="in"/><arg type="u" direction="in"/><arg type="q" direction="in"/></method>
    <method name="RequestConfirmation"><arg type="o" direction="in"/><arg type="u" direction="in"/></method>
    <method name="RequestAuthorization"><arg type="o" direction="in"/></method>
    <method name="AuthorizeService"><arg type="o" direction="in"/><arg type="s" direction="in"/></method>
    <method name="Cancel"/>
  </interface>
</node>
"""

bus = Gio.bus_get_sync(Gio.BusType.SYSTEM)
pending = {}  # id -> (invocation, método)
next_id = 0


def emit(**data):
    print(json.dumps(data), flush=True)


def address(device_path):
    return device_path.rsplit("/dev_", 1)[-1].replace("_", ":")


def device_paired(device_path):
    try:
        value = bus.call_sync("org.bluez", device_path, "org.freedesktop.DBus.Properties", "Get",
                              GLib.Variant("(ss)", ("org.bluez.Device1", "Paired")), GLib.VariantType("(v)"),
                              Gio.DBusCallFlags.NONE, 2000, None)
        return bool(value.unpack()[0])
    except GLib.Error:
        return False


def ask(invocation, method, event, device_path, passkey=None):
    global next_id
    next_id += 1
    pending[next_id] = (invocation, method)
    emit(id=next_id, event=event, address=address(device_path),
         **({"passkey": passkey} if passkey is not None else {}))


def reject(invocation):
    invocation.return_dbus_error("org.bluez.Error.Rejected", "Rejected by user")


def on_method(_conn, _sender, _path, _iface, method, params, invocation):
    args = params.unpack()
    if method == "RequestConfirmation":
        ask(invocation, method, "confirm", args[0], f"{args[1]:06d}")
    elif method == "RequestAuthorization":
        ask(invocation, method, "authorize", args[0])
    elif method == "RequestPinCode":
        ask(invocation, method, "pin", args[0])
    elif method == "RequestPasskey":
        ask(invocation, method, "passkey", args[0])
    elif method in ("DisplayPinCode", "DisplayPasskey"):
        code = args[1] if method == "DisplayPinCode" else f"{args[1]:06d}"
        emit(id=0, event="display", address=address(args[0]), passkey=code)
        invocation.return_value(None)
    elif method == "AuthorizeService":
        # Conexiones entrantes de un dispositivo ya emparejado (p. ej. un control que se enciende): se aceptan.
        if device_paired(args[0]):
            invocation.return_value(None)
        else:
            reject(invocation)
    elif method == "Cancel":
        for invocation_pending, _ in pending.values():
            invocation_pending.return_dbus_error("org.bluez.Error.Canceled", "Canceled")
        pending.clear()
        emit(id=0, event="cancel")
        invocation.return_value(None)
    else:  # Release
        invocation.return_value(None)
        loop.quit()


def on_stdin(channel, condition):
    if condition & (GLib.IO_HUP | GLib.IO_ERR):
        loop.quit()
        return False
    line = channel.readline()
    if not line:
        loop.quit()
        return False
    parts = line.strip().split(maxsplit=1)
    if len(parts) != 2 or not parts[0].isdigit() or int(parts[0]) not in pending:
        return True
    invocation, method = pending.pop(int(parts[0]))
    answer = parts[1]
    if answer == "no":
        reject(invocation)
    elif method in ("RequestConfirmation", "RequestAuthorization"):
        invocation.return_value(None)
    elif method == "RequestPinCode":
        invocation.return_value(GLib.Variant("(s)", (answer,)))
    elif method == "RequestPasskey" and answer.isdigit():
        invocation.return_value(GLib.Variant("(u)", (int(answer),)))
    else:
        reject(invocation)
    return True


def manager(method, *args):
    signature = "(" + "".join("o" if a == AGENT_PATH else "s" for a in args) + ")"
    bus.call_sync("org.bluez", "/org/bluez", "org.bluez.AgentManager1", method,
                  GLib.Variant(signature, args), None, Gio.DBusCallFlags.NONE, 3000, None)


loop = GLib.MainLoop()
node = Gio.DBusNodeInfo.new_for_xml(INTROSPECTION)
bus.register_object(AGENT_PATH, node.interfaces[0], on_method, None, None)
try:
    manager("RegisterAgent", AGENT_PATH, CAPABILITY)
    manager("RequestDefaultAgent", AGENT_PATH)
except GLib.Error as e:
    emit(id=0, event="error", message=e.message)
    sys.exit(1)
emit(id=0, event="ready")

stdin = GLib.IOChannel.unix_new(sys.stdin.fileno())
GLib.io_add_watch(stdin, GLib.PRIORITY_DEFAULT, GLib.IO_IN | GLib.IO_HUP | GLib.IO_ERR, on_stdin)
try:
    loop.run()
except KeyboardInterrupt:
    pass
try:
    manager("UnregisterAgent", AGENT_PATH)
except GLib.Error:
    pass
