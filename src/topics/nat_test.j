# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.28.0

# routeros - white-box tests for the nat topic.
# Spliced into routeros_test.j via include - run with:
#   jennifer test src/routeros_test.j

func testEnsureForwardProtocolAcceptsTcpUdp() {
    ensureForwardProtocol("tcp");
    ensureForwardProtocol("udp");
    testing.assertTrue(true);
}

func failEnsureForwardProtocolIcmp() {
    ensureForwardProtocol("icmp");
}

func testEnsureForwardProtocolRejectsIcmp() {
    testing.assertThrows("failEnsureForwardProtocolIcmp", "routeros");
}

func failEnsureForwardProtocolEmpty() {
    ensureForwardProtocol("");
}

func testEnsureForwardProtocolRejectsEmpty() {
    testing.assertThrows("failEnsureForwardProtocolEmpty", "routeros");
}

func testFindMasqueradeRowMatches() {
    def rows as list of map of string to string init [
        {".id": "*1", "chain": "dstnat", "action": "dst-nat", "dst-port": "8080"},
        {".id": "*2", "chain": "srcnat", "action": "masquerade", "out-interface": "ether1"}
    ];
    def row as map of string to string init findMasqueradeRow($rows, "ether1");
    testing.assertEqual(rowValue($row, ".id"), "*2");
}

func testFindMasqueradeRowWrongInterfaceIsMiss() {
    def rows as list of map of string to string init [
        {".id": "*1", "chain": "srcnat", "action": "masquerade", "out-interface": "ether2"}
    ];
    def row as map of string to string init findMasqueradeRow($rows, "ether1");
    testing.assertEqual(len($row), 0);
}

func testFindMasqueradeRowIgnoresOtherSrcnatActions() {
    def rows as list of map of string to string init [
        {".id": "*1", "chain": "srcnat", "action": "src-nat", "out-interface": "ether1"}
    ];
    def row as map of string to string init findMasqueradeRow($rows, "ether1");
    testing.assertEqual(len($row), 0);
}

func testFindMasqueradeRowEmptyRows() {
    def rows as list of map of string to string init [];
    def row as map of string to string init findMasqueradeRow($rows, "ether1");
    testing.assertEqual(len($row), 0);
}

func testNatFromRowPortForward() {
    def row as map of string to string init {
        ".id": "*A",
        "chain": "dstnat",
        "action": "dst-nat",
        "protocol": "tcp",
        "dst-port": "8080",
        "to-addresses": "192.168.88.10",
        "to-ports": "80",
        "in-interface": "ether1",
        "comment": "web server",
        "disabled": "false"
    };
    def n as NatRule init natFromRow($row);
    testing.assertEqual($n.id, "*A");
    testing.assertEqual($n.chain, "dstnat");
    testing.assertEqual($n.action, "dst-nat");
    testing.assertEqual($n.protocol, "tcp");
    testing.assertEqual($n.dstPort, "8080");
    testing.assertEqual($n.toAddresses, "192.168.88.10");
    testing.assertEqual($n.toPorts, "80");
    testing.assertEqual($n.inInterface, "ether1");
    testing.assertEqual($n.outInterface, "");
    testing.assertEqual($n.comment, "web server");
    testing.assertFalse($n.disabled);
}

func testNatFromRowMasquerade() {
    def row as map of string to string init {
        ".id": "*B",
        "chain": "srcnat",
        "action": "masquerade",
        "out-interface": "ether1"
    };
    def n as NatRule init natFromRow($row);
    testing.assertEqual($n.chain, "srcnat");
    testing.assertEqual($n.action, "masquerade");
    testing.assertEqual($n.outInterface, "ether1");
    testing.assertEqual($n.toAddresses, "");
    testing.assertEqual($n.dstPort, "");
    testing.assertFalse($n.disabled);
}

# Verbs: local validation before any I/O. offlineClient() has no socket, so a
# verb that got past its checks would fail with kind "closed", not "routeros".

func failForwardPortIcmp() {
    forwardPort(offlineClient(), "icmp", 8080, "192.168.88.10", 80, "web");
}

func testForwardPortRejectsNonTcpUdpProtocol() {
    testing.assertThrows("failForwardPortIcmp", "routeros");
}

func failForwardPortBadTarget() {
    forwardPort(offlineClient(), "tcp", 8080, "nas.lan", 80, "web");
}

func testForwardPortRejectsNonAddressTarget() {
    testing.assertThrows("failForwardPortBadTarget", "routeros");
}

func failRemoveNatRuleEmptyId() {
    removeNatRule(offlineClient(), "");
}

func testRemoveNatRuleRejectsEmptyId() {
    testing.assertThrows("failRemoveNatRuleEmptyId", "routeros");
}

func failMoveNatRuleEmptyId() {
    moveNatRule(offlineClient(), "", "*1");
}

func testMoveNatRuleRejectsEmptyId() {
    testing.assertThrows("failMoveNatRuleEmptyId", "routeros");
}

# Without an interface a bare dst-port match redirected LAN clients'
# outgoing connections to that port on any internet host.
func testNatForwardAttrsWithoutInterfaceMatchesLocal() {
    def a as map of string to string init natForwardAttrs(
        "",
        "tcp",
        443,
        "192.168.88.10",
        443,
        "web");
    testing.assertEqual($a["dst-address-type"], "local");
    testing.assertFalse(maps.has($a, "in-interface"));
    testing.assertEqual($a["dst-port"], "443");
    testing.assertEqual($a["to-addresses"], "192.168.88.10");
    testing.assertEqual($a["comment"], "web");
}

func testNatForwardAttrsWithInterface() {
    def a as map of string to string init natForwardAttrs(
        "ether1",
        "udp",
        51820,
        "192.168.88.2",
        51820,
        "");
    testing.assertEqual($a["in-interface"], "ether1");
    testing.assertFalse(maps.has($a, "dst-address-type"));
    testing.assertFalse(maps.has($a, "comment"));
}

func failForwardPortIpv6() {
    forwardPort(offlineClient(), "tcp", 80, "2001:db8::1", 80, "");
}

func testForwardPortRefusesIpv6() {
    testing.assertThrows("failForwardPortIpv6", "routeros");
}

# A disabled masquerade is switched on, and only srcnat masquerades are read.
func testAddMasqueradeEnablesDisabledRule() {
    def r as FakeRouter init fakeWithRows(
        fakeRouter(),
        INTERFACE_PATH,
        [{".id": "*1", "name": "ether1"}]);
    $r = fakeWithRows(
        $r,
        NAT_PATH,
        [
            {
                ".id": "*7",
                "chain": "srcnat",
                "action": "masquerade",
                "out-interface": "ether1",
                "disabled": "true"
            }
        ]);
    def f as Fake init fakeStart($r);
    def c as Client init fakeClient($f);
    testing.assertEqual(addMasquerade($c, "ether1", ""), "*7");
    def log as list of string init fakeLog($c, $f);
    testing.assertTrue(fakeSaw($log, NAT_PATH + "/set"));
    testing.assertFalse(fakeSawExactly($log, NAT_PATH + "/print"));
}
