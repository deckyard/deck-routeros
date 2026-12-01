# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.28.0

# routeros - white-box tests for the ip topic.
# Spliced into routeros_test.j via include - run with:
#   jennifer test src/routeros_test.j

func testIpAddressFromRow() {
    def row as map of string to string init {
        ".id": "*1",
        "address": "192.168.88.1/24",
        "network": "192.168.88.0",
        "interface": "brlan",
        "dynamic": "false",
        "disabled": "false",
        "comment": "lan gateway"
    };
    def a as IpAddress init ipAddressFromRow($row);
    testing.assertEqual($a.id, "*1");
    testing.assertEqual($a.address, "192.168.88.1/24");
    testing.assertEqual($a.network, "192.168.88.0");
    testing.assertEqual($a.interfaceName, "brlan");
    testing.assertFalse($a.dynamic);
    testing.assertFalse($a.disabled);
    testing.assertEqual($a.comment, "lan gateway");
}

# Verbs: local validation before any I/O

func failAddIpAddressNoPrefix() {
    addIpAddress(offlineClient(), "192.168.88.1", "ether2");
}

func testAddIpAddressRejectsMissingPrefix() {
    testing.assertThrows("failAddIpAddressNoPrefix", "routeros");
}

func failAddIpAddressIpv6() {
    addIpAddress(offlineClient(), "2001:db8::1/64", "ether1");
}

func testAddIpAddressRefusesIpv6() {
    testing.assertThrows("failAddIpAddressIpv6", "routeros");
}

# A dynamic row with the same address is not the one to remove.
func testRemoveIpAddressSkipsDynamic() {
    def f as Fake init fakeStart(fakeWithRows(
        fakeRouter(),
        IP_ADDRESS_PATH,
        [
            {".id": "*1", "address": "10.0.0.1/24", "interface": "ether1", "dynamic": "true"},
            {".id": "*2", "address": "10.0.0.1/24", "interface": "ether2", "dynamic": "false"}
        ]));
    def c as Client init fakeClient($f);
    removeIpAddress($c, " 10.0.0.1/24 ");
    def log as list of string init fakeLog($c, $f);
    testing.assertEqual(
        fakeSentence($log, IP_ADDRESS_PATH + "/remove"),
        IP_ADDRESS_PATH + "/remove =.id=*2");
}
