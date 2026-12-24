//! `shellctl bt-player`: Bluetooth headphone buttons (AVRCP). Registers a single player with BlueZ: the
//! shell's active one.
//!
//! Headphones send play or pause depending on the state of the player the computer announces; with none, they
//! stop sending the button after the first press. mpris-proxy announced every player and the headphones used the
//! first one (the browser, even when something else was playing). This announces one, with the state from services/Media.qml:
//!
//!   stdin   one line per change: "Playing|Paused|Stopped<TAB>title<TAB>artist"
//!   stdout  what the headphones asked for: playPause | next | previous
//!
//! Exits when stdin closes (the shell quit or reloaded).

use std::collections::{HashMap, HashSet};
use std::io::{BufRead, Write};
use std::sync::{Arc, Mutex};

use zbus::blocking::{Connection, fdo};
use zbus::zvariant::{ObjectPath, OwnedObjectPath, OwnedValue, Value};

const PATH: &str = "/org/shell/bluetooth/player";

#[derive(Clone, Default, PartialEq)]
struct State { status: String, title: String, artist: String }

fn say(cmd: &str) {
    let mut out = std::io::stdout().lock();
    let _ = writeln!(out, "{cmd}").and_then(|_| out.flush());
}

fn owned(v: Value<'_>) -> OwnedValue { v.try_into().expect("no file descriptors") }

fn metadata(s: &State) -> HashMap<String, OwnedValue> {
    let artists: Vec<String> = if s.artist.is_empty() { vec![] } else { vec![s.artist.clone()] };
    HashMap::from([
        ("mpris:trackid".into(), owned(ObjectPath::from_static_str_unchecked("/org/shell/bluetooth/track").into())),
        ("xesam:title".into(), owned(s.title.as_str().into())),
        ("xesam:artist".into(), owned(artists.into())),
    ])
}

/// All properties, for RegisterPlayer
fn properties(s: &State) -> HashMap<&'static str, OwnedValue> {
    let mut p = HashMap::from([
        ("PlaybackStatus", owned(s.status.as_str().into())),
        ("Metadata", owned(metadata(s).into())),
        ("Position", owned(0i64.into())),
    ]);
    for name in ["CanControl", "CanPlay", "CanPause", "CanGoNext", "CanGoPrevious"] { p.insert(name, owned(true.into())); }
    p
}

struct Player { state: Arc<Mutex<State>> }

#[zbus::interface(name = "org.mpris.MediaPlayer2.Player")]
impl Player {
    fn play(&self) { if !self.playing() { say("playPause"); } }
    fn pause(&self) { if self.playing() { say("playPause"); } }
    fn stop(&self) { if self.playing() { say("playPause"); } }
    fn play_pause(&self) { say("playPause"); }
    fn next(&self) { say("next"); }
    fn previous(&self) { say("previous"); }

    #[zbus(property)]
    fn playback_status(&self) -> String { self.state.lock().unwrap().status.clone() }
    #[zbus(property)]
    fn metadata(&self) -> HashMap<String, OwnedValue> { metadata(&self.state.lock().unwrap()) }
    #[zbus(property)]
    fn position(&self) -> i64 { 0 }
    #[zbus(property)]
    fn can_control(&self) -> bool { true }
    #[zbus(property)]
    fn can_play(&self) -> bool { true }
    #[zbus(property)]
    fn can_pause(&self) -> bool { true }
    #[zbus(property)]
    fn can_go_next(&self) -> bool { true }
    #[zbus(property)]
    fn can_go_previous(&self) -> bool { true }
}

impl Player {
    fn playing(&self) -> bool { self.state.lock().unwrap().status == "Playing" }
}

/// Registers the player on every adapter with org.bluez.Media1 that doesn't have it yet
struct Bluez { conn: Connection, state: Arc<Mutex<State>>, registered: Mutex<HashSet<OwnedObjectPath>> }

impl Bluez {
    fn register(&self, adapter: OwnedObjectPath) {
        if !self.registered.lock().unwrap().insert(adapter.clone()) { return; }
        let props = properties(&self.state.lock().unwrap());
        let path = ObjectPath::from_static_str_unchecked(PATH);
        if let Err(e) = self.conn.call_method(Some("org.bluez"), &adapter, Some("org.bluez.Media1"), "RegisterPlayer", &(path, props)) {
            self.registered.lock().unwrap().remove(&adapter);
            eprintln!("bt-player: RegisterPlayer {}: {e}", adapter.as_str());
        }
    }

    fn scan(&self) {
        let Ok(om) = fdo::ObjectManagerProxy::builder(&self.conn).destination("org.bluez").and_then(|b| b.path("/")).and_then(|b| b.build()) else { return };
        let Ok(objects) = om.get_managed_objects() else { return };
        for (path, ifaces) in objects {
            if ifaces.keys().any(|i| i.as_str() == "org.bluez.Media1") { self.register(path); }
        }
    }
}

pub fn run(_args: &[String]) -> Result<(), String> {
    let state = Arc::new(Mutex::new(State { status: "Stopped".into(), ..Default::default() }));
    let conn = Connection::system().map_err(|e| format!("system bus: {e}"))?;
    conn.object_server().at(PATH, Player { state: state.clone() }).map_err(|e| e.to_string())?;
    let bluez = Arc::new(Bluez { conn: conn.clone(), state: state.clone(), registered: Mutex::new(HashSet::new()) });

    // New adapter (or BlueZ just started): register there
    {
        let bluez = bluez.clone();
        std::thread::spawn(move || {
            let Ok(om) = fdo::ObjectManagerProxy::builder(&bluez.conn).destination("org.bluez").and_then(|b| b.path("/")).and_then(|b| b.build()) else { return };
            let Ok(added) = om.receive_interfaces_added() else { return };
            for signal in added {
                let Ok(args) = signal.args() else { continue };
                if args.interfaces_and_properties().keys().any(|i| i.as_str() == "org.bluez.Media1") {
                    bluez.register(args.object_path().to_owned().into());
                }
            }
        });
    }
    // BlueZ restarted (e.g. setup post): registrations are lost, register again
    {
        let bluez = bluez.clone();
        std::thread::spawn(move || {
            let Ok(dbus) = fdo::DBusProxy::new(&bluez.conn) else { return };
            let Ok(changes) = dbus.receive_name_owner_changed_with_args(&[(0, "org.bluez")]) else { return };
            for signal in changes {
                let Ok(args) = signal.args() else { continue };
                bluez.registered.lock().unwrap().clear();
                if args.new_owner().is_some() { bluez.scan(); }
            }
        });
    }
    bluez.scan();

    let iface = conn.object_server().interface::<_, Player>(PATH).map_err(|e| e.to_string())?;
    for line in std::io::stdin().lock().lines() {
        let Ok(line) = line else { break };
        let mut f = line.split('\t');
        let status = f.next().unwrap_or("");
        if !matches!(status, "Playing" | "Paused" | "Stopped") { continue; }
        let next = State { status: status.into(), title: f.next().unwrap_or("").into(), artist: f.next().unwrap_or("").into() };
        {
            let mut cur = state.lock().unwrap();
            if *cur == next { continue; }
            *cur = next;
        }
        let player = iface.get();
        let emitter = iface.signal_emitter();
        zbus::block_on(async {
            let _ = player.playback_status_changed(emitter).await;
            let _ = player.metadata_changed(emitter).await;
        });
    }
    Ok(())
}
