// SPDX-License-Identifier: GPL-3.0-only
//
// What the lock service draws on each screen. It takes everything Omarchy's
// LockView takes and gives back the same four signals, and hands them to
// FrameLockView, Caelestia's lock screen. That file is loaded by name, so if it
// (or anything it uses) does not compile, after an Omarchy update that changed
// what it builds on, say, this draws Omarchy's own LockView instead: a lock
// screen that cannot be typed into is the one failure this must not have.
import QtQuick

Item {
  id: root

  // Omarchy's LockView, property for property.
  property string backgroundPath: ""
  property string videoPosterPath: ""
  property int backgroundVersion: 0
  property string backgroundVersionPrefix: "v"
  property size wallpaperDecodeSize: Qt.size(0, 0)
  property bool fingerprintConfigured: false
  property bool fingerprintUnavailable: false
  property bool authenticatingPassword: false
  property string failureMessage: ""
  property int failedAttempts: 0
  property bool inputEnabled: true
  property bool loadBackground: true
  property string passwordText: ""

  // On screen: always for a lock surface, which exists only while locked, and
  // while it is up for the preview window, which is always there.
  property bool shown: true
  // Authentication passed; the session unlocks in a moment.
  property bool unlocking: false
  property var screen: null
  // shell.json's bar subtree: whether Liminal's frame is the bar, and its settings.
  property var barConfig: null
  // Milliseconds since the epoch.
  property double lockedSince: 0

  signal submitPassword(string password)
  signal passwordTextEdited(string password)
  signal clearFailureRequested()
  signal wakeRequested()

  // FrameLockView, once loaded.
  readonly property alias view: frameView.item

  readonly property bool fallback: frameView.status === Loader.Error
    || (frameView.status === Loader.Null && frameView.tried)

  Loader {
    id: frameView

    property bool tried: false

    anchors.fill: parent
    Component.onCompleted: {
      setSource(Qt.resolvedUrl("FrameLockView.qml"), { host: root })
      tried = true
    }
    onStatusChanged: {
      if (status === Loader.Error) console.warn("Liminal lock: FrameLockView did not load; drawing Omarchy's lock view")
    }
  }

  Loader {
    anchors.fill: parent
    active: root.fallback

    sourceComponent: LockView {
      backgroundPath: root.backgroundPath
      videoPosterPath: root.videoPosterPath
      backgroundVersion: root.backgroundVersion
      backgroundVersionPrefix: root.backgroundVersionPrefix
      wallpaperDecodeSize: root.wallpaperDecodeSize
      fingerprintConfigured: root.fingerprintConfigured
      fingerprintUnavailable: root.fingerprintUnavailable
      authenticatingPassword: root.authenticatingPassword
      failureMessage: root.failureMessage
      failedAttempts: root.failedAttempts
      inputEnabled: root.inputEnabled
      loadBackground: root.loadBackground
      passwordText: root.passwordText
      onSubmitPassword: function(password) { root.submitPassword(password) }
      onPasswordTextEdited: function(password) { root.passwordTextEdited(password) }
      onClearFailureRequested: root.clearFailureRequested()
      onWakeRequested: root.wakeRequested()
    }
  }
}
