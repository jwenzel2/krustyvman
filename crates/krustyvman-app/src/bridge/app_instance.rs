// AppInstance — single-instance hand-off for the manager window.
//
// The console viewer (and a second `krustyvman` launch) run
// `krustyvman --show VIEW [--uri URI] [--uuid UUID]`. main.rs first tries to
// deliver that request to an already-running manager over a Unix socket in
// $XDG_RUNTIME_DIR; if one answers, the new process exits. Otherwise this
// instance becomes the listener: QML calls `listen()` once at startup and
// receives `activationRequested(view, uri, uuid)` for every request —
// including the one this process was launched with.
//
// Wire format: one line per request, `view\turi\tuuid\n`.
// Views: "manager" (just raise), "details", "snapshots", "clone", "delete".

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        type AppInstance = super::AppInstanceRust;

        #[qinvokable]
        fn listen(self: Pin<&mut AppInstance>);

        #[qsignal]
        fn activation_requested(
            self: Pin<&mut AppInstance>,
            view: QString,
            uri: QString,
            uuid: QString,
        );
    }

    impl cxx_qt::Threading for AppInstance {}
}

use core::pin::Pin;
use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::PathBuf;

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;

/// Env var main.rs uses to hand the launch request to `listen()`.
pub const INITIAL_REQUEST_ENV: &str = "KRUSTYVMAN_INITIAL_REQUEST";

#[derive(Default)]
pub struct AppInstanceRust {
    listening: bool,
}

pub fn socket_path() -> PathBuf {
    match std::env::var_os("XDG_RUNTIME_DIR") {
        Some(dir) if !dir.is_empty() => PathBuf::from(dir).join("krustyvman.sock"),
        _ => {
            let user = std::env::var("USER").unwrap_or_else(|_| "user".into());
            std::env::temp_dir().join(format!("krustyvman-{user}.sock"))
        }
    }
}

pub fn encode_request(view: &str, uri: &str, uuid: &str) -> String {
    let clean = |s: &str| s.replace(['\t', '\n'], " ");
    format!("{}\t{}\t{}\n", clean(view), clean(uri), clean(uuid))
}

fn decode_request(line: &str) -> Option<(String, String, String)> {
    let line = line.trim_end_matches(['\r', '\n']);
    if line.is_empty() {
        return None;
    }
    let mut parts = line.splitn(3, '\t');
    let view = parts.next()?.to_string();
    let uri = parts.next().unwrap_or("").to_string();
    let uuid = parts.next().unwrap_or("").to_string();
    Some((view, uri, uuid))
}

/// Try to hand `request` to a running manager. Returns true when another
/// instance accepted it (the caller should then exit).
pub fn forward_to_running_instance(request: &str) -> bool {
    let Ok(mut stream) = UnixStream::connect(socket_path()) else {
        return false;
    };
    let _ = stream.set_write_timeout(Some(std::time::Duration::from_secs(2)));
    stream.write_all(request.as_bytes()).is_ok() && stream.flush().is_ok()
}

impl qobject::AppInstance {
    pub fn listen(mut self: Pin<&mut Self>) {
        if self.as_ref().listening {
            return;
        }
        self.as_mut().rust_mut().listening = true;
        let qt_thread = self.as_ref().qt_thread();

        let path = socket_path();
        // main.rs already failed to connect, so any socket file left here is
        // stale (a crashed instance) and safe to replace.
        let _ = std::fs::remove_file(&path);
        match UnixListener::bind(&path) {
            Ok(listener) => {
                let qt_thread = qt_thread.clone();
                std::thread::spawn(move || {
                    for stream in listener.incoming() {
                        let Ok(stream) = stream else { continue };
                        let mut reader = BufReader::new(stream);
                        let mut line = String::new();
                        if reader.read_line(&mut line).is_err() {
                            continue;
                        }
                        let Some((view, uri, uuid)) = decode_request(&line) else {
                            continue;
                        };
                        log::info!("AppInstance: request view={view} uri={uri} uuid={uuid}");
                        let queued = qt_thread.queue(move |mut qobj| {
                            qobj.as_mut().activation_requested(
                                QString::from(&view),
                                QString::from(&uri),
                                QString::from(&uuid),
                            );
                        });
                        if queued.is_err() {
                            break;
                        }
                    }
                });
            }
            Err(e) => log::warn!("AppInstance: cannot listen on {}: {e}", path.display()),
        }

        // Replay the request this process was started with, after QML's
        // Connections are in place (queued, so it lands on the next loop).
        if let Ok(initial) = std::env::var(INITIAL_REQUEST_ENV) {
            std::env::remove_var(INITIAL_REQUEST_ENV);
            if let Some((view, uri, uuid)) = decode_request(&initial) {
                let _ = qt_thread.queue(move |mut qobj| {
                    qobj.as_mut().activation_requested(
                        QString::from(&view),
                        QString::from(&uri),
                        QString::from(&uuid),
                    );
                });
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn request_round_trip() {
        let line = encode_request("details", "qemu:///system", "abc-123");
        assert_eq!(
            decode_request(&line),
            Some(("details".into(), "qemu:///system".into(), "abc-123".into()))
        );
    }

    #[test]
    fn separators_in_fields_are_neutralised() {
        let line = encode_request("clone", "qemu:///sys\ttem", "a\nb");
        assert_eq!(line.matches('\n').count(), 1);
        let (view, uri, uuid) = decode_request(&line).unwrap();
        assert_eq!((view.as_str(), uri.as_str(), uuid.as_str()), ("clone", "qemu:///sys tem", "a b"));
    }

    #[test]
    fn bare_view_defaults_empty_fields() {
        assert_eq!(decode_request("manager\n"), Some(("manager".into(), String::new(), String::new())));
        assert_eq!(decode_request("\n"), None);
    }
}
