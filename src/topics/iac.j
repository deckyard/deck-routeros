# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.31.0

# routeros - infrastructure as code: plan the changes that bring the rows a
# program owns to a desired state, apply them, undo them on a failure.
# Spliced into routeros.j via include - not a standalone module.

/**
 * A RouterOS menu the desired state covers.
 *
 * Made by `menu`, `orderedMenu` or `singleMenu`.
 *
 * @field path {string}     the menu path ("/interface/bridge")
 * @field key {string}      the property that identifies a row ("name", or
 *        "comment" for menus without names); "" for a single-row menu
 * @field ordered {bool}    the row order matters (firewall, NAT, mangle,
 *        raw): `plan` adds moves that put the owned rows in the desired order
 * @field single {bool}     a menu with one row and no `.id` (`/ip/dns`,
 *        `/system/identity`, `/system/clock`)
 */
export def struct Menu {
    path as string,
    key as string,
    ordered as bool,
    single as bool
};

/**
 * The desired rows of one menu.
 *
 * Each row names only the properties it manages, with RouterOS names and
 * values ("mtu": "1500", "disabled": "no"); properties it leaves out are
 * never compared or changed.
 *
 * @field menu {Menu} the menu
 * @field rows {list of map of string to string} the desired rows, in order
 */
export def struct Desired {
    menu as Menu,
    rows as list of map of string to string
};

/**
 * One step of a plan.
 *
 * @field op {string}   "add", "set", "move" or "remove"
 * @field path {string} the menu path
 * @field keyName {string} the menu's key property ("name", "comment"); ""
 *        for a single-row menu
 * @field key {string}  the row's key value ("brlan", or the comment without
 *        the owner prefix); "" for a single-row menu
 * @field id {string}   the row's `.id`; "" for an add until it is applied,
 *        and for a single-row menu
 * @field attrs {map of string to string} add: the whole row; set: the
 *        changed properties with their new values
 * @field old {map of string to string} set: the changed properties with
 *        their values before; move (once applied): "before", the id of the
 *        row it stood before ("" for the end of the table)
 * @field beforeKey {string} move: the key of the row it goes before
 * @field blind {list of string} set: the secret properties in `attrs` whose
 *        old value the router did not send (a user's password); an undo
 *        cannot restore them
 */
export def struct Change {
    op as string,
    path as string,
    keyName as string,
    key as string,
    id as string,
    attrs as map of string to string,
    old as map of string to string,
    beforeKey as string,
    blind as list of string init []
};

/**
 * The changes `plan` found, in the order `apply` sends them: adds, sets
 * and moves in menu order, removes in reverse menu order.
 *
 * @field owner {string} the comment prefix that marks owned rows
 * @field changes {list of Change} the steps; empty when the router is in sync
 * @field conflicts {list of string} desired keys held by a row the owner
 *        does not own; `apply` refuses a plan with conflicts
 * @field ids {map of string to string} path + "\n" + key to `.id`, for the
 *        owned rows the plan found
 * @field orders {map of string to list of string} per ordered menu, every
 *        row's `.id` in table order
 */
export def struct Plan {
    owner as string,
    changes as list of Change,
    conflicts as list of string,
    ids as map of string to string,
    orders as map of string to list of string
};

/**
 * What `applyReport` did.
 *
 * @field ok {bool} every change was applied
 * @field done {list of Change} the changes applied, in order (ids filled in)
 * @field undone {list of Change} after a failure, the changes undone
 * @field notUndone {list of Change} after a failure, the changes that are
 *        or may be in place: first the failed step itself when its answer
 *        was lost (not in `done`; an add has no id), then every applied
 *        change when a remove was among them, else undo steps that failed
 *        and sets with a secret whose old value is unknown (`blind`)
 * @field errorKind {string} the failure's kind, "" when ok
 * @field errorMessage {string} the failure's message, "" when ok
 */
export def struct Applied {
    ok as bool,
    done as list of Change,
    undone as list of Change,
    notUndone as list of Change,
    errorKind as string,
    errorMessage as string
};

# The ids and table orders `apply` keeps up to date while it runs.
def struct ApplyRun {
    ids as map of string to string,
    orders as map of string to list of string,
    done as list of Change
};

/**
 * A menu whose rows are matched by `key` and whose order does not matter.
 *
 * @param path {string} the menu path ("/interface/bridge")
 * @param key {string}  the identifying property ("name", "comment", ...)
 * @return {Menu} the menu
 * @throws {Error} kind "routeros" on an empty path or key
 * @example
 *   def bridges as mt.Menu init mt.menu(mt.BRIDGE_PATH, "name");
 */
export func menu(path as string, key as string) as Menu {
    return Menu{path: apiPath($path), key: menuKey($key), ordered: false, single: false};
}

/**
 * A menu whose row order matters (firewall filter, NAT, mangle, raw).
 *
 * `plan` adds moves so the owned rows follow the order of the desired
 * rows. Rows the owner does not own keep their places.
 *
 * @param path {string} the menu path ("/ip/firewall/filter")
 * @param key {string}  the identifying property, usually "comment"
 * @return {Menu} the menu
 * @throws {Error} kind "routeros" on an empty path or key
 */
export func orderedMenu(path as string, key as string) as Menu {
    return Menu{path: apiPath($path), key: menuKey($key), ordered: true, single: false};
}

/**
 * A menu with a single row and no `.id` (`/ip/dns`, `/system/identity`).
 *
 * Its desired state is one row; `plan` sets the properties that differ.
 *
 * @param path {string} the menu path ("/ip/dns")
 * @return {Menu} the menu
 * @throws {Error} kind "routeros" on an empty path
 */
export func singleMenu(path as string) as Menu {
    return Menu{path: apiPath($path), key: "", ordered: false, single: true};
}

/**
 * Set properties of a single-row menu (`<path>/set` without `.id`).
 *
 * @param c {Client}    an open client
 * @param path {string} the menu path ("/ip/dns", "/system/identity")
 * @param attrs {map of string to string} the properties to set
 * @throws {Error} kind "routeros" on an empty path, no properties or a
 *                 `.id`; kind "mikrotik" when the router refuses
 * @example
 *   mt.setSettings($c, mt.DNS_PATH, {"servers": "1.1.1.1"});
 */
export func setSettings(c as Client, path as string, attrs as map of string to string) as null {
    def p as string init apiPath($path);
    if (len($attrs) == 0) {
        raiseError("setSettings needs at least one property");
    }
    if (maps.has($attrs, ".id")) {
        raiseError("setSettings is for menus without .id; use set");
    }
    apiRun($c, $p + "/set", $attrs);
}

/**
 * Compare the desired state with the router and list the changes.
 *
 * A row is owned when its comment starts with `owner` and it is not
 * dynamic, default or built in. Owned rows are matched with the desired
 * rows by the menu's key: a desired row without a match is added, an owned
 * row without one is removed, and a matched row gets a set of the
 * properties that differ ("yes"/"true" and "no"/"false" count as equal).
 * A secret the router does not send back (a user's password) always counts
 * as different, so it is set on every apply.
 * Rows the owner does not own are never changed. Every desired row's
 * comment is written as `owner` plus its own comment, which is the key in
 * a menu keyed by comment.
 *
 * Nothing is sent before every menu and row has been checked.
 *
 * @param c {Client}     an open client
 * @param owner {string} the comment prefix of owned rows ("iac:")
 * @param desired {list of Desired} the menus, in dependency order (a
 *        bridge before its ports)
 * @return {Plan} the changes; empty when the router is in sync
 * @throws {Error} kind "routeros" on an empty owner, a menu listed twice, a
 *                 single-row menu without exactly one row, a row without
 *                 its key, a key listed twice or a property starting with "."
 * @example
 *   def p as mt.Plan init mt.plan($c, "iac:", [
 *       mt.Desired{menu: mt.menu(mt.BRIDGE_PATH, "name"), rows: [{"name": "brlan"}]}
 *   ]);
 *   io.printf("%s", mt.formatPlan($p));
 */
export func plan(c as Client, owner as string, desired as list of Desired) as Plan {
    ensureOwner($owner);
    def paths as list of string init [];
    def prepared as list of Desired init [];
    for (def d in $desired) {
        if (lists.contains($paths, $d.menu.path)) {
            raiseError("the menu " + $d.menu.path + " is listed twice");
        }
        $paths[] = $d.menu.path;
        $prepared[] = Desired{menu: $d.menu, rows: preparedRows($d, $owner)};
    }
    def p as Plan;
    $p.owner = $owner;
    def adds as list of Change init [];
    def sets as list of Change init [];
    def moves as list of Change init [];
    def removes as list of list of Change init [];
    for (def d in $prepared) {
        if ($d.menu.single) {
            def rows as list of map of string to string init apiPrint($c, $d.menu.path);
            def change as Change init singleChange($d, $rows);
            if ($change.op != "") {
                $sets[] = $change;
            }
            continue;
        }
        def rows as list of map of string to string init apiPrintSelect(
            $c,
            $d.menu.path,
            planColumns($d),
            []);
        def menuPlan as Plan init diffMenu($owner, $d, $rows);
        $p.conflicts = lists.concat($p.conflicts, $menuPlan.conflicts);
        $p.ids = maps.merge($p.ids, $menuPlan.ids);
        if ($d.menu.ordered) {
            $p.orders[$d.menu.path] = $menuPlan.orders[$d.menu.path];
        }
        def menuRemoves as list of Change init [];
        for (def ch in $menuPlan.changes) {
            if ($ch.op == "add") {
                $adds[] = $ch;
            } elseif ($ch.op == "set") {
                $sets[] = $ch;
            } elseif ($ch.op == "move") {
                $moves[] = $ch;
            } else {
                $menuRemoves[] = $ch;
            }
        }
        $removes[] = $menuRemoves;
    }
    $p.changes = lists.concat(lists.concat($adds, $sets), $moves);
    for (def menuRemoves in lists.reverse($removes)) {
        $p.changes = lists.concat($p.changes, $menuRemoves);
    }
    return $p;
}

/**
 * Apply a plan; on a failure, undo what was applied and rethrow.
 *
 * Adds, sets, moves and removes are sent in the plan's order. When one
 * fails, the applied changes are undone in reverse (an add is removed, a
 * set restores the old values, a move goes back) and the original error is
 * thrown unchanged. A secret whose old value the router did not send keeps
 * its new value. A remove cannot be undone, so removes come last; once one
 * was applied, nothing is undone and the next `plan` finishes the job. Use
 * `applyReport` to see what was undone.
 *
 * The plan is applied against the ids it was made from: a router changed
 * in between makes a step fail, which rolls back.
 *
 * @param c {Client} an open client
 * @param p {Plan}   a plan from `plan`
 * @return {list of Change} the applied changes, ids filled in
 * @throws {Error} kind "routeros" for a plan with conflicts (nothing is
 *                 sent); "cancelled" when the task was cancelled, without an
 *                 undo; otherwise the failing step's error, after the undo
 */
export func apply(c as Client, p as Plan) as list of Change {
    def result as Applied init runPlan($c, $p, true);
    return $result.done;
}

/**
 * Apply a plan like `apply`, but report a failure instead of throwing it.
 *
 * @param c {Client} an open client
 * @param p {Plan}   a plan from `plan`
 * @return {Applied} what was applied, undone and left in place
 * @throws {Error} kind "routeros" for a plan with conflicts (nothing is
 *                 sent); "cancelled" when the task was cancelled
 */
export func applyReport(c as Client, p as Plan) as Applied {
    return runPlan($c, $p, false);
}

/**
 * Render a plan for a person, one change per line.
 *
 * `+` add, `~` set (new value, then the old one), `>` move, `-` remove,
 * `!` conflict. Secret values are redacted as in verbose logging; the old
 * value of a secret the router did not send is shown as `unknown`.
 *
 * @param p {Plan} a plan
 * @return {string} the lines, each ending in "\n"; "" for an empty plan
 */
export func formatPlan(p as Plan) as string {
    def out as string init "";
    for (def conflict in $p.conflicts) {
        $out = $out + "! " + $conflict + "\n";
    }
    for (def ch in $p.changes) {
        def head as string init $ch.path + changeLabel($ch.path, $ch.keyName, $ch.key);
        if ($ch.op == "add") {
            def parts as list of string init [];
            for (def k in lists.sort(maps.keys($ch.attrs))) {
                $parts[] = $k + "=" + loggedValueFor($ch.path + "/add", $k, $ch.attrs[$k]);
            }
            $out = $out + "+ " + $head + " " + strings.join($parts, " ") + "\n";
        } elseif ($ch.op == "set") {
            $out = $out + "~ " + $head + " " + setText($ch) + "\n";
        } elseif ($ch.op == "move") {
            $out = $out + "> " + $head + " before" +
                changeLabel($ch.path, $ch.keyName, $ch.beforeKey) + "\n";
        } else {
            $out = $out + "- " + $head + "\n";
        }
    }
    return $out;
}

/**
 * A set's properties as shown by formatPlan: new value, then the old one.
 *
 * @param ch {Change} the set
 * @return {string} "key=new (was old), ..." with secrets redacted
 * @internal
 */
func setText(ch as Change) {
    def command as string init $ch.path + "/set";
    def parts as list of string init [];
    for (def k in lists.sort(maps.keys($ch.attrs))) {
        def was as string init "unknown";
        if (not lists.contains($ch.blind, $k)) {
            $was = loggedValueFor($command, $k, rowValue($ch.old, $k));
        }
        $parts[] = $k + "=" + loggedValueFor($command, $k, $ch.attrs[$k]) + " (was " + $was + ")";
    }
    return strings.join($parts, ", ");
}

/**
 * A change's key as shown by formatPlan.
 *
 * @param path {string} the menu path
 * @param keyName {string} the key property
 * @param key {string} the key value
 * @return {string} " [key]", or "" for a single-row menu
 * @internal
 */
func changeLabel(path as string, keyName as string, key as string) {
    if ($key == "") {
        return "";
    }
    return " [" + shownKey($path, $keyName, $key) + "]";
}

/**
 * A key value as it may be shown: redacted when the key property carries
 * a secret (an SNMP community's name).
 *
 * @param path {string} the menu path
 * @param keyName {string} the key property
 * @param key {string} the key value
 * @return {string} the value, or "<redacted>"
 * @internal
 */
func shownKey(path as string, keyName as string, key as string) {
    return loggedValueFor($path + "/set", $keyName, $key);
}

/**
 * The columns `plan` reads of a multi-row menu: the id, the ownership
 * flags, the key and every property a desired row names. A large table
 * (an address list) then moves only these.
 *
 * @param d {Desired} the menu and its rows
 * @return {list of string} the property names for `.proplist`
 * @internal
 */
func planColumns(d as Desired) {
    def cols as list of string init [".id", "comment", "dynamic", "default", "builtin"];
    def seen as map of string to bool init {};
    for (def col in $cols) {
        $seen[$col] = true;
    }
    if (not maps.has($seen, $d.menu.key)) {
        $cols[] = $d.menu.key;
        $seen[$d.menu.key] = true;
    }
    for (def row in $d.rows) {
        for (def k in maps.keys($row)) {
            if (not maps.has($seen, $k)) {
                $cols[] = $k;
                $seen[$k] = true;
            }
        }
    }
    return $cols;
}

/**
 * Validate a menu key.
 *
 * @param key {string} the identifying property
 * @return {string} the key
 * @throws {Error} kind "routeros" on an empty key, spaces or a "." key
 * @internal
 */
func menuKey(key as string) {
    ensurePropertyName($key, "the menu key");
    return $key;
}

/**
 * Validate a property name: it becomes the `=name=` of an API word, so an
 * `=` in it would shift the value, and a leading `.`, `?` or `!` would name
 * an id, a query or a reply word.
 *
 * @param key {string} the property name
 * @param what {string} what it is, for the message
 * @throws {Error} kind "routeros" on an empty name, spaces, control
 *                 characters, an `=`, or a leading `.`, `?` or `!`
 * @internal
 */
func ensurePropertyName(key as string, what as string) {
    if ($key == "" or strings.contains($key, " ") or strings.contains($key, "=") or
        hasControlChar($key)) {
        raiseError($what + " \"" + $key + "\", which is not a property name");
    }
    for (def lead in [".", "?", "!"]) {
        if (strings.startsWith($key, $lead)) {
            raiseError($what + " \"" + $key + "\", which is not a property name");
        }
    }
}

/**
 * Validate the owner prefix.
 *
 * @param owner {string} the comment prefix
 * @throws {Error} kind "routeros" when it is empty or has control characters
 * @internal
 */
func ensureOwner(owner as string) {
    if ($owner == "" or hasControlChar($owner)) {
        raiseError("the owner prefix must be non-empty text without control characters");
    }
}

/**
 * Check one menu's desired rows and write the owner into their comments.
 *
 * @param d {Desired} the menu and its rows
 * @param owner {string} the comment prefix
 * @return {list of map of string to string} the rows as they are to be stored
 * @throws {Error} kind "routeros" on a "." property, a single-row menu
 *                 without exactly one row, a missing or repeated key
 * @internal
 */
func preparedRows(d as Desired, owner as string) {
    def m as Menu init $d.menu;
    for (def row in $d.rows) {
        for (def k in maps.keys($row)) {
            ensurePropertyName($k, "a desired row of " + $m.path + " sets");
        }
    }
    if ($m.single) {
        if (len($d.rows) != 1 or len($d.rows[0]) == 0) {
            raiseError("the single-row menu " + $m.path + " needs exactly one non-empty row");
        }
        return $d.rows;
    }
    def keys as list of string init [];
    def out as list of map of string to string init [];
    for (def row in $d.rows) {
        def key as string init rowValue($row, $m.key);
        if ($key == "" or hasControlChar($key)) {
            raiseError("a desired row of " + $m.path + " has no " + $m.key);
        }
        if (lists.contains($keys, $key)) {
            raiseError("the " + $m.key + " \"" + shownKey($m.path, $m.key, $key) +
                "\" is listed twice under " + $m.path);
        }
        $keys[] = $key;
        def stored as map of string to string init $row;
        $stored["comment"] = $owner + rowValue($row, "comment");
        $out[] = $stored;
    }
    return $out;
}

/**
 * The set that brings a single-row menu to its desired row.
 *
 * @param d {Desired} the menu and its one row
 * @param rows {list of map of string to string} the router's rows
 * @return {Change} the set, or a Change with op "" when nothing differs
 * @internal
 */
func singleChange(d as Desired, rows as list of map of string to string) {
    def current as map of string to string init {};
    if (len($rows) > 0) {
        $current = $rows[0];
    }
    def ch as Change init changedAttrs($d.menu.path, $d.rows[0], $current);
    if (len($ch.attrs) > 0) {
        $ch.op = "set";
        $ch.path = $d.menu.path;
    }
    return $ch;
}

/**
 * The properties of `want` whose value differs in `have`.
 *
 * @param path {string} the menu path, which decides what is a secret
 * @param want {map of string to string} the desired row
 * @param have {map of string to string} the router's row
 * @return {Change} attrs: the new values; old: the current ones; blind: the
 *         secrets `have` does not carry
 * @internal
 */
func changedAttrs(
    path as string,
    want as map of string to string,
    have as map of string to string) {
    def ch as Change;
    for (def k in lists.sort(maps.keys($want))) {
        def now as string init rowValue($have, $k);
        if (not sameValue($want[$k], $now)) {
            $ch.attrs[$k] = $want[$k];
            $ch.old[$k] = $now;
            if (not maps.has($have, $k) and isSecretFor($path + "/set", $k)) {
                $ch.blind[] = $k;
            }
        }
    }
    return $ch;
}

/**
 * Whether two property values are equal as RouterOS reads them.
 *
 * "yes" and "true", "no" and "false" are the same flag; anything else is
 * compared as text.
 *
 * @param a {string} one value
 * @param b {string} the other
 * @return {bool} true when equal
 * @internal
 */
func sameValue(a as string, b as string) {
    if ($a == $b) {
        return true;
    }
    return isFlagWord($a) and isFlagWord($b) and rowBool({"v": $a}, "v") == rowBool({"v": $b}, "v");
}

/**
 * Whether a value is one of RouterOS's flag words.
 *
 * @param v {string} the value
 * @return {bool} true for "yes", "no", "true" and "false"
 * @internal
 */
func isFlagWord(v as string) {
    return $v == "yes" or $v == "no" or $v == "true" or $v == "false";
}

/**
 * Whether the owner may manage a row.
 *
 * @param row {map of string to string} a router row
 * @param owner {string} the comment prefix
 * @return {bool} true for a static row whose comment starts with the owner
 * @internal
 */
func isOwned(row as map of string to string, owner as string) {
    if (rowBool($row, "dynamic") or rowBool($row, "default") or rowBool($row, "builtin")) {
        return false;
    }
    return strings.startsWith(rowValue($row, "comment"), $owner);
}

/**
 * A row's key value as the plan names it.
 *
 * @param row {map of string to string} a router or desired row
 * @param m {Menu} its menu
 * @param owner {string} the comment prefix, cut from a comment key
 * @return {string} the key value
 * @internal
 */
func keyOf(row as map of string to string, m as Menu, owner as string) {
    def v as string init rowValue($row, $m.key);
    if ($m.key == "comment" and strings.startsWith($v, $owner)) {
        return $v[len($owner)..];
    }
    return $v;
}

/**
 * The changes of one multi-row menu.
 *
 * @param owner {string} the comment prefix of owned rows
 * @param d {Desired} the menu and its prepared rows
 * @param rows {list of map of string to string} the router's rows, in table order
 * @return {Plan} this menu's changes, conflicts, ids and order
 * @internal
 */
func diffMenu(owner as string, d as Desired, rows as list of map of string to string) {
    def m as Menu init $d.menu;
    def p as Plan;
    $p.owner = $owner;
    def owned as map of string to map of string to string init {};
    def ownedOrder as list of string init [];
    def unowned as map of string to bool init {};
    def ids as list of string init [];
    def removes as list of Change init [];
    for (def row in $rows) {
        $ids[] = rowValue($row, ".id");
        def key as string init keyOf($row, $m, $p.owner);
        if (not isOwned($row, $p.owner)) {
            $unowned[$key] = true;
        } elseif ($key == "" or maps.has($owned, $key)) {
            # A copy, or an owned row without its key: not in any desired state.
            $removes[] = removeChange($m, $key, $row);
        } else {
            $owned[$key] = $row;
            $ownedOrder[] = $key;
        }
    }
    if ($m.ordered) {
        $p.orders[$m.path] = $ids;
    }
    def wanted as list of string init [];
    def isWanted as map of string to bool init {};
    def added as list of string init [];
    for (def want in $d.rows) {
        def key as string init keyOf($want, $m, $p.owner);
        if (maps.has($owned, $key)) {
            def have as map of string to string init $owned[$key];
            $p.ids[$m.path + "\n" + $key] = rowValue($have, ".id");
            def ch as Change init changedAttrs($m.path, $want, $have);
            if (len($ch.attrs) > 0) {
                $ch.op = "set";
                $ch.path = $m.path;
                $ch.keyName = $m.key;
                $ch.key = $key;
                $ch.id = rowValue($have, ".id");
                $p.changes[] = $ch;
            }
            $wanted[] = $key;
            $isWanted[$key] = true;
        } elseif ($m.key != "comment" and maps.has($unowned, $key)) {
            $p.conflicts[] = $m.path + ": " + $m.key + " \"" + shownKey($m.path, $m.key, $key) +
                "\" belongs to a row not owned by " + $p.owner;
        } else {
            def ch as Change;
            $ch.op = "add";
            $ch.path = $m.path;
            $ch.keyName = $m.key;
            $ch.key = $key;
            $ch.attrs = $want;
            $p.changes[] = $ch;
            $wanted[] = $key;
            $isWanted[$key] = true;
            $added[] = $key;
        }
    }
    for (def key in $ownedOrder) {
        if (not maps.has($isWanted, $key)) {
            $removes[] = removeChange($m, $key, $owned[$key]);
        }
    }
    if ($m.ordered) {
        for (def mv in orderMoves($m, $ownedOrder, $added, $wanted)) {
            $p.changes[] = $mv;
        }
    }
    for (def ch in $removes) {
        $p.changes[] = $ch;
    }
    return $p;
}

/**
 * A remove of one router row.
 *
 * @param m {Menu} its menu
 * @param key {string} its key value
 * @param row {map of string to string} the row
 * @return {Change} the remove
 * @internal
 */
func removeChange(m as Menu, key as string, row as map of string to string) {
    def ch as Change;
    $ch.op = "remove";
    $ch.path = $m.path;
    $ch.keyName = $m.key;
    $ch.key = $key;
    $ch.id = rowValue($row, ".id");
    return $ch;
}

/**
 * The moves that put the owned rows of an ordered menu in desired order.
 *
 * After the adds the owned rows stand in table order, the added ones at the
 * end. Walking the desired order backwards, each row that does not stand
 * right before its successor is moved before it; the last desired row
 * stays where it is and anchors the block.
 *
 * @param m {Menu} the menu
 * @param ownedOrder {list of string} the owned keys in table order
 * @param added {list of string} the keys the plan adds, in desired order
 * @param wanted {list of string} the desired keys, in order
 * @return {list of Change} the moves, in the order to send them
 * @internal
 */
func orderMoves(
    m as Menu,
    ownedOrder as list of string,
    added as list of string,
    wanted as list of string) {
    def order as list of string init [];
    for (def key in $ownedOrder) {
        if (lists.contains($wanted, $key)) {
            $order[] = $key;
        }
    }
    $order = lists.concat($order, $added);
    def moves as list of Change init [];
    if (len($wanted) < 2) {
        return $moves;
    }
    def i as int init len($wanted) - 2;
    while ($i >= 0) {
        def key as string init $wanted[$i];
        def next as string init $wanted[$i + 1];
        if (lists.indexOf($order, $key) + 1 != lists.indexOf($order, $next)) {
            def ch as Change;
            $ch.op = "move";
            $ch.path = $m.path;
            $ch.keyName = $m.key;
            $ch.key = $key;
            $ch.beforeKey = $next;
            $moves[] = $ch;
            $order = movedBefore($order, $key, $next);
        }
        $i = $i - 1;
    }
    return $moves;
}

/**
 * A list with `item` taken out and put back right before `before`.
 *
 * @param items {list of string} the list
 * @param item {string} the element to move
 * @param before {string} the element it goes before; "" for the end
 * @return {list of string} the new order
 * @internal
 */
func movedBefore(items as list of string, item as string, before as string) {
    def out as list of string init [];
    for (def x in $items) {
        if ($x == $before) {
            $out[] = $item;
        }
        if ($x != $item) {
            $out[] = $x;
        }
    }
    if ($before == "" or not lists.contains($items, $before)) {
        $out[] = $item;
    }
    return $out;
}

/**
 * Apply a plan, undoing on a failure.
 *
 * @param c {Client} an open client
 * @param p {Plan} the plan
 * @param rethrow {bool} throw the failure after the undo instead of reporting it
 * @return {Applied} the outcome
 * @internal
 */
func runPlan(c as Client, p as Plan, rethrow as bool) {
    if (len($p.conflicts) > 0) {
        raiseError("the plan has conflicts: " + strings.join($p.conflicts, "; "));
    }
    def run as ApplyRun init ApplyRun{ids: $p.ids, orders: $p.orders, done: []};
    def result as Applied;
    for (def ch in $p.changes) {
        def step as Change init $ch;
        try {
            $step = applyStep($c, $run, $ch);
        } catch (e) {
            if ($e.kind == "cancelled") {
                # The session is closed under the cancelled exchange: no undo.
                throw $e;
            }
            def reply as string init "";
            def sent as bool init true;
            if ($e.kind == "mikrotik") {
                $reply = $e.reply;
            } elseif ($e.kind == "net") {
                # A failed read comes after the whole command was written.
                $sent = $e.sent or $e.op == "read";
            }
            def lost as list of Change init [];
            if ($c.session.socket.id != 0 and maybeApplied($e.kind, $reply, $sent)) {
                $lost[] = $ch;
            }
            $result = undoRun($c, $run.done, $lost);
            if ($rethrow) {
                throw $e;
            }
            $result.errorKind = $e.kind;
            $result.errorMessage = $e.message;
            return $result;
        }
        def key as string init $ch.path + "\n" + $ch.key;
        if ($ch.op == "add") {
            $run.ids[$key] = $step.id;
        }
        if (maps.has($run.orders, $ch.path) and ($ch.op == "add" or $ch.op == "move")) {
            def beforeId as string init "";
            if ($ch.op == "move") {
                $beforeId = $run.ids[$ch.path + "\n" + $ch.beforeKey];
            }
            $run.orders[$ch.path] = movedBefore($run.orders[$ch.path], $step.id, $beforeId);
        }
        $run.done[] = $step;
    }
    $result.ok = true;
    $result.done = $run.done;
    return $result;
}

/**
 * Send one change.
 *
 * @param c {Client} an open client
 * @param run {ApplyRun} the ids and orders so far (read only)
 * @param ch {Change} the change
 * @return {Change} the change as applied: an add's new id, a move's id and
 *         the id it stood before
 * @internal
 */
func applyStep(c as Client, run as ApplyRun, ch as Change) {
    def step as Change init $ch;
    if ($ch.op == "add") {
        $step.id = add($c, $ch.path, $ch.attrs);
    } elseif ($ch.op == "set") {
        if ($ch.id == "") {
            setSettings($c, $ch.path, $ch.attrs);
        } else {
            set($c, $ch.path, $ch.id, $ch.attrs);
        }
    } elseif ($ch.op == "move") {
        def id as string init $run.ids[$ch.path + "\n" + $ch.key];
        def beforeId as string init $run.ids[$ch.path + "\n" + $ch.beforeKey];
        def order as list of string init $run.orders[$ch.path];
        def at as int init lists.indexOf($order, $id);
        def oldNext as string init "";
        if ($at >= 0 and $at + 1 < len($order)) {
            $oldNext = $order[$at + 1];
        }
        moveRule($c, $ch.path, $id, $beforeId);
        $step.id = $id;
        $step.old = {"before": $oldNext};
    } else {
        remove($c, $ch.path, $ch.id);
    }
    return $step;
}

/**
 * Whether a step that failed may still be in place on the router.
 *
 * @param kind {string}  the error kind
 * @param reply {string} a "mikrotik" error's reply, "" for another kind
 * @param sent {bool}    a "net" error's `sent` flag, true for another kind
 * @return {bool} false when the deck or the router (`!trap`) refused it, or
 *         it was never sent; true when the answer was lost
 * @internal
 */
func maybeApplied(kind as string, reply as string, sent as bool) {
    return $kind != "routeros" and $reply != "trap" and $sent;
}

/**
 * Undo applied changes in reverse order.
 *
 * With a remove among them (or lost, so perhaps in place) nothing is undone:
 * taking the adds back would leave neither the removed rows nor the ones
 * that replace them.
 *
 * @param c {Client} an open client
 * @param done {list of Change} the applied changes
 * @param lost {list of Change} the failed step when its answer was lost
 * @return {Applied} done, undone and notUndone filled in, ok false
 * @throws {Error} kind "cancelled" when the task is cancelled meanwhile
 * @internal
 */
func undoRun(c as Client, done as list of Change, lost as list of Change) {
    def result as Applied;
    $result.done = $done;
    $result.notUndone = $lost;
    if (hasRemove($done) or hasRemove($lost)) {
        $result.notUndone = lists.concat($lost, lists.reverse($done));
        return $result;
    }
    for (def ch in lists.reverse($done)) {
        try {
            undoStep($c, $ch);
        } catch (e) {
            if ($e.kind == "cancelled") {
                throw $e;
            }
            $result.notUndone[] = $ch;
            continue;
        }
        if (len($ch.blind) > 0) {
            $result.notUndone[] = $ch;
        } else {
            $result.undone[] = $ch;
        }
    }
    return $result;
}

/**
 * Whether a list of changes holds a remove.
 *
 * @param changes {list of Change} the changes
 * @return {bool} true when one is a remove
 * @internal
 */
func hasRemove(changes as list of Change) {
    for (def ch in $changes) {
        if ($ch.op == "remove") {
            return true;
        }
    }
    return false;
}

/**
 * Reverse one applied add, set or move.
 *
 * A set's `blind` properties are left out: their old value is not known, and
 * sending "" would leave the row without its password or key.
 *
 * @param c {Client} an open client
 * @param ch {Change} the applied change
 * @internal
 */
func undoStep(c as Client, ch as Change) {
    if ($ch.op == "add") {
        remove($c, $ch.path, $ch.id);
    } elseif ($ch.op == "set") {
        def known as map of string to string init maps.without($ch.old, $ch.blind);
        if (len($known) == 0) {
            return;
        }
        if ($ch.id == "") {
            setSettings($c, $ch.path, $known);
        } else {
            set($c, $ch.path, $ch.id, $known);
        }
    } else {
        moveRule($c, $ch.path, $ch.id, $ch.old["before"]);
    }
}
