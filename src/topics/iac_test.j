# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.31.0

# routeros - white-box tests for the iac topic.
# Spliced into routeros_test.j via include - run with:
#   jennifer test src/routeros_test.j

def const IAC_PORT_PATH as string init "/interface/bridge/port";

# Bridges: brlan owned, old owned and no longer wanted, manual not owned,
# dyn dynamic.
func iacBridgeRows() {
    return [
        {".id": "*1", "name": "brlan", "mtu": "1500", "disabled": "false", "comment": "iac:"},
        {".id": "*2", "name": "old", "mtu": "1500", "comment": "iac:legacy"},
        {".id": "*3", "name": "manual", "mtu": "1500", "comment": "by hand"},
        {".id": "*4", "name": "dyn", "dynamic": "true", "comment": "iac:"}
    ];
}

# Filter rules: c and a owned, a manual drop between them.
func iacFilterRows() {
    return [
        {".id": "*10", "chain": "input", "action": "accept", "comment": "iac:c"},
        {".id": "*11", "chain": "input", "action": "drop", "comment": "manual drop"},
        {".id": "*12", "chain": "input", "action": "accept", "comment": "iac:a"}
    ];
}

func iacFilterWant() {
    return Desired{
        menu: orderedMenu(FIREWALL_PATH, "comment"),
        rows: [
            {"comment": "a", "chain": "input", "action": "accept"},
            {"comment": "b", "chain": "input", "action": "accept"},
            {"comment": "c", "chain": "input", "action": "accept"}
        ]
    };
}

func iacOps(p as Plan) {
    def ops as list of string init [];
    for (def ch in $p.changes) {
        $ops[] = $ch.op + " " + $ch.key;
    }
    return $ops;
}

# The sentence the log holds for a command, "" when it was not sent.
func iacSent(log as list of string, prefix as string) {
    for (def s in $log) {
        if (strings.startsWith($s, $prefix)) {
            return $s;
        }
    }
    return "";
}

func testIacMenus() {
    def m as Menu init menu("interface/bridge/", "name");
    testing.assertEqual($m.path, "/interface/bridge");
    testing.assertFalse($m.ordered);
    testing.assertTrue(orderedMenu(FIREWALL_PATH, "comment").ordered);
    def s as Menu init singleMenu(DNS_PATH);
    testing.assertTrue($s.single);
    testing.assertEqual($s.key, "");
}

func failIacMenuNoKey() {
    menu(BRIDGE_PATH, "");
}

func failIacMenuIdKey() {
    menu(BRIDGE_PATH, ".id");
}

func failIacMenuNoPath() {
    orderedMenu("", "comment");
}

func testIacMenusRefuseBadInput() {
    testing.assertThrows("failIacMenuNoKey", "routeros");
    testing.assertThrows("failIacMenuIdKey", "routeros");
    testing.assertThrows("failIacMenuNoPath", "routeros");
}

func failIacPlanNoOwner() {
    plan(offlineClient(), "", []);
}

func failIacPlanMenuTwice() {
    def d as Desired init Desired{menu: menu(BRIDGE_PATH, "name"), rows: []};
    plan(offlineClient(), "iac:", [$d, $d]);
}

func failIacPlanKeyTwice() {
    plan(
        offlineClient(),
        "iac:",
        [Desired{menu: menu(BRIDGE_PATH, "name"), rows: [{"name": "br1"}, {"name": "br1"}]}]);
}

func failIacPlanNoKey() {
    plan(
        offlineClient(),
        "iac:",
        [Desired{menu: menu(BRIDGE_PATH, "name"), rows: [{"mtu": "1500"}]}]);
}

func failIacPlanSetsId() {
    plan(
        offlineClient(),
        "iac:",
        [Desired{menu: menu(BRIDGE_PATH, "name"), rows: [{"name": "br1", ".id": "*1"}]}]);
}

func failIacPlanSingleTwoRows() {
    plan(
        offlineClient(),
        "iac:",
        [
            Desired{
                menu: singleMenu(DNS_PATH),
                rows: [{"servers": "1.1.1.1"}, {"servers": "9.9.9.9"}]
            }
        ]);
}

# Bad desired state is refused before anything is sent: a valid one would
# fail with "closed" on the never-connected client.
func testIacPlanRefusesBadInput() {
    testing.assertThrows("failIacPlanNoOwner", "routeros");
    testing.assertThrows("failIacPlanMenuTwice", "routeros");
    testing.assertThrows("failIacPlanKeyTwice", "routeros");
    testing.assertThrows("failIacPlanNoKey", "routeros");
    testing.assertThrows("failIacPlanSetsId", "routeros");
    testing.assertThrows("failIacPlanSingleTwoRows", "routeros");
}

func failIacSetSettingsEmpty() {
    setSettings(offlineClient(), DNS_PATH, {});
}

func failIacSetSettingsId() {
    setSettings(offlineClient(), DNS_PATH, {".id": "*1", "servers": "1.1.1.1"});
}

func failIacSetSettingsOffline() {
    setSettings(offlineClient(), DNS_PATH, {"servers": "1.1.1.1"});
}

func testIacSetSettings() {
    testing.assertThrows("failIacSetSettingsEmpty", "routeros");
    testing.assertThrows("failIacSetSettingsId", "routeros");
    testing.assertThrows("failIacSetSettingsOffline", "closed");
    def f as Fake init fakeStart(fakeRouter());
    def c as Client init fakeClient($f);
    setSettings($c, SYSTEM_IDENTITY_PATH, {"name": "core1"});
    def log as list of string init fakeLog($c, $f);
    testing.assertEqual(iacSent($log, "/system/identity/set"), "/system/identity/set =name=core1");
}

# An owned row gets a set of the changed properties only, a new one an add,
# an owned row no longer wanted a remove; rows not owned and dynamic rows
# are left alone.
func testIacPlanAddSetRemove() {
    def f as Fake init fakeStart(fakeWithRows(fakeRouter(), BRIDGE_PATH, iacBridgeRows()));
    def c as Client init fakeClient($f);
    def p as Plan init plan(
        $c,
        "iac:",
        [
            Desired{
                menu: menu(BRIDGE_PATH, "name"),
                rows: [
                    {"name": "brlan", "mtu": "9000", "disabled": "no"},
                    {"name": "brnew", "comment": "guests"}
                ]
            }
        ]);
    fakeLog($c, $f);
    testing.assertEqual(iacOps($p), ["add brnew", "set brlan", "remove old"]);
    testing.assertEqual($p.changes[0].attrs, {"name": "brnew", "comment": "iac:guests"});
    testing.assertEqual($p.changes[1].id, "*1");
    testing.assertEqual($p.changes[1].attrs, {"mtu": "9000"});
    testing.assertEqual($p.changes[1].old, {"mtu": "1500"});
    testing.assertEqual($p.changes[2].id, "*2");
    testing.assertEqual(len($p.conflicts), 0);
}

# A desired name held by a row not owned is a conflict; apply refuses the
# plan before sending anything.
func testIacConflictRefused() {
    def f as Fake init fakeStart(fakeWithRows(fakeRouter(), BRIDGE_PATH, iacBridgeRows()));
    def c as Client init fakeClient($f);
    def p as Plan init plan(
        $c,
        "iac:",
        [Desired{menu: menu(BRIDGE_PATH, "name"), rows: [{"name": "brlan"}, {"name": "manual"}]}]);
    def refused as bool init false;
    try {
        apply($c, $p);
    } catch (e) {
        $refused = $e.kind == "routeros";
    }
    def log as list of string init fakeLog($c, $f);
    testing.assertTrue($refused);
    testing.assertEqual(len($p.conflicts), 1);
    testing.assertTrue(strings.contains($p.conflicts[0], "\"manual\""));
    # Only the id, the ownership flags, the key and the named properties are read.
    testing.assertEqual(
        iacSent($log, BRIDGE_PATH + "/"),
        BRIDGE_PATH + "/print =.proplist=.id,comment,dynamic,default,builtin,name");
    testing.assertEqual(iacSent($log, BRIDGE_PATH + "/remove"), "");
}

# Copies of an owned row beyond the first are removed.
func testIacOwnedDuplicateRemoved() {
    def rows as list of map of string to string init iacBridgeRows();
    $rows[] = {".id": "*9", "name": "brlan", "comment": "iac:"};
    def f as Fake init fakeStart(fakeWithRows(fakeRouter(), BRIDGE_PATH, $rows));
    def c as Client init fakeClient($f);
    def p as Plan init plan(
        $c,
        "iac:",
        [
            Desired{
                menu: menu(BRIDGE_PATH, "name"),
                rows: [{"name": "brlan", "mtu": "1500"}, {"name": "old", "comment": "legacy"}]
            }
        ]);
    fakeLog($c, $f);
    testing.assertEqual(iacOps($p), ["remove brlan"]);
    testing.assertEqual($p.changes[0].id, "*9");
}

# Removes run in reverse menu order: ports before their bridge.
func testIacRemovesInReverseMenuOrder() {
    def r as FakeRouter init fakeWithRows(fakeRouter(), BRIDGE_PATH, iacBridgeRows());
    $r = fakeWithRows(
        $r,
        IAC_PORT_PATH,
        [{".id": "*20", "interface": "ether2", "bridge": "old", "comment": "iac:"}]);
    def f as Fake init fakeStart($r);
    def c as Client init fakeClient($f);
    def p as Plan init plan(
        $c,
        "iac:",
        [
            Desired{menu: menu(BRIDGE_PATH, "name"), rows: [{"name": "brlan"}]},
            Desired{menu: menu(IAC_PORT_PATH, "interface"), rows: []}
        ]);
    fakeLog($c, $f);
    testing.assertEqual(iacOps($p), ["remove ether2", "remove old"]);
}

# A single-row menu gets one set without .id; yes/true count as equal.
func testIacSingleMenu() {
    def r as FakeRouter init fakeWithRows(
        fakeRouter(),
        DNS_PATH,
        [{"servers": "8.8.8.8", "allow-remote-requests": "true"}]);
    def f as Fake init fakeStart(fakeStateful($r));
    def c as Client init fakeClient($f);
    def want as list of Desired init [
        Desired{
            menu: singleMenu(DNS_PATH),
            rows: [{"servers": "1.1.1.1", "allow-remote-requests": "yes"}]
        }
    ];
    def p as Plan init plan($c, "iac:", $want);
    testing.assertEqual(iacOps($p), ["set "]);
    testing.assertEqual($p.changes[0].attrs, {"servers": "1.1.1.1"});
    apply($c, $p);
    def again as Plan init plan($c, "iac:", $want);
    def log as list of string init fakeLog($c, $f);
    testing.assertEqual(iacSent($log, DNS_PATH + "/set"), DNS_PATH + "/set =servers=1.1.1.1");
    testing.assertEqual(len($again.changes), 0);
}

# An ordered menu: the added rule goes to the end, moves put the owned rules
# in desired order before the last one (c, at the top); the manual drop
# keeps its place among the rows not owned.
func testIacOrderedMenuConverges() {
    def r as FakeRouter init fakeStateful(fakeWithRows(
        fakeRouter(),
        FIREWALL_PATH,
        iacFilterRows()));
    def f as Fake init fakeStart($r);
    def c as Client init fakeClient($f);
    def p as Plan init plan($c, "iac:", [iacFilterWant()]);
    testing.assertEqual(iacOps($p), ["add b", "move b", "move a"]);
    testing.assertEqual($p.changes[1].beforeKey, "c");
    def done as list of Change init apply($c, $p);
    testing.assertEqual($done[0].id, "*F1");
    testing.assertEqual($done[1].old, {"before": ""});
    def comments as list of string init [];
    for (def row in getAll($c, FIREWALL_PATH)) {
        $comments[] = $row["comment"];
    }
    def again as Plan init plan($c, "iac:", [iacFilterWant()]);
    fakeLog($c, $f);
    testing.assertEqual($comments, ["iac:a", "iac:b", "iac:c", "manual drop"]);
    testing.assertEqual(len($again.changes), 0);
    testing.assertEqual(formatPlan($again), "");
}

# A failing step undoes the applied ones in reverse and rethrows; applyReport
# reports it instead.
func testIacRollbackOnTrap() {
    def r as FakeRouter init fakeWithRows(fakeRouter(), BRIDGE_PATH, iacBridgeRows());
    $r = fakeWithRows($r, FIREWALL_PATH, iacFilterRows());
    $r = fakeWithTrap(fakeStateful($r), FIREWALL_PATH + "/move", "", "no such item");
    def f as Fake init fakeStart($r);
    def c as Client init fakeClient($f);
    def p as Plan init plan(
        $c,
        "iac:",
        [
            Desired{
                menu: menu(BRIDGE_PATH, "name"),
                rows: [
                    {"name": "brlan", "mtu": "9000"},
                    {"name": "old", "comment": "legacy"},
                    {"name": "brnew"}
                ]
            },
            iacFilterWant()
        ]);
    def report as Applied init applyReport($c, $p);
    def kind as string init "";
    try {
        apply($c, $p);
    } catch (e) {
        $kind = $e.kind;
    }
    def after as Plan init plan(
        $c,
        "iac:",
        [
            Desired{
                menu: menu(BRIDGE_PATH, "name"),
                rows: [{"name": "brlan", "mtu": "1500"}, {"name": "old", "comment": "legacy"}]
            }
        ]);
    def log as list of string init fakeLog($c, $f);
    testing.assertFalse($report.ok);
    testing.assertEqual($report.errorKind, "mikrotik");
    testing.assertEqual($report.errorMessage != "", true);
    testing.assertEqual(len($report.done), 3);
    def undone as list of string init [];
    for (def ch in $report.undone) {
        $undone[] = $ch.op + " " + $ch.key;
    }
    testing.assertEqual($undone, ["set brlan", "add b", "add brnew"]);
    testing.assertEqual(len($report.notUndone), 0);
    testing.assertEqual($kind, "mikrotik");
    testing.assertEqual(len($after.changes), 0);
    testing.assertTrue(fakeSaw($log, BRIDGE_PATH + "/set =.id=*1 =mtu=1500") or
        fakeSaw($log, BRIDGE_PATH + "/set =mtu=1500 =.id=*1"));
}

# A connection dropped mid-apply leaves the undo unsent.
func testIacDroppedConnectionNotUndone() {
    def r as FakeRouter init fakeStateful(fakeWithRows(fakeRouter(), BRIDGE_PATH, iacBridgeRows()));
    def f as Fake init fakeStart(fakeWithClose($r, BRIDGE_PATH + "/set"));
    def c as Client init fakeClient($f);
    def p as Plan init plan(
        $c,
        "iac:",
        [
            Desired{
                menu: menu(BRIDGE_PATH, "name"),
                rows: [{"name": "brlan", "mtu": "9000"}, {"name": "brnew"}]
            }
        ]);
    def report as Applied init applyReport($c, $p);
    fakeLog($c, $f);
    testing.assertFalse($report.ok);
    testing.assertEqual(len($report.done), 1);
    testing.assertEqual(len($report.undone), 0);
    testing.assertEqual(len($report.notUndone), 2);
    testing.assertEqual($report.notUndone[0].op, "set");
    testing.assertEqual($report.notUndone[1].op, "add");
}

# The router got the step but its answer never came: the step may be in place.
func testIacUnansweredStepIsNotUndone() {
    def r as FakeRouter init fakeWithRows(fakeRouter(), BRIDGE_PATH, iacBridgeRows());
    def f as Fake init fakeStart(fakeWithSilence($r, BRIDGE_PATH + "/set"));
    def c as Client init fakeClient($f);
    def p as Plan init plan(
        $c,
        "iac:",
        [Desired{menu: menu(BRIDGE_PATH, "name"), rows: [{"name": "brlan", "mtu": "9000"}]}]);
    net.setIdleTimeout($c.session.socket, 200);
    def report as Applied init applyReport($c, $p);
    def log as list of string init fakeLog($c, $f);
    testing.assertTrue(fakeSaw($log, BRIDGE_PATH + "/set"));
    testing.assertFalse($report.ok);
    testing.assertEqual($report.errorKind, "timeout");
    testing.assertEqual(len($report.done), 0);
    testing.assertEqual(len($report.notUndone), 1);
    testing.assertEqual($report.notUndone[0].op, "set");
    testing.assertEqual($report.notUndone[0].key, "brlan");
}

func testIacMaybeApplied() {
    testing.assertFalse(maybeApplied("mikrotik", "trap", true));
    testing.assertFalse(maybeApplied("routeros", "", true));
    testing.assertFalse(maybeApplied("net", "", false));
    testing.assertTrue(maybeApplied("net", "", true));
    testing.assertTrue(maybeApplied("timeout", "", true));
    testing.assertTrue(maybeApplied("closed", "", true));
    testing.assertTrue(maybeApplied("mikrotik", "fatal", true));
}

func testIacFormatPlanRedacts() {
    def f as Fake init fakeStart(fakeWithRows(
        fakeRouter(),
        "/ppp/secret",
        [{".id": "*1", "name": "alice", "password": "old-pw", "comment": "iac:"}]));
    def c as Client init fakeClient($f);
    def p as Plan init plan(
        $c,
        "iac:",
        [
            Desired{
                menu: menu("/ppp/secret", "name"),
                rows: [
                    {"name": "alice", "password": "new-pw"},
                    {"name": "bob", "password": "s3cret", "service": "pppoe"}
                ]
            }
        ]);
    fakeLog($c, $f);
    def text as string init formatPlan($p);
    testing.assertEqual(
        $text,
        "+ /ppp/secret [bob] comment=iac: name=bob password=<redacted> service=pppoe\n" +
            "~ /ppp/secret [alice] password=<redacted> (was <redacted>)\n");
}

# The writes of a log, without the login and the prints.
func iacWrites(log as list of string) {
    def out as list of string init [];
    for (def s in $log) {
        if (fakeIsWrite(strings.split($s, " ")[0])) {
            $out[] = $s;
        }
    }
    return $out;
}

# One plan with every kind of step: a bridge to add, a user whose password
# the router does not send back, a PPP secret with a readable one, a filter
# table to reorder, two rules to remove.
func iacEveryStepRouter() {
    def r as FakeRouter init fakeStateful(fakeWithRows(
        fakeRouter(),
        USER_PATH,
        [{".id": "*2", "name": "ops", "group": "read", "comment": "iac:"}]));
    $r = fakeWithRows(
        $r,
        "/ppp/secret",
        [{".id": "*5", "name": "alice", "password": "old-pw", "comment": "iac:"}]);
    return fakeWithRows(
        $r,
        FIREWALL_PATH,
        [
            {".id": "*10", "chain": "input", "comment": "iac:b"},
            {".id": "*11", "chain": "input", "comment": "iac:a"},
            {".id": "*12", "chain": "input", "comment": "iac:old1"},
            {".id": "*13", "chain": "input", "comment": "iac:old2"}
        ]);
}

func iacEveryStepWant() {
    return [
        Desired{menu: menu(BRIDGE_PATH, "name"), rows: [{"name": "brnew"}]},
        Desired{
            menu: menu(USER_PATH, "name"),
            rows: [{"name": "ops", "group": "full", "password": "new-pw"}]
        },
        Desired{menu: menu("/ppp/secret", "name"), rows: [{"name": "alice", "password": "new-pw"}]},
        Desired{
            menu: orderedMenu(FIREWALL_PATH, "comment"),
            rows: [{"comment": "a", "chain": "input"}, {"comment": "b", "chain": "input"}]
        }
    ];
}

def const IAC_EVERY_STEP as list of string init [
    "/interface/bridge/add =name=brnew =comment=iac:",
    "/user/set =group=full =password=new-pw =.id=*2",
    "/ppp/secret/set =password=new-pw =.id=*5",
    "/ip/firewall/filter/move =numbers=*11 =destination=*10",
    "/ip/firewall/filter/remove =.id=*12",
    "/ip/firewall/filter/remove =.id=*13"
];

# The undo of the steps above, last step first. The user's old password is
# unknown: only its group goes back.
def const IAC_EVERY_UNDO as list of string init [
    "/ip/firewall/filter/move =numbers=*11 =destination=*12",
    "/ppp/secret/set =password=old-pw =.id=*5",
    "/user/set =group=read =.id=*2",
    "/interface/bridge/remove =.id=*F1"
];

# Whichever step the router refuses, the undo sends exactly the reverse of
# the steps before it, never an empty secret, and nothing at all once a
# remove was applied.
func testIacRollbackAtEveryStep() {
    for (def at in 0..len(IAC_EVERY_STEP)) {
        def r as FakeRouter init fakeWithTrap(
            iacEveryStepRouter(),
            IAC_EVERY_STEP[$at],
            "",
            "refused");
        def f as Fake init fakeStart($r);
        def c as Client init fakeClient($f);
        def report as Applied init applyReport($c, plan($c, "iac:", iacEveryStepWant()));
        def sent as list of string init iacWrites(fakeLog($c, $f));
        def want as list of string init IAC_EVERY_STEP[..$at + 1];
        def undone as int init 0;
        def kept as int init $at;
        if ($at <= 4) {
            # Step 4 is the first remove: refused, so nothing was removed.
            $want = lists.concat($want, IAC_EVERY_UNDO[4 - $at..]);
            $kept = 0;
            if ($at > 1) {
                $kept = 1;
            }
            $undone = $at - $kept;
        }
        testing.assertEqual($sent, $want);
        testing.assertFalse($report.ok);
        testing.assertEqual(len($report.done), $at);
        testing.assertEqual(len($report.undone), $undone);
        testing.assertEqual(len($report.notUndone), $kept);
        if ($at == 4) {
            testing.assertEqual($report.notUndone[0].path, USER_PATH);
        }
    }
}

# apply rethrows the refusal and leaves the replacement in place; the next
# plan holds only the remove that is still due.
func testIacFailedRemoveRollsForward() {
    def f as Fake init fakeStart(fakeWithTrap(
        iacEveryStepRouter(),
        IAC_EVERY_STEP[5],
        "",
        "refused"));
    def c as Client init fakeClient($f);
    def want as list of Desired init [iacEveryStepWant()[3]];
    def kind as string init "";
    try {
        apply($c, plan($c, "iac:", $want));
    } catch (e) {
        $kind = $e.kind;
    }
    def again as Plan init plan($c, "iac:", $want);
    fakeLog($c, $f);
    testing.assertEqual($kind, "mikrotik");
    testing.assertEqual(iacOps($again), ["remove old2"]);
}

# A step whose answer was cut off by a reset may be in place; a remove of
# that kind counts as applied.
func testIacResetStepMayBeInPlace() {
    for (def command in [BRIDGE_PATH + "/add", FIREWALL_PATH + "/remove"]) {
        def f as Fake init fakeStart(fakeWithReset(iacEveryStepRouter(), $command));
        def c as Client init fakeClient($f);
        def report as Applied init applyReport($c, plan($c, "iac:", iacEveryStepWant()));
        fakeLog($c, $f);
        testing.assertEqual($report.errorKind, "net");
        testing.assertEqual(len($report.undone), 0);
        testing.assertEqual(len($report.notUndone), len($report.done) + 1);
        testing.assertTrue(strings.startsWith($command, $report.notUndone[0].path));
    }
}

# A secret the router does not send is part of every plan, with its old
# value unknown; one it sends is compared.
func testIacUnreadableSecret() {
    def f as Fake init fakeStart(iacEveryStepRouter());
    def c as Client init fakeClient($f);
    def want as list of Desired init [
        Desired{
            menu: menu(USER_PATH, "name"),
            rows: [{"name": "ops", "group": "read", "password": "pw"}]
        },
        Desired{menu: menu("/ppp/secret", "name"), rows: [{"name": "alice", "password": "old-pw"}]}
    ];
    def p as Plan init plan($c, "iac:", $want);
    fakeLog($c, $f);
    testing.assertEqual(iacOps($p), ["set ops"]);
    testing.assertEqual($p.changes[0].blind, ["password"]);
    testing.assertEqual(formatPlan($p), "~ /user [ops] password=<redacted> (was unknown)\n");
}

# A cancelled task gets "cancelled" from applyReport, and no undo is sent.
func testIacCancelledApply() {
    def f as Fake init fakeStart(fakeWithSilence(iacEveryStepRouter(), USER_PATH + "/set"));
    def c as Client init fakeClient($f);
    def p as Plan init plan($c, "iac:", iacEveryStepWant());
    def t as task of string init spawn {
        try {
            applyReport($c, $p);
        } catch (e) {
            return $e.kind;
        }
        return "";
    };
    try {
        task.waitTimeout($t, 300);
    } catch (e) {
        testing.assertEqual($e.kind, "timeout");
    }
    task.cancel($t);
    def kind as string init task.wait($t);
    def sent as list of string init iacWrites(fakeLog($c, $f));
    testing.assertEqual($kind, "cancelled");
    testing.assertEqual($sent, IAC_EVERY_STEP[..2]);
}

func testIacFormatPlanMovesAndConflicts() {
    def p as Plan;
    $p.conflicts = ["/interface/bridge: name \"x\" belongs to a row not owned by iac:"];
    def mv as Change;
    $mv.op = "move";
    $mv.path = FIREWALL_PATH;
    $mv.key = "a";
    $mv.beforeKey = "b";
    def rm as Change;
    $rm.op = "remove";
    $rm.path = BRIDGE_PATH;
    $rm.key = "old";
    def st as Change;
    $st.op = "set";
    $st.path = DNS_PATH;
    $st.attrs = {"servers": "1.1.1.1"};
    $st.old = {"servers": "8.8.8.8"};
    $p.changes = [$mv, $rm, $st];
    testing.assertEqual(
        formatPlan($p),
        "! /interface/bridge: name \"x\" belongs to a row not owned by iac:\n" +
            "> /ip/firewall/filter [a] before [b]\n" +
            "- /interface/bridge [old]\n" +
            "~ /ip/dns servers=1.1.1.1 (was 8.8.8.8)\n");
}

func failIacPlanKeyWithEquals() {
    plan(
        offlineClient(),
        "iac:",
        [Desired{menu: menu(BRIDGE_PATH, "name"), rows: [{"name": "br1", "mtu=9000 x": "1"}]}]);
}

func failIacPlanQueryKey() {
    plan(
        offlineClient(),
        "iac:",
        [Desired{menu: menu(BRIDGE_PATH, "name"), rows: [{"name": "br1", "?name": "x"}]}]);
}

func failIacMenuReplyKey() {
    menu(BRIDGE_PATH, "!re");
}

func failIacMenuKeyWithEquals() {
    menu(BRIDGE_PATH, "name=x");
}

# A property name becomes `=name=value` on the wire: an `=` would shift the
# value, a leading `?` or `!` would make a query or reply word.
func testIacPropertyNamesChecked() {
    testing.assertThrows("failIacPlanKeyWithEquals", "routeros");
    testing.assertThrows("failIacPlanQueryKey", "routeros");
    testing.assertThrows("failIacMenuReplyKey", "routeros");
    testing.assertThrows("failIacMenuKeyWithEquals", "routeros");
}

# An SNMP community's name is its secret: formatPlan and the conflict text
# redact it as verbose logging does.
func testIacSecretKeyRedacted() {
    def f as Fake init fakeStart(fakeWithRows(
        fakeRouter(),
        SNMP_COMMUNITY_PATH,
        [
            {".id": "*1", "name": "hunter2", "comment": ""},
            {".id": "*2", "name": "old-secret", "comment": "iac:"}
        ]));
    def c as Client init fakeClient($f);
    def p as Plan init plan(
        $c,
        "iac:",
        [
            Desired{
                menu: menu(SNMP_COMMUNITY_PATH, "name"),
                rows: [{"name": "hunter2"}, {"name": "new-secret", "addresses": "10.0.0.0/24"}]
            }
        ]);
    fakeLog($c, $f);
    def text as string init formatPlan($p);
    testing.assertFalse(strings.contains($text, "hunter2"));
    testing.assertFalse(strings.contains($text, "new-secret"));
    testing.assertFalse(strings.contains($text, "old-secret"));
    testing.assertTrue(strings.contains($text, "- /snmp/community [<redacted>]"));
}
