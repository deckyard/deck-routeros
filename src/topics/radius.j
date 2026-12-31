# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.31.0

# routeros - RADIUS: central authentication for logins, VPN, hotspot.
# Spliced into routeros.j via include - not a standalone module.

/** RouterOS API path of the RADIUS client list. */
export def const RADIUS_PATH as string init "/radius";

def const RADIUS_SERVICES as list of string init [
    "login",
    "ppp",
    "hotspot",
    "wireless",
    "dhcp",
    "ipsec",
    "dot1x"
];

/**
 * One RADIUS server the router authenticates against.
 *
 * @field id {string}       internal RouterOS id
 * @field address {string}  server address
 * @field services {string} subsystems that use it, comma-separated
 * @field timeout {string}  request timeout as RouterOS prints it
 * @field disabled {bool}   true when switched off
 * @field comment {string}  free-text comment, "" when unset
 */
export def struct RadiusServer {
    id as string,
    address as string,
    services as string,
    timeout as string,
    disabled as bool,
    comment as string
};

/**
 * List the configured RADIUS servers.
 *
 * @param c {Client} an open client
 * @return {list of RadiusServer} all servers
 */
export func radiusServers(c as Client) as list of RadiusServer {
    def rows as list of map of string to string init getAll($c, RADIUS_PATH);
    def out as list of RadiusServer init [];
    for (def row in $rows) {
        $out[] = radiusServerFromRow($row);
    }
    return $out;
}

/**
 * Point one or more subsystems at a RADIUS server.
 *
 * Logins for the listed subsystems are then checked against the server
 * instead of local `/user` accounts or PPP secrets. The shared secret
 * authenticates the router to the server. Converges by address: on a
 * server with that address the secret is always set (the router does not
 * send it back to compare), the services and a non-empty comment when they
 * differ. Its other settings stay as they are.
 *
 * @param c {Client}        an open client
 * @param address {string}  server IP address (v4 or v6, not a DNS name)
 * @param secret {string}   shared secret, write-only on the router
 * @param services {string} comma-separated subsystems: login, ppp,
 *                          hotspot, wireless, dhcp, ipsec, dot1x
 * @param comment {string}  free-text note, "" for none
 * @return {string} the id of the new or existing server
 * @throws {Error} kind "routeros" on an address that is not an IP, an
 *                 empty secret, an empty or unknown service, or when
 *                 several servers have that address
 * @example
 *   mt.addRadiusServer($c, "10.0.9.20", "a shared secret", "login,ppp", "AD");
 */
export func addRadiusServer(
    c as Client,
    address as string,
    secret as string,
    services as string,
    comment as string) as string {
    def server as string init strings.trim($address);
    ensureIpAddress($server);
    if (strings.trim($secret) == "") {
        raiseError("the RADIUS shared secret must not be empty");
    }
    def svc as string init normalizedRadiusServices($services);
    def rows as list of map of string to string init getAll($c, RADIUS_PATH);
    def existing as map of string to string init onlyRowByField(
        $rows,
        "address",
        $server,
        "RADIUS server at");
    if (len($existing) > 0) {
        def changes as map of string to string init {"secret": $secret};
        if (not sameServices(rowValue($existing, "service"), $svc)) {
            $changes["service"] = $svc;
        }
        if ($comment != "" and rowValue($existing, "comment") != $comment) {
            $changes["comment"] = $comment;
        }
        set($c, RADIUS_PATH, rowValue($existing, ".id"), $changes);
        return rowValue($existing, ".id");
    }
    def attrs as map of string to string init {
        "address": $server,
        "secret": $secret,
        "service": $svc
    };
    if ($comment != "") {
        $attrs["comment"] = $comment;
    }
    return add($c, RADIUS_PATH, $attrs);
}

/**
 * Remove a RADIUS server.
 *
 * @param c {Client}       an open client
 * @param address {string} the server's address
 * @throws {Error} kind "routeros" when no server has that address
 */
export func removeRadiusServer(c as Client, address as string) as null {
    def rows as list of map of string to string init getAll($c, RADIUS_PATH);
    def row as map of string to string init findRowByField(
        $rows,
        "address",
        strings.trim($address));
    if (len($row) == 0) {
        raiseError("no RADIUS server at \"" + $address + "\" was found");
    }
    remove($c, RADIUS_PATH, rowValue($row, ".id"));
}

/**
 * Validate and normalize a RADIUS service list.
 *
 * @param csv {string} the candidate list
 * @return {string} the normalized list
 * @throws {Error} kind "routeros" on an empty list or an unknown service
 * @internal
 */
func normalizedRadiusServices(csv as string) {
    def parts as list of string init strings.split($csv, ",");
    def out as list of string init [];
    for (def part in $parts) {
        def p as string init strings.trim($part);
        if ($p == "") {
            raiseError("the service list \"" + $csv + "\" must not contain empty entries");
        }
        if (not lists.contains(RADIUS_SERVICES, $p)) {
            raiseError("unknown RADIUS service \"" + $p + "\" - use one of: " +
                strings.join(RADIUS_SERVICES, ", "));
        }
        $out[] = $p;
    }
    if (len($out) == 0) {
        raiseError("the service list must name at least one service");
    }
    return strings.join($out, ",");
}

/**
 * Whether two comma-separated service lists name the same services, in any
 * order.
 *
 * @param a {string} one list
 * @param b {string} the other
 * @return {bool} true when they are the same set
 * @internal
 */
func sameServices(a as string, b as string) {
    return lists.sort(strings.split($a, ",")) == lists.sort(strings.split($b, ","));
}

/**
 * Fold a reply row into a RadiusServer.
 *
 * @param row {map of string to string} a "/radius/print" row
 * @return {RadiusServer} the typed server
 * @internal
 */
func radiusServerFromRow(row as map of string to string) {
    return RadiusServer{
        id: rowValue($row, ".id"),
        address: rowValue($row, "address"),
        services: rowValue($row, "service"),
        timeout: rowValue($row, "timeout"),
        disabled: rowBool($row, "disabled"),
        comment: rowValue($row, "comment")
    };
}
