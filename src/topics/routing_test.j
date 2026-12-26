# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.31.0

# routeros - white-box tests for the routing topic.
# Spliced into routeros_test.j via include - run with:
#   jennifer test src/routeros_test.j

func testEnsureDistanceAcceptsBounds() {
    ensureDistance(1);
    ensureDistance(255);
    testing.assertTrue(true);
}

func failEnsureDistanceZero() {
    ensureDistance(0);
}

func testEnsureDistanceRejectsZero() {
    testing.assertThrows("failEnsureDistanceZero", "routeros");
}

func failEnsureDistanceTooBig() {
    ensureDistance(256);
}

func testEnsureDistanceRejectsTooBig() {
    testing.assertThrows("failEnsureDistanceTooBig", "routeros");
}

func testStaticRouteRowSkipsDynamic() {
    def rows as list of map of string to string init [
        {".id": "*1", "dst-address": "10.20.0.0/16", "dynamic": "true"},
        {".id": "*2", "dst-address": "10.20.0.0/16", "dynamic": "false"}
    ];
    def row as map of string to string init staticRouteRow($rows, "10.20.0.0/16");
    testing.assertEqual(rowValue($row, ".id"), "*2");
}

func testStaticRouteRowOnlyDynamicIsMiss() {
    def rows as list of map of string to string init [
        {".id": "*1", "dst-address": "192.168.88.0/24", "dynamic": "true"}
    ];
    def row as map of string to string init staticRouteRow($rows, "192.168.88.0/24");
    testing.assertEqual(len($row), 0);
}

func testStaticRouteRowUnknownDestinationIsMiss() {
    def rows as list of map of string to string init [
        {".id": "*1", "dst-address": "10.20.0.0/16", "dynamic": "false"}
    ];
    def row as map of string to string init staticRouteRow($rows, "10.30.0.0/16");
    testing.assertEqual(len($row), 0);
}

func testStaticRouteRowMissingDynamicKeyIsStatic() {
    def rows as list of map of string to string init [{".id": "*1", "dst-address": "0.0.0.0/0"}];
    def row as map of string to string init staticRouteRow($rows, "0.0.0.0/0");
    testing.assertEqual(rowValue($row, ".id"), "*1");
}

func testRouteFromRow() {
    def row as map of string to string init {
        ".id": "*1",
        "dst-address": "0.0.0.0/0",
        "gateway": "192.168.88.254",
        "distance": "1",
        "routing-table": "main",
        "active": "true",
        "dynamic": "false",
        "disabled": "false",
        "comment": "uplink"
    };
    def r as Route init routeFromRow($row);
    testing.assertEqual($r.id, "*1");
    testing.assertEqual($r.dstAddress, "0.0.0.0/0");
    testing.assertEqual($r.gateway, "192.168.88.254");
    testing.assertEqual($r.distance, "1");
    testing.assertEqual($r.routingTable, "main");
    testing.assertTrue($r.active);
    testing.assertFalse($r.dynamic);
    testing.assertFalse($r.disabled);
    testing.assertEqual($r.comment, "uplink");
}

func testRouteFromRowConnectedRoute() {
    def row as map of string to string init {
        ".id": "*2",
        "dst-address": "192.168.88.0/24",
        "gateway": "brlan",
        "dynamic": "true",
        "active": "true"
    };
    def r as Route init routeFromRow($row);
    testing.assertEqual($r.gateway, "brlan");
    testing.assertTrue($r.dynamic);
    testing.assertEqual($r.distance, "");
    testing.assertEqual($r.comment, "");
}

func testRoutingRuleFromRow() {
    def row as map of string to string init {
        ".id": "*1",
        "src-address": "10.30.0.0/24",
        "action": "lookup",
        "table": "backupisp",
        "disabled": "false",
        "comment": "guests via backup"
    };
    def rule as RoutingRule init routingRuleFromRow($row);
    testing.assertEqual($rule.id, "*1");
    testing.assertEqual($rule.srcAddress, "10.30.0.0/24");
    testing.assertEqual($rule.action, "lookup");
    testing.assertEqual($rule.table, "backupisp");
    testing.assertFalse($rule.disabled);
    testing.assertEqual($rule.comment, "guests via backup");
}

func testRoutingRuleFromSparseRow() {
    def row as map of string to string init {
        ".id": "*2",
        "action": "lookup-only-in-table",
        "table": "main"
    };
    def rule as RoutingRule init routingRuleFromRow($row);
    testing.assertEqual($rule.srcAddress, "");
    testing.assertEqual($rule.dstAddress, "");
    testing.assertEqual($rule.interfaceName, "");
    testing.assertEqual($rule.action, "lookup-only-in-table");
}

func testFindRoutingRuleRowMatchesBoth() {
    def rows as list of map of string to string init [
        {".id": "*1", "src-address": "10.30.0.0/24", "table": "backupisp"},
        {".id": "*2", "src-address": "10.30.0.0/24", "table": "main"},
        {".id": "*3", "src-address": "10.40.0.0/24", "table": "backupisp"}
    ];
    def row as map of string to string init findRoutingRuleRow(
        $rows,
        "10.30.0.0/24",
        "backupisp",
        "");
    testing.assertEqual(rowValue($row, ".id"), "*1");
}

func testFindRoutingRuleRowMissOnTableMismatch() {
    def rows as list of map of string to string init [
        {".id": "*1", "src-address": "10.30.0.0/24", "table": "backupisp"}
    ];
    def row as map of string to string init findRoutingRuleRow(
        $rows,
        "10.30.0.0/24",
        "otherisp",
        "");
    testing.assertEqual(len($row), 0);
}

# Verbs: local validation before any I/O

func failAddRouteNoPrefix() {
    addRoute(offlineClient(), "10.20.0.0", "192.168.88.254", "branch office");
}

func testAddRouteRejectsMissingPrefix() {
    testing.assertThrows("failAddRouteNoPrefix", "routeros");
}

func failAddRouteWithDistanceTooFar() {
    addRouteWithDistance(offlineClient(), "10.20.0.0/16", "192.168.88.254", 256, "");
}

func testAddRouteWithDistanceRejectsDistanceAbove255() {
    testing.assertThrows("failAddRouteWithDistanceTooFar", "routeros");
}

func failAddRouteWithDistanceZero() {
    addRouteWithDistance(offlineClient(), "10.20.0.0/16", "192.168.88.254", 0, "");
}

func testAddRouteWithDistanceRejectsZero() {
    testing.assertThrows("failAddRouteWithDistanceZero", "routeros");
}

func failAddDefaultRouteEmptyGateway() {
    addDefaultRoute(offlineClient(), "  ", "uplink");
}

func testAddDefaultRouteRejectsEmptyGateway() {
    testing.assertThrows("failAddDefaultRouteEmptyGateway", "routeros");
}

func failUseRoutingTableBadSource() {
    useRoutingTable(offlineClient(), "192.168.88.999", "viaisp2", "");
}

func testUseRoutingTableRejectsBadSource() {
    testing.assertThrows("failUseRoutingTableBadSource", "routeros");
}

func failUseRoutingTableOnlySpacedTable() {
    useRoutingTableOnly(offlineClient(), "192.168.88.0/24", "via isp2", "");
}

func testUseRoutingTableOnlyRejectsSpacedTable() {
    testing.assertThrows("failUseRoutingTableOnlySpacedTable", "routeros");
}

# The router lists a destination canonically: host bits cleared, IPv6
# lower-case and compressed. An exact string match missed those.
func testStaticRouteRowMatchesCanonicalNetwork() {
    def rows as list of map of string to string init [
        {".id": "*1", "dst-address": "10.20.0.0/16", "dynamic": "false"},
        {".id": "*2", "dst-address": "2001:db8::/32", "dynamic": "false"}
    ];
    testing.assertEqual(rowValue(staticRouteRow($rows, "10.20.1.0/16"), ".id"), "*1");
    testing.assertEqual(rowValue(staticRouteRow($rows, "2001:DB8:0::/32"), ".id"), "*2");
    testing.assertEqual(len(staticRouteRow($rows, "10.20.0.0/24")), 0);
}

func testCanonicalNetwork() {
    testing.assertEqual(canonicalNetwork(" 10.1.2.3/8 "), "10.0.0.0/8");
    testing.assertEqual(canonicalNetwork("2001:DB8::1/64"), "2001:db8::/64");
    testing.assertEqual(canonicalNetwork("nonsense"), "");
    testing.assertFalse(sameNetwork("nonsense", "nonsense"));
}

# A plain source address is the same rule as its /32.
func testFindRoutingRuleRowPlainAddressMatchesHostPrefix() {
    def rows as list of map of string to string init [
        {".id": "*1", "src-address": "192.168.88.5/32", "table": "vpn"}
    ];
    testing.assertEqual(
        rowValue(findRoutingRuleRow($rows, "192.168.88.5", "vpn", ""), ".id"),
        "*1");
    testing.assertTrue(sameSource("2001:db8::5", "2001:DB8::5/128"));
    testing.assertFalse(sameSource("192.168.88.5", "192.168.88.0/24"));
}

func failRemoveRouteNotCidr() {
    removeRoute(offlineClient(), "10.20.0.0");
}

# The lookup queries one destination, so it validates first.
func testRemoveRouteRejectsNonCidr() {
    testing.assertThrows("failRemoveRouteNotCidr", "routeros");
}

func failAddRouteIpv6() {
    addRoute(offlineClient(), "2001:db8::/32", "192.168.88.1", "");
}

func testAddRouteRejectsIpv6Destination() {
    testing.assertThrows("failAddRouteIpv6", "routeros");
}

# The lookup asks for the one destination instead of reading the table.
func testRemoveRouteQueriesDestinationOnly() {
    def rows as list of map of string to string init [
        {".id": "*1", "dst-address": "10.20.0.0/16", "dynamic": "false"},
        {".id": "*2", "dst-address": "10.30.0.0/16", "dynamic": "false"}
    ];
    def f as Fake init fakeStart(fakeWithRows(fakeRouter(), ROUTE_PATH, $rows));
    def c as Client init fakeClient($f);
    removeRoute($c, "10.20.1.0/16");
    def log as list of string init fakeLog($c, $f);
    testing.assertTrue(fakeSaw($log, ROUTE_PATH + "/print ?dst-address=10.20.0.0/16"));
    testing.assertTrue(fakeSaw($log, ROUTE_PATH + "/remove =.id=*1"));
}

func ruleFake(rule as map of string to string) {
    def r as FakeRouter init fakeWithRows(
        fakeRouter(),
        ROUTING_TABLE_PATH,
        [{".id": "*1", "name": "vpn"}]);
    return fakeWithRows($r, ROUTING_RULE_PATH, [$rule]);
}

# A "lookup" rule is not the "lookup-only-in-table" rule a kill switch needs.
func testUseRoutingTableOnlyIgnoresLookupRule() {
    def f as Fake init fakeStart(ruleFake({
        ".id": "*3",
        "src-address": "10.30.0.0/24",
        "action": "lookup",
        "table": "vpn"
    }));
    def c as Client init fakeClient($f);
    def id as string init useRoutingTableOnly($c, "10.30.0.0/24", "vpn", "");
    def log as list of string init fakeLog($c, $f);
    testing.assertTrue($id != "*3");
    testing.assertTrue(fakeSaw($log, ROUTING_RULE_PATH + "/add"));
}

# A rule that also matches a destination is a different rule.
func testUseRoutingTableIgnoresNarrowerRule() {
    def f as Fake init fakeStart(ruleFake({
        ".id": "*3",
        "src-address": "10.30.0.0/24",
        "dst-address": "8.8.8.8/32",
        "action": "lookup",
        "table": "vpn"
    }));
    def c as Client init fakeClient($f);
    useRoutingTable($c, "10.30.0.0/24", "vpn", "");
    def log as list of string init fakeLog($c, $f);
    testing.assertTrue(fakeSaw($log, ROUTING_RULE_PATH + "/add"));
}

# A disabled matching rule is switched on, not reported as working.
func testUseRoutingTableEnablesDisabledRule() {
    def f as Fake init fakeStart(ruleFake({
        ".id": "*3",
        "src-address": "10.30.0.0/24",
        "action": "lookup",
        "table": "vpn",
        "disabled": "true"
    }));
    def c as Client init fakeClient($f);
    testing.assertEqual(useRoutingTable($c, "10.30.0.0/24", "vpn", ""), "*3");
    def log as list of string init fakeLog($c, $f);
    testing.assertTrue(fakeSaw($log, ROUTING_RULE_PATH + "/set"));
}

# removeRoute acts on the main table, not a policy table's default route.
func testRemoveRouteSkipsOtherTables() {
    def f as Fake init fakeStart(fakeWithRows(
        fakeRouter(),
        ROUTE_PATH,
        [
            {".id": "*9", "dst-address": "0.0.0.0/0", "routing-table": "backupisp"},
            {".id": "*2", "dst-address": "0.0.0.0/0", "routing-table": "main"}
        ]));
    def c as Client init fakeClient($f);
    removeRoute($c, "0.0.0.0/0");
    def log as list of string init fakeLog($c, $f);
    testing.assertEqual(fakeSentence($log, ROUTE_PATH + "/remove"), ROUTE_PATH + "/remove =.id=*2");
}

func testAddRouteOptions() {
    def f as Fake init fakeStart(fakeRouter());
    def c as Client init fakeClient($f);
    addRoute($c, "10.20.0.0/16", "192.168.88.254", "b");
    addRoute($c, "10.20.0.0/16", "192.168.88.254", "b", RouteOptions{distance: 10});
    addRouteWithDistance($c, "10.20.0.0/16", "192.168.88.254", 10, "b");
    def adds as list of string init fakeSentences(fakeLog($c, $f), ROUTE_PATH + "/add");
    testing.assertFalse(strings.contains($adds[0], "=distance="));
    testing.assertContains($adds[1], "=distance=10");
    testing.assertEqual($adds[1], $adds[2]);
}

func failAddRouteDistanceTooBig() {
    addRoute(offlineClient(), "10.20.0.0/16", "192.168.88.254", "", RouteOptions{distance: 256});
}

func testAddRouteRefusesABadDistance() {
    testing.assertThrows("failAddRouteDistanceTooBig", "routeros");
}
