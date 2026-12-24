// SPDX-License-Identifier: GPL-3.0-only
//
// Caelestia's modules/lock/Center.qml and center/: the clock, the date, the
// password pill and the line under it, in the middle of the column. The
// clock and the date are in the desktop clock's format (ClockFormat.js). What is typed
// shows as Caelestia's row of dots, each arriving as a larger shape that
// settles into a dot; Caelestia draws Material shapes for that, these are
// rounded squares.
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Commons as Commons
import "ClockFormat.js" as ClockFormat

ColumnLayout {
  id: root

  required property var view

  readonly property var host: view.host
  readonly property real centerWidth: view.centerWidth
  readonly property real pillScale: Math.max(0.8, view.centerScale)
  readonly property bool hasBuffer: view.buffer.length > 0

  spacing: 20

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // The clock ticks only while the lock is on screen.
  property date now: new Date()

  Timer {
    interval: 1000
    repeat: true
    running: root.host.shown
    triggeredOnStart: true
    onTriggered: root.now = new Date()
  }

  // The desktop clock's format, from its entry in shell.json's bar layout:
  // the hours the way it shows them, and its date. Day and month names
  // follow the Omarchy language, as they do on the desktop.
  readonly property var formats: ClockFormat.lockFormats(view.barConfig)
  readonly property var formatLocale: Qt.locale(Commons.I18n.formatLocale)
  // Hours and AM/PM together, since Qt counts to twelve only beside AM/PM.
  readonly property var hourParts: root.now.toLocaleString(root.formatLocale,
    root.formats.period ? root.formats.hour + "'\n'" + root.formats.period : root.formats.hour).split("\n")
  readonly property string dateText: {
    var week = ClockFormat.isoWeek(root.now.getFullYear(), root.now.getMonth(), root.now.getDate())
    week = week.split("").map(function(digit) { return Commons.I18n.formatNumber(digit) }).join("")
    return root.now.toLocaleString(root.formatLocale, ClockFormat.withWeek(root.formats.date, week))
  }

  // The clock, the date and the password sit together in the middle.
  Item { Layout.fillHeight: true }

  // --- clock -----------------------------------------------------------------

  Item {
    id: clock

    // As large as before, unless the separator or AM/PM would make the clock
    // wider than the column: then as large as fits.
    readonly property int fullSize: Math.round(root.centerWidth * 0.36)
    readonly property real fullWidth: fullMetrics.advanceWidth + (period.visible ? fullPeriodMetrics.advanceWidth + 8 : 0)
    readonly property int digitSize: Math.floor(fullSize * Math.min(1, root.centerWidth / Math.max(1, fullWidth)))

    TextMetrics {
      id: fullMetrics

      text: hours.text + (separator.visible ? separator.text : " ") + minutes.text
      font.family: root.view.fontFamily
      font.pixelSize: clock.fullSize
      font.bold: true
    }

    TextMetrics {
      id: fullPeriodMetrics

      text: period.text
      font.family: root.view.fontFamily
      font.pixelSize: Math.round(clock.fullSize * 0.2)
      font.weight: Font.DemiBold
    }

    Layout.alignment: Qt.AlignHCenter
    implicitWidth: minutes.x + minutes.implicitWidth + (period.visible ? period.implicitWidth + 8 : 0)
    implicitHeight: hourMetrics.tightBoundingRect.height

    Text {
      id: hours

      y: -(hourMetrics.tightBoundingRect.y - hourMetrics.boundingRect.y)
      textFormat: Text.PlainText
      text: root.hourParts[0]
      color: root.view.primary
      font.family: root.view.fontFamily
      font.pixelSize: clock.digitSize
      font.bold: true

      TextMetrics { id: hourMetrics; text: hours.text; font: hours.font }
    }

    Text {
      id: minutes

      x: hours.implicitWidth + (separator.visible ? separator.implicitWidth : 8)
      y: -(minuteMetrics.tightBoundingRect.y - minuteMetrics.boundingRect.y)
      textFormat: Text.PlainText
      text: Qt.formatTime(root.now, "mm")
      color: root.view.ink
      font: hours.font

      TextMetrics { id: minuteMetrics; text: minutes.text; font: minutes.font }
    }

    // What the desktop clock's format has between the hours and the minutes:
    // the colon of "h:mm".
    Text {
      id: separator

      visible: text !== ""
      x: hours.implicitWidth
      y: hours.y
      textFormat: Text.PlainText
      text: root.formats.separator
      color: root.view.ink
      font: hours.font
    }

    // AM or PM, where the desktop clock shows it.
    Text {
      id: period

      visible: text !== ""
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      textFormat: Text.PlainText
      text: root.hourParts.length > 1 ? root.hourParts[1] : ""
      color: root.view.inkSoft
      font.family: root.view.fontFamily
      font.pixelSize: Math.round(clock.digitSize * 0.2)
      font.weight: Font.DemiBold
    }
  }

  Text {
    Layout.alignment: Qt.AlignHCenter
    textFormat: Text.PlainText
    text: root.dateText.toUpperCase()
    color: root.view.ink
    font.family: root.view.fontFamily
    font.pixelSize: Style.font.heading
    font.weight: Font.DemiBold
  }

  // --- password --------------------------------------------------------------

  Rectangle {
    id: pill

    // Never narrower than its hint, which a small screen's column would cut.
    readonly property real fullWidth: Math.max(root.centerWidth * 0.8, restWidth)
    // The icon and the arrow are squares as high as the row: asking them for
    // their width would ask the layout this width decides, which with
    // animations off settled too narrow and cut the hint.
    readonly property real restWidth: placeholderMetrics.width + 2 * (implicitHeight - 2 * row.anchors.margins) + row.spacing * 2 + 24

    Layout.alignment: Qt.AlignHCenter
    Layout.topMargin: Math.round(36 * root.view.centerScale)
    implicitWidth: root.hasBuffer ? fullWidth : Math.min(fullWidth, restWidth)
    implicitHeight: Math.round(48 * root.pillScale)
    radius: height / 2
    color: root.view.container

    Behavior on implicitWidth { Anim {} }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.IBeamCursor
      onClicked: { root.host.wakeRequested(); root.view.forcePasswordFocus() }
    }

    RowLayout {
      id: row

      anchors.fill: parent
      anchors.margins: 4
      spacing: 12

      // What can open the lock, or that a password is being checked.
      Item {
        id: leading

        Layout.fillHeight: true
        implicitWidth: height

        Text {
          anchors.centerIn: parent
          visible: !root.host.authenticatingPassword
          textFormat: Text.PlainText
          text: root.host.fingerprintConfigured
            ? (root.host.fingerprintUnavailable ? "\u{F0EB1}" : "\u{F0237}")
            : "\u{F033E}"
          color: root.host.fingerprintConfigured && root.host.fingerprintUnavailable ? root.view.error : root.view.inkSoft
          font.family: root.view.fontFamily
          font.pixelSize: Math.round(20 * root.pillScale)
        }

        Rectangle {
          id: spinner

          anchors.centerIn: parent
          visible: root.host.authenticatingPassword
          width: parent.height - 16
          height: width
          radius: width / 2
          color: "transparent"
          border.width: 2
          border.color: root.view.containerHigh

          Rectangle {
            width: 6
            height: 6
            radius: 3
            color: root.view.primary
            anchors.horizontalCenter: parent.horizontalCenter
            y: -2
          }

          RotationAnimation on rotation {
            running: spinner.visible && !Style.reduceMotion
            from: 0
            to: 360
            duration: 900
            loops: Animation.Infinite
          }
        }
      }

      Item {
        id: field

        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true

        TextMetrics {
          id: placeholderMetrics

          text: placeholder.text
          font: placeholder.font
        }

        Text {
          id: placeholder

          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: root.host.authenticatingPassword ? Commons.I18n.t("lock.checking") : Commons.I18n.t("lock.enterPassword")
          color: root.host.authenticatingPassword ? root.view.ink : root.view.outline
          font.family: root.view.fontFamily
          font.pixelSize: Math.round(Style.font.title * root.pillScale / 0.8)
          opacity: root.hasBuffer ? 0 : 1

          Behavior on opacity { Anim { type: "defaultEffects" } }
        }

        ListModel { id: dots }

        Connections {
          target: root.view

          function onBufferChanged() {
            var length = root.view.buffer.length
            if (length === 0) dots.clear()
            while (dots.count > length) dots.remove(dots.count - 1)
            while (dots.count < length) dots.append({ turn: Math.random() * 90 })
          }
        }

        ListView {
          id: dotList

          readonly property real dotSize: Math.round(12 * root.pillScale / 0.8)

          anchors.verticalCenter: parent.verticalCenter
          // Centred while it fits; the newest dot stays in view once it does not.
          x: contentWidth > field.width ? field.width - contentWidth : (field.width - contentWidth) / 2
          width: contentWidth
          height: dotSize * 1.5
          orientation: Qt.Horizontal
          spacing: 4
          interactive: false
          model: dots

          Behavior on x { Anim {} }

          delegate: Item {
            id: dot

            required property real turn

            width: dotList.dotSize
            height: dotList.height

            ListView.onRemove: leave.start()

            Rectangle {
              id: dotShape

              anchors.centerIn: parent
              width: dotList.dotSize * 1.5
              height: width
              radius: width * 0.3
              rotation: dot.turn
              color: root.view.ink
            }

            SequentialAnimation {
              running: true

              ParallelAnimation {
                Anim { target: dot; property: "opacity"; from: 0; to: 1; type: "defaultEffects" }
                Anim { target: dot; property: "scale"; from: 0; to: 1; type: "fastSpatial" }
              }
              PauseAnimation { duration: Style.duration(180) }
              ParallelAnimation {
                Anim { target: dotShape; property: "radius"; to: dotShape.width / 2; type: "defaultEffects" }
                Anim { target: dotShape; property: "scale"; to: 2 / 3; type: "fastSpatial" }
              }
            }

            SequentialAnimation {
              id: leave

              PropertyAction { target: dot; property: "ListView.delayRemove"; value: true }
              ParallelAnimation {
                Anim { target: dot; property: "opacity"; to: 0; type: "defaultEffects" }
                Anim { target: dot; property: "scale"; to: 0.5 }
              }
              PropertyAction { target: dot; property: "ListView.delayRemove"; value: false }
            }
          }
        }
      }

      // Enter: a quiet arrow until something is typed, then the accent.
      Rectangle {
        id: enter

        Layout.fillHeight: true
        implicitWidth: height
        radius: height / 2
        color: root.hasBuffer ? root.view.primary : root.view.containerHigh
        scale: !root.hasBuffer ? 1 : enterMouse.pressed ? 0.8 : 1

        Behavior on scale { Anim { type: "fastSpatial" } }
        Behavior on color { ColorAnimation { duration: Style.duration(200) } }

        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: Commons.I18n.rightToLeft ? "\u{F004D}" : "\u{F0054}"
          color: root.hasBuffer ? root.view.surface : root.view.inkSoft
          font.family: root.view.fontFamily
          font.pixelSize: Math.round(20 * root.pillScale)
        }

        MouseArea {
          id: enterMouse

          anchors.fill: parent
          hoverEnabled: true
          cursorShape: root.hasBuffer ? Qt.PointingHandCursor : Qt.ArrowCursor
          onClicked: {
            root.host.wakeRequested()
            if (root.hasBuffer && root.host.inputEnabled && !root.host.authenticatingPassword) root.view.submit()
          }
        }
      }
    }
  }

  // --- the line under it -------------------------------------------------------

  Item {
    id: messages

    // A failed attempt, or a reader that cannot be reached.
    readonly property string problem: root.host.failureMessage.length > 0
      ? root.host.failureMessage
      : (root.host.fingerprintConfigured && root.host.fingerprintUnavailable ? Commons.I18n.t("lock.fingerprintUnavailable") : "")
    readonly property string note: root.view.capsLock ? strings.t("capsLock") : ""

    Layout.fillWidth: true
    implicitHeight: Math.max(problemText.implicitHeight, noteText.implicitHeight)

    onProblemChanged: {
      if (problem) {
        problemText.text = problem
        leaveProblem.stop()
        if (problemText.scale < 1) arriveProblem.restart()
        else flashProblem.restart()
      } else {
        arriveProblem.stop()
        flashProblem.stop()
        leaveProblem.start()
      }
    }

    // Each further failure flashes the line again.
    Connections {
      target: root.host

      function onFailedAttemptsChanged() {
        if (root.host.failedAttempts > 0 && problemText.scale >= 1) flashProblem.restart()
      }
    }

    Text {
      id: noteText

      anchors.left: parent.left
      anchors.right: parent.right
      textFormat: Text.PlainText
      text: messages.note
      color: root.view.inkSoft
      font.family: root.view.fontFamily
      font.pixelSize: Style.font.bodySmall
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.WrapAtWordBoundaryOrAnywhere
      opacity: messages.note && !messages.problem ? 1 : 0
      scale: messages.note && !messages.problem ? 1 : 0.7

      Behavior on opacity { Anim { type: "defaultEffects" } }
      Behavior on scale { Anim {} }
    }

    Text {
      id: problemText

      anchors.left: parent.left
      anchors.right: parent.right
      textFormat: Text.PlainText
      color: root.view.error
      font.family: root.view.fontFamily
      font.pixelSize: Style.font.bodySmall
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.WrapAtWordBoundaryOrAnywhere
      opacity: 0
      scale: 0.7
    }

    Anim {
      id: arriveProblem

      target: problemText
      properties: "scale,opacity"
      to: 1
      type: "defaultEffects"
      onFinished: flashProblem.restart()
    }

    SequentialAnimation {
      id: flashProblem

      loops: 2

      NumberAnimation { target: problemText; property: "opacity"; to: 0.3; duration: Style.duration(200) }
      NumberAnimation { target: problemText; property: "opacity"; to: 1; duration: Style.duration(200) }
    }

    ParallelAnimation {
      id: leaveProblem

      Anim { target: problemText; property: "scale"; to: 0.7; type: "standardLarge" }
      Anim { target: problemText; property: "opacity"; to: 0; type: "standardLarge" }
    }
  }

  Item { Layout.fillHeight: true }
}
