use glib::subclass::prelude::*;
use gtk4 as gtk;
use gtk::prelude::*;
use libadwaita as adw;

use crate::config;
use crate::ui::window::Window;

mod imp {
    use super::*;
    use gio::subclass::prelude::ApplicationImpl;
    use gtk::subclass::prelude::GtkApplicationImpl;
    use adw::subclass::prelude::AdwApplicationImpl;

    #[derive(Debug, Default)]
    pub struct KrustyvmanApplication;

    #[glib::object_subclass]
    impl ObjectSubclass for KrustyvmanApplication {
        const NAME: &'static str = "KrustyvmanApplication";
        type Type = super::KrustyvmanApplication;
        type ParentType = adw::Application;
    }

    impl ObjectImpl for KrustyvmanApplication {}

    impl ApplicationImpl for KrustyvmanApplication {
        fn activate(&self) {
            let app = self.obj();
            let window = Window::new(app.upcast_ref());
            window.present();
        }
    }

    impl GtkApplicationImpl for KrustyvmanApplication {}
    impl AdwApplicationImpl for KrustyvmanApplication {}
}

glib::wrapper! {
    pub struct KrustyvmanApplication(ObjectSubclass<imp::KrustyvmanApplication>)
        @extends adw::Application, gtk::Application, gio::Application,
        @implements gio::ActionGroup, gio::ActionMap;
}

impl KrustyvmanApplication {
    pub fn new() -> Self {
        glib::Object::builder()
            .property("application-id", config::APP_ID)
            .build()
    }
}
