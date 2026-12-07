# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.29.0

# routeros - white-box tests for the contrack topic.
# Spliced into routeros_test.j via include - run with:
#   jennifer test src/routeros_test.j

func testConntrackFromRow() {
    def row as map of string to string init {
        "enabled": "yes",
        "total-entries": "1234",
        "max-entries": "131072"
    };
    def s as ConntrackSettings init conntrackFromRow($row);
    testing.assertEqual($s.enabled, "yes");
    testing.assertEqual($s.totalEntries, 1234);
    testing.assertEqual($s.maxEntries, 131072);
}

func testConnectionFromRow() {
    def row as map of string to string init {
        ".id": "*1",
        "protocol": "tcp",
        "src-address": "192.168.88.10:51000",
        "dst-address": "93.184.216.34:443",
        "tcp-state": "established",
        "timeout": "23h59m",
        "connection-mark": "voip-conn"
    };
    def con as Connection init connectionFromRow($row);
    testing.assertEqual($con.protocol, "tcp");
    testing.assertEqual($con.srcAddress, "192.168.88.10:51000");
    testing.assertEqual($con.dstAddress, "93.184.216.34:443");
    testing.assertEqual($con.tcpState, "established");
    testing.assertEqual($con.connectionMark, "voip-conn");
}

func testConnectionFromSparseRow() {
    def row as map of string to string init {".id": "*2", "protocol": "udp"};
    def con as Connection init connectionFromRow($row);
    testing.assertEqual($con.tcpState, "");
    testing.assertEqual($con.connectionMark, "");
}

# Verbs: local validation before any I/O. offlineClient() has no socket, so a
# verb that got past its checks would fail with kind "closed", not "routeros".

func failConnectionsForBadAddress() {
    connectionsFor(offlineClient(), "192.168.88.300");
}

func testConnectionsForRejectsBadAddress() {
    testing.assertThrows("failConnectionsForBadAddress", "routeros");
}

func failDropConnectionsForNetwork() {
    dropConnectionsFor(offlineClient(), "192.168.88.0/24");
}

func testDropConnectionsForRejectsNetwork() {
    testing.assertThrows("failDropConnectionsForNetwork", "routeros");
}

func connectionFake() {
    return fakeWithRows(
        fakeRouter(),
        CONNECTION_PATH,
        [
            {".id": "*1", "src-address": "10.0.0.1:51000", "dst-address": "93.184.216.34:443"},
            {".id": "*2", "src-address": "10.0.0.10:51001", "dst-address": "93.184.216.34:443"},
            {".id": "*3", "src-address": "110.0.0.1:5000", "dst-address": "10.0.0.100:22"},
            {".id": "*4", "src-address": "8.8.8.8", "dst-address": "10.0.0.1", "protocol": "icmp"}
        ]);
}

func testDropConnectionsForMatchesTheHostExactly() {
    def f as Fake init fakeStart(connectionFake());
    def c as Client init fakeClient($f);
    testing.assertEqual(dropConnectionsFor($c, "10.0.0.1"), 2);
    def log as list of string init fakeLog($c, $f);
    testing.assertTrue(fakeSaw(
        $log,
        "/ip/firewall/connection/print =.proplist=.id,src-address,dst-address"));
    testing.assertTrue(fakeSaw($log, "/ip/firewall/connection/remove =.id=*1,*4"));
    testing.assertFalse(fakeSaw($log, "/ip/firewall/connection/remove =.id=*1,*2"));
}

func testConnectionsForMatchesTheHostExactly() {
    def f as Fake init fakeStart(connectionFake());
    def c as Client init fakeClient($f);
    def got as list of Connection init connectionsFor($c, "10.0.0.10");
    fakeLog($c, $f);
    testing.assertEqual(len($got), 1);
    testing.assertEqual($got[0].id, "*2");
}

func failConnectionsForIpv6() {
    connectionsFor(offlineClient(), "2001:db8::1");
}

func testConnectionsForRejectsIpv6() {
    testing.assertThrows("failConnectionsForIpv6", "routeros");
}

func testEndpointHost() {
    testing.assertEqual(endpointHost("10.0.0.1:443"), "10.0.0.1");
    testing.assertEqual(endpointHost("10.0.0.1"), "10.0.0.1");
}

# A port-forwarded flow shows the LAN host only in the reply direction.
func testConnectionTouchesReplyDirection() {
    def row as map of string to string init {
        "src-address": "198.51.100.9:50000",
        "dst-address": "203.0.113.1:443",
        "reply-src-address": "192.168.88.10:443",
        "reply-dst-address": "198.51.100.9:50000"
    };
    testing.assertTrue(connectionTouches($row, "192.168.88.10"));
    testing.assertFalse(connectionTouches($row, "192.168.88.11"));
}
