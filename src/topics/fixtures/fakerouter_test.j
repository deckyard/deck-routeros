# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.31.0

# routeros - a scripted RouterOS API peer for the verb tests.
# Spliced into routeros_test.j via include - not a standalone module.
#
# The fake listens on a loopback port, accepts one plain-API connection,
# answers `/login`, `<path>/print` (with `?` query words and `.proplist`),
# `<path>/add` (ret `*F1`, `*F2`, ...) and every other command with `!done`,
# and records each sentence it reads. A test starts it, connects a client,
# calls the verb, then `fakeLog` disconnects and returns the sentences, each
# as its words joined with one space ("/ip/arp/remove =.id=*1").
#
#   def f as Fake init fakeStart(fakeWithRows(fakeRouter(), ARP_PATH, [...]));
#   def c as Client init fakeClient($f);
#   removeArpEntry($c, "10.0.0.5");
#   def log as list of string init fakeLog($c, $f);

# The script: rows per list path, traps per command (or per whole sentence,
# "/user/remove =.id=*2"), commands that drop or reset the connection, commands that go unanswered; a stateful fake applies `add`,
# `set`, `remove` and `move` to its rows, so a later print sees them.
def struct FakeRouter {
    rows as map of string to list of map of string to string,
    trapCategories as map of string to string,
    trapMessages as map of string to string,
    closeOn as list of string,
    resetOn as list of string,
    silentOn as list of string,
    stateful as bool
};

# A running fake: its listener, the serving task and the bound port.
def struct Fake {
    listener as net.Listener,
    server as task of list of string,
    port as int
};

# Idle limit of the fake's reads, so a test that never disconnects still ends.
def const FAKE_IDLE_MS as int init 5000;

func fakeRouter() {
    def rows as map of string to list of map of string to string init {};
    def texts as map of string to string init {};
    return FakeRouter{
        rows: $rows,
        trapCategories: $texts,
        trapMessages: $texts,
        closeOn: [],
        resetOn: [],
        silentOn: [],
        stateful: false
    };
}

func fakeStateful(r as FakeRouter) {
    $r.stateful = true;
    return $r;
}

func fakeWithRows(r as FakeRouter, path as string, rows as list of map of string to string) {
    $r.rows[$path] = $rows;
    return $r;
}

func fakeWithTrap(r as FakeRouter, command as string, category as string, message as string) {
    $r.trapCategories[$command] = $category;
    $r.trapMessages[$command] = $message;
    return $r;
}

func fakeWithClose(r as FakeRouter, command as string) {
    $r.closeOn[] = $command;
    return $r;
}

func fakeWithReset(r as FakeRouter, command as string) {
    $r.resetOn[] = $command;
    return $r;
}

func fakeWithSilence(r as FakeRouter, command as string) {
    $r.silentOn[] = $command;
    return $r;
}

func fakeStart(r as FakeRouter) {
    def l as net.Listener init net.listen("127.0.0.1:0");
    def addr as string init net.address($l);
    def port as int init convert.toInt($addr[strings.lastIndexOf($addr, ":") + 1..]);
    def t as task of list of string init spawn {
        return fakeServe($l, $r);
    };
    return Fake{listener: $l, server: $t, port: $port};
}

func fakeClient(f as Fake) {
    return connect(
        "127.0.0.1",
        "admin",
        "pw",
        ConnectOptions{port: $f.port, allowInsecureAuth: true});
}

func fakeLog(c as Client, f as Fake) {
    try {
        disconnect($c);
    } catch (e) { # lint-disable: L103
        # The fake may have dropped the connection on purpose (fakeWithClose).
    }
    def log as list of string init task.wait($f.server);
    net.close($f.listener);
    return $log;
}

# Did the fake see a sentence starting with `prefix`?
func fakeSaw(log as list of string, prefix as string) {
    for (def s in $log) {
        if (strings.startsWith($s, $prefix)) {
            return true;
        }
    }
    return false;
}

func fakeServe(l as net.Listener, r as FakeRouter) {
    def conn as net.Conn init net.accept($l);
    net.setIdleTimeout($conn, FAKE_IDLE_MS);
    def log as list of string init [];
    def next as int init 0;
    while (true) {
        def words as list of string init [];
        try {
            $words = fakeReadSentence($conn);
        } catch (e) {
            if (not lists.contains(["timeout", "closed", "net"], $e.kind)) {
                throw $e;
            }
        }
        if (len($words) == 0) {
            net.close($conn);
            return $log;
        }
        # A tagged command gets its tag on every reply; the log leaves it out.
        def tags as list of string init [];
        if (strings.startsWith($words[len($words) - 1], ".tag=")) {
            $tags[] = $words[len($words) - 1];
            $words = $words[..len($words) - 1];
        }
        $log[] = strings.join($words, " ");
        def cmd as string init $words[0];
        if (lists.contains($r.closeOn, $cmd)) {
            net.close($conn);
            return $log;
        }
        if (lists.contains($r.resetOn, $cmd)) {
            net.abort($conn);
            return $log;
        }
        if (lists.contains($r.silentOn, $cmd)) {
            continue;
        }
        def trapKey as string init $cmd;
        if (maps.has($r.trapMessages, strings.join($words, " "))) {
            $trapKey = strings.join($words, " ");
        }
        if (maps.has($r.trapMessages, $trapKey)) {
            def trap as list of string init ["!trap", "=message=" + $r.trapMessages[$trapKey]];
            if ($r.trapCategories[$trapKey] != "") {
                $trap[] = "=category=" + $r.trapCategories[$trapKey];
            }
            fakeWrite($conn, lists.concat($trap, $tags));
            fakeWrite($conn, lists.concat(["!done"], $tags));
        } elseif (strings.endsWith($cmd, "/print")) {
            def path as string init $cmd[..len($cmd) - 6];
            def rows as list of map of string to string init [];
            if (maps.has($r.rows, $path)) {
                $rows = $r.rows[$path];
            }
            for (def row in fakeSelect($rows, $words)) {
                def out as list of string init ["!re"];
                for (def k in maps.keys($row)) {
                    $out[] = "=" + $k + "=" + $row[$k];
                }
                fakeWrite($conn, lists.concat($out, $tags));
            }
            fakeWrite($conn, lists.concat(["!done"], $tags));
        } elseif ($r.stateful and fakeIsWrite($cmd)) {
            $next = $next + 1;
            def ret as string init "*F" + convert.toString($next);
            $r = fakeMutate($r, $words, $ret);
            if (strings.endsWith($cmd, "/add")) {
                fakeWrite($conn, lists.concat(["!done", "=ret=" + $ret], $tags));
            } else {
                fakeWrite($conn, lists.concat(["!done"], $tags));
            }
        } elseif (strings.endsWith($cmd, "/add")) {
            $next = $next + 1;
            fakeWrite($conn, lists.concat(["!done", "=ret=*F" + convert.toString($next)], $tags));
        } else {
            fakeWrite($conn, lists.concat(["!done"], $tags));
        }
    }
    return $log;
}

func fakeIsWrite(cmd as string) {
    for (def verb in ["/add", "/set", "/remove", "/move"]) {
        if (strings.endsWith($cmd, $verb)) {
            return true;
        }
    }
    return false;
}

# Apply one write to the fake's rows: `add` appends a row with id `ret`, `set`
# merges into the rows named by `.id` (the only row of a menu without ids),
# `remove` drops the rows named by `.id`, `move` puts `numbers` before
# `destination` (or at the end).
func fakeMutate(r as FakeRouter, words as list of string, ret as string) {
    def cmd as string init $words[0];
    def at as int init strings.lastIndexOf($cmd, "/");
    def path as string init $cmd[..$at];
    def verb as string init $cmd[$at + 1..];
    def attrs as map of string to string init {};
    for (def w in $words[1..]) {
        if (strings.startsWith($w, "=")) {
            def eq as int init strings.indexOf($w[1..], "=") + 1;
            $attrs[$w[1..$eq]] = $w[$eq + 1..];
        }
    }
    def rows as list of map of string to string init [];
    if (maps.has($r.rows, $path)) {
        $rows = $r.rows[$path];
    }
    def ids as list of string init [];
    if (maps.has($attrs, ".id")) {
        $ids = strings.split($attrs[".id"], ",");
    }
    def out as list of map of string to string init [];
    if ($verb == "add") {
        $out = $rows;
        def row as map of string to string init $attrs;
        $row[".id"] = $ret;
        $out[] = $row;
    } elseif ($verb == "set") {
        if (len($rows) == 0 and len($ids) == 0) {
            $rows[] = {};
        }
        for (def row in $rows) {
            if (len($ids) == 0 or lists.contains($ids, rowValue($row, ".id"))) {
                $out[] = fakeMerged($row, $attrs);
            } else {
                $out[] = $row;
            }
        }
    } elseif ($verb == "remove") {
        for (def row in $rows) {
            if (not lists.contains($ids, rowValue($row, ".id"))) {
                $out[] = $row;
            }
        }
    } else {
        def moving as map of string to string init {};
        def rest as list of map of string to string init [];
        for (def row in $rows) {
            if (rowValue($row, ".id") == $attrs["numbers"]) {
                $moving = $row;
            } else {
                $rest[] = $row;
            }
        }
        def dest as string init rowValue($attrs, "destination");
        def placed as bool init false;
        for (def row in $rest) {
            if (rowValue($row, ".id") == $dest) {
                $out[] = $moving;
                $placed = true;
            }
            $out[] = $row;
        }
        if (not $placed) {
            $out[] = $moving;
        }
    }
    $r.rows[$path] = $out;
    return $r;
}

# A row with a set's attributes merged in (all but `.id`).
func fakeMerged(row as map of string to string, attrs as map of string to string) {
    def merged as map of string to string init maps.merge($row, $attrs);
    if (maps.has($row, ".id")) {
        $merged[".id"] = $row[".id"];
    } elseif (maps.has($merged, ".id")) {
        $merged = maps.without($merged, [".id"]);
    }
    return $merged;
}

# The rows a print returns: filtered by its `?` words (RPN, as RouterOS
# evaluates them) and cut to its `.proplist`.
func fakeSelect(rows as list of map of string to string, words as list of string) {
    def props as list of string init [];
    def queries as list of string init [];
    for (def w in $words) {
        if (strings.startsWith($w, "=.proplist=")) {
            $props = strings.split($w[11..], ",");
        } elseif (strings.startsWith($w, "?")) {
            $queries[] = $w[1..];
        }
    }
    def out as list of map of string to string init [];
    for (def row in $rows) {
        if (fakeMatches($row, $queries)) {
            if (len($props) == 0) {
                $out[] = $row;
            } else {
                def cut as map of string to string init {};
                for (def p in $props) {
                    if (maps.has($row, $p)) {
                        $cut[$p] = $row[$p];
                    }
                }
                $out[] = $cut;
            }
        }
    }
    return $out;
}

func fakeMatches(row as map of string to string, queries as list of string) {
    def stack as list of bool init [];
    for (def q in $queries) {
        if ($q == "#|" or $q == "#&") {
            def b as bool init $stack[len($stack) - 1];
            def a as bool init $stack[len($stack) - 2];
            $stack = $stack[..len($stack) - 2];
            if ($q == "#|") {
                $stack[] = $a or $b;
            } else {
                $stack[] = $a and $b;
            }
        } elseif ($q == "#!") {
            def top as bool init $stack[len($stack) - 1];
            $stack[len($stack) - 1] = not $top;
        } elseif (strings.startsWith($q, "-")) {
            $stack[] = not maps.has($row, $q[1..]);
        } elseif (strings.contains($q, "=")) {
            def at as int init strings.indexOf($q, "=");
            def key as string init $q[..$at];
            $stack[] = maps.has($row, $key) and $row[$key] == $q[$at + 1..];
        } else {
            $stack[] = maps.has($row, $q);
        }
    }
    for (def ok in $stack) {
        if (not $ok) {
            return false;
        }
    }
    return true;
}

func fakeReadSentence(conn as net.Conn) {
    def words as list of string init [];
    while (true) {
        def head as bytes init net.readBytes($conn, 1);
        if (len($head) == 0) {
            return [];
        }
        def n as int init fakeLength($conn, $head[0]);
        if ($n == 0) {
            return $words;
        }
        $words[] = encoding.decode("utf-8", net.readN($conn, $n));
    }
    return $words;
}

func fakeLength(conn as net.Conn, first as int) {
    if ($first < 0x80) {
        return $first;
    }
    def extra as int init 1;
    def value as int init $first & 0x3F;
    if ($first >= 0xE0) {
        $extra = 3;
        $value = $first & 0x0F;
    } elseif ($first >= 0xC0) {
        $extra = 2;
        $value = $first & 0x1F;
    }
    def rest as bytes init net.readN($conn, $extra);
    for (def b in $rest) {
        $value = ($value << 8) | $b;
    }
    return $value;
}

func fakeWrite(conn as net.Conn, words as list of string) {
    def out as bytes;
    for (def w in $words) {
        def b as bytes init encoding.encode("utf-8", $w);
        def n as int init len($b);
        if ($n < 0x80) {
            $out[] = $n;
        } elseif ($n < 0x4000) {
            $out[] = ($n >> 8) | 0x80;
            $out[] = $n & 0xFF;
        } else {
            $out[] = ($n >> 16) | 0xC0;
            $out[] = ($n >> 8) & 0xFF;
            $out[] = $n & 0xFF;
        }
        $out = binary.concat($out, $b);
    }
    $out[] = 0;
    net.writeBytes($conn, $out);
}

# The first sentence starting with `prefix`, "" when none was sent.
func fakeSentence(log as list of string, prefix as string) {
    for (def s in $log) {
        if (strings.startsWith($s, $prefix)) {
            return $s;
        }
    }
    return "";
}

# Whether the log holds exactly this sentence (a print without any query).
func fakeSawExactly(log as list of string, sentence as string) {
    return lists.contains($log, $sentence);
}

# Every sentence starting with `prefix`.
func fakeSentences(log as list of string, prefix as string) {
    def out as list of string init [];
    for (def s in $log) {
        if (strings.startsWith($s, $prefix)) {
            $out[] = $s;
        }
    }
    return $out;
}
