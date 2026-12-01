# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.28.0

# routeros - white-box tests for the l2tp topic.
# Spliced into routeros_test.j via include - run with:
#   jennifer test src/routeros_test.j

func testL2tpServerFromRowEnabled() {
    def row as map of string to string init {
        "enabled": "true",
        "use-ipsec": "required",
        "default-profile": "default-encryption"
    };
    def s as L2tpServer init l2tpServerFromRow($row);
    testing.assertTrue($s.enabled);
    testing.assertTrue($s.useIpsec);
    testing.assertEqual($s.defaultProfile, "default-encryption");
}

func testL2tpServerFromRowNoIpsec() {
    def row as map of string to string init {"enabled": "false", "use-ipsec": "no"};
    def s as L2tpServer init l2tpServerFromRow($row);
    testing.assertFalse($s.enabled);
    testing.assertFalse($s.useIpsec);
}

func testL2tpClientFromRow() {
    def row as map of string to string init {
        ".id": "*1",
        "name": "l2tpto-hq",
        "connect-to": "vpn.example.org",
        "user": "branch",
        "running": "true",
        "disabled": "false",
        "comment": "to HQ"
    };
    def cl as L2tpClient init l2tpClientFromRow($row);
    testing.assertEqual($cl.name, "l2tpto-hq");
    testing.assertEqual($cl.connectTo, "vpn.example.org");
    testing.assertEqual($cl.user, "branch");
    testing.assertTrue($cl.running);
    testing.assertEqual($cl.comment, "to HQ");
}

# Verbs: local validation before any I/O

func failEnableL2tpServerEmptySecret() {
    enableL2tpServer(offlineClient(), "  ");
}

func testEnableL2tpServerRejectsEmptySecret() {
    testing.assertThrows("failEnableL2tpServerEmptySecret", "routeros");
}

func failAddL2tpClientEmptyPassword() {
    addL2tpClient(offlineClient(), "l2tp-hq", "vpn.example.org", "branch", "", "psk");
}

func testAddL2tpClientRejectsEmptyPassword() {
    testing.assertThrows("failAddL2tpClientEmptyPassword", "routeros");
}

func failAddL2tpClientEmptySecret() {
    addL2tpClient(offlineClient(), "l2tp-hq", "vpn.example.org", "branch", "pw", " ");
}

# The client dials over IPsec with the server's key; the plain variant says so.
func testAddL2tpClientUsesIpsec() {
    testing.assertThrows("failAddL2tpClientEmptySecret", "routeros");
    def f as Fake init fakeStart(fakeRouter());
    def c as Client init fakeClient($f);
    addL2tpClient($c, "l2tp-hq", "vpn.example.org", "branch", "pw", "psk");
    addL2tpClientPlain($c, "l2tp-lab", "vpn.example.org", "branch", "pw");
    def log as list of string init fakeLog($c, $f);
    def adds as list of string init fakeSentences($log, L2TP_CLIENT_PATH + "/add");
    testing.assertEqual(len($adds), 2);
    testing.assertTrue(strings.contains($adds[0], "=use-ipsec=yes"));
    testing.assertTrue(strings.contains($adds[0], "=ipsec-secret=psk"));
    testing.assertTrue(strings.contains($adds[1], "=use-ipsec=no"));
}
