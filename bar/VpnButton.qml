// SPDX-License-Identifier: GPL-3.0-only
//
// The frame's VPN button. Lit while a VPN interface is up (WireGuard, a tun
// device, Tailscale, NordLynx, PPP, IPsec), dimmed otherwise. It reads the
// kernel's links rather than any one VPN client (VpnLinks.js says which
// count), and listens for link changes instead of polling.
//
// While NetworkManager is still bringing a VPN up, the button is yellow. That
// state is asked of nmcli: often for a few seconds after a click, so the
// button answers at once, then once a second until the connection is up or
// has given up.
//
//   left   toggle the VPN: liminal.vpnToggle from shell.json if set, otherwise
//          NordVPN, Tailscale or the first NetworkManager VPN, whichever is
//          installed
//   right  open Omarchy's network panel
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "VpnLinks.js" as VpnLinks

BarWidget {
  id: root

  // Names of the VPN interfaces that are up.
  property var links: []
  readonly property bool connected: links.length > 0
  // NetworkManager has a VPN on its way up.
  property bool connecting: false
  readonly property string toggleCommand: bar && bar.config ? String(bar.config.vpnToggle || "") : ""

  // Tried in order when shell.json names no command. Its two arguments are
  // the title and body of the notice shown when no VPN client is found.
  readonly property string defaultToggle: "
    if command -v nordvpn >/dev/null 2>&1; then
      if nordvpn status 2>/dev/null | grep -q 'Status: Connected'; then nordvpn disconnect; else nordvpn connect; fi
    elif command -v tailscale >/dev/null 2>&1; then
      if tailscale status >/dev/null 2>&1; then tailscale down; else tailscale up; fi
    elif command -v nmcli >/dev/null 2>&1 && name=$(nmcli -t -f NAME,TYPE connection show 2>/dev/null | awk -F: '$2 == \"vpn\" || $2 == \"wireguard\" { print $1; exit }') && [ -n \"$name\" ]; then
      if nmcli -t -f NAME connection show --active | grep -Fxq -- \"$name\"; then nmcli connection down \"$name\"; else nmcli connection up \"$name\"; fi
    else
      omarchy-notification-send \"$1\" \"$2\"
    fi"

  function update(raw) {
    links = VpnLinks.names(raw)
  }

  function updateConnecting(raw) {
    var lines = String(raw || "").split("\n")
    var found = false
    for (var i = 0; i < lines.length && !found; i++) {
      var fields = lines[i].split(":")
      found = (fields[0] === "vpn" || fields[0] === "wireguard") && fields[1] === "activating"
    }
    connecting = found
  }

  function toggle() {
    watch.fast = 20
    watch.restart()
    if (toggleCommand) Quickshell.execDetached(["bash", "-lc", toggleCommand])
    else Quickshell.execDetached(["bash", "-c", defaultToggle, "liminal-vpn", strings.t("vpn.title"), strings.t("vpn.none")])
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("../i18n")
  }

  WidgetButton {
    id: button

    anchors.fill: parent
    bar: root.bar
    text: root.connected ? "\u{F099D}" : "\u{F0499}"
    active: root.connecting || root.connected
    // The shell's palette has no green or yellow of its own.
    activeColor: root.connecting ? "#fbc02d" : "#4caf50"
    dimmed: !root.connecting && !root.connected
    tooltipText: root.connecting ? strings.t("vpn.connecting", "VPN connecting")
      : root.connected ? strings.t("vpn.on").arg(root.links.join(", ")) : strings.t("vpn.off")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        if (root.bar && typeof root.bar.summonBarWidget === "function") root.bar.summonBarWidget("omarchy.network")
      } else {
        root.toggle()
      }
    }
  }

  Process {
    id: query

    command: ["ip", "-j", "-d", "link", "show"]
    running: true
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.update(text)
    }
  }

  // One line per link change; several arrive together, so wait for the last.
  // setpriv: it goes with the shell even when the shell is killed or crashes.
  Process {
    command: ["setpriv", "--pdeathsig", "TERM", "ip", "monitor", "link"]
    running: true
    stdout: SplitParser {
      onRead: settle.restart()
    }
  }

  Timer {
    id: settle
    interval: 400
    onTriggered: {
      if (!query.running) query.running = true
      watch.fast = Math.max(watch.fast, 4)
      if (!watch.running) watch.restart()
    }
  }

  Process {
    id: nmState

    command: ["bash", "-c", "command -v nmcli >/dev/null 2>&1 || exit 0; nmcli -t -f TYPE,STATE connection show --active"]
    running: true
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.updateConnecting(text)
    }
  }

  // Asks for the state: every quarter second for the first few after a click
  // or a link change, then every second for as long as a VPN is on its way up.
  Timer {
    id: watch

    property int fast: 0

    interval: fast > 0 ? 250 : 1000
    repeat: true
    onTriggered: {
      if (fast > 0) fast--
      else if (!root.connecting) { stop(); return }
      if (!nmState.running) nmState.running = true
    }
  }
}
