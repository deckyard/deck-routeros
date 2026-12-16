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
  caps `"limit"` (close the client then). All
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

The guides follow RouterOS's menus, one page per topic, in the sidebar's
groups: getting started ([Core](core.md), [Infrastructure as code](iac.md)),
interfaces and layer 2, firewall, addressing and services, routing and
tunnels, traffic management, and system. Every function is on the
[cheatsheet](cheatsheet.md).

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
