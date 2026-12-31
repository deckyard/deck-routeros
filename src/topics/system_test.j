# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.31.0

# routeros - white-box tests for the system topic.
# Spliced into routeros_test.j via include - run with:
#   jennifer test src/routeros_test.j

func testPackageFromRow() {
    def row as map of string to string init {
        ".id": "*1",
        "name": "routeros",
        "version": "7.15.2",
        "disabled": "false"
    };
    def p as Package init packageFromRow($row);
    testing.assertEqual($p.id, "*1");
    testing.assertEqual($p.name, "routeros");
    testing.assertEqual($p.version, "7.15.2");
    testing.assertFalse($p.disabled);
}

func testUpdateStatusNewerVersionAvailable() {
    def row as map of string to string init {
        "channel": "stable",
        "installed-version": "7.15.2",
        "latest-version": "7.16",
        "status": "New version is available"
    };
    def st as UpdateStatus init updateStatusFromRow($row);
    testing.assertEqual($st.channel, "stable");
    testing.assertEqual($st.installedVersion, "7.15.2");
    testing.assertEqual($st.latestVersion, "7.16");
    testing.assertEqual($st.status, "New version is available");
    testing.assertTrue($st.updateAvailable);
}

func testUpdateStatusAlreadyCurrent() {
    def row as map of string to string init {
        "channel": "stable",
        "installed-version": "7.16",
        "latest-version": "7.16",
        "status": "System is already up to date"
    };
    def st as UpdateStatus init updateStatusFromRow($row);
    testing.assertFalse($st.updateAvailable);
}

func testUpdateStatusUnknownLatestIsNotAvailable() {
    def row as map of string to string init {
        "installed-version": "7.15.2",
        "status": "ERROR: could not resolve dns name"
    };
    def st as UpdateStatus init updateStatusFromRow($row);
    testing.assertEqual($st.latestVersion, "");
    testing.assertFalse($st.updateAvailable);
}

func testRouterboardFromRowUpgradePending() {
    def row as map of string to string init {
        "model": "RB4011iGS+",
        "serial-number": "ABCDEF123456",
        "firmware-type": "al2",
        "current-firmware": "7.15.1",
        "upgrade-firmware": "7.15.2"
    };
    def rb as Routerboard init routerboardFromRow($row);
    testing.assertEqual($rb.model, "RB4011iGS+");
    testing.assertEqual($rb.serialNumber, "ABCDEF123456");
    testing.assertEqual($rb.firmwareType, "al2");
    testing.assertEqual($rb.currentFirmware, "7.15.1");
    testing.assertEqual($rb.upgradeFirmware, "7.15.2");
    testing.assertTrue($rb.upgradeAvailable);
}

func testRouterboardFromRowFirmwareCurrent() {
    def row as map of string to string init {
        "model": "hAP ac^2",
        "current-firmware": "7.15.2",
        "upgrade-firmware": "7.15.2"
    };
    def rb as Routerboard init routerboardFromRow($row);
    testing.assertFalse($rb.upgradeAvailable);
}

func testRouterboardFromRowUnknownFirmware() {
    def row as map of string to string init {"model": "CHR"};
    def rb as Routerboard init routerboardFromRow($row);
    testing.assertEqual($rb.currentFirmware, "");
    testing.assertFalse($rb.upgradeAvailable);
}

func testSystemInfoFromRow() {
    def row as map of string to string init {
        "version": "7.15.2 (stable)",
        "board-name": "RB4011iGS+",
        "architecture-name": "arm64",
        "uptime": "2w3d4h5m6s",
        "cpu-load": "4",
        "free-memory": "845611008",
        "total-memory": "1073741824"
    };
    def info as SystemInfo init systemInfoFromRow($row);
    testing.assertEqual($info.version, "7.15.2 (stable)");
    testing.assertEqual($info.boardName, "RB4011iGS+");
    testing.assertEqual($info.architecture, "arm64");
    testing.assertEqual($info.uptime, "2w3d4h5m6s");
    testing.assertEqual($info.cpuLoad, "4");
    testing.assertEqual($info.freeMemory, "845611008");
    testing.assertEqual($info.totalMemory, "1073741824");
}

func testDeviceModeFromRow() {
    def row as map of string to string init {
        "mode": "advanced",
        "flagging-enabled": "true",
        "container": "true",
        "scheduler": "true",
        "fetch": "true",
        "email": "true",
        "socks": "false",
        "install-any-version": "false"
    };
    def d as DeviceMode init deviceModeFromRow($row);
    testing.assertEqual($d.mode, "advanced");
    testing.assertTrue($d.container);
    testing.assertTrue($d.scheduler);
    testing.assertFalse($d.socks);
    testing.assertFalse($d.installAnyVersion);
}

func testDeviceModeFromHomeRow() {
    def row as map of string to string init {"mode": "home"};
    def d as DeviceMode init deviceModeFromRow($row);
    testing.assertEqual($d.mode, "home");
    testing.assertFalse($d.scheduler);
    testing.assertFalse($d.container);
}

func testEnsureDeviceModeAcceptsConstants() {
    ensureDeviceMode(DEVICE_MODE_HOME);
    ensureDeviceMode(DEVICE_MODE_ADVANCED);
    ensureDeviceMode(DEVICE_MODE_ENTERPRISE);
    testing.assertTrue(true);
}

func failDeviceModeUnknown() {
    ensureDeviceMode("developer");
}

func testEnsureDeviceModeRejectsUnknown() {
    testing.assertThrows("failDeviceModeUnknown", "routeros");
}

# Verbs: local validation before any I/O

func failSetIdentityBlank() {
    setIdentity(offlineClient(), "   ");
}

func testSetIdentityRejectsBlankName() {
    testing.assertThrows("failSetIdentityBlank", "routeros");
}

func failUpdateDeviceModeUnknown() {
    updateDeviceMode(offlineClient(), "basic");
}

func testUpdateDeviceModeRejectsUnknownMode() {
    testing.assertThrows("failUpdateDeviceModeUnknown", "routeros");
}

func failRebootNeverConnected() {
    reboot(offlineClient());
}

func failInstallUpdatesNeverConnected() {
    installUpdates(offlineClient());
}

# A session that never connected sent nothing: the reboot must not be
# reported as done.
func testRebootNeverConnectedThrows() {
    testing.assertThrows("failRebootNeverConnected", "closed");
    testing.assertThrows("failInstallUpdatesNeverConnected", "closed");
}

func testDroppedAfterSend() {
    testing.assertTrue(droppedAfterSend("closed", ""));
    testing.assertTrue(droppedAfterSend("mikrotik", "fatal"));
    testing.assertTrue(droppedAfterSend("net", ""));
    testing.assertFalse(droppedAfterSend("mikrotik", "trap"));
    testing.assertFalse(droppedAfterSend("timeout", ""));
    testing.assertFalse(droppedAfterSend("limit", ""));
}

# The router dropping the connection after reading the reboot is success.
func testRebootClosedByRouterIsSuccess() {
    def f as Fake init fakeStart(fakeWithClose(fakeRouter(), "/system/reboot"));
    def c as Client init fakeClient($f);
    reboot($c);
    def log as list of string init fakeLog($c, $f);
    testing.assertTrue(fakeSaw($log, "/system/reboot"));
}

func failRebootRefused() {
    def f as Fake init fakeStart(fakeWithTrap(
        fakeRouter(),
        "/system/reboot",
        "",
        "not enough permissions"));
    def c as Client init fakeClient($f);
    defer fakeLog($c, $f);
    reboot($c);
}

func testRebootRefusedIsThrown() {
    testing.assertThrows("failRebootRefused", "mikrotik");
}

func testRebootResetByRouterIsSuccess() {
    def f as Fake init fakeStart(fakeWithReset(fakeRouter(), "/system/reboot"));
    def c as Client init fakeClient($f);
    reboot($c);
    testing.assertTrue(fakeSaw(fakeLog($c, $f), "/system/reboot"));
}

# The router may confirm the command before it goes down, and an install
# reports its progress first.
func testInstallUpdatesAnswered() {
    def f as Fake init fakeStart(fakeRouter());
    def c as Client init fakeClient($f);
    installUpdates($c);
    testing.assertTrue(fakeSawExactly(fakeLog($c, $f), "/system/package/update/install"));
}

# On a client closed earlier the command never leaves: "closed", not success.
func testRebootOnAClosedClientThrows() {
    def verbs as list of func(Client) as null init [reboot, shutdown, installUpdates];
    for (def verb in $verbs) {
        def f as Fake init fakeStart(fakeRouter());
        def c as Client init fakeClient($f);
        disconnect($c);
        def kind as string init "";
        try {
            $verb($c);
        } catch (e) {
            $kind = $e.kind;
        }
        testing.assertEqual($kind, "closed");
        testing.assertEqual(len(fakeLog($c, $f)), 1);
    }
}

# After a refusal the session is still in step.
func testRebootRefusedKeepsTheSession() {
    def f as Fake init fakeStart(fakeWithTrap(fakeRouter(), "/system/reboot", "", "no"));
    def c as Client init fakeClient($f);
    def message as string init "";
    try {
        reboot($c);
    } catch (e) {
        $message = $e.message;
    }
    def rows as list of map of string to string init getAll($c, BRIDGE_PATH);
    fakeLog($c, $f);
    testing.assertTrue(strings.contains($message, "no"));
    testing.assertEqual(len($rows), 0);
}
