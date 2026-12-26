# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.31.0

# routeros - white-box tests for the dhcp topic.
# Spliced into routeros_test.j via include - run with:
#   jennifer test src/routeros_test.j

func testDhcpServerFromRow() {
    def row as map of string to string init {
        ".id": "*2",
        "name": "dhcplan",
        "interface": "brlan",
        "address-pool": "dhcplan",
        "lease-time": "30m",
        "disabled": "false"
    };
    def s as DhcpServer init dhcpServerFromRow($row);
    testing.assertEqual($s.id, "*2");
    testing.assertEqual($s.name, "dhcplan");
    testing.assertEqual($s.interfaceName, "brlan");
    testing.assertEqual($s.addressPool, "dhcplan");
    testing.assertEqual($s.leaseTime, "30m");
    testing.assertFalse($s.disabled);
}

func testDhcpLeaseFromRowDynamic() {
    def row as map of string to string init {
        ".id": "*3",
        "address": "192.168.88.42",
        "mac-address": "AA:BB:CC:DD:EE:FF",
        "host-name": "laptop",
        "server": "dhcplan",
        "status": "bound",
        "dynamic": "true",
        "expires-after": "23m11s"
    };
    def l as DhcpLease init dhcpLeaseFromRow($row);
    testing.assertEqual($l.address, "192.168.88.42");
    testing.assertEqual($l.mac, "AA:BB:CC:DD:EE:FF");
    testing.assertEqual($l.hostName, "laptop");
    testing.assertEqual($l.server, "dhcplan");
    testing.assertEqual($l.status, "bound");
    testing.assertTrue($l.dynamic);
    testing.assertEqual($l.expiresAfter, "23m11s");
    testing.assertEqual($l.comment, "");
}

func testDhcpLeaseFromRowStaticReservation() {
    def row as map of string to string init {
        ".id": "*4",
        "address": "192.168.88.50",
        "mac-address": "AA:BB:CC:00:11:22",
        "dynamic": "false",
        "comment": "printer"
    };
    def l as DhcpLease init dhcpLeaseFromRow($row);
    testing.assertFalse($l.dynamic);
    testing.assertEqual($l.expiresAfter, "");
    testing.assertEqual($l.comment, "printer");
}

func testDhcpClientFromRowBound() {
    def row as map of string to string init {
        ".id": "*1",
        "interface": "ether1",
        "status": "bound",
        "address": "203.0.113.5/24",
        "gateway": "203.0.113.1",
        "primary-dns": "203.0.113.53",
        "secondary-dns": "203.0.113.54",
        "expires-after": "23h59m",
        "use-peer-dns": "true",
        "add-default-route": "yes",
        "disabled": "false",
        "comment": "isp uplink"
    };
    def w as DhcpClient init dhcpClientFromRow($row);
    testing.assertEqual($w.id, "*1");
    testing.assertEqual($w.interfaceName, "ether1");
    testing.assertEqual($w.status, "bound");
    testing.assertTrue($w.bound);
    testing.assertEqual($w.address, "203.0.113.5/24");
    testing.assertEqual($w.gateway, "203.0.113.1");
    testing.assertEqual($w.primaryDns, "203.0.113.53");
    testing.assertEqual($w.secondaryDns, "203.0.113.54");
    testing.assertEqual($w.expiresAfter, "23h59m");
    testing.assertTrue($w.usePeerDns);
    testing.assertEqual($w.addDefaultRoute, "yes");
    testing.assertFalse($w.disabled);
    testing.assertEqual($w.comment, "isp uplink");
}

func testDhcpClientFromRowSearching() {
    def row as map of string to string init {
        ".id": "*2",
        "interface": "ether1",
        "status": "searching..."
    };
    def w as DhcpClient init dhcpClientFromRow($row);
    testing.assertEqual($w.status, "searching...");
    testing.assertFalse($w.bound);
    testing.assertEqual($w.address, "");
    testing.assertEqual($w.gateway, "");
}

func testDhcpClientFromRowKeepsSpecialRoute() {
    def row as map of string to string init {
        ".id": "*3",
        "interface": "ether2",
        "status": "bound",
        "add-default-route": "special-classless",
        "use-peer-dns": "false"
    };
    def w as DhcpClient init dhcpClientFromRow($row);
    testing.assertEqual($w.addDefaultRoute, "special-classless");
    testing.assertFalse($w.usePeerDns);
}

func testDhcpRelayFromRow() {
    def row as map of string to string init {
        ".id": "*1",
        "name": "vlan20-relay",
        "interface": "vlanoffice",
        "dhcp-server": "10.0.0.5",
        "disabled": "false"
    };
    def r as DhcpRelay init dhcpRelayFromRow($row);
    testing.assertEqual($r.name, "vlan20-relay");
    testing.assertEqual($r.interfaceName, "vlanoffice");
    testing.assertEqual($r.dhcpServer, "10.0.0.5");
    testing.assertFalse($r.disabled);
}

# Verbs: local validation before any I/O

func failSetupDhcpGatewayOutside() {
    setupDhcp(
        offlineClient(),
        "lan",
        "brlan",
        "192.168.88.0/24",
        "192.168.89.1",
        "192.168.88.10",
        "192.168.88.254",
        "192.168.88.1");
}

func testSetupDhcpRejectsGatewayOutsideNetwork() {
    testing.assertThrows("failSetupDhcpGatewayOutside", "routeros");
}

func failSetupDhcpEmptyDnsEntry() {
    setupDhcp(
        offlineClient(),
        "lan",
        "brlan",
        "192.168.88.0/24",
        "192.168.88.1",
        "192.168.88.10",
        "192.168.88.254",
        "1.1.1.1,,9.9.9.9");
}

func testSetupDhcpRejectsEmptyDnsEntry() {
    testing.assertThrows("failSetupDhcpEmptyDnsEntry", "routeros");
}

func failAddStaticLeaseBadMac() {
    addStaticLease(offlineClient(), "192.168.88.20", "AABBCCDDEEFF", "printer");
}

func testAddStaticLeaseRejectsBadMac() {
    testing.assertThrows("failAddStaticLeaseBadMac", "routeros");
}

func failRemoveLeaseByMacBadMac() {
    removeLeaseByMac(offlineClient(), "GG:BB:CC:DD:EE:FF");
}

func testRemoveLeaseByMacRejectsBadMac() {
    testing.assertThrows("failRemoveLeaseByMacBadMac", "routeros");
}

func failAddDhcpRelayBadServer() {
    addDhcpRelay(offlineClient(), "relay1", "vlan20", "dhcp.example.org");
}

func testAddDhcpRelayRejectsNonAddressServer() {
    testing.assertThrows("failAddDhcpRelayBadServer", "routeros");
}

func failSetupDhcpBackwardsRange() {
    setupDhcp(
        offlineClient(),
        "dhcplan",
        "brlan",
        "192.168.77.0/24",
        "192.168.77.1",
        "192.168.77.199",
        "192.168.77.10",
        "192.168.77.1");
}

func testSetupDhcpRejectsBackwardsRange() {
    testing.assertThrows("failSetupDhcpBackwardsRange", "routeros");
}

func failSetupDhcpIpv6() {
    setupDhcp(
        offlineClient(),
        "dhcplan",
        "brlan",
        "2001:db8::/64",
        "2001:db8::1",
        "2001:db8::10",
        "2001:db8::20",
        "2001:db8::1");
}

func testSetupDhcpRejectsIpv6() {
    testing.assertThrows("failSetupDhcpIpv6", "routeros");
}

func testSetupDhcpSendsTrimmedValues() {
    def r as FakeRouter init fakeWithRows(
        fakeRouter(),
        INTERFACE_PATH,
        [{".id": "*1", "name": "brlan"}]);
    def f as Fake init fakeStart($r);
    def c as Client init fakeClient($f);
    setupDhcp(
        $c,
        "dhcplan",
        "brlan",
        " 192.168.77.0/24",
        " 192.168.77.1 ",
        "192.168.77.10 ",
        " 192.168.77.199",
        "192.168.77.1");
    def log as list of string init fakeLog($c, $f);
    testing.assertTrue(fakeSaw(
        $log,
        "/ip/pool/add =name=dhcplan =ranges=192.168.77.10-192.168.77.199"));
    testing.assertTrue(fakeSaw(
        $log,
        "/ip/dhcp-server/network/add =address=192.168.77.0/24 =gateway=192.168.77.1 "));
}

func testRemoveLeaseByMacFiltersOnTheRouter() {
    def r as FakeRouter init fakeWithRows(
        fakeRouter(),
        DHCP_LEASE_PATH,
        [{".id": "*9", "mac-address": "AA:BB:CC:DD:EE:FF", "address": "10.0.0.9"}]);
    def f as Fake init fakeStart($r);
    def c as Client init fakeClient($f);
    removeLeaseByMac($c, "aa:bb:cc:dd:ee:ff");
    def log as list of string init fakeLog($c, $f);
    testing.assertTrue(fakeSaw($log, "/ip/dhcp-server/lease/print ?mac-address=AA:BB:CC:DD:EE:FF"));
    testing.assertTrue(fakeSaw($log, "/ip/dhcp-server/lease/remove =.id=*9"));
}

func testSetupWanOptions() {
    def f as Fake init fakeStart(fakeWithRows(
        fakeRouter(),
        INTERFACE_PATH,
        [{".id": "*1", "name": "ether1"}]));
    def c as Client init fakeClient($f);
    setupWan($c, "ether1");
    setupWan($c, "ether1", WanOptions{usePeerDns: false});
    setupWanWith($c, "ether1", false, true);
    def adds as list of string init fakeSentences(fakeLog($c, $f), DHCP_CLIENT_PATH + "/add");
    testing.assertContains($adds[0], "=use-peer-dns=yes");
    testing.assertContains($adds[0], "=add-default-route=yes");
    testing.assertContains($adds[1], "=use-peer-dns=no");
    testing.assertContains($adds[1], "=add-default-route=yes");
    testing.assertEqual($adds[1], $adds[2]);
}
