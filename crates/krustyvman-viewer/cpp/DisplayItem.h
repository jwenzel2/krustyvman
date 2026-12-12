// DisplayItem — QQuickPaintedItem that blits a SPICE framebuffer.
//
// The SPICE GLib thread calls display_item_post_frame() (a C function)
// which copies pixel data and schedules a repaint via QMetaObject::invokeMethod.
// Only one DisplayItem instance exists at a time (singleton via s_instance).

#ifndef DISPLAYITEM_H
#define DISPLAYITEM_H

#include <QImage>
#include <QMutex>
#include <QSet>
#include <QQuickPaintedItem>

class DisplayItem : public QQuickPaintedItem {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(int frameWidth READ frameWidth NOTIFY frameSizeChanged)
    Q_PROPERTY(int frameHeight READ frameHeight NOTIFY frameSizeChanged)
    Q_PROPERTY(int scaleMode READ scaleMode WRITE setScaleMode NOTIFY scaleModeChanged)
    Q_PROPERTY(double zoomFactor READ zoomFactor WRITE setZoomFactor NOTIFY zoomFactorChanged)
    Q_PROPERTY(bool fullscreenActive READ fullscreenActive WRITE setFullscreenActive NOTIFY fullscreenActiveChanged)
    // virt-manager style keyboard grab: when enabled, clicking into the
    // display grabs the keyboard so host shortcuts reach the guest; pressing
    // and releasing Ctrl+Alt releases it. Only effective where the platform
    // supports grabs (X11) — keyboardGrabbed reports what actually happened.
    Q_PROPERTY(bool grabKeyboardEnabled READ grabKeyboardEnabled WRITE setGrabKeyboardEnabled NOTIFY grabKeyboardEnabledChanged)
    Q_PROPERTY(bool keyboardGrabbed READ keyboardGrabbed NOTIFY keyboardGrabbedChanged)

public:
    enum ScaleMode {
        ScaleAlways = 0,
        ScaleNever = 1,
        ScaleFullscreenOnly = 2,
    };
    Q_ENUM(ScaleMode)

    explicit DisplayItem(QQuickItem *parent = nullptr);
    ~DisplayItem() override;

    void paint(QPainter *painter) override;

    int frameWidth() const;
    int frameHeight() const;

    int scaleMode() const { return m_scaleMode; }
    void setScaleMode(int m);

    double zoomFactor() const { return m_zoomFactor; }
    void setZoomFactor(double z);

    bool fullscreenActive() const { return m_fullscreenActive; }
    void setFullscreenActive(bool f);

    bool grabKeyboardEnabled() const { return m_grabKeyboardEnabled; }
    void setGrabKeyboardEnabled(bool e);
    bool keyboardGrabbed() const { return m_keyboardGrabbed; }

    Q_INVOKABLE void releaseKeyboardGrab();

    /// Save the current framebuffer to an image file. Format inferred from
    /// extension (png/jpg/bmp). Returns true on success.
    Q_INVOKABLE bool saveScreenshot(const QString &path);

    /// Called from any thread — copies BGRA data and schedules repaint.
    void postFrame(const uint8_t *data, int width, int height, int stride);

    static DisplayItem *instance() { return s_instance; }

signals:
    void frameSizeChanged();
    void scaleModeChanged();
    void zoomFactorChanged();
    void fullscreenActiveChanged();
    void grabKeyboardEnabledChanged();
    void keyboardGrabbedChanged();
    void doRepaint(); // internal: cross-thread repaint trigger

    // Input forwarding signals (connected in QML to ViewerController).
    void mousePressed(int x, int y, int button);
    void mouseReleased(int x, int y, int button);
    void mouseMoved(int x, int y, int buttons);
    // Wheel delta in 1/8-degree units (one notch == 120), sign matches
    // Qt (positive == scroll up / away from user).
    void mouseWheel(int deltaX, int deltaY);
    void keyPressed(int nativeScanCode);
    void keyReleased(int nativeScanCode);

protected:
    void mousePressEvent(QMouseEvent *event) override;
    void mouseReleaseEvent(QMouseEvent *event) override;
    void mouseMoveEvent(QMouseEvent *event) override;
    void wheelEvent(QWheelEvent *event) override;
    void keyPressEvent(QKeyEvent *event) override;
    void keyReleaseEvent(QKeyEvent *event) override;
    void focusOutEvent(QFocusEvent *event) override;

private slots:
    void onDoRepaint();

private:
    // Returns the destination rectangle the framebuffer paints into, in
    // item-local coordinates, accounting for scaleMode and zoomFactor.
    QRectF destRect() const;
    QPoint toFrameCoords(const QPointF &pos) const;
    bool shouldScaleFit() const;
    void tryGrabKeyboard();
    void releaseHeldKeys();

    QImage m_image;
    mutable QMutex m_mutex;
    int m_scaleMode = ScaleAlways;
    double m_zoomFactor = 1.0;
    bool m_fullscreenActive = false;
    bool m_grabKeyboardEnabled = true;
    bool m_keyboardGrabbed = false;
    // XT scancodes currently held down in the guest, so we can release them
    // when focus leaves (otherwise Alt+Tab away leaves Alt stuck down).
    QSet<quint32> m_heldKeys;
    // Ctrl+Alt release-grab chord tracking.
    bool m_chordArmed = false;
    static DisplayItem *s_instance;
};

// C API for Rust FFI — posts a frame to the singleton DisplayItem.
extern "C" {
    void display_item_post_frame(const uint8_t *data, int width, int height,
                                 int stride);
}

#endif // DISPLAYITEM_H
