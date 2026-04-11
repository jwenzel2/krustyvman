// Phase 2 slice 7: PerfSeries bridge — rolling perf buffers for one VM.
//
// Exposed as a QML singleton. QML navigates to the Performance page with
// `PerfSeries.startPolling(uri, uuid, diskTargets, ifaceTargets)`, then binds
// the rolling QStringLists (stringified f64s) to a ChartView. Leaving the
// page calls `stopPolling()` which flips an internal flag the worker
// thread checks on each tick.
//
// Delta calculation is done in Rust on the Qt thread after the worker
// delivers the raw RawPerfSample via CxxQtThread::queue. Previous-sample
// state lives in the Rust struct (non-qproperty fields).

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;

        include!("cxx-qt-lib/qstringlist.h");
        type QStringList = cxx_qt_lib::QStringList;
    }

    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        #[qproperty(QString, current_uri)]
        #[qproperty(QString, current_uuid)]
        #[qproperty(QString, last_error)]
        // Rolling buffers — each string is an f64 formatted via {:.3}.
        // Bound length: MAX_SAMPLES (60) — oldest is dropped on push.
        #[qproperty(QStringList, cpu_series)]
        #[qproperty(QStringList, mem_used_percent_series)]
        #[qproperty(QStringList, mem_used_mib_series)]
        #[qproperty(QStringList, disk_read_series)]
        #[qproperty(QStringList, disk_write_series)]
        #[qproperty(QStringList, net_rx_series)]
        #[qproperty(QStringList, net_tx_series)]
        // Latest values for headline labels next to the chart.
        #[qproperty(f64, cpu_percent_latest)]
        #[qproperty(f64, mem_used_percent_latest)]
        #[qproperty(f64, mem_used_mib_latest)]
        #[qproperty(f64, mem_total_mib_latest)]
        #[qproperty(f64, disk_read_bps_latest)]
        #[qproperty(f64, disk_write_bps_latest)]
        #[qproperty(f64, net_rx_bps_latest)]
        #[qproperty(f64, net_tx_bps_latest)]
        #[qproperty(bool, polling)]
        type PerfSeries = super::PerfSeriesRust;

        #[qinvokable]
        fn start_polling(
            self: Pin<&mut PerfSeries>,
            uri: &QString,
            uuid: &QString,
            disk_targets: &QStringList,
            iface_targets: &QStringList,
        );

        #[qinvokable]
        fn stop_polling(self: Pin<&mut PerfSeries>);

        #[qinvokable]
        fn clear(self: Pin<&mut PerfSeries>);
    }

    impl cxx_qt::Threading for PerfSeries {}
}

use core::pin::Pin;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::{QList, QString, QStringList};
use krustyvman_backend::{performance::collect_perf_sample, types::RawPerfSample};

const MAX_SAMPLES: usize = 60;

fn qsl_to_vec(list: &QStringList) -> Vec<String> {
    // QStringList doesn't expose a direct iterator in cxx-qt-lib 0.7.
    // Go via QList<QString> which does.
    let qlist: QList<QString> = QList::<QString>::from(list);
    qlist.iter().map(|s| s.to_string()).collect()
}

fn push_rolling(series: &QStringList, value: f64) -> QStringList {
    let mut qlist: QList<QString> = QList::<QString>::from(series);
    if qlist.len() >= MAX_SAMPLES as isize {
        qlist.remove(0);
    }
    qlist.append(QString::from(&format!("{value:.3}")));
    QStringList::from(&qlist)
}

/// Shared stop flag — the polling thread reads this on every tick and
/// exits when the Qt thread flips it via `stop_polling()`.
#[derive(Default)]
struct PollState {
    stop: bool,
}

pub struct PerfSeriesRust {
    current_uri: QString,
    current_uuid: QString,
    last_error: QString,
    cpu_series: QStringList,
    mem_used_percent_series: QStringList,
    mem_used_mib_series: QStringList,
    disk_read_series: QStringList,
    disk_write_series: QStringList,
    net_rx_series: QStringList,
    net_tx_series: QStringList,
    cpu_percent_latest: f64,
    mem_used_percent_latest: f64,
    mem_used_mib_latest: f64,
    mem_total_mib_latest: f64,
    disk_read_bps_latest: f64,
    disk_write_bps_latest: f64,
    net_rx_bps_latest: f64,
    net_tx_bps_latest: f64,
    polling: bool,
    // Non-qproperty state — previous sample for delta math.
    prev_sample: Option<(Instant, RawPerfSample)>,
    poll_state: Option<Arc<Mutex<PollState>>>,
}

impl Default for PerfSeriesRust {
    fn default() -> Self {
        Self {
            current_uri: QString::default(),
            current_uuid: QString::default(),
            last_error: QString::default(),
            cpu_series: QStringList::default(),
            mem_used_percent_series: QStringList::default(),
            mem_used_mib_series: QStringList::default(),
            disk_read_series: QStringList::default(),
            disk_write_series: QStringList::default(),
            net_rx_series: QStringList::default(),
            net_tx_series: QStringList::default(),
            cpu_percent_latest: 0.0,
            mem_used_percent_latest: 0.0,
            mem_used_mib_latest: 0.0,
            mem_total_mib_latest: 0.0,
            disk_read_bps_latest: 0.0,
            disk_write_bps_latest: 0.0,
            net_rx_bps_latest: 0.0,
            net_tx_bps_latest: 0.0,
            polling: false,
            prev_sample: None,
            poll_state: None,
        }
    }
}

impl qobject::PerfSeries {
    /// Bind the singleton to a VM and spawn the worker thread. Safe to
    /// call again to switch VMs: any in-flight poller is stopped first.
    pub fn start_polling(
        mut self: Pin<&mut Self>,
        uri: &QString,
        uuid: &QString,
        disk_targets: &QStringList,
        iface_targets: &QStringList,
    ) {
        // Stop any existing poller before rebinding.
        self.as_mut().stop_polling();
        self.as_mut().clear();

        self.as_mut().set_current_uri(uri.clone());
        self.as_mut().set_current_uuid(uuid.clone());

        let uri_s = uri.to_string();
        let uuid_s = uuid.to_string();
        let disks = qsl_to_vec(disk_targets);
        let ifaces = qsl_to_vec(iface_targets);

        let state = Arc::new(Mutex::new(PollState::default()));
        self.as_mut().rust_mut().poll_state = Some(Arc::clone(&state));
        self.as_mut().set_polling(true);

        let qt_thread = self.as_ref().qt_thread();
        std::thread::spawn(move || {
            log::debug!("PerfSeries polling thread started uuid={uuid_s}");
            loop {
                if state.lock().map(|s| s.stop).unwrap_or(true) {
                    break;
                }
                match collect_perf_sample(&uri_s, &uuid_s, &disks, &ifaces) {
                    Ok(sample) => {
                        let now = Instant::now();
                        if qt_thread
                            .queue(move |qobj| {
                                qobj.apply_sample(now, sample);
                            })
                            .is_err()
                        {
                            break;
                        }
                    }
                    Err(e) => {
                        let msg = format!("collect_perf_sample: {e}");
                        log::debug!("{msg}");
                        let msg_owned = msg.clone();
                        if qt_thread
                            .queue(move |mut qobj| {
                                qobj.as_mut().set_last_error(QString::from(&msg_owned));
                            })
                            .is_err()
                        {
                            break;
                        }
                    }
                }
                std::thread::sleep(Duration::from_secs(2));
            }
            log::debug!("PerfSeries polling thread exiting");
        });
    }

    pub fn stop_polling(mut self: Pin<&mut Self>) {
        if let Some(state) = self.as_mut().rust_mut().poll_state.take() {
            if let Ok(mut s) = state.lock() {
                s.stop = true;
            }
        }
        self.as_mut().set_polling(false);
    }

    /// Wipe all series + prev-sample state. Called on rebind and on
    /// explicit QML clear.
    pub fn clear(mut self: Pin<&mut Self>) {
        self.as_mut().set_cpu_series(QStringList::default());
        self.as_mut()
            .set_mem_used_percent_series(QStringList::default());
        self.as_mut()
            .set_mem_used_mib_series(QStringList::default());
        self.as_mut().set_disk_read_series(QStringList::default());
        self.as_mut().set_disk_write_series(QStringList::default());
        self.as_mut().set_net_rx_series(QStringList::default());
        self.as_mut().set_net_tx_series(QStringList::default());
        self.as_mut().set_cpu_percent_latest(0.0);
        self.as_mut().set_mem_used_percent_latest(0.0);
        self.as_mut().set_mem_used_mib_latest(0.0);
        self.as_mut().set_mem_total_mib_latest(0.0);
        self.as_mut().set_disk_read_bps_latest(0.0);
        self.as_mut().set_disk_write_bps_latest(0.0);
        self.as_mut().set_net_rx_bps_latest(0.0);
        self.as_mut().set_net_tx_bps_latest(0.0);
        self.as_mut().set_last_error(QString::default());
        self.as_mut().rust_mut().prev_sample = None;
    }

    /// Called on the Qt thread via CxxQtThread::queue when a new raw
    /// sample arrives. Computes deltas against prev_sample and pushes
    /// into the rolling series.
    pub fn apply_sample(mut self: Pin<&mut Self>, now: Instant, sample: RawPerfSample) {
        let prev = self.as_mut().rust_mut().prev_sample.take();

        // Always update mem_total / mem_used latest — these are absolute.
        let mem_total_kib = sample.memory_total_kib as f64;
        let mem_unused_kib = sample.memory_unused_kib as f64;
        let mem_used_kib = if mem_unused_kib > 0.0 {
            mem_total_kib - mem_unused_kib
        } else {
            mem_total_kib
        };
        let mem_used_percent = if mem_total_kib > 0.0 {
            (mem_used_kib / mem_total_kib * 100.0).clamp(0.0, 100.0)
        } else {
            0.0
        };
        let mem_used_mib = mem_used_kib / 1024.0;
        let mem_total_mib = mem_total_kib / 1024.0;
        self.as_mut().set_mem_used_percent_latest(mem_used_percent);
        self.as_mut().set_mem_used_mib_latest(mem_used_mib);
        self.as_mut().set_mem_total_mib_latest(mem_total_mib);

        if let Some((prev_time, prev_sample)) = prev {
            let wall_delta_ns = now.duration_since(prev_time).as_nanos() as f64;
            if wall_delta_ns > 0.0 {
                let cpu_delta =
                    (sample.cpu_time_ns as f64) - (prev_sample.cpu_time_ns as f64);
                let denom = wall_delta_ns * sample.nr_vcpus.max(1) as f64;
                let cpu_percent = ((cpu_delta / denom) * 100.0).clamp(0.0, 100.0);

                let wall_delta_sec = wall_delta_ns / 1_000_000_000.0;
                let disk_rd =
                    (sample.disk_rd_bytes - prev_sample.disk_rd_bytes).max(0) as f64
                        / wall_delta_sec;
                let disk_wr =
                    (sample.disk_wr_bytes - prev_sample.disk_wr_bytes).max(0) as f64
                        / wall_delta_sec;
                let net_rx =
                    (sample.net_rx_bytes - prev_sample.net_rx_bytes).max(0) as f64
                        / wall_delta_sec;
                let net_tx =
                    (sample.net_tx_bytes - prev_sample.net_tx_bytes).max(0) as f64
                        / wall_delta_sec;

                // Push into rolling series.
                let cpu_s = push_rolling(self.as_ref().cpu_series(), cpu_percent);
                self.as_mut().set_cpu_series(cpu_s);
                let memp_s =
                    push_rolling(self.as_ref().mem_used_percent_series(), mem_used_percent);
                self.as_mut().set_mem_used_percent_series(memp_s);
                let memm_s = push_rolling(self.as_ref().mem_used_mib_series(), mem_used_mib);
                self.as_mut().set_mem_used_mib_series(memm_s);
                let drd_s = push_rolling(self.as_ref().disk_read_series(), disk_rd);
                self.as_mut().set_disk_read_series(drd_s);
                let dwr_s = push_rolling(self.as_ref().disk_write_series(), disk_wr);
                self.as_mut().set_disk_write_series(dwr_s);
                let nrx_s = push_rolling(self.as_ref().net_rx_series(), net_rx);
                self.as_mut().set_net_rx_series(nrx_s);
                let ntx_s = push_rolling(self.as_ref().net_tx_series(), net_tx);
                self.as_mut().set_net_tx_series(ntx_s);

                // Latest scalars.
                self.as_mut().set_cpu_percent_latest(cpu_percent);
                self.as_mut().set_disk_read_bps_latest(disk_rd);
                self.as_mut().set_disk_write_bps_latest(disk_wr);
                self.as_mut().set_net_rx_bps_latest(net_rx);
                self.as_mut().set_net_tx_bps_latest(net_tx);
                self.as_mut().set_last_error(QString::default());
                log::debug!(
                    "PerfSeries tick cpu={cpu_percent:.1}% mem={mem_used_percent:.1}% drd={disk_rd:.0} dwr={disk_wr:.0}"
                );
            }
        }

        self.as_mut().rust_mut().prev_sample = Some((now, sample));
    }
}
