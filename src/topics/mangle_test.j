# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.29.0

# routeros - white-box tests for the mangle topic.
# Spliced into routeros_test.j via include - run with:
#   jennifer test src/routeros_test.j

func testMangleFromRow() {
    def row as map of string to string init {
        ".id": "*1",
        "chain": "prerouting",
        "action": "mark-packet",
        "connection-mark": "voip-conn",
        "new-packet-mark": "voip",
        "passthrough": "false",
        "disabled": "false",
        "comment": "mark: voip (packets)"
    };
    def m as MangleRule init mangleFromRow($row);
    testing.assertEqual($m.id, "*1");
    testing.assertEqual($m.chain, "prerouting");
    testing.assertEqual($m.action, "mark-packet");
    testing.assertEqual($m.connectionMark, "voip-conn");
    testing.assertEqual($m.newPacketMark, "voip");
    testing.assertFalse($m.passthrough);
    testing.assertEqual($m.comment, "mark: voip (packets)");
}

func testMangleFromRowMssClamp() {
    def row as map of string to string init {
        ".id": "*2",
        "chain": "forward",
        "action": "change-mss",
        "protocol": "tcp",
        "new-mss": "clamp-to-pmtu",
        "out-interface": "pppoewan",
        "passthrough": "true"
    };
    def m as MangleRule init mangleFromRow($row);
    testing.assertEqual($m.action, "change-mss");
    testing.assertEqual($m.newMss, "clamp-to-pmtu");
    testing.assertEqual($m.outInterface, "pppoewan");
    testing.assertTrue($m.passthrough);
    testing.assertEqual($m.newPacketMark, "");
}

func testPacketMarkRuleAttrsPair() {
    def matcher as FirewallRule init firewallRule("prerouting", "accept");
    $matcher = withProtocol($matcher, "udp");
    $matcher = withDstPort($matcher, "5060-5200");
    def pair as list of map of string to string init packetMarkRuleAttrs($matcher, "voip");
    testing.assertEqual(len($pair), 2);
    def conn as map of string to string init $pair[0];
    testing.assertEqual($conn["chain"], "prerouting");
    testing.assertEqual($conn["action"], "mark-connection");
    testing.assertEqual($conn["protocol"], "udp");
    testing.assertEqual($conn["dst-port"], "5060-5200");
    testing.assertEqual($conn["new-connection-mark"], "voip-conn");
    testing.assertEqual($conn["connection-state"], "new");
    testing.assertEqual($conn["passthrough"], "yes");
    testing.assertEqual($conn["comment"], "mark: voip (connections)");
    def pkt as map of string to string init $pair[1];
    testing.assertEqual($pkt["chain"], "prerouting");
    testing.assertEqual($pkt["action"], "mark-packet");
    testing.assertEqual($pkt["connection-mark"], "voip-conn");
    testing.assertEqual($pkt["new-packet-mark"], "voip");
    testing.assertEqual($pkt["passthrough"], "no");
    testing.assertEqual($pkt["comment"], "mark: voip (packets)");
    testing.assertEqual(rowValue($pkt, "protocol"), "");
}

func testRoutingMarkAttrs() {
    def attrs as map of string to string init routingMarkAttrs("backupisp", "10.30.0.0/24");
    testing.assertEqual($attrs["chain"], "prerouting");
    testing.assertEqual($attrs["action"], "mark-routing");
    testing.assertEqual($attrs["src-address"], "10.30.0.0/24");
    testing.assertEqual($attrs["new-routing-mark"], "backupisp");
    testing.assertEqual($attrs["passthrough"], "yes");
    testing.assertEqual($attrs["comment"], "route mark: backupisp for 10.30.0.0/24");
}

func testMssClampAttrsDirections() {
    def outAttrs as map of string to string init mssClampAttrs("pppoewan", "out");
    testing.assertEqual($outAttrs["chain"], "forward");
    testing.assertEqual($outAttrs["action"], "change-mss");
    testing.assertEqual($outAttrs["protocol"], "tcp");
    testing.assertEqual($outAttrs["tcp-flags"], "syn");
    testing.assertEqual($outAttrs["new-mss"], "clamp-to-pmtu");
    testing.assertEqual($outAttrs["out-interface"], "pppoewan");
    testing.assertEqual(rowValue($outAttrs, "in-interface"), "");
    def inAttrs as map of string to string init mssClampAttrs("pppoewan", "in");
    testing.assertEqual($inAttrs["in-interface"], "pppoewan");
    testing.assertEqual(rowValue($inAttrs, "out-interface"), "");
    testing.assertEqual($inAttrs["comment"], "mss clamp: pppoewan (in)");
}

# Verbs: local validation before any I/O. offlineClient() has no socket, so a
# verb that got past its checks would fail with kind "closed", not "routeros".

func failSetupPacketMarkEmptyName() {
    def m as FirewallRule init firewallRule(CHAIN_FORWARD, ACTION_ACCEPT);
    $m = withProtocol($m, "udp");
    setupPacketMark(offlineClient(), "", $m);
}

func testSetupPacketMarkRejectsEmptyName() {
    testing.assertThrows("failSetupPacketMarkEmptyName", "routeros");
}

func failMarkRoutingForBadPrefix() {
    markRoutingFor(offlineClient(), "viawan2", "192.168.88.0/33");
}

func testMarkRoutingForRejectsBadPrefix() {
    testing.assertThrows("failMarkRoutingForBadPrefix", "routeros");
}

func failMarkRoutingForHostName() {
    markRoutingFor(offlineClient(), "viawan2", "laptop.lan");
}

func testMarkRoutingForRejectsHostName() {
    testing.assertThrows("failMarkRoutingForHostName", "routeros");
}

func failMoveMangleRuleEmptyId() {
    moveMangleRule(offlineClient(), "", "");
}

func testMoveMangleRuleRejectsEmptyId() {
    testing.assertThrows("failMoveMangleRuleEmptyId", "routeros");
}

# With the connection rule present but the packet rule missing (a run
# that failed half-way), a re-run added the connection rule twice.
func testSetupPacketMarkAddsOnlyMissingRule() {
    def rows as list of map of string to string init [
        {
            ".id": "*1",
            "chain": "prerouting",
            "action": "mark-connection",
            "comment": "mark: voip (connections)"
        }
    ];
    def f as Fake init fakeStart(fakeWithRows(fakeRouter(), MANGLE_PATH, $rows));
    def c as Client init fakeClient($f);
    def m as FirewallRule init firewallRule(CHAIN_PREROUTING, ACTION_ACCEPT);
    $m = withProtocol($m, "udp");
    setupPacketMark($c, "voip", $m);
    def log as list of string init fakeLog($c, $f);
    def adds as list of string init [];
    for (def s in $log) {
        if (strings.startsWith($s, MANGLE_PATH + "/add")) {
            $adds[] = $s;
        }
    }
    testing.assertEqual(len($adds), 1);
    testing.assertTrue(strings.contains($adds[0], "mark-packet"));
}

# The mangle helpers ask for their own comments only.
func testMangleHelpersQueryByComment() {
    def f as Fake init fakeStart(fakeWithRows(
        fakeRouter(),
        MANGLE_PATH,
        [
            {".id": "*1", "comment": "mark: voip (connections)"},
            {".id": "*2", "comment": "mark: voip (packets)"},
            {".id": "*3", "comment": "unrelated"}
        ]));
    def c as Client init fakeClient($f);
    removePacketMark($c, "voip");
    def log as list of string init fakeLog($c, $f);
    testing.assertFalse(fakeSawExactly($log, MANGLE_PATH + "/print"));
    testing.assertTrue(fakeSaw($log, MANGLE_PATH + "/remove =.id=*1"));
    testing.assertTrue(fakeSaw($log, MANGLE_PATH + "/remove =.id=*2"));
    testing.assertFalse(fakeSaw($log, MANGLE_PATH + "/remove =.id=*3"));
}
