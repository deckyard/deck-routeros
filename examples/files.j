#!/usr/bin/env -S jennifer run
# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.31.0

/**
 * files example - files and configuration backups.
 *
 * Read-only unless noted; mutating calls are shown as comments.
 * Set the router credentials in the environment:
 *   MT_HOST=192.168.88.1 MT_USER=admin MT_PASSWORD=secret jennifer run examples/files.j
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

def c as mt.Client init mt.connectTLS($host, $user, $password);

def storage as list of mt.RouterFile init mt.files($c);
for (def f in $storage) {
    io.printf("file %s (%s) %d bytes\n", $f.name, $f.kind, $f.size);
}

#   mt.saveBackup($c, "before-changes",
#       mt.BackupOptions{password: "a strong password"});
#   mt.writeFileText($c, "note.txt", "hello");

mt.disconnect($c);
