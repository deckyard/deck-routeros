# routeros

`@deckyard/routeros` drives a MikroTik™ router over the RouterOS™ binary API.
Most guides cover one topic, and [Remote-access VPN](vpn.md) covers L2TP,
SSTP and OpenVPN™ together; the [cheatsheet](cheatsheet.md) lists every
function, constant and struct. MikroTik's
[RouterOS documentation](https://help.mikrotik.com/docs/) describes the menus
behind the paths.

**Infrastructure as Code (IaC).** A router's configuration becomes a Jennifer
program: kept in version control, reviewed, and re-run like any other code.
Many `add*` and `setup*` helpers are idempotent (by name, interface or
comment; the [cheatsheet](cheatsheet.md) says which), so a script can be
applied again to bring a router back to the configuration it describes; the
others add a new item on every run. `plan` and `apply` work from a desired
state instead: they list and send the changes that bring the rows the program
owns there, undo them when a step fails, and find drift
([Infrastructure as code](iac.md)).

This deck is part of [Deckyard](https://github.com/deckyard), community decks for [Jennifer](https://jennifer-lang.dev/).

## Conventions

Snippets assume a connection:

```jennifer
import "@deckyard/routeros/" as mt;

def c as mt.Client init mt.connectTLS("192.168.88.1", "admin", "secret");
# ... snippet ...
mt.disconnect($c);
```

- **Errors.** Input rejected locally throws `Error{kind: "routeros"}` before
  anything is sent. A router refusal or a failed login throws
  `mikrotik.MikrotikError` (kind `"mikrotik"`); a router that cannot be
  reached throws `net.NetError` (kind `"net"`), a deadline `"timeout"`, a
  dropped connection `"closed"`, a reply over the `mikrotik` client's size
  caps `"limit"` (jennifer 0.27.0 and later; close the client then). All
  carry a readable `message`.
- **Ids.** RouterOS gives every list item an id like `"*3"`. `add*` functions
  return it, structs carry it in `.id`, and the generic verbs take it. Most
  helpers take a name or a comment instead, because ids change when an item is
  re-created.
- **Verbose mode.** `$c = mt.setVerbose($c, true);` prints every command sent,
  with credentials redacted; `MT_VERBOSE=1` sets it when connecting. See
  [core.md](core.md).

Every topic has a read-only example in
[`examples/`](https://github.com/deckyard/deck-routeros/tree/main/examples):
`MT_HOST=... MT_USER=... MT_PASSWORD=... jennifer run examples/<topic>.j`.

## Guides

| Guide | Covers |
|---|---|
| [core.md](core.md) | connecting, the generic add/set/remove verbs, shared validation |
| [iac.md](iac.md) | infrastructure as code: a desired state, its plan, apply with undo, drift checks |
| [interfaces.md](interfaces.md) | listing, enabling, renaming physical and virtual interfaces |
| [interfacelist.md](interfacelist.md) | interface lists: WAN/LAN groups for firewall matching |
| [lte.md](lte.md) | LTE / cellular uplink: signal, APN, backup WAN |
| [ethernet.md](ethernet.md) | port settings: speed, duplex, MTU, PoE, link state |
| [bonding.md](bonding.md) | link aggregation: LACP trunks, failover bundles |
| [bridges.md](bridges.md) | bridges and bridge ports (virtual switches) |
| [switch.md](switch.md) | switch chip: hardware offload inventory and verification |
| [vlans.md](vlans.md) | 802.1Q tagged interfaces |
| [firewall.md](firewall.md) | filter rules: the builder, comment handles, shortcuts |
| [nat.md](nat.md) | masquerade and port forwarding |
| [upnp.md](upnp.md) | UPnP: LAN devices open their own port forwards |
| [trafficflow.md](trafficflow.md) | NetFlow™ / IPFIX export to a collector |
| [raw.md](raw.md) | firewall raw: pre-conntrack drop / notrack |
| [addresslist.md](addresslist.md) | firewall address lists: one rule, living list |
| [mangle.md](mangle.md) | packet marking: queue marks, policy routing, MSS clamp |
| [contrack.md](contrack.md) | connection tracking: the live connection table |
| [ip.md](ip.md) | IP addresses on interfaces |
| [ipv6.md](ipv6.md) | IPv6: the stack switch, addresses, router advertisements |
| [arp.md](arp.md) | the ARP table: who is on the LAN, pinned bindings |
| [neighbor.md](neighbor.md) | neighbor discovery: what is on this segment (LLDP/CDP/MNDP) |
| [dhcp.md](dhcp.md) | DHCP server, leases, and the WAN-side DHCP client |
| [ppp.md](ppp.md) | PPPoE dial-in WAN (DSL/fiber) |
| [hotspot.md](hotspot.md) | the captive guest portal: vouchers, bypass, walled garden |
| [vpn.md](vpn.md) | remote-access VPN: L2TP, SSTP, OpenVPN, IKEv2, PPP users |
| [dns.md](dns.md) | resolver settings and static DNS entries |
| [routing.md](routing.md) | static routes and the default route |
| [queues.md](queues.md) | bandwidth limiting with simple queues |
| [wireless.md](wireless.md) | WiFi: SSIDs, passwords, guest networks, clients (classic menu) |
| [wifi.md](wifi.md) | modern WiFi (wifiwave2/ax, RouterOS v7) |
| [wireguard.md](wireguard.md) | WireGuard™ VPN tunnels (RouterOS v7) |
| [eoip.md](eoip.md) | EoIP: one LAN across two sites |
| [gre.md](gre.md) | GRE: routed site-to-site links, any vendor |
| [ipsec.md](ipsec.md) | IPsec: standards-based site-to-site, multi-vendor |
| [vrrp.md](vrrp.md) | VRRP: two routers, one gateway, automatic failover |
| [tools.md](tools.md) | ping, bandwidth test, fetch, e-mail alerting |
| [sms.md](sms.md) | text messages over the cellular modem |
| [netwatch.md](netwatch.md) | continuous host monitoring with on-change scripts |
| [scheduler.md](scheduler.md) | scripts on a timer |
| [script.md](script.md) | the stored-script repository (run by name) |
| [users.md](users.md) | router accounts, groups, active sessions |
| [services.md](services.md) | management services: hardening the ways in |
| [certificates.md](certificates.md) | TLS: self-signed, Let's Encrypt, the acme flow |
| [clock.md](clock.md) | clock and NTP: a router that knows what time it is |
| [files.md](files.md) | files and configuration backups |
| [disk.md](disk.md) | storage devices: list, format, eject |
| [cloud.md](cloud.md) | MikroTik Cloud DDNS: a stable name for a dynamic WAN |
| [snmp.md](snmp.md) | SNMP: plug the router into monitoring |
| [radius.md](radius.md) | RADIUS: central authentication for logins/VPN/hotspot |
| [health.md](health.md) | system health: temperature, voltage, fans |
| [container.md](container.md) | run OCI containers on the router (v7) |
| [capsman.md](capsman.md) | CAPsMAN™: central management of many access points |
| [log.md](log.md) | reading the router log, routing what gets logged |
| [system.md](system.md) | packages, updates, firmware, reboot |

## Disclaimer

The deck changes the configuration of live network equipment. Use at your
own risk; no warranty of any kind. Licensed LGPL-3.0-only, see
[LICENSE](https://github.com/deckyard/deck-routeros/blob/main/LICENSE).

## Trademarks

MikroTik™, RouterOS™, RouterBOARD™, WinBox™ and WebFig™ are trademarks of
SIA "Mikrotīkls". WireGuard™ is a trademark of Jason A. Donenfeld. OpenVPN™
is a trademark of OpenVPN, Inc. Cisco™ is a trademark of Cisco Systems, Inc.
CAPsMAN™, NetFlow™ and other product and company names may be trademarks of
their respective owners. They are used only to identify the products this
deck works with. This deck is an independent project, not affiliated with,
sponsored, endorsed or supported by SIA "Mikrotīkls".
