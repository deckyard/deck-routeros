# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.31.0

# routeros - white-box tests for the hotspot topic.
# Spliced into routeros_test.j via include - run with:
#   jennifer test src/routeros_test.j

func testHotspotFromRow() {
    def row as map of string to string init {
        ".id": "*1",
        "name": "guests",
        "interface": "brguest",
        "address-pool": "guests",
        "profile": "guests",
        "disabled": "false"
    };
    def h as HotspotServer init hotspotFromRow($row);
    testing.assertEqual($h.id, "*1");
    testing.assertEqual($h.name, "guests");
    testing.assertEqual($h.interfaceName, "brguest");
    testing.assertEqual($h.addressPool, "guests");
    testing.assertEqual($h.profile, "guests");
    testing.assertFalse($h.disabled);
}

func testHotspotUserFromRow() {
    def row as map of string to string init {
        ".id": "*2",
        "name": "visitor",
        "profile": "default",
        "limit-uptime": "1d",
        "uptime": "3h12m",
        "disabled": "false",
        "comment": "front desk"
    };
    def u as HotspotUser init hotspotUserFromRow($row);
    testing.assertEqual($u.name, "visitor");
    testing.assertEqual($u.profile, "default");
    testing.assertEqual($u.limitUptime, "1d");
    testing.assertEqual($u.uptime, "3h12m");
    testing.assertFalse($u.disabled);
    testing.assertEqual($u.comment, "front desk");
}

func testHotspotUserFromSparseRow() {
    def row as map of string to string init {".id": "*3", "name": "guest"};
    def u as HotspotUser init hotspotUserFromRow($row);
    testing.assertEqual($u.limitUptime, "");
    testing.assertEqual($u.uptime, "");
    testing.assertFalse($u.disabled);
}

func testHotspotSessionFromRow() {
    def row as map of string to string init {
        "user": "visitor",
        "address": "10.5.50.23",
        "mac-address": "AA:BB:CC:DD:EE:FF",
        "uptime": "1h2m",
        "idle-time": "3m",
        "bytes-in": "1048576",
        "bytes-out": "20971520"
    };
    def s as HotspotSession init hotspotSessionFromRow($row);
    testing.assertEqual($s.user, "visitor");
    testing.assertEqual($s.address, "10.5.50.23");
    testing.assertEqual($s.mac, "AA:BB:CC:DD:EE:FF");
    testing.assertEqual($s.uptime, "1h2m");
    testing.assertEqual($s.idleTime, "3m");
    testing.assertEqual($s.bytesIn, 1048576);
    testing.assertEqual($s.bytesOut, 20971520);
}

func testHotspotSessionFromSparseRow() {
    def row as map of string to string init {"user": "visitor", "address": "10.5.50.23"};
    def s as HotspotSession init hotspotSessionFromRow($row);
    testing.assertEqual($s.bytesIn, 0);
    testing.assertEqual($s.bytesOut, 0);
    testing.assertEqual($s.idleTime, "");
}

# Verbs: local validation before any I/O

func failSetupHotspotEmptyName() {
    setupHotspot(
        offlineClient(),
        "  ",
        "ether3",
        "10.5.50.0/24",
        "10.5.50.1",
        "10.5.50.10",
        "10.5.50.254");
}

func testSetupHotspotRejectsEmptyName() {
    testing.assertThrows("failSetupHotspotEmptyName", "routeros");
}

func failAddHotspotUserEmptyPassword() {
    addHotspotUser(offlineClient(), "guest1", "", "lobby");
}

func testAddHotspotUserRejectsEmptyPassword() {
    testing.assertThrows("failAddHotspotUserEmptyPassword", "routeros");
}

func failAddHotspotVoucherBadLimit() {
    addHotspotVoucher(offlineClient(), "v1001", "k7q2", "two hours", "");
}

func testAddHotspotVoucherRejectsBadLimit() {
    testing.assertThrows("failAddHotspotVoucherBadLimit", "routeros");
}

func failAddHotspotVoucherEmptyLimit() {
    addHotspotVoucher(offlineClient(), "v1001", "k7q2", " ", "");
}

func testAddHotspotVoucherRejectsEmptyLimit() {
    testing.assertThrows("failAddHotspotVoucherEmptyLimit", "routeros");
}

func failBypassHotspotMacBadMac() {
    bypassHotspotMac(offlineClient(), "AA:BB:CC:DD:EE", "printer");
}

func testBypassHotspotMacRejectsBadMac() {
    testing.assertThrows("failBypassHotspotMacBadMac", "routeros");
}

func failRemoveHotspotBypassBadMac() {
    removeHotspotBypass(offlineClient(), "AA-BB-CC-DD-EE-FF");
}

func testRemoveHotspotBypassRejectsBadMac() {
    testing.assertThrows("failRemoveHotspotBypassBadMac", "routeros");
}

func failAllowBeforeLoginEmptyHost() {
    allowBeforeLogin(offlineClient(), "   ", "payment page");
}

func testAllowBeforeLoginRejectsEmptyHost() {
    testing.assertThrows("failAllowBeforeLoginEmptyHost", "routeros");
}

func testTeardownHotspotRethrowsTransportErrors() {
    def r as FakeRouter init fakeWithRows(
        fakeRouter(),
        HOTSPOT_PATH,
        [{".id": "*H", "name": "guests"}]);
    $r = fakeWithClose($r, "/ip/dhcp-server/print");
    def f as Fake init fakeStart($r);
    def c as Client init fakeClient($f);
    def got as string init "";
    try {
        teardownHotspot($c, "guests", "10.5.50.0/24");
    } catch (e) {
        $got = $e.kind;
    }
    fakeLog($c, $f);
    testing.assertTrue($got != "");
    testing.assertTrue($got != "routeros");
}

func testTeardownHotspotCountsDhcpPieces() {
    def r as FakeRouter init fakeWithRows(
        fakeRouter(),
        DHCP_NETWORK_PATH,
        [{".id": "*N", "address": "10.5.50.0/24"}]);
    def f as Fake init fakeStart($r);
    def c as Client init fakeClient($f);
    teardownHotspot($c, "guests", "10.5.50.0/24");
    def log as list of string init fakeLog($c, $f);
    testing.assertTrue(fakeSaw($log, "/ip/dhcp-server/network/remove =.id=*N"));
}

func bindingFake(kind as string) {
    return fakeWithRows(
        fakeRouter(),
        HOTSPOT_BINDING_PATH,
        [{".id": "*7", "mac-address": "AA:BB:CC:DD:EE:FF", "type": $kind}]);
}

func testBypassRefusesABlockedBinding() {
    def f as Fake init fakeStart(bindingFake("blocked"));
    def c as Client init fakeClient($f);
    def got as string init "";
    try {
        bypassHotspotMac($c, "aa:bb:cc:dd:ee:ff", "printer");
    } catch (e) {
        $got = $e.kind;
    }
    def log as list of string init fakeLog($c, $f);
    testing.assertEqual($got, "routeros");
    testing.assertFalse(fakeSaw($log, "/ip/hotspot/ip-binding/add"));
}

func testBypassReturnsAnExistingBypass() {
    def f as Fake init fakeStart(bindingFake("bypassed"));
    def c as Client init fakeClient($f);
    testing.assertEqual(bypassHotspotMac($c, "aa:bb:cc:dd:ee:ff", "printer"), "*7");
    fakeLog($c, $f);
}

func testRemoveBypassSparesABlockedBinding() {
    def f as Fake init fakeStart(bindingFake("blocked"));
    def c as Client init fakeClient($f);
    def got as string init "";
    try {
        removeHotspotBypass($c, "aa:bb:cc:dd:ee:ff");
    } catch (e) {
        $got = $e.kind;
    }
    def log as list of string init fakeLog($c, $f);
    testing.assertEqual($got, "routeros");
    testing.assertFalse(fakeSaw($log, "/ip/hotspot/ip-binding/remove"));
}

func failRemoveWalledGardenEmpty() {
    removeWalledGardenEntry(offlineClient(), "  ");
}

func testRemoveWalledGardenRefusesEmptyHost() {
    testing.assertThrows("failRemoveWalledGardenEmpty", "routeros");
}

func testKickHotspotUserEndsEverySession() {
    def f as Fake init fakeStart(fakeWithRows(
        fakeRouter(),
        HOTSPOT_ACTIVE_PATH,
        [
            {".id": "*1", "user": "visitor"},
            {".id": "*2", "user": "other"},
            {".id": "*3", "user": "visitor"}
        ]));
    def c as Client init fakeClient($f);
    kickHotspotUser($c, "visitor");
    def log as list of string init fakeLog($c, $f);
    testing.assertTrue(fakeSawExactly($log, HOTSPOT_ACTIVE_PATH + "/remove =.id=*1,*3"));
}
