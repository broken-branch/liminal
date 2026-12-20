// SPDX-License-Identifier: GPL-3.0-only
//
// Which of the kernel's links are a VPN, for the frame's VPN button. Pure, so
// it can be tested without a shell (tests/logic.test.mjs).
.pragma library

// Link kinds that only a VPN makes.
var KINDS = ["wireguard", "ppp", "xfrm", "vti", "vti6", "ipsec"]
// For a link the kernel names no kind for: the names VPN clients give theirs.
var NAMES = /^(wg|tun|tailscale|nordlynx|proton|ppp|vpn)/

// link: one entry of `ip -j -d link show`. True for a VPN interface that is
// up. The button says "connected" on the strength of this, so a link that
// may be something else does not count: a tap device is kind "tun" as well,
// and is what a virtual machine or a container is given for its network
// card (vnet0, tap0), with no VPN anywhere. Tailscale, OpenVPN and the
// others in their usual routed mode make a tun.
function isVpnLink(link) {
  if (!link || !Array.isArray(link.flags) || link.flags.indexOf("UP") === -1) return false
  var info = link.linkinfo && typeof link.linkinfo === "object" ? link.linkinfo : {}
  var kind = String(info.info_kind || "")
  if (kind === "tun") return !info.info_data || String(info.info_data.type || "tun") === "tun"
  if (KINDS.indexOf(kind) !== -1) return true
  // Any other kind (a bridge, a veth pair, a vlan) is not a VPN whatever it
  // is called.
  if (kind) return false
  return NAMES.test(String(link.ifname || ""))
}

// raw: the output of `ip -j -d link show`. The names of the VPN links that
// are up, at most eight, each cut to 32 characters.
function names(raw) {
  var found = []
  try {
    var parsed = JSON.parse(raw)
    for (var i = 0; Array.isArray(parsed) && i < parsed.length && found.length < 8; i++)
      if (isVpnLink(parsed[i])) found.push(String(parsed[i].ifname).slice(0, 32))
  } catch (error) {
    found = []
  }
  return found
}
