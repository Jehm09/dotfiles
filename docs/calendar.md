# Calendar accounts

The shell shows the events of the calendars configured in **Evolution**
(GNOME's mail and calendar app), read-only:

- **Sidebar:** the month next to the chosen day and its events. Days with
  something out of the routine are bold; a double click opens the calendar
  window on that day. Below, the next events that aren't part of the routine.
- **Bar clock popup:** the next five events.
- **Calendar window (`calendar.qml`):** a month grid with the day's agenda,
  an "Upcoming" list and event details (location, description,
  *Join meeting*). It opens from the sidebar and from notifications.
- **Notifications:** sent `calendar.events.notifyMinutes` before every timed
  event.

## Why Evolution

Google and Microsoft only show their sign-in page to apps registered with
them, and many companies block unregistered apps. Evolution is already
registered and verified with both, so signing in needs no developer console
or credentials. Its background service, `evolution-data-server`, keeps the
calendars in sync even while Evolution is closed. The shell reads that
service; it never talks to Google or Microsoft itself.

## Adding accounts

Package: `evolution`. Only the calendar is needed: mail is read in the
browser. Outlook/Hotmail/Microsoft 365 would also need `evolution-ews`, but
that is not installed: Joe connects no Microsoft account. The work 365 account
is only used on the company's own Windows machine.

**Recommended: calendar only.** In Evolution, go to the *Calendar* view and
choose **New ▾ → Calendar**:

1. **Type:** *Google* (or the Microsoft type for Outlook/Hotmail).
2. **User:** the address.
3. **Retrieve List** opens the provider's sign-in window. Pick the calendar,
   then give it a name and a colour.
4. Leave *Show reminder before every event* unticked, because the shell sends
   the reminders.

This works for company domains too (e.g. Google Workspace), where the
*Collection Account* look-up only finds mail. Add one calendar at a time.

**Alternative: Collection Account** (*Edit → Accounts → Add*). It brings in
every calendar of a `@gmail.com` account at once, but also its mail and
contacts. Turn those off afterwards so they do not sync. In
`evolution-data-server` this is the collection's `mail-enabled` and
`contacts-enabled` flags; on 2026-12-05 they were set to false on the
personal Gmail, and the contact-based *Birthdays & Anniversaries* calendar
was disabled.

Then, in **Settings → Calendar**, click **Sync now**. Each calendar can be
hidden or recoloured there; this only affects the shell. Accounts are removed
in Evolution.

**Work accounts:** if the company blocks third-party apps, Evolution may be
blocked too. On 2026-12-05 the Insights Workspace allowed it.

## How it works

| Piece | What it does |
|---|---|
| `scripts/calendar/calendar_sync.py` | Reads every enabled calendar from evolution-data-server (Python `gi`: `EDataServer`, `ECal`, `ICalGLib`), expands recurring events from 62 days back to 365 days ahead, and writes the files below. `--refresh` first asks each calendar to fetch from its server. |
| `scripts/calendar/run.sh` | Runs the script, then sends `ipc call calendarEvents reload` to the shell, Settings and the calendar window. They are separate processes, and the file watcher cannot see a file that did not exist when it started. |
| `~/.local/state/quickshell/user/calendar/accounts.json` | Accounts (EDS collections) and their calendars, with the colours and on/off state. |
| `~/.local/state/quickshell/user/calendar/events.json` | The events. |
| `~/.local/state/quickshell/user/calendar/prefs.json` | The shell's own colour and visibility per calendar. By default it follows what is ticked in Evolution. |
| `services/CalendarEvents.qml` | Reads the JSON files. Used by the bar, the sidebar, Settings and the window. |
| `modules/ii/calendarEvents/CalendarNotifier.qml` | Runs in the shell only: syncs every `calendar.events.syncMinutes` and sends the notifications. |

Commands:

- Sync now: `qs -p ~/.config/quickshell/shell ipc call calendarEvents sync`
- Open the window on a given day: `qs -p ~/.config/quickshell/shell ipc call calendarEvents open 2026-12-24`

## Known limits

- **Evolution's colours** come from the GTK palette, which GTK3 only reads at
  start-up. After a theme change, reopen Evolution to see it.
- **`evolution-alarm-notify`** (~300 MB, GTK) is started by Evolution and
  stays alive after Evolution closes. The shell does not need it, so
  `CalendarNotifier` kills it on every sync.
- **Connecting is slow without another client:** `ECal.Client.connect_sync`
  always uses up its whole wait when nothing else (Evolution,
  alarm-notify) holds the calendars open, although the data can already be
  read. The script waits 1 s and connects to all calendars in parallel. A
  refresh only finishes while the client stays connected, so `--refresh`
  keeps the calendars open 4 s before reading. That makes about 5 s every 10
  minutes; a local read takes about 1 s.
- **Reminders come from the shell only.** `CalendarNotifier` turns off
  Evolution's own (`org.gnome.evolution-data-server.calendar`
  `notify-enable-display`/`notify-enable-audio` = false) every time the shell
  starts, so they do not arrive twice.
- **Icons of newly installed apps** (Evolution included) do not show in the
  launcher until the shell restarts (Ctrl+Super+R): Qt caches the icon lookups
  made before the app was installed.
- **Proton Calendar** has no CalDAV access. Only its read-only `.ics` link
  could be added, as a "On the Web" calendar in Evolution.
