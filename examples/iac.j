#!/usr/bin/env -S jennifer run
# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.28.0

/**
 * iac example - plan a desired state and show the drift.
 *
 * Read-only: prints the plan and exits with 1 when the router differs; the
 * apply call is shown as a comment.
 * Set the router credentials in the environment:
 *   MT_HOST=192.168.88.1 MT_USER=admin MT_PASSWORD=secret jennifer run examples/iac.j
 */

use io;
use os;

import "../src/routeros.j" as mt;

def host as string init os.getEnv("MT_HOST");
def user as string init os.getEnv("MT_USER");
def password as string init os.getEnv("MT_PASSWORD");

if ($host == "" or $user == "") {
    io.printf("set MT_HOST, MT_USER and MT_PASSWORD first\n");
    exit 1;
}

def want as list of mt.Desired init [
    mt.Desired{menu: mt.singleMenu(mt.SYSTEM_IDENTITY_PATH), rows: [{"name": "core1"}]},
    mt.Desired{menu: mt.menu(mt.BRIDGE_PATH, "name"), rows: [{"name": "brlan"}]},
    mt.Desired{
        menu: mt.menu("/interface/bridge/port", "interface"),
        rows: [{"interface": "ether2", "bridge": "brlan"}]
    }
];

def c as mt.Client init mt.connectTLS($host, $user, $password);
def p as mt.Plan init mt.plan($c, "iac:", $want);
io.printf("%s", mt.formatPlan($p));

#   mt.apply($c, $p);

mt.disconnect($c);
if (len($p.changes) > 0 or len($p.conflicts) > 0) {
    exit 1;
}
