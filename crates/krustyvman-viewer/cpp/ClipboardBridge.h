// ClipboardBridge — bridges QGuiApplication::clipboard() to the SPICE Rust
// layer. A singleton QObject listens for host clipboard changes and forwards
// UTF-8 text via a registered C callback; conversely, Rust pushes guest
// clipboard text onto the host via clipboard_bridge_set_host_text().
//
// Only one ClipboardBridge exists at a time. It is created on first use of
// the extern "C" API and owned by the application.

#ifndef CLIPBOARDBRIDGE_H
#define CLIPBOARDBRIDGE_H

#include <QObject>
#include <QString>

class ClipboardBridge : public QObject {
    Q_OBJECT

public:
    static ClipboardBridge *instance();

    // When enabled, host clipboard changes fire the registered callback.
    void setEnabled(bool enabled);
    bool isEnabled() const { return m_enabled; }

    // Push guest-originated text onto the host clipboard. Suppresses the
    // next dataChanged signal so we don't echo the text back to the guest.
    void setHostText(const QString &text);

    // Returns the current host clipboard text (UTF-8 in a std::string-like
    // form via extern "C" accessor). Empty if clipboard has no text.
    QString hostText() const;

private slots:
    void onClipboardDataChanged();

private:
    explicit ClipboardBridge(QObject *parent = nullptr);
    ~ClipboardBridge() override = default;

    bool m_enabled = false;
    bool m_suppressNext = false;
    QString m_lastText;

    static ClipboardBridge *s_instance;
};

// --- C API for Rust FFI ---
//
// Called from Rust whenever the host clipboard text changes while enabled.
// Text is UTF-8, NUL-terminated. Lifetime is the duration of the call; copy
// before returning.
using ClipboardHostChangeCallback = void (*)(const char *utf8, void *user_data);

extern "C" {
    // Idempotent: creates the bridge if it doesn't exist yet.
    void clipboard_bridge_init();
    // Register the callback invoked when the host clipboard changes. Pass
    // nullptr to unregister.
    void clipboard_bridge_set_callback(ClipboardHostChangeCallback cb,
                                       void *user_data);
    // Enable/disable host→guest forwarding. Enabling does not immediately
    // push the current text — the caller grabs explicitly if it wants to.
    void clipboard_bridge_set_enabled(int enabled);
    // Push guest text onto host clipboard (UTF-8, NUL-terminated).
    void clipboard_bridge_set_host_text(const char *utf8);
    // Duplicate the current host clipboard text. Returns NULL if the
    // clipboard has no text. Caller must free with clipboard_bridge_free().
    char *clipboard_bridge_get_host_text();
    void clipboard_bridge_free(char *s);
}

#endif // CLIPBOARDBRIDGE_H
