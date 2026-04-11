// krustyvman-backend — pure-Rust libvirt logic, UI-agnostic.
//
// Lifted verbatim from the legacy `src/backend/` tree during the GTK4 → Qt6
// migration. Contains every libvirt-facing concern: connection management,
// domain CRUD + XML parsing, snapshots, storage, networks, host info,
// performance sampling, host devices, OS info, VMware/VirtualBox import.
//
// No GUI dependencies — only `virt`, `quick-xml`, and friends.

pub mod backup;
pub mod connection;
pub mod domain;
pub mod domain_xml;
pub mod error;
pub mod network;
pub mod nodedev;
pub mod osinfo;
pub mod performance;
pub mod snapshot;
pub mod storage;
pub mod types;
pub mod virtualbox;
pub mod vmware;
