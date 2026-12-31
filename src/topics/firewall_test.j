# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.31.0

# routeros - white-box tests for the firewall topic.
# Spliced into routeros_test.j via include - run with:
#   jennifer test src/routeros_test.j

func failEnsureActionUnknown() {
    ensureAction("frobnicate");
}

func testEnsureActionRejectsUnknown() {
    testing.assertThrows("failEnsureActionUnknown", "routeros");
}

func failEnsureProtocolUnknown() {
    ensureProtocol("carrier-pigeon");
}

func testEnsureProtocolRejectsUnknown() {
    testing.assertThrows("failEnsureProtocolUnknown", "routeros");
}

func testFirewallRuleFromRow() {
    def row as map of string to string init {
        ".id": "*A",
        "chain": "input",
        "action": "accept",
        "protocol": "tcp",
        "src-address": "10.0.0.0/8",
        "dst-address": "192.168.88.1",
        "src-port": "1024-65535",
        "dst-port": "22,443",
        "in-interface": "ether1",
        "out-interface": "brlan",
        "comment": "management",
        "disabled": "true"
    };
    def r as FirewallRule init firewallRuleFromRow($row);
    testing.assertEqual($r.id, "*A");
    testing.assertEqual($r.chain, "input");
    testing.assertEqual($r.action, "accept");
    testing.assertEqual($r.protocol, "tcp");
    testing.assertEqual($r.srcAddress, "10.0.0.0/8");
    testing.assertEqual($r.dstAddress, "192.168.88.1");
    testing.assertEqual($r.srcPort, "1024-65535");
    testing.assertEqual($r.dstPort, "22,443");
    testing.assertEqual($r.inInterface, "ether1");
    testing.assertEqual($r.outInterface, "brlan");
    testing.assertEqual($r.comment, "management");
    testing.assertTrue($r.disabled);
}

func testFirewallRuleStartsBlank() {
    def r as FirewallRule init firewallRule("input", "accept");
    testing.assertEqual($r.chain, "input");
    testing.assertEqual($r.action, "accept");
    testing.assertEqual($r.id, "");
    testing.assertEqual($r.protocol, "");
    testing.assertEqual($r.srcAddress, "");
    testing.assertEqual($r.dstPort, "");
    testing.assertEqual($r.comment, "");
    testing.assertFalse($r.disabled);
}

func testFirewallRuleAcceptsCustomChain() {
    def r as FirewallRule init firewallRule("myservices", "drop");
    testing.assertEqual($r.chain, "myservices");
}

func failFirewallRuleBadAction() {
    firewallRule("input", "explode");
}

func testFirewallRuleRejectsBadAction() {
    testing.assertThrows("failFirewallRuleBadAction", "routeros");
}

func failFirewallRuleEmptyChain() {
    firewallRule("", "accept");
}

func testFirewallRuleRejectsEmptyChain() {
    testing.assertThrows("failFirewallRuleEmptyChain", "routeros");
}

func testWithHelpersRefine() {
    def r as FirewallRule init firewallRule("forward", "drop");
    $r = withProtocol($r, "tcp");
    $r = withSrcAddress($r, "10.0.0.0/8");
    $r = withDstAddress($r, "192.168.88.0/24");
    $r = withSrcPort($r, "1024-65535");
    $r = withDstPort($r, "445");
    $r = withInInterface($r, "ether1");
    $r = withOutInterface($r, "brlan");
    $r = withComment($r, "no smb across segments");
    $r = withDisabled($r, true);
    testing.assertEqual($r.protocol, "tcp");
    testing.assertEqual($r.srcAddress, "10.0.0.0/8");
    testing.assertEqual($r.dstAddress, "192.168.88.0/24");
    testing.assertEqual($r.srcPort, "1024-65535");
    testing.assertEqual($r.dstPort, "445");
    testing.assertEqual($r.inInterface, "ether1");
    testing.assertEqual($r.outInterface, "brlan");
    testing.assertEqual($r.comment, "no smb across segments");
    testing.assertTrue($r.disabled);
}

func testWithHelpersCopyNotMutate() {
    def base as FirewallRule init firewallRule("input", "accept");
    def refined as FirewallRule init withProtocol($base, "udp");
    testing.assertEqual($refined.protocol, "udp");
    testing.assertEqual($base.protocol, "");
}

func testWithAddressListMatchers() {
    def r as FirewallRule init firewallRule("input", "drop");
    $r = withSrcAddressList($r, "blocklist");
    $r = withDstAddressList($r, "honeypots");
    testing.assertEqual($r.srcAddressList, "blocklist");
    testing.assertEqual($r.dstAddressList, "honeypots");
    def attrs as map of string to string init ruleAttrs($r);
    testing.assertEqual($attrs["src-address-list"], "blocklist");
    testing.assertEqual($attrs["dst-address-list"], "honeypots");
    testing.assertEqual(len($attrs), 4);
}

func failWithSrcAddressListEmpty() {
    withSrcAddressList(firewallRule("input", "drop"), "  ");
}

func testWithSrcAddressListRejectsEmpty() {
    testing.assertThrows("failWithSrcAddressListEmpty", "routeros");
}

func testRuleAttrsMinimal() {
    def r as FirewallRule init firewallRule("input", "accept");
    def attrs as map of string to string init ruleAttrs($r);
    testing.assertEqual(len($attrs), 2);
    testing.assertEqual($attrs["chain"], "input");
    testing.assertEqual($attrs["action"], "accept");
}

func testRuleAttrsFull() {
    def r as FirewallRule init firewallRule("forward", "drop");
    $r = withProtocol($r, "tcp");
    $r = withSrcAddress($r, "203.0.113.0/24");
    $r = withDstAddress($r, "192.168.88.10");
    $r = withSrcPort($r, "1024-65535");
    $r = withDstPort($r, "80,443");
    $r = withInInterface($r, "ether1");
    $r = withOutInterface($r, "brlan");
    $r = withComment($r, "block web to server");
    $r = withDisabled($r, true);
    def attrs as map of string to string init ruleAttrs($r);
    testing.assertEqual($attrs["chain"], "forward");
    testing.assertEqual($attrs["action"], "drop");
    testing.assertEqual($attrs["protocol"], "tcp");
    testing.assertEqual($attrs["src-address"], "203.0.113.0/24");
    testing.assertEqual($attrs["dst-address"], "192.168.88.10");
    testing.assertEqual($attrs["src-port"], "1024-65535");
    testing.assertEqual($attrs["dst-port"], "80,443");
    testing.assertEqual($attrs["in-interface"], "ether1");
    testing.assertEqual($attrs["out-interface"], "brlan");
    testing.assertEqual($attrs["comment"], "block web to server");
    testing.assertEqual($attrs["disabled"], "yes");
    testing.assertEqual(len($attrs), 11);
}

func testRuleAttrsOmitsUnsetFields() {
    def r as FirewallRule init firewallRule("input", "drop");
    $r = withSrcAddress($r, "203.0.113.7");
    def attrs as map of string to string init ruleAttrs($r);
    testing.assertEqual(len($attrs), 3);
    testing.assertContains($attrs, "chain");
    testing.assertContains($attrs, "action");
    testing.assertContains($attrs, "src-address");
    testing.assertEqual(rowValue($attrs, "protocol"), "");
    testing.assertEqual(rowValue($attrs, "disabled"), "");
}

func failRuleAttrsPortWithoutProtocol() {
    def r as FirewallRule init firewallRule("input", "accept");
    $r = withDstPort($r, "80");
    ruleAttrs($r);
}

func testRuleAttrsRejectsPortWithoutProtocol() {
    testing.assertThrows("failRuleAttrsPortWithoutProtocol", "routeros");
}

# Verbs: local validation before any I/O. offlineClient() has no socket, so a
# verb that got past its checks would fail with kind "closed", not "routeros".

func failAddFirewallRulePortWithoutProtocol() {
    def r as FirewallRule init firewallRule(CHAIN_INPUT, ACTION_ACCEPT);
    $r = withDstPort($r, "22");
    addFirewallRule(offlineClient(), $r);
}

func testAddFirewallRuleRejectsPortWithoutProtocol() {
    testing.assertThrows("failAddFirewallRulePortWithoutProtocol", "routeros");
}

func failRemoveFirewallRuleEmptyId() {
    removeFirewallRule(offlineClient(), " ");
}

func testRemoveFirewallRuleRejectsEmptyId() {
    testing.assertThrows("failRemoveFirewallRuleEmptyId", "routeros");
}

func failMoveFirewallRuleBeforeItself() {
    moveFirewallRule(offlineClient(), "*3", "*3");
}

func testMoveFirewallRuleRejectsSelfMove() {
    testing.assertThrows("failMoveFirewallRuleBeforeItself", "routeros");
}

func failAllowServicePortOutOfRange() {
    allowService(offlineClient(), "tcp", 65536, "too high");
}

func testAllowServiceRejectsPortOutOfRange() {
    testing.assertThrows("failAllowServicePortOutOfRange", "routeros");
}

func failAllowServiceUnknownProtocol() {
    allowService(offlineClient(), "smtp", 25, "mail");
}

func testAllowServiceRejectsUnknownProtocol() {
    testing.assertThrows("failAllowServiceUnknownProtocol", "routeros");
}

func failBlockAddressEmpty() {
    blockAddress(offlineClient(), "", "nobody");
}

func testBlockAddressRejectsEmptyAddress() {
    testing.assertThrows("failBlockAddressEmpty", "routeros");
}

func testInputAcceptSweepSparesOtherChains() {
    def r as FakeRouter init fakeWithRows(
        fakeRouter(),
        FIREWALL_PATH,
        [
            {".id": "*1", "chain": "input", "action": "accept", "comment": "sstp: server"},
            {
                ".id": "*2",
                "chain": "forward",
                "action": "drop",
                "comment": "sstp: server clients may not reach LAN"
            }
        ]);
    def f as Fake init fakeStart($r);
    def c as Client init fakeClient($f);
    testing.assertEqual(removeInputAcceptsByPrefix($c, "sstp: server"), 1);
    def log as list of string init fakeLog($c, $f);
    testing.assertTrue(fakeSaw($log, "/ip/firewall/filter/remove =.id=*1"));
    testing.assertFalse(fakeSaw($log, "/ip/firewall/filter/remove =.id=*1,*2"));
    testing.assertFalse(fakeSaw($log, "/ip/firewall/filter/remove =.id=*2"));
}

func failInputAcceptSweepEmptyPrefix() {
    removeInputAcceptsByPrefix(offlineClient(), "");
}

func testInputAcceptSweepRefusesEmptyPrefix() {
    testing.assertThrows("failInputAcceptSweepEmptyPrefix", "routeros");
}

func testEnsureInputAcceptUpdatesAStalePort() {
    def r as FakeRouter init fakeWithRows(
        fakeRouter(),
        FIREWALL_PATH,
        [
            {
                ".id": "*1",
                "chain": "input",
                "action": "accept",
                "protocol": "tcp",
                "dst-port": "443",
                "comment": "sstp: server"
            }
        ]);
    def f as Fake init fakeStart($r);
    def c as Client init fakeClient($f);
    ensureInputAccept($c, "sstp: server", {"protocol": "tcp", "dst-port": "8443"});
    def log as list of string init fakeLog($c, $f);
    testing.assertTrue(fakeSaw($log, "/ip/firewall/filter/set =dst-port=8443 =.id=*1"));
    testing.assertFalse(fakeSaw($log, "/ip/firewall/filter/add"));
}

func testEnsureInputAcceptLeavesAMatchingRule() {
    def row as map of string to string init {
        "chain": "input",
        "action": "accept",
        "protocol": "udp",
        "dst-port": "1701"
    };
    testing.assertEqual(len(inputAcceptChanges($row, {"protocol": "udp", "dst-port": "1701"})), 0);
    def moved as map of string to string init inputAcceptChanges(
        $row,
        {"protocol": "udp", "dst-port": "1702"});
    testing.assertEqual($moved["dst-port"], "1702");
    testing.assertEqual(len($moved), 1);
}

# An input accept is only found among input accepts: a forward drop with
# the same comment is not rewritten, and a disabled accept is switched on.
func testEnsureInputAcceptLeavesOtherChains() {
    def f as Fake init fakeStart(fakeWithRows(
        fakeRouter(),
        FIREWALL_PATH,
        [{".id": "*5", "chain": "forward", "action": "drop", "comment": "wireguard: wg0"}]));
    def c as Client init fakeClient($f);
    ensureInputAccept($c, "wireguard: wg0", {"protocol": "udp", "dst-port": "13231"});
    def log as list of string init fakeLog($c, $f);
    testing.assertFalse(fakeSaw($log, FIREWALL_PATH + "/set"));
    testing.assertTrue(fakeSaw($log, FIREWALL_PATH + "/add"));
}

func testEnsureInputAcceptEnablesDisabledRule() {
    def f as Fake init fakeStart(fakeWithRows(
        fakeRouter(),
        FIREWALL_PATH,
        [
            {
                ".id": "*5",
                "chain": "input",
                "action": "accept",
                "protocol": "udp",
                "dst-port": "13231",
                "disabled": "true",
                "comment": "wireguard: wg0"
            }
        ]));
    def c as Client init fakeClient($f);
    ensureInputAccept($c, "wireguard: wg0", {"protocol": "udp", "dst-port": "13231"});
    def log as list of string init fakeLog($c, $f);
    testing.assertTrue(
        strings.contains(fakeSentence($log, FIREWALL_PATH + "/set"), "=disabled=no"));
}

func failRuleIcmpWithPort() {
    def r as FirewallRule init withProtocol(firewallRule(CHAIN_INPUT, ACTION_ACCEPT), "icmp");
    $r.dstPort = "22";
    ruleAttrs($r);
}

func failRuleBadProtocolField() {
    def r as FirewallRule init firewallRule(CHAIN_INPUT, ACTION_ACCEPT);
    $r.protocol = "tcpp";
    ruleAttrs($r);
}

func failRuleBadPortField() {
    def r as FirewallRule init withProtocol(firewallRule(CHAIN_INPUT, ACTION_ACCEPT), "tcp");
    $r.dstPort = "22;80";
    ruleAttrs($r);
}

# Fields set on the struct directly are checked like the with* setters.
func testRuleAttrsRechecksFields() {
    testing.assertThrows("failRuleIcmpWithPort", "routeros");
    testing.assertThrows("failRuleBadProtocolField", "routeros");
    testing.assertThrows("failRuleBadPortField", "routeros");
}

# A comment two rules carry names neither of them.
func testCommentOfSeveralRulesRefused() {
    def f as Fake init fakeStart(fakeWithRows(
        fakeRouter(),
        FIREWALL_PATH,
        [
            {".id": "*1", "chain": "input", "comment": "ssh"},
            {".id": "*2", "chain": "forward", "comment": "ssh"}
        ]));
    def c as Client init fakeClient($f);
    def kind as string init "";
    try {
        removeFirewallRuleByComment($c, "ssh");
    } catch (e) {
        $kind = $e.kind;
    }
    def log as list of string init fakeLog($c, $f);
    testing.assertEqual($kind, "routeros");
    testing.assertFalse(fakeSaw($log, FIREWALL_PATH + "/remove"));
}
