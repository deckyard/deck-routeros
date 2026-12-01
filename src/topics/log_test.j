# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.28.0

# routeros - white-box tests for the log topic.
# Spliced into routeros_test.j via include - run with:
#   jennifer test src/routeros_test.j

func testLogHasTopicFindsExactWord() {
    testing.assertTrue(logHasTopic("system,info", "info"));
    testing.assertTrue(logHasTopic("firewall", "firewall"));
    testing.assertTrue(logHasTopic("system, info", "info"));
}

func testLogHasTopicNoPartialMatch() {
    testing.assertFalse(logHasTopic("system,info", "inf"));
    testing.assertFalse(logHasTopic("firewalls", "firewall"));
    testing.assertFalse(logHasTopic("", "info"));
}

func testIsProblemTopics() {
    testing.assertTrue(isProblemTopics("system,error"));
    testing.assertTrue(isProblemTopics("critical"));
    testing.assertFalse(isProblemTopics("system,info"));
    testing.assertFalse(isProblemTopics("warning"));
}

func testNormalizedLogTopicsForms() {
    testing.assertEqual(normalizedLogTopics("firewall"), "firewall");
    testing.assertEqual(normalizedLogTopics(" info , !dns "), "info,!dns");
    testing.assertEqual(
        normalizedLogTopics("info,warning,error,critical"),
        "info,warning,error,critical");
}

func failLogTopicsEmptyEntry() {
    normalizedLogTopics("info,,error");
}

func testNormalizedLogTopicsRejectsEmptyEntry() {
    testing.assertThrows("failLogTopicsEmptyEntry", "routeros");
}

func failLogTopicsSpacedWord() {
    normalizedLogTopics("fire wall");
}

func testNormalizedLogTopicsRejectsSpacedWord() {
    testing.assertThrows("failLogTopicsSpacedWord", "routeros");
}

func testFindLoggingRowMatchesBoth() {
    def rows as list of map of string to string init [
        {".id": "*1", "topics": "info", "action": "memory"},
        {".id": "*2", "topics": "firewall", "action": "disk"},
        {".id": "*3", "topics": "firewall", "action": "memory"}
    ];
    def row as map of string to string init findLoggingRow($rows, "firewall", "disk");
    testing.assertEqual(rowValue($row, ".id"), "*2");
}

func testFindLoggingRowMissesOnActionMismatch() {
    def rows as list of map of string to string init [
        {".id": "*1", "topics": "firewall", "action": "memory"}
    ];
    def row as map of string to string init findLoggingRow($rows, "firewall", "remote");
    testing.assertEqual(len($row), 0);
}

func testLastEntriesTakesTail() {
    def entries as list of LogEntry init [
        LogEntry{id: "*1", time: "10:00:00", topics: "system,info", message: "one"},
        LogEntry{id: "*2", time: "10:01:00", topics: "system,info", message: "two"},
        LogEntry{id: "*3", time: "10:02:00", topics: "system,info", message: "three"}
    ];
    def tail as list of LogEntry init lastEntries($entries, 2);
    testing.assertEqual(len($tail), 2);
    testing.assertEqual($tail[0].message, "two");
    testing.assertEqual($tail[1].message, "three");
}

func testLastEntriesShortListStaysWhole() {
    def entries as list of LogEntry init [
        LogEntry{id: "*1", time: "10:00:00", topics: "system,info", message: "one"}
    ];
    def tail as list of LogEntry init lastEntries($entries, 10);
    testing.assertEqual(len($tail), 1);
}

func testLogEntryFromRow() {
    def row as map of string to string init {
        ".id": "*42",
        "time": "15:33:02",
        "topics": "system,info",
        "message": "user admin logged in from 10.0.9.5 via api"
    };
    def entry as LogEntry init logEntryFromRow($row);
    testing.assertEqual($entry.id, "*42");
    testing.assertEqual($entry.time, "15:33:02");
    testing.assertEqual($entry.topics, "system,info");
    testing.assertEqual($entry.message, "user admin logged in from 10.0.9.5 via api");
}

func testLogEntryFromSparseRow() {
    def row as map of string to string init {"message": "boot"};
    def entry as LogEntry init logEntryFromRow($row);
    testing.assertEqual($entry.time, "");
    testing.assertEqual($entry.topics, "");
    testing.assertEqual($entry.message, "boot");
}

func testLoggingRuleFromRow() {
    def row as map of string to string init {
        ".id": "*1",
        "topics": "info,!dns",
        "action": "remote",
        "prefix": "gw",
        "disabled": "false"
    };
    def rule as LoggingRule init loggingRuleFromRow($row);
    testing.assertEqual($rule.id, "*1");
    testing.assertEqual($rule.topics, "info,!dns");
    testing.assertEqual($rule.action, "remote");
    testing.assertEqual($rule.prefix, "gw");
    testing.assertFalse($rule.disabled);
}

func testLoggingRuleFromSparseRow() {
    def row as map of string to string init {".id": "*2", "topics": "critical", "action": "echo"};
    def rule as LoggingRule init loggingRuleFromRow($row);
    testing.assertEqual($rule.prefix, "");
    testing.assertFalse($rule.disabled);
}

# Verbs: local validation before any I/O

func failRecentLogEntriesZero() {
    recentLogEntries(offlineClient(), 0);
}

func testRecentLogEntriesRejectsZero() {
    testing.assertThrows("failRecentLogEntriesZero", "routeros");
}

func failAddLoggingRuleEmptyTopic() {
    addLoggingRule(offlineClient(), "firewall,,info", "remote");
}

func testAddLoggingRuleRejectsEmptyTopic() {
    testing.assertThrows("failAddLoggingRuleEmptyTopic", "routeros");
}

func failRemoveLoggingRuleSpacedTopic() {
    removeLoggingRule(offlineClient(), "system info", "remote");
}

func testRemoveLoggingRuleRejectsSpacedTopic() {
    testing.assertThrows("failRemoveLoggingRuleSpacedTopic", "routeros");
}

func failSetupRemoteLoggingHostname() {
    setupRemoteLogging(offlineClient(), "syslog.example.org", 514, "info");
}

func testSetupRemoteLoggingRejectsHostname() {
    testing.assertThrows("failSetupRemoteLoggingHostname", "routeros");
}

func failSetupRemoteLoggingPortZero() {
    setupRemoteLogging(offlineClient(), "192.168.88.10", 0, "info");
}

func testSetupRemoteLoggingRejectsPortZero() {
    testing.assertThrows("failSetupRemoteLoggingPortZero", "routeros");
}

# The log read asks only for the four LogEntry properties (fewer words
# per row against the reply cap) and still returns the tail.
func testRecentLogEntriesRequestsOnlyEntryProps() {
    def rows as list of map of string to string init [
        {".id": "*1", "time": "10:00:00", "topics": "system,info", "message": "a"},
        {".id": "*2", "time": "10:00:01", "topics": "system,info", "message": "b"},
        {".id": "*3", "time": "10:00:02", "topics": "dhcp,info", "message": "c"}
    ];
    def f as Fake init fakeStart(fakeWithRows(fakeRouter(), LOG_PATH, $rows));
    def c as Client init fakeClient($f);
    def last as list of LogEntry init recentLogEntries($c, 2);
    def log as list of string init fakeLog($c, $f);
    testing.assertEqual(len($last), 2);
    testing.assertEqual($last[1].message, "c");
    testing.assertTrue(fakeSaw($log, LOG_PATH + "/print =.proplist=.id,time,topics,message"));
}

func failSetupRemoteLoggingBadTopics() {
    setupRemoteLogging(offlineClient(), "10.0.0.9", 514, " , ");
}

# Bad topics are refused before the remote action is changed.
func testSetupRemoteLoggingChecksTopicsFirst() {
    testing.assertThrows("failSetupRemoteLoggingBadTopics", "routeros");
}
