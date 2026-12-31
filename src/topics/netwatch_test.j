# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.31.0

# routeros - white-box tests for the netwatch topic.
# Spliced into routeros_test.j via include - run with:
#   jennifer test src/routeros_test.j

func testNetwatchFromRowUp() {
    def row as map of string to string init {
        ".id": "*1",
        "host": "192.168.88.50",
        "status": "up",
        "since": "2026-07-24 08:00:01",
        "interval": "10s",
        "timeout": "1s",
        "up-script": ":log info \"printer back\"",
        "down-script": ":log warning \"printer down\"",
        "disabled": "false",
        "comment": "printer"
    };
    def n as NetwatchHost init netwatchFromRow($row);
    testing.assertEqual($n.id, "*1");
    testing.assertEqual($n.host, "192.168.88.50");
    testing.assertEqual($n.status, "up");
    testing.assertTrue($n.up);
    testing.assertEqual($n.since, "2026-07-24 08:00:01");
    testing.assertEqual($n.interval, "10s");
    testing.assertEqual($n.timeout, "1s");
    testing.assertEqual($n.upScript, ":log info \"printer back\"");
    testing.assertEqual($n.downScript, ":log warning \"printer down\"");
    testing.assertFalse($n.disabled);
    testing.assertEqual($n.comment, "printer");
}

func testNetwatchFromRowDown() {
    def row as map of string to string init {
        ".id": "*2",
        "host": "203.0.113.1",
        "status": "down",
        "since": "2026-07-24 03:12:44"
    };
    def n as NetwatchHost init netwatchFromRow($row);
    testing.assertEqual($n.status, "down");
    testing.assertFalse($n.up);
    testing.assertEqual($n.since, "2026-07-24 03:12:44");
    testing.assertEqual($n.upScript, "");
}

func testNetwatchFromRowUnknownIsNotUp() {
    def row as map of string to string init {".id": "*3", "host": "10.0.0.9", "status": "unknown"};
    def n as NetwatchHost init netwatchFromRow($row);
    testing.assertEqual($n.status, "unknown");
    testing.assertFalse($n.up);
    testing.assertEqual($n.since, "");
}

func testNetwatchFromSparseRow() {
    def row as map of string to string init {".id": "*4", "host": "10.0.0.10"};
    def n as NetwatchHost init netwatchFromRow($row);
    testing.assertEqual($n.status, "");
    testing.assertFalse($n.up);
    testing.assertFalse($n.disabled);
    testing.assertEqual($n.comment, "");
}

# Verbs: local validation before any I/O

func failWatchHostEmpty() {
    watchHost(offlineClient(), "  ", "uplink");
}

func testWatchHostRejectsEmptyHost() {
    testing.assertThrows("failWatchHostEmpty", "routeros");
}

func failWatchHostScriptedNoScripts() {
    watchHostScripted(offlineClient(), "8.8.8.8", "", "  ", "uplink");
}

func testWatchHostScriptedRejectsNoScripts() {
    testing.assertThrows("failWatchHostScriptedNoScripts", "routeros");
}

func failWatchHostWithBadInterval() {
    watchHost(offlineClient(), "8.8.8.8", "uplink", WatchOptions{interval: "10x"});
}

func testWatchHostRejectsBadInterval() {
    testing.assertThrows("failWatchHostWithBadInterval", "routeros");
}

func testWatchHostOptions() {
    def f as Fake init fakeStart(fakeRouter());
    def c as Client init fakeClient($f);
    watchHost($c, "192.168.88.10", "nas");
    watchHost($c, "192.168.88.10", "nas", WatchOptions{interval: "10s"});
    def adds as list of string init fakeSentences(fakeLog($c, $f), NETWATCH_PATH + "/add");
    testing.assertFalse(strings.contains($adds[0], "=interval="));
    testing.assertContains($adds[1], "=interval=10s");
}

func failWatchHostBlankInterval() {
    watchHost(offlineClient(), "192.168.88.10", "nas", WatchOptions{interval: " "});
}

func testWatchHostRefusesABlankInterval() {
    testing.assertThrows("failWatchHostBlankInterval", "routeros");
}

# What a watchHost variant changes on a host already watched: only what the
# call names and what differs.
func testWatchHostConverges() {
    def r as FakeRouter init fakeStateful(fakeWithRows(
        fakeRouter(),
        NETWATCH_PATH,
        [
            {
                ".id": "*7",
                "host": "10.0.0.5",
                "interval": "10s",
                "up-script": ":log info up",
                "comment": "printer"
            }
        ]));
    def f as Fake init fakeStart($r);
    def c as Client init fakeClient($f);
    testing.assertEqual(watchHost($c, "10.0.0.5", ""), "*7");
    watchHost($c, "10.0.0.5", "printer", WatchOptions{interval: "10s"});
    watchHost($c, "10.0.0.5", "", WatchOptions{interval: "30s"});
    watchHostScripted($c, "10.0.0.5", ":log info down", "", "lobby");
    def log as list of string init fakeLog($c, $f);
    testing.assertFalse(fakeSaw($log, NETWATCH_PATH + "/add"));
    testing.assertEqual(
        fakeSentences($log, NETWATCH_PATH + "/set"),
        [
            "/tool/netwatch/set =interval=30s =.id=*7",
            "/tool/netwatch/set =down-script=:log info down =comment=lobby =.id=*7"
        ]);
}
