// Phase 2 slice 8: BackupController bridge — backup + restore with progress.
//
// Exposed as a QML singleton. QML calls `BackupController.backup(uri, uuid,
// destPath)` or `.restore(uri, archivePath)` and binds `progress` +
// `statusMessage` to a ProgressBar + Label. The backend fns run on a
// worker thread; their progress callback captures a CxxQtThread handle
// and queues property updates back onto the Qt event loop.
//
// Only one operation can be in flight at a time — `running` gates
// re-entry. QML should disable the action until `running` returns to
// false.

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
        #[qproperty(bool, running)]
        #[qproperty(f64, progress)]
        #[qproperty(QString, status_message)]
        #[qproperty(QString, last_error)]
        #[qproperty(QString, last_result)]
        type BackupController = super::BackupControllerRust;

        #[qinvokable]
        fn backup(
            self: Pin<&mut BackupController>,
            uri: &QString,
            uuid: &QString,
            dest_path: &QString,
        );

        #[qinvokable]
        fn restore(
            self: Pin<&mut BackupController>,
            uri: &QString,
            archive_path: &QString,
        );
    }

    impl cxx_qt::Threading for BackupController {}
}

use core::pin::Pin;

use cxx_qt::Threading;
use cxx_qt_lib::QString;
use krustyvman_backend::backup::{backup_vm, restore_vm};

pub struct BackupControllerRust {
    running: bool,
    progress: f64,
    status_message: QString,
    last_error: QString,
    last_result: QString,
}

impl Default for BackupControllerRust {
    fn default() -> Self {
        Self {
            running: false,
            progress: 0.0,
            status_message: QString::default(),
            last_error: QString::default(),
            last_result: QString::default(),
        }
    }
}

impl qobject::BackupController {
    /// Start a backup. No-op if a backup or restore is already in progress.
    pub fn backup(
        mut self: Pin<&mut Self>,
        uri: &QString,
        uuid: &QString,
        dest_path: &QString,
    ) {
        if *self.as_ref().running() {
            log::warn!("BackupController::backup refused — already running");
            return;
        }
        self.as_mut().reset();
        self.as_mut().set_running(true);

        let uri_s = uri.to_string();
        let uuid_s = uuid.to_string();
        let dest_s = dest_path.to_string();
        let qt_thread = self.as_ref().qt_thread();
        let qt_thread_progress = qt_thread.clone();

        std::thread::spawn(move || {
            log::info!("BackupController::backup starting dest={dest_s}");
            // Progress closure runs on the worker thread and queues
            // Qt-thread property updates for every callback.
            let progress = move |frac: f64, msg: &str| {
                let msg_owned = msg.to_string();
                let _ = qt_thread_progress.queue(move |mut qobj| {
                    qobj.as_mut().set_progress(frac);
                    qobj.as_mut().set_status_message(QString::from(&msg_owned));
                });
            };

            let result = backup_vm(&uri_s, &uuid_s, &dest_s, &progress);

            let _ = qt_thread.queue(move |mut qobj| {
                qobj.as_mut().set_running(false);
                match result {
                    Ok(()) => {
                        qobj.as_mut().set_progress(1.0);
                        qobj.as_mut()
                            .set_status_message(QString::from("Backup complete"));
                        qobj.as_mut().set_last_error(QString::default());
                        log::info!("BackupController::backup complete");
                    }
                    Err(e) => {
                        let msg = format!("backup_vm: {e}");
                        log::warn!("{msg}");
                        qobj.as_mut().set_last_error(QString::from(&msg));
                    }
                }
            });
        });
    }

    /// Start a restore. No-op if a backup or restore is already in progress.
    pub fn restore(
        mut self: Pin<&mut Self>,
        uri: &QString,
        archive_path: &QString,
    ) {
        if *self.as_ref().running() {
            log::warn!("BackupController::restore refused — already running");
            return;
        }
        self.as_mut().reset();
        self.as_mut().set_running(true);

        let uri_s = uri.to_string();
        let archive_s = archive_path.to_string();
        let qt_thread = self.as_ref().qt_thread();
        let qt_thread_progress = qt_thread.clone();

        std::thread::spawn(move || {
            log::info!("BackupController::restore starting archive={archive_s}");
            let progress = move |frac: f64, msg: &str| {
                let msg_owned = msg.to_string();
                let _ = qt_thread_progress.queue(move |mut qobj| {
                    qobj.as_mut().set_progress(frac);
                    qobj.as_mut().set_status_message(QString::from(&msg_owned));
                });
            };

            let result = restore_vm(&uri_s, &archive_s, &progress);

            let _ = qt_thread.queue(move |mut qobj| {
                qobj.as_mut().set_running(false);
                match result {
                    Ok(vm_name) => {
                        qobj.as_mut().set_progress(1.0);
                        qobj.as_mut()
                            .set_status_message(QString::from("Restore complete"));
                        qobj.as_mut().set_last_result(QString::from(&vm_name));
                        qobj.as_mut().set_last_error(QString::default());
                        log::info!("BackupController::restore complete name={vm_name}");
                    }
                    Err(e) => {
                        let msg = format!("restore_vm: {e}");
                        log::warn!("{msg}");
                        qobj.as_mut().set_last_error(QString::from(&msg));
                    }
                }
            });
        });
    }

    fn reset(mut self: Pin<&mut Self>) {
        self.as_mut().set_progress(0.0);
        self.as_mut().set_status_message(QString::default());
        self.as_mut().set_last_error(QString::default());
        self.as_mut().set_last_result(QString::default());
    }
}
