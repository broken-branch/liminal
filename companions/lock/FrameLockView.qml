// SPDX-License-Identifier: GPL-3.0-only
//
// Caelestia's lock screen (modules/lock/LockSurface.qml and Content.qml) for
// Omarchy's lock service. The screen as it was fades to a flat colour (or blurs), Liminal's frame
// stays where it is with nothing on its bar, and a padlock spins in at the
// middle and opens into a card: what the machine is doing either side, and
// the clock, the date and the password between them. A passed authentication
// folds the card back into the padlock and lets the blur go.
//
// The password field is Omarchy's TextInput, kept whole for what it knows
// about focus, key repeat and input methods, but not drawn: Caelestia's dots
// are drawn from its length.
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Motion.js" as Motion

Item {
  id: root

  // LockHost: Omarchy's LockView properties and signals, and a few more.
  required property var host

  // --- settings --------------------------------------------------------------

  // Liminal's frame is the bar when shell.json's bar.id says so; its settings are
  // the `liminal` object beside it (config/Config.qml in the frame has the same
  // defaults).
  readonly property var barConfig: host.barConfig && typeof host.barConfig === "object" ? host.barConfig : ({})
  readonly property var frameSettings: barConfig.liminal && typeof barConfig.liminal === "object" ? barConfig.liminal : ({})

  function setting(key, fallback, min, max) {
    var raw = frameSettings[key]
    if (typeof raw !== "number" && !(typeof raw === "string" && raw.trim() !== "")) return fallback
    var value = Number(raw)
    return isFinite(value) ? Math.max(min, Math.min(max, value)) : fallback
  }

  // "solid" (the default): the theme's background colour, plain. "screen"
  // (Caelestia's): the screen as it was when it locked, blurred. "wallpaper":
  // the wallpaper, blurred, as Omarchy's lock has it.
  readonly property bool solid: frameSettings.lockBackground !== "wallpaper" && frameSettings.lockBackground !== "screen"
  readonly property bool useScreen: frameSettings.lockBackground !== "wallpaper"

  readonly property bool frameHorizontal: frameSettings.edge !== "left"
  readonly property real frameThickness: setting("thickness", 10, 1, 64)
  readonly property real frameRounding: setting("rounding", 25, 0, 200)
  readonly property real frameBarSize: frameHorizontal
    ? setting("barInnerHeight", 22, 16, 200) + 4
    : setting("barInnerWidth", 40, 16, 200) + Math.max(8, frameThickness) * 2

  // Whether the frame is on this screen right now: it is the bar, and it has
  // not folded away under a fullscreen window. Asked when the lock comes up.
  property bool framed: false

  function refreshFramed() {
    if (String(barConfig.id || "") !== "io.github.broken-branch.liminal") {
      framed = false
      return
    }
    try {
      var name = host.screen ? String(host.screen.name || "") : ""
      var answer = IpcRegistry.call("liminal-frame", "deckInsets", [name])
      framed = answer.ran === true && String(answer.output || "") !== ""
    } catch (e) {
      framed = false
    }
  }

  // --- colours and sizes -----------------------------------------------------

  // The card is the frame's own surface: the theme's bar background.
  readonly property color surface: Util.alpha(Commons.Color.bar.background, 1)
  // Its text is the bar's too, so a light frame gets dark text; the accent and
  // error colours are deepened on a light card to stay readable.
  readonly property bool lightSurface: surface.hslLightness > 0.6
  readonly property color ink: Commons.Color.bar.text
  readonly property color inkSoft: Util.alpha(ink, 0.72)
  readonly property color outline: Util.alpha(ink, 0.5)
  readonly property color container: Util.alpha(ink, 0.06)
  readonly property color containerHigh: Util.alpha(ink, 0.12)
  readonly property color primary: lightSurface ? Qt.darker(Commons.Color.accent, 2.1) : Commons.Color.accent
  readonly property color error: lightSurface ? Qt.darker(Commons.Color.urgent, 1.6) : Commons.Color.urgent
  readonly property string fontFamily: Style.font.family

  // Caelestia's LockTokens: the card is 0.7 of the screen's height and 16:9,
  // the middle column 600 wide on a 1440 screen.
  readonly property real cardHeight: Math.round(height * 0.7)
  readonly property real cardWidth: Math.round(Math.min(cardHeight * 16 / 9, width - (frameThickness + 24) * 2))
  readonly property real centerScale: Math.min(1, height / 1440)
  readonly property real centerWidth: Math.round(Math.min(600 * centerScale, cardWidth - 64))
  readonly property real contentPadding: 16
  readonly property real columnGap: 40
  readonly property real sideWidth: (cardWidth - contentPadding * 2 - centerWidth - columnGap * 2) / 2
  readonly property bool showSides: sideWidth >= 200

  // --- what is typed -----------------------------------------------------------

  readonly property alias buffer: passwordInput.text
  property bool syncingPasswordText: false
  property bool capsLock: false

  function forcePasswordFocus() {
    passwordInput.forceActiveFocus()
  }

  // As in Omarchy's LockView: a held key types nothing, except to delete.
  function dropsAutoRepeat(key) {
    return key !== Qt.Key_Backspace && key !== Qt.Key_Delete
  }

  function syncPasswordText() {
    if (passwordInput.text === host.passwordText) return
    syncingPasswordText = true
    passwordInput.text = host.passwordText
    syncingPasswordText = false
  }

  function restorePasswordFocus() {
    if (host.inputEnabled && passwordInput.enabled && !passwordInput.activeFocus) forcePasswordFocus()
  }

  function submit() {
    var submitted = host.passwordText
    host.passwordTextEdited("")
    if (submitted.length > 0) host.submitPassword(submitted)
  }

  Connections {
    target: root.host

    function onPasswordTextChanged() { root.syncPasswordText() }
    function onInputEnabledChanged() {
      if (!root.host.inputEnabled) return
      // The way out was called off (a lock asked for during it): come back in.
      if (root.leaving && root.host.shown) root.enter()
      Qt.callLater(root.forcePasswordFocus)
    }
    function onShownChanged() { root.host.shown ? root.enter() : root.reset() }
    function onUnlockingChanged() {
      if (!root.host.unlocking) return
      root.leaving = true
      leaveAnim.start()
    }
  }

  // Omarchy's: a VT switch takes the keyboard and nothing gives it back.
  Window.onActiveFocusItemChanged: Qt.callLater(restorePasswordFocus)

  Component.onCompleted: {
    syncPasswordText()
    if (host.inputEnabled) Qt.callLater(forcePasswordFocus)
    if (host.shown) enter()
  }

  Process {
    id: capsProbe

    command: ["bash", "-c", "hyprctl devices -j 2>/dev/null | jq -e 'any(.keyboards[]?; .capsLock == true)' >/dev/null"]
    onExited: function(exitCode) { root.capsLock = exitCode === 0 }
  }

  Timer {
    id: capsTimer

    interval: 80
    onTriggered: if (!capsProbe.running) capsProbe.running = true
  }

  // --- the way in and the way out --------------------------------------------

  // 0: the screen as it was. 1: blurred, with the frame over it.
  property real veil: 0
  // The way out has started and nothing has put the card back since.
  property bool leaving: false

  function reset() {
    enterAnim.stop()
    leaveAnim.stop()
    leaving = false
    veil = 0
    card.opacity = 1
    card.scale = 0
    card.rotation = 180
    card.width = card.closedSize
    card.height = card.closedSize
    cardBackground.radius = card.closedRadius
    padlock.rotation = 180
    padlock.opacity = 1
    content.opacity = 0
    content.scale = 0
  }

  function enter() {
    reset()
    refreshFramed()
    capsTimer.restart()
    enterAnim.start()
  }

  ParallelAnimation {
    id: enterAnim

    Anim { target: root; property: "veil"; to: 1; type: "standardLarge" }
    SequentialAnimation {
      ParallelAnimation {
        Anim { target: card; property: "scale"; to: 1; type: "fastSpatial" }
        Anim {
          target: card; property: "rotation"; to: 360
          duration: Style.duration(Motion.durations.fastSpatial)
          easing.bezierCurve: Motion.curves.standardAccel
        }
      }
      ParallelAnimation {
        Anim { target: padlock; property: "rotation"; to: 360; easing.bezierCurve: Motion.curves.standardDecel }
        Anim { target: padlock; property: "opacity"; to: 0; type: "defaultEffects" }
        Anim { target: content; property: "opacity"; to: 1; type: "defaultEffects" }
        Anim { target: content; property: "scale"; to: 1 }
        Anim { target: cardBackground; property: "radius"; to: card.openRadius }
        Anim { target: card; property: "width"; to: root.cardWidth }
        Anim { target: card; property: "height"; to: root.cardHeight }
      }
    }
  }

  // The service unlocks 620 ms after authentication passes; this is done by
  // then, and nothing here can hold it up.
  ParallelAnimation {
    id: leaveAnim

    Anim { target: card; properties: "width,height"; to: card.closedSize }
    Anim { target: cardBackground; property: "radius"; to: card.closedRadius }
    Anim { target: content; property: "scale"; to: 0 }
    Anim { target: content; property: "opacity"; to: 0; type: "standardSmall" }
    Anim { target: padlock; property: "opacity"; to: 1; type: "standardLarge" }
    Anim { target: root; property: "veil"; to: 0; type: "standardLarge" }
    SequentialAnimation {
      PauseAnimation { duration: Style.duration(Motion.durations.small) }
      Anim { target: card; property: "opacity"; to: 0; type: "standard" }
    }
  }

  // Once open the card follows the screen's size (a monitor changing mode).
  onCardWidthChanged: if (!enterAnim.running && !leaveAnim.running && content.opacity === 1) card.width = cardWidth
  onCardHeightChanged: if (!enterAnim.running && !leaveAnim.running && content.opacity === 1) card.height = cardHeight

  // --- behind the card -------------------------------------------------------

  // The wallpaper, blurred as Omarchy's lock blurs it: the whole backdrop in
  // wallpaper mode, and what is there when the screen could not be captured.
  Item {
    id: wallpaperLayer

    anchors.fill: parent
    visible: !root.solid && !screenLayer.ready
    opacity: root.veil

    Rectangle {
      anchors.fill: parent
      color: Commons.Color.background
    }

    BackgroundMedia {
      id: wallpaper

      readonly property bool video: Util.isVideoPath(root.host.backgroundPath)

      anchors.fill: parent
      path: root.host.loadBackground ? (video ? root.host.videoPosterPath : root.host.backgroundPath) : ""
      version: root.host.backgroundVersion
      versionPrefix: root.host.backgroundVersionPrefix
      cached: true
      constrainDecode: true
      decodeSize: root.host.wallpaperDecodeSize.width > 0 && root.host.wallpaperDecodeSize.height > 0
        ? root.host.wallpaperDecodeSize
        : Qt.size(width, height)
    }

    MultiEffect {
      anchors.fill: wallpaper
      source: wallpaper
      autoPaddingEnabled: false
      blurEnabled: root.host.loadBackground && wallpaper.ready
      blur: 1.0
      blurMax: 128
      blurMultiplier: 1.25
      contrast: -0.08
    }
  }

  // The screen as it was when the lock came up, captured once and blurred in
  // place. The compositor gives no capture once the session is locked, so
  // this asks as it is created.
  Item {
    id: screenLayer

    readonly property bool ready: screenCapture.item !== null && screenCapture.item.hasContent

    anchors.fill: parent
    visible: ready

    layer.enabled: ready && !root.solid
    layer.effect: MultiEffect {
      autoPaddingEnabled: false
      blurEnabled: root.veil > 0
      blur: root.veil
      blurMax: 64
      blurMultiplier: 1
    }

    Loader {
      id: screenCapture

      anchors.fill: parent
      active: root.useScreen && root.host.shown && root.host.screen !== null

      sourceComponent: ScreencopyView {
        captureSource: root.host.screen
      }
    }
  }

  // One flat colour, fading in over the screen as it was and out again.
  Rectangle {
    anchors.fill: parent
    visible: root.solid
    opacity: root.veil
    color: Util.alpha(Commons.Color.background, 1)
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    onClicked: { root.host.wakeRequested(); root.forcePasswordFocus() }
    onPositionChanged: root.host.wakeRequested()
  }

  // The frame, where it was, with nothing on its bar. One rectangle whose
  // border is the frame: it starts far outside the screen, so every edge is
  // covered however wide, and its inner corners have the frame's rounding.
  Item {
    anchors.fill: parent
    visible: root.framed
    opacity: root.veil
    clip: true

    Rectangle {
      readonly property real reach: 240
      readonly property real holeX: root.frameHorizontal ? root.frameThickness : root.frameBarSize
      readonly property real holeY: root.frameHorizontal ? root.frameBarSize : root.frameThickness

      x: holeX - border.width
      y: holeY - border.width
      width: parent.width - holeX - root.frameThickness + border.width * 2
      height: parent.height - holeY - root.frameThickness + border.width * 2
      radius: root.frameRounding + border.width
      color: "transparent"
      border.width: reach + root.frameThickness
      border.color: Commons.Color.bar.background
    }
  }

  // --- the card --------------------------------------------------------------

  Item {
    id: card

    readonly property real closedSize: padlock.implicitHeight + 64
    readonly property real closedRadius: closedSize / 4
    readonly property real openRadius: 42

    anchors.centerIn: parent
    width: closedSize
    height: closedSize
    rotation: 180
    scale: 0

    Rectangle {
      id: cardBackground

      anchors.fill: parent
      color: root.surface
      radius: card.closedRadius

      layer.enabled: !root.solid
      layer.effect: MultiEffect {
        shadowEnabled: true
        blurMax: 15
        shadowColor: Qt.rgba(0, 0, 0, 0.7)
      }
    }

    Text {
      id: padlock

      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: "\u{F033E}"
      color: root.ink
      font.family: root.fontFamily
      font.pixelSize: 96
      rotation: 180
    }

    RowLayout {
      id: content

      anchors.centerIn: parent
      width: root.cardWidth - root.contentPadding * 2
      height: root.cardHeight - root.contentPadding * 2
      spacing: root.columnGap
      opacity: 0
      scale: 0

      ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        visible: root.showSides
        spacing: 12

        LockFetch {
          Layout.fillWidth: true
          view: root
          stats: stats
        }

        LockMedia {
          Layout.fillWidth: true
          Layout.fillHeight: true
          view: root
        }
      }

      LockCenter {
        Layout.preferredWidth: root.centerWidth
        Layout.fillWidth: !root.showSides
        Layout.fillHeight: true
        Layout.alignment: Qt.AlignHCenter
        view: root
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        visible: root.showSides
        spacing: 12

        LockResources {
          Layout.fillWidth: true
          view: root
          stats: stats
        }

        LockNotifs {
          Layout.fillWidth: true
          Layout.fillHeight: true
          view: root
        }
      }
    }
  }

  LockStats {
    id: stats

    running: root.host.shown && root.showSides
  }

  // Omarchy's password field (LockView.qml), not drawn.
  TextInput {
    id: passwordInput

    width: 1
    height: 1
    opacity: 0
    activeFocusOnPress: false
    enabled: root.host.inputEnabled && !root.host.authenticatingPassword
    readOnly: root.host.authenticatingPassword
    echoMode: TextInput.Password
    passwordMaskDelay: 0
    cursorVisible: false

    onTextChanged: {
      if (!root.syncingPasswordText) root.host.passwordTextEdited(text)
      if (text.length > 0) root.host.wakeRequested()
      if (text.length > 0 && root.host.failureMessage.length > 0) root.host.clearFailureRequested()
    }

    onAccepted: root.submit()

    Keys.onPressed: function(event) {
      root.host.wakeRequested()
      if (event.key === Qt.Key_CapsLock) capsTimer.restart()
      if (event.isAutoRepeat && root.dropsAutoRepeat(event.key)) {
        event.accepted = true
        return
      }
      if (event.key === Qt.Key_Escape || (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_U)) {
        root.host.passwordTextEdited("")
        event.accepted = true
      }
    }
  }
}
