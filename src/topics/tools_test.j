# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.31.0

# routeros - white-box tests for the tools topic.
# Spliced into routeros_test.j via include - run with:
#   jennifer test src/routeros_test.j

func testEnsureBandwidthParamsAcceptsBounds() {
    ensureBandwidthParams(1, "receive");
    ensureBandwidthParams(240, "transmit");
    ensureBandwidthParams(10, "both");
    testing.assertTrue(true);
}

func failBandwidthParamsZeroSeconds() {
    ensureBandwidthParams(0, "receive");
}

func testBandwidthParamsRejectZeroSeconds() {
    testing.assertThrows("failBandwidthParamsZeroSeconds", "routeros");
}

func failBandwidthParamsTooLong() {
    ensureBandwidthParams(301, "receive");
}

func testBandwidthParamsRejectTooLong() {
    testing.assertThrows("failBandwidthParamsTooLong", "routeros");
}

func failBandwidthParamsBadDirection() {
    ensureBandwidthParams(10, "sideways");
}

func testBandwidthParamsRejectBadDirection() {
    testing.assertThrows("failBandwidthParamsBadDirection", "routeros");
}

func testPingResultFromRowReachable() {
    def row as map of string to string init {
        "host": "1.1.1.1",
        "sent": "4",
        "received": "4",
        "packet-loss": "0",
        "min-rtt": "1ms52us",
        "avg-rtt": "2ms10us",
        "max-rtt": "4ms1us"
    };
    def p as PingResult init pingResultFromRow($row);
    testing.assertEqual($p.host, "1.1.1.1");
    testing.assertEqual($p.sent, 4);
    testing.assertEqual($p.received, 4);
    testing.assertEqual($p.packetLoss, 0);
    testing.assertEqual($p.minRtt, "1ms52us");
    testing.assertEqual($p.avgRtt, "2ms10us");
    testing.assertEqual($p.maxRtt, "4ms1us");
    testing.assertTrue($p.reachable);
}

func testPingResultFromRowAllLost() {
    def row as map of string to string init {
        "host": "10.99.99.99",
        "sent": "4",
        "received": "0",
        "packet-loss": "100"
    };
    def p as PingResult init pingResultFromRow($row);
    testing.assertEqual($p.received, 0);
    testing.assertEqual($p.packetLoss, 100);
    testing.assertFalse($p.reachable);
    testing.assertEqual($p.avgRtt, "");
}

func testPingResultFromMergedProgressRows() {
    def rows as list of map of string to string init [
        {"host": "1.1.1.1", "seq": "0", "time": "2ms"},
        {"host": "1.1.1.1", "seq": "1", "time": "3ms"},
        {
            "host": "1.1.1.1",
            "sent": "2",
            "received": "2",
            "packet-loss": "0",
            "min-rtt": "2ms",
            "avg-rtt": "2ms500us",
            "max-rtt": "3ms"
        }
    ];
    def p as PingResult init pingResultFromRow(mergeRows($rows));
    testing.assertEqual($p.sent, 2);
    testing.assertEqual($p.received, 2);
    testing.assertTrue($p.reachable);
}

func testBandwidthResultFromRow() {
    def row as map of string to string init {
        "status": "done testing",
        "direction": "receive",
        "tx-current": "0",
        "tx-total-average": "0",
        "rx-current": "94371840",
        "rx-total-average": "89128960",
        "lost-packets": "12"
    };
    def b as BandwidthResult init bandwidthResultFromRow($row);
    testing.assertEqual($b.status, "done testing");
    testing.assertEqual($b.direction, "receive");
    testing.assertEqual($b.rxCurrent, "94371840");
    testing.assertEqual($b.rxAverage, "89128960");
    testing.assertEqual($b.lostPackets, 12);
}

func testBandwidthResultFromSparseRow() {
    def row as map of string to string init {"status": "connecting"};
    def b as BandwidthResult init bandwidthResultFromRow($row);
    testing.assertEqual($b.status, "connecting");
    testing.assertEqual($b.rxAverage, "");
    testing.assertEqual($b.lostPackets, 0);
}

func testTracerouteHopFromRow() {
    def row as map of string to string init {
        "address": "10.0.0.1",
        "loss": "0%",
        "avg": "2.1ms",
        "status": ""
    };
    def h as TracerouteHop init tracerouteHopFromRow($row);
    testing.assertEqual($h.address, "10.0.0.1");
    testing.assertEqual($h.loss, "0%");
    testing.assertEqual($h.avgRtt, "2.1ms");
}

func testTracerouteHopFromTimeoutRow() {
    def row as map of string to string init {"loss": "100%", "status": "timeout"};
    def h as TracerouteHop init tracerouteHopFromRow($row);
    testing.assertEqual($h.address, "");
    testing.assertEqual($h.status, "timeout");
}

func testFetchResultFromRowOk() {
    def row as map of string to string init {
        "status": "finished",
        "downloaded": "1048576",
        "data": "203.0.113.5"
    };
    def r as FetchResult init fetchResultFromRow($row);
    testing.assertEqual($r.status, "finished");
    testing.assertTrue($r.ok);
    testing.assertEqual($r.downloaded, "1048576");
    testing.assertEqual($r.data, "203.0.113.5");
}

func testFetchResultFromRowFailed() {
    def row as map of string to string init {"status": "failed"};
    def r as FetchResult init fetchResultFromRow($row);
    testing.assertFalse($r.ok);
    testing.assertEqual($r.data, "");
}

func testEmailTlsWordModernPassesThrough() {
    testing.assertEqual(emailTlsWord(EMAIL_TLS_STARTTLS, "tls"), "starttls");
    testing.assertEqual(emailTlsWord(EMAIL_TLS_IMPLICIT, "tls"), "yes");
    testing.assertEqual(emailTlsWord(EMAIL_TLS_NONE, "tls"), "no");
}

# pre-7.12 routers spell the same three states differently
func testEmailTlsWordLegacyRemaps() {
    testing.assertEqual(emailTlsWord(EMAIL_TLS_STARTTLS, "start-tls"), "yes");
    testing.assertEqual(emailTlsWord(EMAIL_TLS_IMPLICIT, "start-tls"), "tls-only");
    testing.assertEqual(emailTlsWord(EMAIL_TLS_NONE, "start-tls"), "no");
}

func testModernTlsWordFoldsLegacyReadings() {
    testing.assertEqual(modernTlsWord("yes"), EMAIL_TLS_STARTTLS);
    testing.assertEqual(modernTlsWord("tls-only"), EMAIL_TLS_IMPLICIT);
    testing.assertEqual(modernTlsWord("no"), EMAIL_TLS_NONE);
    testing.assertEqual(modernTlsWord(""), EMAIL_TLS_NONE);
}

func testEmailTlsRoundTripsThroughLegacySpelling() {
    testing.assertEqual(
        modernTlsWord(emailTlsWord(EMAIL_TLS_STARTTLS, "start-tls")),
        EMAIL_TLS_STARTTLS);
    testing.assertEqual(
        modernTlsWord(emailTlsWord(EMAIL_TLS_IMPLICIT, "start-tls")),
        EMAIL_TLS_IMPLICIT);
    testing.assertEqual(modernTlsWord(emailTlsWord(EMAIL_TLS_NONE, "start-tls")), EMAIL_TLS_NONE);
}

func testEnsureEmailTlsAcceptsConstants() {
    ensureEmailTls(EMAIL_TLS_NONE);
    ensureEmailTls(EMAIL_TLS_STARTTLS);
    ensureEmailTls(EMAIL_TLS_IMPLICIT);
    testing.assertTrue(true);
}

func failEmailTlsUnknown() {
    ensureEmailTls("ssl");
}

func testEnsureEmailTlsRejectsUnknown() {
    testing.assertThrows("failEmailTlsUnknown", "routeros");
}

# Verbs: local validation before any I/O

func failPingSpacedHost() {
    ping(offlineClient(), "my router");
}

func testPingRejectsSpacedHost() {
    testing.assertThrows("failPingSpacedHost", "routeros");
}

func failPingWithCountZero() {
    ping(offlineClient(), "1.1.1.1", PingOptions{count: 0});
}

func testPingRejectsCountZero() {
    testing.assertThrows("failPingWithCountZero", "routeros");
}

func failPingWithCountTooBig() {
    ping(offlineClient(), "1.1.1.1", PingOptions{count: 101});
}

func testPingRejectsCountTooBig() {
    testing.assertThrows("failPingWithCountTooBig", "routeros");
}

func failIsReachableEmptyHost() {
    isReachable(offlineClient(), "   ");
}

func testIsReachableRejectsEmptyHost() {
    testing.assertThrows("failIsReachableEmptyHost", "routeros");
}

func failBandwidthTestUnknownDirection() {
    bandwidthTest(offlineClient(), "192.168.88.2", 10, "sideways");
}

func testBandwidthTestRejectsUnknownDirection() {
    testing.assertThrows("failBandwidthTestUnknownDirection", "routeros");
}

func failBandwidthTestWithTooLong() {
    bandwidthTest(offlineClient(), "192.168.88.2", 301, "both");
}

func testBandwidthTestRejectsTooLong() {
    testing.assertThrows("failBandwidthTestWithTooLong", "routeros");
}

func failTracerouteEmptyHost() {
    traceroute(offlineClient(), "");
}

func testTracerouteRejectsEmptyHost() {
    testing.assertThrows("failTracerouteEmptyHost", "routeros");
}

func failFetchUrlNotHttp() {
    fetchUrl(offlineClient(), "ftp://example.org/file.txt");
}

func testFetchUrlRejectsNonHttpUrl() {
    testing.assertThrows("failFetchUrlNotHttp", "routeros");
}

func failDownloadFileSpacedName() {
    downloadFile(offlineClient(), "https://example.org/a.rsc", "my script.rsc");
}

func testDownloadFileRejectsSpacedFileName() {
    testing.assertThrows("failDownloadFileSpacedName", "routeros");
}

func failConfigureEmailPortZero() {
    configureEmail(offlineClient(), "smtp.example.org", 0, "router@example.org", "", "");
}

func testConfigureEmailRejectsPortZero() {
    testing.assertThrows("failConfigureEmailPortZero", "routeros");
}

func failConfigureEmailWithUnknownTls() {
    configureEmail(
        offlineClient(),
        "smtp.example.org",
        587,
        "router@example.org",
        "router",
        "secret",
        EmailOptions{tls: "ssl"});
}

func testConfigureEmailRejectsUnknownTlsMode() {
    testing.assertThrows("failConfigureEmailWithUnknownTls", "routeros");
}

func failSendEmailEmptyRecipient() {
    sendEmail(offlineClient(), " ", "test", "hello");
}

func testSendEmailRejectsEmptyRecipient() {
    testing.assertThrows("failSendEmailEmptyRecipient", "routeros");
}

func failFetchUrlHttpLookalike() {
    fetchUrl(offlineClient(), "httpfoo://example.org/");
}

func failDownloadFileBareScheme() {
    downloadFile(offlineClient(), "https://", "x.rsc");
}

# "http" as a bare prefix let "httpfoo://..." through.
func testFetchUrlRejectsLookalikeScheme() {
    testing.assertThrows("failFetchUrlHttpLookalike", "routeros");
    testing.assertThrows("failDownloadFileBareScheme", "routeros");
}

# RouterOS skips the certificate check unless told otherwise.
func testFetchAttrsCheckCertificate() {
    def a as map of string to string init fetchAttrs(
        " HTTPS://example.org/ip ",
        {"output": "user"});
    testing.assertEqual($a["url"], "HTTPS://example.org/ip");
    testing.assertEqual($a["check-certificate"], "yes-without-crl");
    testing.assertEqual($a["output"], "user");
    testing.assertFalse(maps.has($a, "mode"));
}

# The API sends the hop table again on each update (.section 0, 1, ...);
# collecting every row listed early hops several times.
func testTracerouteHopsKeepsLastSection() {
    def rows as list of map of string to string init [
        {".section": "0", "address": "192.168.88.1"},
        {".section": "1", "address": "192.168.88.1"},
        {".section": "1", "address": "10.0.0.1"},
        {".section": "2", "address": "192.168.88.1", "avg": "1ms"},
        {".section": "2", "address": "10.0.0.1"},
        {".section": "2", "address": "1.1.1.1", "status": ""}
    ];
    def hops as list of TracerouteHop init tracerouteHops($rows);
    testing.assertEqual(len($hops), 3);
    testing.assertEqual($hops[0].avgRtt, "1ms");
    testing.assertEqual($hops[2].address, "1.1.1.1");
}

func testTracerouteHopsWithoutSections() {
    def rows as list of map of string to string init [{"address": "a"}, {"address": "b"}];
    testing.assertEqual(len(tracerouteHops($rows)), 2);
}

func failFetchUrlWithCredentials() {
    fetchUrl(offlineClient(), "https://user:s3cret@");
}

# A URL's user information never reaches a log line or an error message.
func testUrlCredentialsRedacted() {
    testing.assertEqual(
        redactedUrl("https://user:s3cret@host/x?a=b@c"),
        "https://<redacted>@host/x?a=b@c");
    testing.assertEqual(redactedUrl("https://host/a@b"), "https://host/a@b");
    testing.assertEqual(
        loggedValueFor(FETCH_COMMAND, "url", "http://u:p@h/"),
        "http://<redacted>@h/");
    def message as string init "";
    try {
        failFetchUrlWithCredentials();
    } catch (e) {
        $message = $e.message;
    }
    testing.assertFalse(strings.contains($message, "s3cret"));
}

func testPingOptions() {
    def f as Fake init fakeStart(fakeRouter());
    def c as Client init fakeClient($f);
    ping($c, "1.1.1.1");
    ping($c, "1.1.1.1", PingOptions{count: 9});
    def pings as list of string init fakeSentences(fakeLog($c, $f), PING_COMMAND);
    testing.assertContains($pings[0], "=count=4");
    testing.assertContains($pings[1], "=count=9");
}

func testBandwidthTestOptions() {
    def f as Fake init fakeStart(fakeRouter());
    def c as Client init fakeClient($f);
    bandwidthTest($c, "192.168.88.2", 5, "both");
    bandwidthTest($c, "192.168.88.2", 5, "both", BandwidthOptions{user: "bt", password: "pw"});
    def runs as list of string init fakeSentences(fakeLog($c, $f), BANDWIDTH_TEST_COMMAND);
    testing.assertFalse(strings.contains($runs[0], "=user="));
    testing.assertContains($runs[1], "=user=bt");
    testing.assertContains($runs[1], "=password=pw");
}

func testConfigureEmailOptions() {
    def f as Fake init fakeStart(fakeWithRows(
        fakeRouter(),
        EMAIL_PATH,
        [{"server": "old", "tls": "no"}]));
    def c as Client init fakeClient($f);
    configureEmail($c, "smtp.example.org", 587, "r@example.org", "u", "p");
    configureEmail(
        $c,
        "smtp.example.org",
        587,
        "r@example.org",
        "u",
        "p",
        EmailOptions{tls: EMAIL_TLS_STARTTLS});
    def sets as list of string init fakeSentences(fakeLog($c, $f), EMAIL_PATH + "/set");
    testing.assertFalse(strings.contains($sets[0], "=tls="));
    testing.assertContains($sets[1], "=tls=" + EMAIL_TLS_STARTTLS);
}

func failBandwidthOverDeadline() {
    ensureBandwidthParams(241, "both");
}

func failSendEmailSubjectLineBreak() {
    sendEmail(offlineClient(), "noc@example.org", "down\r\nBcc: x@example.org", "body");
}

func failSendEmailRecipientLineBreak() {
    sendEmail(offlineClient(), "noc@example.org\nBcc: x@example.org", "down", "body");
}

func failPingHostControlChar() {
    ping(offlineClient(), "example.org\nx");
}

func testToolsRefuseControlCharsAndLongTests() {
    testing.assertThrows("failBandwidthOverDeadline", "routeros");
    testing.assertThrows("failSendEmailSubjectLineBreak", "routeros");
    testing.assertThrows("failSendEmailRecipientLineBreak", "routeros");
    testing.assertThrows("failPingHostControlChar", "routeros");
}
