# Infrastructure as code

File: `src/topics/iac.j`.
Reference: [cheatsheet](cheatsheet.md#infrastructure-as-code).

The topic verbs change a router one call at a time. `plan` and `apply`
work from a desired state instead: the program lists the rows it wants,
`plan` compares them with the router and returns the adds, sets, moves and
removes that bring it there, and `apply` sends them. Run against a router
that is already in sync, the plan is empty, which also makes `plan` a
drift check.

```jennifer
def want as list of mt.Desired init [
    mt.Desired{menu: mt.menu(mt.BRIDGE_PATH, "name"), rows: [
        {"name": "brlan", "mtu": "1500"}
    ]},
    mt.Desired{menu: mt.menu("/interface/bridge/port", "interface"), rows: [
        {"interface": "ether2", "bridge": "brlan"},
        {"interface": "ether3", "bridge": "brlan"}
    ]},
    mt.Desired{menu: mt.singleMenu(mt.DNS_PATH), rows: [
        {"servers": "1.1.1.1,9.9.9.9", "allow-remote-requests": "yes"}
    ]}
];
def p as mt.Plan init mt.plan($c, "iac:", $want);
io.printf("%s", mt.formatPlan($p));
mt.apply($c, $p);
```

`formatPlan` prints one line per change, secrets redacted:

```text
+ /interface/bridge/port [ether3] bridge=brlan comment=iac: interface=ether3
~ /interface/bridge [brlan] mtu=1500 (was 9000)
~ /ip/dns servers=1.1.1.1,9.9.9.9 (was 8.8.8.8)
- /interface/bridge/port [ether4]
```

## Ownership

`plan` changes only the rows it owns: rows whose comment starts with the
owner prefix (`"iac:"` above) and that are not dynamic, default or built
in. It writes the prefix into every row it adds or sets, in front of the
row's own comment (`"comment": "guests"` is stored as `iac:guests`). Rows
configured by hand, by another program with another prefix, or by RouterOS™
itself are never changed or removed. Choose a prefix that ends in a
separator: `iac` would also own a comment like `iacs`.

A desired row whose key is held by a row the owner does not own (a bridge
`brlan` created by hand) is a conflict, listed in `conflicts`. `apply`
refuses a plan with conflicts and sends nothing. Take the row over by
adding the prefix to its comment, or remove it.

## Rows and properties

- **The key** matches desired rows with router rows: `name` where the menu
  has names; `comment` for menus without, such as the firewall, where the
  key is the comment after the prefix. Each key appears once per menu.
- **Only named properties are managed.** A property the desired row leaves
  out is never compared or changed, so defaults and counters cause no
  drift. An empty string sets the property to empty.
- **Values compare as text**, except that `yes`/`true` and `no`/`false`
  are the same flag. RouterOS stores some values in its own form (`1d` reads
  back as `1d00:00:00` in some menus): a property that shows up as a set on
  every run is written differently from how the router prints it. Copy the
  value from `getAll`.
- **Write-only secrets are set on every apply.** The router does not send
  a `/user` password back, nor any secret when the API user lacks the
  `sensitive` policy. Such a property cannot be compared: every plan holds
  a set for it, shown as `(was unknown)`. Leave it out of the desired row
  to manage the rest of the row without it.
- **Menus come in dependency order**: list a bridge before its ports. Adds,
  sets and moves follow the menu order, removes the reverse order (ports
  before their bridge).

## Single-row menus

`/ip/dns`, `/system/identity`, `/system/clock` and similar menus have one
row and no `.id`. `singleMenu` takes exactly one desired row; `plan` sets
the properties that differ. `setSettings` does the same set directly:

```jennifer
mt.setSettings($c, mt.SYSTEM_IDENTITY_PATH, {"name": "core1"});
```

## Ordered menus

In the firewall filter, NAT, mangle and raw tables the order is the rule
set. With `orderedMenu`, `plan` adds moves that put the owned rules in the
order of the desired rows. New rules are added at the end of the table;
the moves then gather the owned rules right before the last desired rule,
which stays where it is. Rules not owned keep their order among
themselves.

A first apply on a table with a final drop rule therefore puts the new
rules below it. Own the drop rule as well and list it last, so the block
stays in front of it:

```jennifer
def input as mt.Desired init mt.Desired{menu: mt.orderedMenu(mt.FIREWALL_PATH, "comment"), rows: [
    {"comment": "established", "chain": "input", "connection-state": "established,related", "action": "accept"},
    {"comment": "ssh", "chain": "input", "protocol": "tcp", "dst-port": "22", "action": "accept"},
    {"comment": "drop rest", "chain": "input", "action": "drop"}
]};
```

## Apply and undo

`apply` sends the changes in the plan's order: adds, sets, moves, then
removes. When a step fails, it undoes the applied ones in reverse (an add
is removed, a set restores the old values, a move goes back) and throws the
original error unchanged. `applyReport` returns an `Applied` instead:
`done`, `undone`, `notUndone`, and the error's kind and message.

- A remove cannot be undone, so removes come last. Once one was applied, a
  failure undoes nothing: taking the adds back would leave neither the old
  rows nor their replacements. The applied changes are all in `notUndone`,
  and the next `plan` holds the removes still due.
- A set of a write-only secret cannot be undone either, as the old value is
  unknown. The undo restores the row's other properties and leaves the
  secret at its new value; the change is listed in `notUndone`, its
  `blind` names the properties.
- A cancelled task gets `"cancelled"` from `apply` and `applyReport`; the
  cancel closes the session, so nothing is undone.
- A connection lost during the apply also loses the undo; the steps sent
  before stay applied and are listed in `notUndone`.
- A step whose answer was lost (a timeout, a dropped connection) may be in
  place or not. It is the first entry of `notUndone` and not in `done`;
  plan again on a new connection to see what the router holds.
- The plan is applied against the ids it was read with. A router changed
  in between makes a step fail, which rolls back; plan again.
- RouterOS has no transactions over the API, and its safe mode exists only
  in an interactive console. A step that drops the management connection
  (a firewall rule that blocks the API) is the case the undo cannot
  reach: keep a rule that accepts your management address in the desired
  state, first.

Restoring a backup is not part of this: `/system/backup/load` reboots the
router. See [files.md](files.md) for backups.

## Drift checks

A plan without changes means the router matches the desired state (a
desired state with a write-only secret never gets there). A
scheduled check needs no write access beyond reading:

```jennifer
def p as mt.Plan init mt.plan($c, "iac:", $want);
if (len($p.changes) > 0 or len($p.conflicts) > 0) {
    io.printf("%s", mt.formatPlan($p));
    exit 1;
}
```
