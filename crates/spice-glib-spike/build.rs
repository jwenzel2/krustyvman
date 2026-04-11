// Probe spice-client-glib-2.0 + glib-2.0 + gobject-2.0 via pkg-config and
// emit cargo link metadata. We use raw FFI for everything (no glib-rs crate)
// because the goal of this spike is to prove the GTK-free SPICE path with
// the smallest possible Rust dependency footprint.

fn main() {
    pkg_config::Config::new()
        .atleast_version("0.40")
        .probe("spice-client-glib-2.0")
        .expect("spice-client-glib-2.0 not found via pkg-config");

    pkg_config::probe_library("glib-2.0").expect("glib-2.0 not found");
    pkg_config::probe_library("gobject-2.0").expect("gobject-2.0 not found");
}
