// Bridge layer — Rust QObjects that expose krustyvman-backend to QML.
//
// Each submodule declares a `#[cxx_qt::bridge]` and has a matching entry
// in build.rs's `QmlModule::rust_files` list so the cxx-qt build pipeline
// can pick up its generated moc + qmltyperegistrar code.

pub mod app_controller;
pub mod backup_controller;
pub mod host_devices;
pub mod host_info;
pub mod os_catalog;
pub mod perf_series;
pub mod snapshots;
pub mod vm_details;
