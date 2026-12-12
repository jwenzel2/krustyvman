// Bridge layer — Rust QObjects that expose krustyvman-backend to QML.
//
// Each submodule declares a `#[cxx_qt::bridge]` and has a matching entry
// in build.rs's `QmlModule::rust_files` list so the cxx-qt build pipeline
// can pick up its generated moc + qmltyperegistrar code.

pub mod app_controller;
pub mod app_instance;
pub mod backup_controller;
pub mod convert_controller;
pub mod storage_controller;
pub mod host_devices;
pub mod host_info;
pub mod network_details;
pub mod os_catalog;
pub mod perf_series;
pub mod pool_details;
pub mod snapshots;
pub mod vm_details;
pub mod volumes;
