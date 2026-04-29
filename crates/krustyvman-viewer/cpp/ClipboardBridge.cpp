// ClipboardBridge — host clipboard ↔ SPICE guest clipboard relay.

#include "ClipboardBridge.h"

#include <QClipboard>
#include <QGuiApplication>
#include <QMimeData>
#include <cstdlib>
#include <cstring>

ClipboardBridge *ClipboardBridge::s_instance = nullptr;

static ClipboardHostChangeCallback g_clipboard_cb = nullptr;
static void *g_clipboard_cb_user_data = nullptr;

ClipboardBridge::ClipboardBridge(QObject *parent) : QObject(parent) {
    auto *cb = QGuiApplication::clipboard();
    if (cb) {
        connect(cb, &QClipboard::dataChanged, this,
                &ClipboardBridge::onClipboardDataChanged);
    }
}

ClipboardBridge *ClipboardBridge::instance() {
    if (!s_instance) {
        s_instance = new ClipboardBridge(QGuiApplication::instance());
    }
    return s_instance;
}

void ClipboardBridge::setEnabled(bool enabled) {
    m_enabled = enabled;
}

void ClipboardBridge::setHostText(const QString &text) {
    auto *cb = QGuiApplication::clipboard();
    if (!cb) return;
    // Don't echo this write back to the guest via the dataChanged signal.
    m_suppressNext = true;
    m_lastText = text;
    cb->setText(text, QClipboard::Clipboard);
}

QString ClipboardBridge::hostText() const {
    auto *cb = QGuiApplication::clipboard();
    if (!cb) return QString();
    return cb->text(QClipboard::Clipboard);
}

void ClipboardBridge::onClipboardDataChanged() {
    if (m_suppressNext) {
        m_suppressNext = false;
        return;
    }
    if (!m_enabled) return;
    auto *cb = QGuiApplication::clipboard();
    if (!cb) return;
    const QString text = cb->text(QClipboard::Clipboard);
    if (text.isEmpty()) return;
    if (text == m_lastText) return;
    m_lastText = text;
    if (g_clipboard_cb) {
        const QByteArray utf8 = text.toUtf8();
        g_clipboard_cb(utf8.constData(), g_clipboard_cb_user_data);
    }
}

// --- C API ---

extern "C" void clipboard_bridge_init() {
    ClipboardBridge::instance();
}

extern "C" void clipboard_bridge_set_callback(ClipboardHostChangeCallback cb,
                                              void *user_data) {
    g_clipboard_cb = cb;
    g_clipboard_cb_user_data = user_data;
}

extern "C" void clipboard_bridge_set_enabled(int enabled) {
    ClipboardBridge::instance()->setEnabled(enabled != 0);
}

extern "C" void clipboard_bridge_set_host_text(const char *utf8) {
    if (!utf8) return;
    ClipboardBridge::instance()->setHostText(QString::fromUtf8(utf8));
}

extern "C" char *clipboard_bridge_get_host_text() {
    const QString text = ClipboardBridge::instance()->hostText();
    if (text.isEmpty()) return nullptr;
    const QByteArray utf8 = text.toUtf8();
    char *buf = static_cast<char *>(std::malloc(utf8.size() + 1));
    if (!buf) return nullptr;
    std::memcpy(buf, utf8.constData(), utf8.size());
    buf[utf8.size()] = '\0';
    return buf;
}

extern "C" void clipboard_bridge_free(char *s) {
    std::free(s);
}
