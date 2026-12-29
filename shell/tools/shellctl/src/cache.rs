//! `shellctl cache-clean [--apply] [--daily]`: keeps caches that grow without limit small.
//!
//! - Thumbnails (`~/.cache/thumbnails`, shared with file managers): deletes those of files that no longer
//!   exist and, above 200 MB, the least used first. Thumbnails of unmounted disks are left alone.
//! - Quickshell crash reports (`~/.cache/quickshell/crashes`): keeps the 5 newest, under 14 days old.
//!
//! By default it only shows what it would delete; `--apply` deletes. `--daily` (used by the shell at startup)
//! does nothing if it already ran in the last 24 h.

use crate::sys;
use std::fs;
use std::os::unix::fs::MetadataExt;
use std::path::{Path, PathBuf};
use std::time::{Duration, SystemTime};

const THUMBS_MAX: u64 = 200 * 1024 * 1024;
const CRASHES_KEEP: usize = 5;
const CRASHES_MAX_AGE: Duration = Duration::from_secs(14 * 24 * 3600);
const DAY: Duration = Duration::from_secs(24 * 3600);

pub fn run(args: &[String]) -> Result<(), String> {
    let apply = args.iter().any(|a| a == "--apply");
    let stamp = PathBuf::from(sys::xdg("XDG_STATE_HOME", ".local/state")).join("shell/cache-clean");
    if args.iter().any(|a| a == "--daily") && age(&stamp).is_some_and(|a| a < DAY) {
        return Ok(());
    }
    let cache = PathBuf::from(sys::xdg("XDG_CACHE_HOME", ".cache"));

    let (orphans, over) = thumbnails(&cache.join("thumbnails"));
    let crashes = crash_reports(&cache.join("quickshell/crashes"));
    report("Thumbnails of missing files", &orphans);
    report(&format!("Thumbnails over {} MB (least used)", THUMBS_MAX / 1024 / 1024), &over);
    report(&format!("Crash reports (keeps the {CRASHES_KEEP} newest, under 14 days)"), &crashes);

    if !apply {
        println!("Dry run: nothing deleted. Run with --apply to delete.");
        return Ok(());
    }
    for (path, _) in orphans.iter().chain(&over) {
        let _ = fs::remove_file(path);
    }
    for (path, _) in &crashes {
        let _ = fs::remove_dir_all(path);
    }
    let _ = fs::create_dir_all(stamp.parent().unwrap_or(Path::new("/")));
    fs::write(&stamp, "").map_err(|e| format!("{}: {e}", stamp.display()))
}

fn report(what: &str, items: &[(PathBuf, u64)]) {
    let bytes: u64 = items.iter().map(|(_, b)| b).sum();
    println!("{what}: {} ({:.1} MB)", items.len(), bytes as f64 / 1e6);
}

fn age(path: &Path) -> Option<Duration> {
    SystemTime::now().duration_since(fs::metadata(path).ok()?.modified().ok()?).ok()
}

/// Files with their size
type SizedFiles = Vec<(PathBuf, u64)>;

/// (orphaned, over the cap)
fn thumbnails(root: &Path) -> (SizedFiles, SizedFiles) {
    let mut orphans = Vec::new();
    let mut kept = Vec::new(); // (path, size, last use)
    for dir in fs::read_dir(root).into_iter().flatten().flatten() {
        for entry in fs::read_dir(dir.path()).into_iter().flatten().flatten() {
            let path = entry.path();
            let Ok(meta) = entry.metadata() else { continue };
            if !meta.is_file() { continue; }
            match thumb_source(&path) {
                Some(src) if !src.exists() && !on_unmounted_disk(&src) => orphans.push((path, meta.len())),
                _ => kept.push((path, meta.len(), meta.atime().max(meta.mtime()))),
            }
        }
    }
    // Over the cap: the least used go first
    kept.sort_by_key(|k| std::cmp::Reverse(k.2));
    let mut total = 0;
    let over = kept.into_iter().filter_map(|(path, len, _)| {
        total += len;
        (total > THUMBS_MAX).then_some((path, len))
    }).collect();
    (orphans, over)
}

/// A thumbnail's original file (PNG with the `Thumb::URI` = file:///… text), if it is local
fn thumb_source(png: &Path) -> Option<PathBuf> {
    let mut head = vec![0; 4096];
    let n = std::io::Read::read(&mut fs::File::open(png).ok()?, &mut head).ok()?;
    let data = &head[..n];
    let key = b"Thumb::URI\0";
    let start = data.windows(key.len()).position(|w| w == key)? + key.len();
    let end = data[start..].iter().position(|&b| !(32..127).contains(&b)).map_or(data.len(), |e| start + e);
    let uri = std::str::from_utf8(&data[start..end]).ok()?;
    Some(PathBuf::from(percent_decode(uri.strip_prefix("file://")?)))
}

fn percent_decode(s: &str) -> String {
    let bytes = s.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%' && i + 2 < bytes.len()
            && let Ok(b) = u8::from_str_radix(std::str::from_utf8(&bytes[i + 1..i + 3]).unwrap_or(""), 16) {
            out.push(b);
            i += 3;
            continue;
        }
        out.push(bytes[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

/// An unmounted external disk: the deepest existing part of the path is the mounts folder
fn on_unmounted_disk(path: &Path) -> bool {
    let user_media = format!("/run/media/{}", std::env::var("USER").unwrap_or_default());
    let deepest = path.ancestors().find(|a| a.exists()).unwrap_or(Path::new("/"));
    [Path::new("/mnt"), Path::new("/media"), Path::new(&user_media)].contains(&deepest)
}

/// Excess reports: beyond the CRASHES_KEEP newest, or older than CRASHES_MAX_AGE
fn crash_reports(root: &Path) -> Vec<(PathBuf, u64)> {
    let mut dirs: Vec<(PathBuf, SystemTime)> = fs::read_dir(root).into_iter().flatten().flatten()
        .filter_map(|e| Some((e.path(), e.metadata().ok().filter(|m| m.is_dir())?.modified().ok()?)))
        .collect();
    dirs.sort_by_key(|d| std::cmp::Reverse(d.1));
    dirs.into_iter().enumerate()
        .filter(|(i, (_, time))| *i >= CRASHES_KEEP || SystemTime::now().duration_since(*time).unwrap_or_default() > CRASHES_MAX_AGE)
        .map(|(_, (path, _))| { let size = dir_size(&path); (path, size) })
        .collect()
}

fn dir_size(path: &Path) -> u64 {
    fs::read_dir(path).into_iter().flatten().flatten().map(|e| match e.metadata() {
        Ok(m) if m.is_dir() => dir_size(&e.path()),
        Ok(m) => m.len(),
        Err(_) => 0,
    }).sum()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn decodes_percent() {
        assert_eq!(percent_decode("/home/a%20b/ni%C3%B1o.png"), "/home/a b/niño.png");
        assert_eq!(percent_decode("100%"), "100%");
        assert_eq!(percent_decode("%zz%4"), "%zz%4");
    }
}
