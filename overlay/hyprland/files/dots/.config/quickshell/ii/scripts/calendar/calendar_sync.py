#!/usr/bin/env python3
"""Eventos de los calendarios de Evolution (evolution-data-server) para el calendario del shell. Solo lectura.

Las cuentas (Gmail, Outlook/Hotmail con evolution-ews, CalDAV...) se agregan en Evolution: ella hace el
login con su propio registro de app y evolution-data-server sincroniza en segundo plano. Este script lee
esa caché y la vuelca en el formato que usa services/CalendarEvents.qml.

  sync [--refresh]                       lee todos los calendarios (--refresh: pide antes al servidor)
  set-calendar CUENTA CAL [--enabled 0|1] [--color HEX|""]   preferencias propias del shell
"""
import argparse
import fcntl
import json
import os
import re
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager

import gi

gi.require_version("EDataServer", "1.2")
gi.require_version("ECal", "2.0")
gi.require_version("ICalGLib", "4.0")
from gi.repository import ECal, EDataServer, GLib, ICalGLib  # noqa: E402

DEFAULT_DIR = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"),
                           "quickshell/user/calendar")
PAST_DAYS = 62
FUTURE_DAYS = 365
# connect_sync espera a que el backend se declare "conectado", y sin otro cliente abierto (Evolution o su
# evolution-alarm-notify) eso no llega nunca: siempre agota la espera. Los datos se leen igual, así que se
# espera poco y en paralelo.
CONNECT_WAIT = 1
# El refresh es asíncrono en el servidor de calendarios y se corta si el cliente se desconecta:
# se mantienen abiertos unos segundos (uno de Google tarda ~2 s).
REFRESH_SETTLE = 4
DESCRIPTION_LIMIT = 4000
MEETING_RE = re.compile(r"https://(?:meet\.google\.com|teams\.microsoft\.com|teams\.live\.com|[\w.-]*zoom\.us)/[^\s<>\"']+")
# Tipo de la colección en EDS -> nombre que se muestra en Settings.
PROVIDER_NAMES = {"google": "Google", "microsoft365": "Microsoft", "ews": "Exchange", "webdav": "CalDAV",
                  "local": "Local", "contacts": "Contacts"}


def emit(**event):
    print(json.dumps(event), flush=True)


@contextmanager
def file_lock(directory, name=".lock", blocking=True):
    os.makedirs(directory, mode=0o700, exist_ok=True)
    with open(os.path.join(directory, name), "w") as f:
        try:
            fcntl.flock(f, fcntl.LOCK_EX | (0 if blocking else fcntl.LOCK_NB))
        except BlockingIOError:
            yield False
            return
        yield True


def read_json(path, default):
    try:
        with open(path) as f:
            return json.load(f)
    except (FileNotFoundError, json.JSONDecodeError):
        return default


def write_json(path, data):
    tmp = f"{path}.tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
    os.replace(tmp, path)


def local_timezone():
    try:
        name = os.path.realpath("/etc/localtime").split("/zoneinfo/", 1)[1]
        return ICalGLib.Timezone.get_builtin_timezone(name) or ICalGLib.Timezone.get_utc_timezone()
    except IndexError:
        return ICalGLib.Timezone.get_utc_timezone()


def iso_utc(epoch):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(epoch))


def ical_date(t):
    return f"{t.get_year():04d}-{t.get_month():02d}-{t.get_day():02d}"


def epoch_of(t, zone):
    return t.as_timet_with_zone(t.get_timezone() or zone)


def meeting_url(icomp, *texts):
    prop = icomp.get_first_property(ICalGLib.PropertyKind.X_PROPERTY)
    while prop:
        if prop.get_x_name() == "X-GOOGLE-CONFERENCE":
            return prop.get_x()
        prop = icomp.get_next_property(ICalGLib.PropertyKind.X_PROPERTY)
    for text in texts:
        match = MEETING_RE.search(text or "")
        if match:
            return match.group(0)
    return ""


def account_info(registry, source):
    """Cuenta = la fuente padre en EDS (la colección de Google, "On This Computer", "Contacts")."""
    parent = registry.ref_source(source.get_parent()) if source.get_parent() else None
    if parent is None:
        return {"id": source.get_uid(), "email": source.get_display_name(), "provider": "local"}
    provider = "local"
    if parent.has_extension(EDataServer.SOURCE_EXTENSION_COLLECTION):
        provider = parent.get_extension(EDataServer.SOURCE_EXTENSION_COLLECTION).get_backend_name() or "local"
    elif parent.get_uid() == "contacts-stub":
        provider = "contacts"
    return {"id": parent.get_uid(), "email": parent.get_display_name(), "provider": provider}


def connect(source, refresh):
    client = ECal.Client.connect_sync(source, ECal.ClientSourceType.EVENTS, CONNECT_WAIT, None)
    if refresh and client.check_refresh_supported():
        try:
            client.refresh_sync(None)
        except GLib.Error as e:
            print(f"[{source.get_display_name()}] refresh: {e.message}", file=sys.stderr)
    return client


def read_events(client, source, account_id, zone, start, end):
    client.set_default_timezone(zone)
    events = []

    def on_instance(icomp, instance_start, instance_end, *_):
        if icomp.get_status() == ICalGLib.PropertyStatus.CANCELLED:
            return True
        description = (icomp.get_description() or "").replace("\r", "").strip()[:DESCRIPTION_LIMIT]
        location = icomp.get_location() or ""
        ev = {
            "account": account_id,
            "calendar": source.get_uid(),
            "title": icomp.get_summary() or "",
            "location": location,
            "description": description,
            "url": "",
            "meetingUrl": meeting_url(icomp, location, description),
        }
        if instance_start.is_date():
            end_date = instance_end if not instance_end.is_null_time() else instance_start
            ev.update(allDay=True, start=ical_date(instance_start), end=ical_date(end_date))
        else:
            begin = epoch_of(instance_start, zone)
            finish = epoch_of(instance_end, zone) if not instance_end.is_null_time() else begin
            ev.update(allDay=False, start=iso_utc(begin), end=iso_utc(max(begin, finish)))
        # Cada repetición de un evento recurrente es una instancia: la uid lleva su inicio.
        ev["uid"] = f"{account_id}|{source.get_uid()}|{icomp.get_uid()}|{ev['start']}"
        events.append(ev)
        return True

    client.generate_instances_sync(start, end, None, on_instance)
    return events


def sync(directory, refresh=False, only_calendar=None):
    registry = EDataServer.SourceRegistry.new_sync(None)
    zone = local_timezone()
    now = int(time.time())
    start, end = now - PAST_DAYS * 86400, now + FUTURE_DAYS * 86400
    prefs = read_json(os.path.join(directory, "prefs.json"), {})
    previous = read_json(os.path.join(directory, "events.json"), {"events": []})["events"]
    stamp = now * 1000

    accounts, to_read = {}, []
    for source in registry.list_enabled(EDataServer.SOURCE_EXTENSION_CALENDAR):
        info = account_info(registry, source)
        account = accounts.setdefault(info["id"], dict(info, name=info["email"], status="ok", error="",
                                                       lastSync=stamp, calendars=[]))
        ext = source.get_extension(EDataServer.SOURCE_EXTENSION_CALENDAR)
        pref = prefs.get(f"{info['id']}|{source.get_uid()}", {})
        cal = {
            "id": source.get_uid(),
            "name": source.get_display_name(),
            "providerColor": ext.get_color() or "#62a0ea",
            "primary": source.get_display_name() == info["email"],
            "color": pref.get("color", ""),
            # Por defecto, lo que esté marcado en Evolution.
            "enabled": pref.get("enabled", ext.get_selected()),
        }
        account["calendars"].append(cal)
        if cal["enabled"] and (not only_calendar or cal["id"] == only_calendar):
            to_read.append((source, account, cal))

    def safe_connect(item):
        try:
            return connect(item[0], refresh)
        except GLib.Error as e:
            item[1].update(status="error", error=f"{item[2]['name']}: {e.message}"[:300])
            return None

    with ThreadPoolExecutor(max_workers=max(1, len(to_read))) as pool:
        clients = list(pool.map(safe_connect, to_read))
    if refresh and any(clients):
        time.sleep(REFRESH_SETTLE)

    events, read_ok = [], set()
    for (source, account, cal), client in zip(to_read, clients):
        if client is None:
            continue
        try:
            events += read_events(client, source, account["id"], zone, start, end)
            read_ok.add(cal["id"])
        except GLib.Error as e:
            account.update(status="error", error=f"{cal['name']}: {e.message}"[:300])

    enabled = {c["id"] for a in accounts.values() for c in a["calendars"] if c["enabled"]}
    # Calendarios activos que no se leyeron (fallaron, o no eran el only_calendar): quedan los eventos anteriores.
    keep = [e for e in previous if e["calendar"] in enabled and e["calendar"] not in read_ok]
    events = sorted(keep + events, key=lambda e: (e["start"], e["title"]))

    order = {"google": 0, "microsoft365": 1, "ews": 2, "webdav": 3, "local": 8, "contacts": 9}
    account_list = sorted(accounts.values(), key=lambda a: (order.get(a["provider"], 5), a["email"]))
    for a in account_list:
        a["providerName"] = PROVIDER_NAMES.get(a["provider"], a["provider"])
        a["calendars"].sort(key=lambda c: (not c["primary"], c["name"].lower()))
    with file_lock(directory):
        write_json(os.path.join(directory, "accounts.json"), {"accounts": account_list})
        write_json(os.path.join(directory, "events.json"), {"events": events, "syncedAt": stamp})
    emit(event="synced", accounts=len(account_list), events=len(events))


def cmd_sync(args):
    with file_lock(args.dir, ".sync.lock", blocking=False) as acquired:
        if not acquired:
            emit(event="busy")
            return
        sync(args.dir, args.refresh)


def cmd_set_calendar(args):
    path = os.path.join(args.dir, "prefs.json")
    with file_lock(args.dir):
        prefs = read_json(path, {})
        pref = prefs.setdefault(f"{args.account}|{args.calendar}", {})
        if args.color is not None:
            if args.color and not re.fullmatch(r"#[0-9a-fA-F]{6}", args.color):
                emit(event="error", message="Invalid color")
                sys.exit(1)
            pref["color"] = args.color
        if args.enabled is not None:
            pref["enabled"] = args.enabled == "1"
        write_json(path, prefs)
    # Lectura local (sin red), solo del calendario tocado: el resto conserva sus eventos.
    sync(args.dir, refresh=False, only_calendar=args.calendar)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--dir", default=DEFAULT_DIR)
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("sync").add_argument("--refresh", action="store_true")
    p = sub.add_parser("set-calendar")
    p.add_argument("account")
    p.add_argument("calendar")
    p.add_argument("--enabled", choices=("0", "1"))
    p.add_argument("--color")
    args = parser.parse_args()
    {"sync": cmd_sync, "set-calendar": cmd_set_calendar}[args.command](args)


if __name__ == "__main__":
    main()
