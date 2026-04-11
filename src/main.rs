mod application;
mod config;
mod models;
mod ui;

// Legacy GTK4 crate now consumes the backend from its dedicated crate.
// These re-exports keep `crate::backend::*` and `crate::error::*` paths
// resolving for the existing GTK4 UI code until Phase 6 deletes it.
pub use krustyvman_backend as backend;
pub use krustyvman_backend::error;

use gtk4::prelude::*;

fn main() {
    env_logger::init();

    let app = application::KrustyvmanApplication::new();
    app.run();
}
