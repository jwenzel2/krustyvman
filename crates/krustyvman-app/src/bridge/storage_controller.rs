// Phase 2 slice: StorageController bridge — pool volume operations.
//
// Covers long-running or result-bearing storage ops that don't fit on
// AppController's fire-and-refresh helpers: uploading a local file into
// a pool as a new volume, creating an empty qcow2/raw volume, deleting
// a volume. Uploads run on a worker thread because they stream file
// contents over the libvirt API and can take a while for large images.
// The rest are fast enough to run inline.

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
        type StorageController = super::StorageControllerRust;

        /// Upload a local file into the pool identified by `pool_uuid`
        /// as a new volume named `vol_name`. Runs on a worker thread.
        /// QML should observe `running` and disable the dialog's OK
        /// button while the upload is in flight.
        #[qinvokable]
        fn upload_volume(
            self: Pin<&mut StorageController>,
            uri: &QString,
            pool_uuid: &QString,
            src_path: &QString,
            vol_name: &QString,
        );

        /// Create an empty volume in the given pool. `format` is
        /// "qcow2" or "raw". Fast enough to run inline.
        #[qinvokable]
        fn create_volume(
            self: Pin<&mut StorageController>,
            uri: &QString,
            pool_uuid: &QString,
            name: &QString,
            capacity_gib: u64,
            format: &QString,
        );

        #[qinvokable]
        fn delete_volume(
            self: Pin<&mut StorageController>,
            uri: &QString,
            pool_uuid: &QString,
            vol_name: &QString,
        );

        #[qinvokable]
        fn rename_volume(
            self: Pin<&mut StorageController>,
            uri: &QString,
            pool_uuid: &QString,
            old_name: &QString,
            new_name: &QString,
        );

        #[qinvokable]
        fn download_volume(
            self: Pin<&mut StorageController>,
            uri: &QString,
            pool_uuid: &QString,
            vol_name: &QString,
            dest_path: &QString,
        );
    }

    impl cxx_qt::Threading for StorageController {}
}

use core::pin::Pin;

use cxx_qt::Threading;
use cxx_qt_lib::QString;
use krustyvman_backend::storage::{
    create_volume as backend_create_volume, delete_volume as backend_delete_volume,
    download_volume as backend_download_volume, rename_volume as backend_rename_volume,
    upload_volume as backend_upload_volume,
};

pub struct StorageControllerRust {
    running: bool,
    progress: f64,
    status_message: QString,
    last_error: QString,
    last_result: QString,
}

impl Default for StorageControllerRust {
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

impl qobject::StorageController {
    pub fn upload_volume(
        mut self: Pin<&mut Self>,
        uri: &QString,
        pool_uuid: &QString,
        src_path: &QString,
        vol_name: &QString,
    ) {
        if *self.as_ref().running() {
            log::warn!("StorageController::upload_volume refused — already running");
            return;
        }

        let uri_s = uri.to_string();
        let pool_s = pool_uuid.to_string();
        let src_s = src_path.to_string();
        let name_s = vol_name.to_string();

        if src_s.is_empty() || name_s.is_empty() || pool_s.is_empty() {
            self.as_mut()
                .set_last_error(QString::from("upload_volume: missing parameters"));
            return;
        }

        self.as_mut().set_running(true);
        self.as_mut().set_progress(0.0);
        self.as_mut()
            .set_status_message(QString::from("Uploading…"));
        self.as_mut().set_last_error(QString::default());
        self.as_mut().set_last_result(QString::default());

        let qt_thread = self.as_ref().qt_thread();
        let qt_thread_progress = qt_thread.clone();

        std::thread::spawn(move || {
            log::info!(
                "StorageController::upload_volume src={src_s} -> pool={pool_s} name={name_s}"
            );

            // Throttle Qt-thread queues: only post an update when the
            // fraction has advanced by at least 0.5%, to avoid swamping
            // the event loop on multi-GiB transfers (~200 updates max).
            let last_frac = std::sync::Mutex::new(-1.0f64);
            let progress = move |frac: f64, msg: &str| {
                let mut last = last_frac.lock().unwrap();
                if frac < 1.0 && frac - *last < 0.005 {
                    return;
                }
                *last = frac;
                drop(last);
                let msg_owned = msg.to_string();
                let _ = qt_thread_progress.queue(move |mut qobj| {
                    qobj.as_mut().set_progress(frac);
                    qobj.as_mut().set_status_message(QString::from(&msg_owned));
                });
            };

            let result = backend_upload_volume(&uri_s, &pool_s, &src_s, &name_s, &progress);

            let _ = qt_thread.queue(move |mut qobj| {
                qobj.as_mut().set_running(false);
                match result {
                    Ok(()) => {
                        qobj.as_mut().set_progress(1.0);
                        qobj.as_mut()
                            .set_status_message(QString::from("Upload complete"));
                        qobj.as_mut().set_last_result(QString::from(&name_s));
                        log::info!("upload_volume ok name={name_s}");
                    }
                    Err(e) => {
                        let msg = format!("upload_volume: {e}");
                        log::warn!("{msg}");
                        qobj.as_mut().set_last_error(QString::from(&msg));
                        qobj.as_mut().set_status_message(QString::default());
                    }
                }
            });
        });
    }

    pub fn create_volume(
        mut self: Pin<&mut Self>,
        uri: &QString,
        pool_uuid: &QString,
        name: &QString,
        capacity_gib: u64,
        format: &QString,
    ) {
        let uri_s = uri.to_string();
        let pool_s = pool_uuid.to_string();
        let name_s = name.to_string();
        let format_s = format.to_string();
        log::info!(
            "StorageController::create_volume pool={pool_s} name={name_s} size={capacity_gib} GiB format={format_s}"
        );

        if name_s.is_empty() || pool_s.is_empty() || capacity_gib == 0 {
            self.as_mut()
                .set_last_error(QString::from("create_volume: missing parameters"));
            return;
        }

        let fmt = if format_s == "raw" { "raw" } else { "qcow2" };
        let capacity_bytes = capacity_gib * 1024 * 1024 * 1024;

        match backend_create_volume(&uri_s, &pool_s, &name_s, capacity_bytes, fmt) {
            Ok(()) => {
                self.as_mut().set_last_error(QString::default());
                self.as_mut().set_last_result(QString::from(&name_s));
                self.as_mut()
                    .set_status_message(QString::from("Volume created"));
            }
            Err(e) => {
                let msg = format!("create_volume: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
                self.as_mut().set_status_message(QString::default());
            }
        }
    }

    pub fn delete_volume(
        mut self: Pin<&mut Self>,
        uri: &QString,
        pool_uuid: &QString,
        vol_name: &QString,
    ) {
        let uri_s = uri.to_string();
        let pool_s = pool_uuid.to_string();
        let name_s = vol_name.to_string();

        if pool_s.is_empty() || name_s.is_empty() {
            self.as_mut()
                .set_last_error(QString::from("delete_volume: missing parameters"));
            return;
        }

        match backend_delete_volume(&uri_s, &pool_s, &name_s) {
            Ok(()) => {
                self.as_mut().set_last_error(QString::default());
                self.as_mut().set_last_result(QString::from(&name_s));
                self.as_mut()
                    .set_status_message(QString::from("Volume deleted"));
            }
            Err(e) => {
                let msg = format!("delete_volume: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
                self.as_mut().set_status_message(QString::default());
            }
        }
    }

    pub fn rename_volume(
        mut self: Pin<&mut Self>,
        uri: &QString,
        pool_uuid: &QString,
        old_name: &QString,
        new_name: &QString,
    ) {
        if *self.as_ref().running() {
            log::warn!("StorageController::rename_volume refused — already running");
            return;
        }

        let uri_s = uri.to_string();
        let pool_s = pool_uuid.to_string();
        let old_name_s = old_name.to_string();
        let new_name_s = new_name.to_string();

        if pool_s.is_empty() || old_name_s.is_empty() || new_name_s.is_empty() {
            self.as_mut()
                .set_last_error(QString::from("rename_volume: missing parameters"));
            return;
        }

        self.as_mut().set_running(true);
        self.as_mut()
            .set_status_message(QString::from("Renaming volume…"));
        self.as_mut().set_last_error(QString::default());
        self.as_mut().set_last_result(QString::default());

        let qt_thread = self.as_ref().qt_thread();
        std::thread::spawn(move || {
            let result = backend_rename_volume(&uri_s, &pool_s, &old_name_s, &new_name_s);

            let _ = qt_thread.queue(move |mut qobj| {
                qobj.as_mut().set_running(false);
                match result {
                    Ok(()) => {
                        qobj.as_mut()
                            .set_status_message(QString::from("Volume renamed"));
                        qobj.as_mut().set_last_result(QString::from(&new_name_s));
                    }
                    Err(e) => {
                        let msg = format!("rename_volume: {e}");
                        log::warn!("{msg}");
                        qobj.as_mut().set_last_error(QString::from(&msg));
                        qobj.as_mut().set_status_message(QString::default());
                    }
                }
            });
        });
    }

    pub fn download_volume(
        mut self: Pin<&mut Self>,
        uri: &QString,
        pool_uuid: &QString,
        vol_name: &QString,
        dest_path: &QString,
    ) {
        if *self.as_ref().running() {
            log::warn!("StorageController::download_volume refused — already running");
            return;
        }

        let uri_s = uri.to_string();
        let pool_s = pool_uuid.to_string();
        let name_s = vol_name.to_string();
        let dest_s = dest_path.to_string();

        if pool_s.is_empty() || name_s.is_empty() || dest_s.is_empty() {
            self.as_mut()
                .set_last_error(QString::from("download_volume: missing parameters"));
            return;
        }

        self.as_mut().set_running(true);
        self.as_mut()
            .set_status_message(QString::from("Downloading volume…"));
        self.as_mut().set_last_error(QString::default());
        self.as_mut().set_last_result(QString::default());

        let qt_thread = self.as_ref().qt_thread();
        std::thread::spawn(move || {
            let result = backend_download_volume(&uri_s, &pool_s, &name_s, &dest_s);

            let _ = qt_thread.queue(move |mut qobj| {
                qobj.as_mut().set_running(false);
                match result {
                    Ok(()) => {
                        qobj.as_mut()
                            .set_status_message(QString::from("Download complete"));
                        qobj.as_mut().set_last_result(QString::from(&dest_s));
                    }
                    Err(e) => {
                        let msg = format!("download_volume: {e}");
                        log::warn!("{msg}");
                        qobj.as_mut().set_last_error(QString::from(&msg));
                        qobj.as_mut().set_status_message(QString::default());
                    }
                }
            });
        });
    }
}
