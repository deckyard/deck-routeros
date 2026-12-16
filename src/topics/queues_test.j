# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.29.0

# routeros - white-box tests for the queues topic.
# Spliced into routeros_test.j via include - run with:
#   jennifer test src/routeros_test.j

func testNormalizedRateKeepsCanonicalForms() {
    testing.assertEqual(normalizedRate("10M"), "10M");
    testing.assertEqual(normalizedRate("512k"), "512k");
    testing.assertEqual(normalizedRate("1G"), "1G");
    testing.assertEqual(normalizedRate("2500000"), "2500000");
    testing.assertEqual(normalizedRate("0"), "0");
}

func testNormalizedRateFixesCaseAndSpace() {
    testing.assertEqual(normalizedRate(" 10m "), "10M");
    testing.assertEqual(normalizedRate("512K"), "512k");
    testing.assertEqual(normalizedRate("1g"), "1G");
}

func failNormalizedRateEmpty() {
    normalizedRate("   ");
}

func testNormalizedRateRejectsEmpty() {
    testing.assertThrows("failNormalizedRateEmpty", "routeros");
}

func failNormalizedRateBadSuffix() {
    normalizedRate("10X");
}

func testNormalizedRateRejectsBadSuffix() {
    testing.assertThrows("failNormalizedRateBadSuffix", "routeros");
}

func failNormalizedRateSuffixOnly() {
    normalizedRate("M");
}

func testNormalizedRateRejectsSuffixOnly() {
    testing.assertThrows("failNormalizedRateSuffixOnly", "routeros");
}

func failNormalizedRateDoubleSuffix() {
    normalizedRate("10Mk");
}

func testNormalizedRateRejectsDoubleSuffix() {
    testing.assertThrows("failNormalizedRateDoubleSuffix", "routeros");
}

func failNormalizedRateDigitsAfterSuffix() {
    normalizedRate("10M5");
}

func testNormalizedRateRejectsDigitsAfterSuffix() {
    testing.assertThrows("failNormalizedRateDigitsAfterSuffix", "routeros");
}

func testRateHalvesSplitsPair() {
    def halves as list of string init rateHalves("10M/20M");
    testing.assertEqual($halves[0], "10M");
    testing.assertEqual($halves[1], "20M");
}

func testRateHalvesSingleValueCountsTwice() {
    def halves as list of string init rateHalves("5M");
    testing.assertEqual($halves[0], "5M");
    testing.assertEqual($halves[1], "5M");
}

func testRateHalvesEmptyStaysEmpty() {
    def halves as list of string init rateHalves("");
    testing.assertEqual($halves[0], "");
    testing.assertEqual($halves[1], "");
}

func testTargetKindClassifies() {
    testing.assertEqual(targetKind("192.168.88.0/24"), "cidr");
    testing.assertEqual(targetKind("192.168.88.50"), "address");
    testing.assertEqual(targetKind("ether1"), "name");
}

func failTargetKindBadCidr() {
    targetKind("192.168.88.0/99");
}

func testTargetKindRejectsBadCidr() {
    testing.assertThrows("failTargetKindBadCidr", "routeros");
}

func failTargetKindSpacedName() {
    targetKind("my queue target");
}

func testTargetKindRejectsSpacedName() {
    testing.assertThrows("failTargetKindSpacedName", "routeros");
}

func testSimpleQueueFromRow() {
    def row as map of string to string init {
        ".id": "*1",
        "name": "guest-wifi",
        "target": "192.168.90.0/24",
        "max-limit": "5M/20M",
        "dynamic": "false",
        "disabled": "false",
        "comment": "guests"
    };
    def q as SimpleQueue init simpleQueueFromRow($row);
    testing.assertEqual($q.id, "*1");
    testing.assertEqual($q.name, "guest-wifi");
    testing.assertEqual($q.target, "192.168.90.0/24");
    testing.assertEqual($q.maxUpload, "5M");
    testing.assertEqual($q.maxDownload, "20M");
    testing.assertFalse($q.dynamic);
    testing.assertFalse($q.disabled);
    testing.assertEqual($q.comment, "guests");
}

func testSimpleQueueFromSparseRow() {
    def row as map of string to string init {".id": "*2", "name": "q", "target": "ether1"};
    def q as SimpleQueue init simpleQueueFromRow($row);
    testing.assertEqual($q.maxUpload, "");
    testing.assertEqual($q.maxDownload, "");
    testing.assertFalse($q.dynamic);
    testing.assertEqual($q.comment, "");
}

func testTreeQueueFromRow() {
    def row as map of string to string init {
        ".id": "*1",
        "name": "qosupvoip",
        "parent": "qosup",
        "packet-mark": "voip",
        "limit-at": "5M",
        "max-limit": "38M",
        "priority": "1",
        "disabled": "false",
        "comment": "voice first"
    };
    def t as TreeQueue init treeQueueFromRow($row);
    testing.assertEqual($t.id, "*1");
    testing.assertEqual($t.name, "qosupvoip");
    testing.assertEqual($t.parent, "qosup");
    testing.assertEqual($t.packetMark, "voip");
    testing.assertEqual($t.limitAt, "5M");
    testing.assertEqual($t.maxLimit, "38M");
    testing.assertEqual($t.priority, 1);
    testing.assertFalse($t.disabled);
    testing.assertEqual($t.comment, "voice first");
}

func testTreeQueueFromRootRow() {
    def row as map of string to string init {
        ".id": "*2",
        "name": "qosup",
        "parent": "pppoewan",
        "max-limit": "38M"
    };
    def t as TreeQueue init treeQueueFromRow($row);
    testing.assertEqual($t.packetMark, "");
    testing.assertEqual($t.limitAt, "");
    testing.assertEqual($t.priority, 0);
}

func testEnsureTreePriorityBounds() {
    ensureTreePriority(1);
    ensureTreePriority(8);
    testing.assertTrue(true);
}

func failTreePriorityZero() {
    ensureTreePriority(0);
}

func testEnsureTreePriorityRejectsZero() {
    testing.assertThrows("failTreePriorityZero", "routeros");
}

func failTreePriorityNine() {
    ensureTreePriority(9);
}

func testEnsureTreePriorityRejectsNine() {
    testing.assertThrows("failTreePriorityNine", "routeros");
}

func testTreeQueueFamilyChildrenFirst() {
    def rows as list of map of string to string init [
        {".id": "*1", "name": "qosup", "parent": "pppoewan"},
        {".id": "*2", "name": "qosupvoip", "parent": "qosup"},
        {".id": "*3", "name": "qosupbulk", "parent": "qosup"},
        {".id": "*4", "name": "qosupbulklow", "parent": "qosupbulk"},
        {".id": "*5", "name": "other", "parent": "brlan"}
    ];
    def ids as list of string init treeQueueFamily($rows, "qosup");
    testing.assertEqual(len($ids), 4);
    testing.assertEqual($ids[3], "*1");
    testing.assertEqual($ids[0], "*4");
}

func testTreeQueueFamilySingleNode() {
    def rows as list of map of string to string init [
        {".id": "*1", "name": "qosup", "parent": "pppoewan"}
    ];
    def ids as list of string init treeQueueFamily($rows, "qosup");
    testing.assertEqual(len($ids), 1);
    testing.assertEqual($ids[0], "*1");
}

func testTreeQueueFamilyUnknownNameIsEmpty() {
    def rows as list of map of string to string init [
        {".id": "*1", "name": "qosup", "parent": "pppoewan"}
    ];
    testing.assertEqual(len(treeQueueFamily($rows, "nosuch")), 0);
}

# "global" and an interface are parents, never nodes: naming one does not
# sweep every queue hanging off it.
func testTreeQueueFamilyGlobalIsNotANode() {
    def rows as list of map of string to string init [
        {".id": "*1", "name": "down", "parent": "global"},
        {".id": "*2", "name": "voip", "parent": "down"},
        {".id": "*3", "name": "up", "parent": "ether1"}
    ];
    testing.assertEqual(len(treeQueueFamily($rows, "global")), 0);
    testing.assertEqual(len(treeQueueFamily($rows, "ether1")), 0);
    testing.assertEqual(len(treeQueueFamily($rows, "")), 0);
}

# A deep tree is one indexed pass, not a scan per level.
func testTreeQueueFamilyDeepChain() {
    def rows as list of map of string to string init [
        {".id": "*0", "name": "q0", "parent": "global"}
    ];
    for (def i as int init 1; $i < 3000; $i = $i + 1) {
        $rows[] = {".id": "*{$i}", "name": "q{$i}", "parent": "q{$i - 1}"};
    }
    def ids as list of string init treeQueueFamily($rows, "q0");
    testing.assertEqual(len($ids), 3000);
    testing.assertEqual($ids[0], "*2999");
    testing.assertEqual($ids[2999], "*0");
}

# Verbs: local validation before any I/O

func failLimitBandwidthSpacedName() {
    limitBandwidth(offlineClient(), "guest wifi", "192.168.88.0/24", "10M", "50M");
}

func testLimitBandwidthRejectsSpacedName() {
    testing.assertThrows("failLimitBandwidthSpacedName", "routeros");
}

func failSetBandwidthLimitBadRate() {
    setBandwidthLimit(offlineClient(), "guests", "10 Mbps", "50M");
}

func testSetBandwidthLimitRejectsBadRate() {
    testing.assertThrows("failSetBandwidthLimitBadRate", "routeros");
}

func failAddQueueTreeRootEmptyName() {
    addQueueTreeRoot(offlineClient(), "", "global", "100M");
}

func testAddQueueTreeRootRejectsEmptyName() {
    testing.assertThrows("failAddQueueTreeRootEmptyName", "routeros");
}

func failAddQueueTreeChildPriorityNine() {
    addQueueTreeChild(offlineClient(), "voip", "qosup", "voip", "1M", "5M", 9);
}

func testAddQueueTreeChildRejectsPriorityNine() {
    testing.assertThrows("failAddQueueTreeChildPriorityNine", "routeros");
}

func failAddQueueTreeChildEmptyMark() {
    addQueueTreeChild(offlineClient(), "voip", "qosup", "", "1M", "5M", 1);
}

func testAddQueueTreeChildRejectsEmptyMark() {
    testing.assertThrows("failAddQueueTreeChildEmptyMark", "routeros");
}

func failRemoveTreeQueueGlobal() {
    def rows as list of map of string to string init [
        {".id": "*1", "name": "down", "parent": "global"},
        {".id": "*2", "name": "voip", "parent": "down"}
    ];
    def f as Fake init fakeStart(fakeWithRows(fakeRouter(), QUEUE_TREE_PATH, $rows));
    def c as Client init fakeClient($f);
    defer fakeLog($c, $f);
    removeTreeQueue($c, "global");
}

# "global" removed every root queue and its subtree.
func testRemoveTreeQueueRefusesGlobal() {
    testing.assertThrows("failRemoveTreeQueueGlobal", "routeros");
}

func testRemoveTreeQueueRemovesSubtreeChildrenFirst() {
    def rows as list of map of string to string init [
        {".id": "*1", "name": "down", "parent": "global"},
        {".id": "*2", "name": "voip", "parent": "down"},
        {".id": "*3", "name": "other", "parent": "global"}
    ];
    def f as Fake init fakeStart(fakeWithRows(fakeRouter(), QUEUE_TREE_PATH, $rows));
    def c as Client init fakeClient($f);
    removeTreeQueue($c, "down");
    def log as list of string init fakeLog($c, $f);
    testing.assertTrue(fakeSaw($log, QUEUE_TREE_PATH + "/remove =.id=*2"));
    testing.assertTrue(fakeSaw($log, QUEUE_TREE_PATH + "/remove =.id=*1"));
    testing.assertFalse(fakeSaw($log, QUEUE_TREE_PATH + "/remove =.id=*3"));
}

# Address-only targets need no interface lookup: nothing is sent.
func testQueueTargetAddressesReadNothing() {
    testing.assertEqual(
        normalizedQueueTarget(offlineClient(), "10.0.0.5, 10.0.1.0/24"),
        "10.0.0.5,10.0.1.0/24");
}
