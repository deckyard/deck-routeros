# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.31.0

# routeros - white-box tests for the radius topic.
# Spliced into routeros_test.j via include - run with:
#   jennifer test src/routeros_test.j

func testRadiusServerFromRow() {
    def row as map of string to string init {
        ".id": "*1",
        "address": "10.0.9.20",
        "service": "login,ppp",
        "timeout": "300ms",
        "disabled": "false",
        "comment": "AD"
    };
    def s as RadiusServer init radiusServerFromRow($row);
    testing.assertEqual($s.address, "10.0.9.20");
    testing.assertEqual($s.services, "login,ppp");
    testing.assertEqual($s.timeout, "300ms");
    testing.assertFalse($s.disabled);
    testing.assertEqual($s.comment, "AD");
}

func testNormalizedRadiusServicesForms() {
    testing.assertEqual(normalizedRadiusServices("login"), "login");
    testing.assertEqual(normalizedRadiusServices(" login , ppp , hotspot "), "login,ppp,hotspot");
}

func failRadiusServiceUnknown() {
    normalizedRadiusServices("login,telepathy");
}

func testNormalizedRadiusServicesRejectsUnknown() {
    testing.assertThrows("failRadiusServiceUnknown", "routeros");
}

func failRadiusServiceEmptyEntry() {
    normalizedRadiusServices("login,,ppp");
}

func testNormalizedRadiusServicesRejectsEmptyEntry() {
    testing.assertThrows("failRadiusServiceEmptyEntry", "routeros");
}

# Verbs: local validation before any I/O

func failAddRadiusServerHostname() {
    addRadiusServer(offlineClient(), "radius.example.org", "s3cret", "login", "");
}

func testAddRadiusServerRejectsHostname() {
    testing.assertThrows("failAddRadiusServerHostname", "routeros");
}

func failAddRadiusServerEmptySecret() {
    addRadiusServer(offlineClient(), "10.0.0.5", "", "login", "");
}

func testAddRadiusServerRejectsEmptySecret() {
    testing.assertThrows("failAddRadiusServerEmptySecret", "routeros");
}

# The sentence a second addRadiusServer sends to an existing server.
func radiusSet(secret as string, services as string, comment as string) {
    def f as Fake init fakeStart(fakeWithRows(
        fakeRouter(),
        RADIUS_PATH,
        [{".id": "*3", "address": "10.0.9.20", "service": "ppp,login", "comment": "AD"}]));
    def c as Client init fakeClient($f);
    testing.assertEqual(addRadiusServer($c, "10.0.9.20", $secret, $services, $comment), "*3");
    def log as list of string init fakeLog($c, $f);
    testing.assertFalse(fakeSaw($log, RADIUS_PATH + "/add"));
    return fakeSentence($log, RADIUS_PATH + "/set");
}

func testAddRadiusServerConverges() {
    testing.assertEqual(radiusSet("s2", "login,ppp", ""), "/radius/set =secret=s2 =.id=*3");
    testing.assertEqual(
        radiusSet("s2", "login", "NPS"),
        "/radius/set =secret=s2 =service=login =comment=NPS =.id=*3");
}

# Two servers at one address (one per service): neither gets the secret.
func testAddRadiusServerRefusesSeveral() {
    def f as Fake init fakeStart(fakeWithRows(
        fakeRouter(),
        RADIUS_PATH,
        [
            {".id": "*3", "address": "10.0.9.20", "service": "login"},
            {".id": "*4", "address": "10.0.9.20", "service": "ppp"}
        ]));
    def c as Client init fakeClient($f);
    def kind as string init "";
    try {
        addRadiusServer($c, "10.0.9.20", "s", "ppp", "");
    } catch (e) {
        $kind = $e.kind;
    }
    def log as list of string init fakeLog($c, $f);
    testing.assertEqual($kind, "routeros");
    testing.assertFalse(fakeSaw($log, RADIUS_PATH + "/set"));
}
