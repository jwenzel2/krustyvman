// DisplayItem — QQuickPaintedItem that blits a SPICE framebuffer.

#include "DisplayItem.h"
#include <QKeyEvent>
#include <QMouseEvent>
#include <QFocusEvent>
#include <QPainter>
#include <QQuickWindow>
#include <QWheelEvent>

// Translate a Qt nativeScanCode to a PC XT scancode for SPICE.
//
// On Linux, Qt (both xcb and wayland platforms) reports nativeScanCode as the
// evdev keycode + 8. We subtract 8 and index into an evdev→XT table. Position-
// based scancodes are what the guest OS expects; the host keyboard layout
// (Qt::Key) is deliberately ignored so that the guest applies its own layout.
//
// Values >= 0x100 use the 0xe0 extended prefix (arrows, right modifiers,
// nav cluster, keypad enter/slash, meta keys) and are encoded as 0xe0XX —
// spice_inputs_channel_key_press splits the bytes internally.
static quint32 evdevToXt(quint32 nativeScanCode) {
    if (nativeScanCode < 8) return 0;
    const quint32 code = nativeScanCode - 8;
    switch (code) {
    case 1:   return 0x01;       // ESC
    case 2:   return 0x02;       // 1
    case 3:   return 0x03;       // 2
    case 4:   return 0x04;       // 3
    case 5:   return 0x05;       // 4
    case 6:   return 0x06;       // 5
    case 7:   return 0x07;       // 6
    case 8:   return 0x08;       // 7
    case 9:   return 0x09;       // 8
    case 10:  return 0x0a;       // 9
    case 11:  return 0x0b;       // 0
    case 12:  return 0x0c;       // -
    case 13:  return 0x0d;       // =
    case 14:  return 0x0e;       // Backspace
    case 15:  return 0x0f;       // Tab
    case 16:  return 0x10;       // Q
    case 17:  return 0x11;       // W
    case 18:  return 0x12;       // E
    case 19:  return 0x13;       // R
    case 20:  return 0x14;       // T
    case 21:  return 0x15;       // Y
    case 22:  return 0x16;       // U
    case 23:  return 0x17;       // I
    case 24:  return 0x18;       // O
    case 25:  return 0x19;       // P
    case 26:  return 0x1a;       // [
    case 27:  return 0x1b;       // ]
    case 28:  return 0x1c;       // Enter
    case 29:  return 0x1d;       // LCtrl
    case 30:  return 0x1e;       // A
    case 31:  return 0x1f;       // S
    case 32:  return 0x20;       // D
    case 33:  return 0x21;       // F
    case 34:  return 0x22;       // G
    case 35:  return 0x23;       // H
    case 36:  return 0x24;       // J
    case 37:  return 0x25;       // K
    case 38:  return 0x26;       // L
    case 39:  return 0x27;       // ;
    case 40:  return 0x28;       // '
    case 41:  return 0x29;       // `
    case 42:  return 0x2a;       // LShift
    case 43:  return 0x2b;       // backslash
    case 44:  return 0x2c;       // Z
    case 45:  return 0x2d;       // X
    case 46:  return 0x2e;       // C
    case 47:  return 0x2f;       // V
    case 48:  return 0x30;       // B
    case 49:  return 0x31;       // N
    case 50:  return 0x32;       // M
    case 51:  return 0x33;       // ,
    case 52:  return 0x34;       // .
    case 53:  return 0x35;       // /
    case 54:  return 0x36;       // RShift
    case 55:  return 0x37;       // KP *
    case 56:  return 0x38;       // LAlt
    case 57:  return 0x39;       // Space
    case 58:  return 0x3a;       // CapsLock
    case 59:  return 0x3b;       // F1
    case 60:  return 0x3c;       // F2
    case 61:  return 0x3d;       // F3
    case 62:  return 0x3e;       // F4
    case 63:  return 0x3f;       // F5
    case 64:  return 0x40;       // F6
    case 65:  return 0x41;       // F7
    case 66:  return 0x42;       // F8
    case 67:  return 0x43;       // F9
    case 68:  return 0x44;       // F10
    case 69:  return 0x45;       // NumLock
    case 70:  return 0x46;       // ScrollLock
    case 71:  return 0x47;       // KP 7
    case 72:  return 0x48;       // KP 8
    case 73:  return 0x49;       // KP 9
    case 74:  return 0x4a;       // KP -
    case 75:  return 0x4b;       // KP 4
    case 76:  return 0x4c;       // KP 5
    case 77:  return 0x4d;       // KP 6
    case 78:  return 0x4e;       // KP +
    case 79:  return 0x4f;       // KP 1
    case 80:  return 0x50;       // KP 2
    case 81:  return 0x51;       // KP 3
    case 82:  return 0x52;       // KP 0
    case 83:  return 0x53;       // KP .
    case 86:  return 0x56;       // ISO <> (102nd key)
    case 87:  return 0x57;       // F11
    case 88:  return 0x58;       // F12
    // Extended (0xe0 prefix)
    case 96:  return 0xe01c;     // KP Enter
    case 97:  return 0xe01d;     // RCtrl
    case 98:  return 0xe035;     // KP /
    case 99:  return 0xe037;     // PrintScreen
    case 100: return 0xe038;     // RAlt
    case 102: return 0xe047;     // Home
    case 103: return 0xe048;     // Up
    case 104: return 0xe049;     // PageUp
    case 105: return 0xe04b;     // Left
    case 106: return 0xe04d;     // Right
    case 107: return 0xe04f;     // End
    case 108: return 0xe050;     // Down
    case 109: return 0xe051;     // PageDown
    case 110: return 0xe052;     // Insert
    case 111: return 0xe053;     // Delete
    case 125: return 0xe05b;     // LMeta / LSuper
    case 126: return 0xe05c;     // RMeta / RSuper
    case 127: return 0xe05d;     // Menu
    default:  return 0;
    }
}

DisplayItem *DisplayItem::s_instance = nullptr;

DisplayItem::DisplayItem(QQuickItem *parent)
    : QQuickPaintedItem(parent) {
    s_instance = this;
    setAcceptedMouseButtons(Qt::AllButtons);
    setFlag(ItemAcceptsInputMethod, true);
    setFillColor(Qt::black);
    setAntialiasing(false);

    // Cross-thread repaint trigger: doRepaint() is emitted from the SPICE
    // thread, onDoRepaint() runs on the GUI thread.
    connect(this, &DisplayItem::doRepaint, this, &DisplayItem::onDoRepaint,
            Qt::QueuedConnection);
}

DisplayItem::~DisplayItem() {
    if (s_instance == this)
        s_instance = nullptr;
}

bool DisplayItem::shouldScaleFit() const {
    switch (m_scaleMode) {
    case ScaleAlways: return true;
    case ScaleNever:  return false;
    case ScaleFullscreenOnly: return m_fullscreenActive;
    default: return true;
    }
}

QRectF DisplayItem::destRect() const {
    // Caller holds m_mutex if needed; we only read primitive sizes.
    const int fw = m_image.width();
    const int fh = m_image.height();
    if (fw <= 0 || fh <= 0 || width() <= 0 || height() <= 0)
        return QRectF();

    if (shouldScaleFit()) {
        QSizeF scaled =
            QSizeF(fw, fh).scaled(QSizeF(width(), height()), Qt::KeepAspectRatio);
        return QRectF((width() - scaled.width()) / 2.0,
                      (height() - scaled.height()) / 2.0,
                      scaled.width(), scaled.height());
    }

    // 1:1 mode with user-controlled zoom factor.
    const double zw = fw * m_zoomFactor;
    const double zh = fh * m_zoomFactor;
    return QRectF((width() - zw) / 2.0, (height() - zh) / 2.0, zw, zh);
}

void DisplayItem::paint(QPainter *painter) {
    QMutexLocker lock(&m_mutex);
    if (m_image.isNull()) {
        return;
    }
    QRectF dest = destRect();
    if (dest.isEmpty())
        return;

    painter->setRenderHint(QPainter::SmoothPixmapTransform,
                           m_zoomFactor != 1.0 || shouldScaleFit());
    painter->drawImage(dest, m_image);
}

void DisplayItem::setScaleMode(int m) {
    if (m == m_scaleMode) return;
    m_scaleMode = m;
    emit scaleModeChanged();
    update();
}

void DisplayItem::setZoomFactor(double z) {
    if (z < 0.1) z = 0.1;
    if (z > 8.0) z = 8.0;
    if (qFuzzyCompare(z, m_zoomFactor)) return;
    m_zoomFactor = z;
    emit zoomFactorChanged();
    update();
}

void DisplayItem::setFullscreenActive(bool f) {
    if (f == m_fullscreenActive) return;
    m_fullscreenActive = f;
    emit fullscreenActiveChanged();
    update();
}

bool DisplayItem::saveScreenshot(const QString &path) {
    QMutexLocker lock(&m_mutex);
    if (m_image.isNull())
        return false;
    return m_image.save(path);
}

int DisplayItem::frameWidth() const {
    QMutexLocker lock(&m_mutex);
    return m_image.width();
}

int DisplayItem::frameHeight() const {
    QMutexLocker lock(&m_mutex);
    return m_image.height();
}

void DisplayItem::postFrame(const uint8_t *data, int w, int h, int stride) {
    QMutexLocker lock(&m_mutex);
    bool sizeChanged = (m_image.width() != w || m_image.height() != h);

    // Deep-copy the pixel data from the SPICE shared buffer.
    m_image = QImage(data, w, h, stride, QImage::Format_RGB32).copy();

    // Unlock BEFORE emitting signals — QML property bindings use
    // DirectConnection and will call frameWidth()/frameHeight()
    // synchronously, which also lock m_mutex.  Emitting while the
    // mutex is held deadlocks on the non-recursive QMutex.
    lock.unlock();

    if (sizeChanged)
        emit frameSizeChanged();
    emit doRepaint(); // queued → runs onDoRepaint on GUI thread
}

void DisplayItem::onDoRepaint() {
    update();
}

// --- Input forwarding ---

QPoint DisplayItem::toFrameCoords(const QPointF &pos) const {
    const int fw = m_image.width();
    const int fh = m_image.height();
    QRectF dest = destRect();
    if (fw <= 0 || fh <= 0 || dest.isEmpty())
        return QPoint(0, 0);

    int x = static_cast<int>((pos.x() - dest.x()) * fw / dest.width());
    int y = static_cast<int>((pos.y() - dest.y()) * fh / dest.height());
    return QPoint(qBound(0, x, fw - 1), qBound(0, y, fh - 1));
}

void DisplayItem::setGrabKeyboardEnabled(bool e) {
    if (e == m_grabKeyboardEnabled) return;
    m_grabKeyboardEnabled = e;
    if (!e) releaseKeyboardGrab();
    emit grabKeyboardEnabledChanged();
}

void DisplayItem::tryGrabKeyboard() {
    if (!m_grabKeyboardEnabled || m_keyboardGrabbed) return;
    QQuickWindow *w = window();
    if (!w) return;
    // Returns false on platforms without client-initiated grabs (Wayland);
    // in that case we simply don't claim to have grabbed anything.
    if (w->setKeyboardGrabEnabled(true)) {
        m_keyboardGrabbed = true;
        emit keyboardGrabbedChanged();
    }
}

void DisplayItem::releaseKeyboardGrab() {
    m_chordArmed = false;
    if (!m_keyboardGrabbed) return;
    if (QQuickWindow *w = window())
        w->setKeyboardGrabEnabled(false);
    m_keyboardGrabbed = false;
    emit keyboardGrabbedChanged();
}

void DisplayItem::releaseHeldKeys() {
    const auto held = m_heldKeys;
    m_heldKeys.clear();
    for (quint32 xt : held)
        emit keyReleased(static_cast<int>(xt));
}

void DisplayItem::focusOutEvent(QFocusEvent *event) {
    releaseHeldKeys();
    releaseKeyboardGrab();
    QQuickPaintedItem::focusOutEvent(event);
}

void DisplayItem::mousePressEvent(QMouseEvent *event) {
    tryGrabKeyboard();
    QMutexLocker lock(&m_mutex);
    QPoint p = toFrameCoords(event->position());
    lock.unlock();
    emit mousePressed(p.x(), p.y(), static_cast<int>(event->button()));
    event->accept();
}

void DisplayItem::mouseReleaseEvent(QMouseEvent *event) {
    QMutexLocker lock(&m_mutex);
    QPoint p = toFrameCoords(event->position());
    lock.unlock();
    emit mouseReleased(p.x(), p.y(), static_cast<int>(event->button()));
    event->accept();
}

void DisplayItem::mouseMoveEvent(QMouseEvent *event) {
    QMutexLocker lock(&m_mutex);
    QPoint p = toFrameCoords(event->position());
    lock.unlock();
    emit mouseMoved(p.x(), p.y(), static_cast<int>(event->buttons()));
    event->accept();
}

void DisplayItem::wheelEvent(QWheelEvent *event) {
    // angleDelta() is in 1/8-degree units; standard mouse wheel notches
    // are ±120 (== 15°). High-res trackpads emit smaller values — the
    // Rust side accumulates them into SPICE button clicks.
    const QPoint d = event->angleDelta();
    if (d.x() != 0 || d.y() != 0) {
        emit mouseWheel(d.x(), d.y());
    }
    event->accept();
}

static bool isCtrl(quint32 xt) { return xt == 0x1d || xt == 0xe01d; }
static bool isAlt(quint32 xt) { return xt == 0x38 || xt == 0xe038; }

void DisplayItem::keyPressEvent(QKeyEvent *event) {
    const quint32 xt = evdevToXt(event->nativeScanCode());
    if (xt != 0) {
        if (!event->isAutoRepeat()) {
            m_heldKeys.insert(xt);
            // Arm the release chord only while nothing but Ctrl/Alt is held.
            bool onlyModifiers = true;
            bool ctrl = false, alt = false;
            for (quint32 k : std::as_const(m_heldKeys)) {
                ctrl |= isCtrl(k);
                alt |= isAlt(k);
                onlyModifiers &= isCtrl(k) || isAlt(k);
            }
            m_chordArmed = onlyModifiers && ctrl && alt;
        }
        emit keyPressed(static_cast<int>(xt));
    }
    event->accept();
}

void DisplayItem::keyReleaseEvent(QKeyEvent *event) {
    const quint32 xt = evdevToXt(event->nativeScanCode());
    if (xt != 0) {
        if (!event->isAutoRepeat()) {
            m_heldKeys.remove(xt);
            if (m_chordArmed && m_keyboardGrabbed && (isCtrl(xt) || isAlt(xt))) {
                // Ctrl+Alt pressed and released on its own: give the
                // keyboard back to the host. The guest still gets the
                // releases so its modifier state stays consistent.
                emit keyReleased(static_cast<int>(xt));
                releaseHeldKeys();
                releaseKeyboardGrab();
                event->accept();
                return;
            }
            m_chordArmed = false;
        }
        emit keyReleased(static_cast<int>(xt));
    }
    event->accept();
}

// --- C API for Rust FFI ---

void display_item_post_frame(const uint8_t *data, int width, int height,
                             int stride) {
    auto *item = DisplayItem::instance();
    if (item) {
        item->postFrame(data, width, height, stride);
    }
}
