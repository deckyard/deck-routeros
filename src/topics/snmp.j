# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.29.0

# routeros - SNMP: plug the router into your monitoring.
# Spliced into routeros.j via include - not a standalone module.

/** RouterOS API path of the SNMP settings menu. */
export def const SNMP_PATH as string init "/snmp";

/** RouterOS API path of the SNMP community list. */
export def const SNMP_COMMUNITY_PATH as string init "/snmp/community";

/**
 * The SNMP agent settings.
 *
 * @field enabled {bool}  true when the agent answers queries
 * @field contact {string}  contact string shown by monitoring systems
 * @field location {string} location string shown by monitoring systems
 */
export def struct SnmpSettings {
    enabled as bool,
    contact as string,
    location as string
};

/**
 * One SNMP community: a shared string that grants access.
 *
 * @field id {string}          internal RouterOS id
 * @field name {string}        community string; works as a password
 * @field addresses {string}   networks allowed to query, "" for anywhere
 * @field readAccess {bool}  true when reading is allowed
 * @field writeAccess {bool} true when writing is allowed
 * @field disabled {bool}    true when switched off
 */
export def struct SnmpCommunity {
    id as string,
    name as string,
    addresses as string,
    readAccess as bool,
    writeAccess as bool,
    disabled as bool
};

/**
 * Read the SNMP agent settings.
 *
 * @param c {Client} an open client
 * @return {SnmpSettings} the agent state
 */
export func snmpSettings(c as Client) as SnmpSettings {
    return snmpFromRow(singleRow($c, SNMP_PATH));
}

/**
 * List the SNMP communities.
 *
 * @param c {Client} an open client
 * @return {list of SnmpCommunity} all communities, including the default
 *         "public" when it exists
 */
export func snmpCommunities(c as Client) as list of SnmpCommunity {
    def rows as list of map of string to string init getAll($c, SNMP_COMMUNITY_PATH);
    def out as list of SnmpCommunity init [];
    for (def row in $rows) {
        $out[] = snmpCommunityFromRow($row);
    }
    return $out;
}

/**
 * Create or update a read-only community and switch the SNMP agent on.
 *
 * Write access is always off. SNMP v2c sends the community string in
 * cleartext: pick a non-obvious name, restrict the sources, and disable
 * the default "public" community (generic `disable` on
 * `SNMP_COMMUNITY_PATH`). Idempotent. Verbose logging shows the
 * community as `<redacted>`.
 *
 * @param c {Client}         an open client
 * @param community {string} community string the monitoring system uses
 * @param addresses {string} allowed sources, comma-separated IPs or CIDRs;
 *                           "" allows any source (sent as
 *                           "0.0.0.0/0,::/0")
 * @return {string} the RouterOS id of the community
 * @throws {Error} kind "routeros" on an empty or spaced community name, or an
 *                 address list with an empty or unparseable entry
 * @example
 *   mt.enableSnmp($c, "mon4711", "10.0.9.0/24");
 *   mt.setSnmpInfo($c, "noc@example.org", "rack 3, office Berlin");
 */
export func enableSnmp(c as Client, community as string, addresses as string) as string {
    ensureName($community, "SNMP community");
    def attrs as map of string to string init {
        "addresses": snmpAllowedAddresses($addresses),
        "read-access": "yes",
        "write-access": "no"
    };
    def id as string init idByName($c, SNMP_COMMUNITY_PATH, $community);
    if ($id == "") {
        $attrs["name"] = $community;
        $id = add($c, SNMP_COMMUNITY_PATH, $attrs);
    } else {
        set($c, SNMP_COMMUNITY_PATH, $id, $attrs);
    }
    apiRun($c, SNMP_PATH + "/set", {"enabled": "yes"});
    return $id;
}

/**
 * Set the contact and location strings monitoring systems display.
 *
 * @param c {Client}        an open client
 * @param contact {string}  whom to contact (e.g. "noc@example.org")
 * @param location {string} where the router is (e.g. "rack 3, office Berlin")
 */
export func setSnmpInfo(c as Client, contact as string, location as string) as null {
    apiRun($c, SNMP_PATH + "/set", {"contact": $contact, "location": $location});
}

/**
 * Switch the SNMP agent off.
 *
 * @param c {Client} an open client
 */
export func disableSnmp(c as Client) as null {
    apiRun($c, SNMP_PATH + "/set", {"enabled": "no"});
}

/**
 * The community's `addresses` value for an allowed-sources argument.
 *
 * "" means any source, written out as both families: RouterOS reads an
 * empty list differently across versions, so it is never sent.
 *
 * @param addresses {string} comma-separated IPs or CIDRs, "" for any
 * @return {string} the normalized list
 * @throws {Error} kind "routeros" on an empty or unparseable entry
 * @internal
 */
func snmpAllowedAddresses(addresses as string) {
    if (strings.trim($addresses) == "") {
        return "0.0.0.0/0,::/0";
    }
    return normalizedUserAddress($addresses);
}

/**
 * Fold a reply row into the SnmpSettings.
 *
 * @param row {map of string to string} the "/snmp/print" row
 * @return {SnmpSettings} the typed settings
 * @internal
 */
func snmpFromRow(row as map of string to string) {
    return SnmpSettings{
        enabled: rowBool($row, "enabled"),
        contact: rowValue($row, "contact"),
        location: rowValue($row, "location")
    };
}

/**
 * Fold a reply row into a SnmpCommunity.
 *
 * @param row {map of string to string} a "/snmp/community/print" row
 * @return {SnmpCommunity} the typed community
 * @internal
 */
func snmpCommunityFromRow(row as map of string to string) {
    return SnmpCommunity{
        id: rowValue($row, ".id"),
        name: rowValue($row, "name"),
        addresses: rowValue($row, "addresses"),
        readAccess: rowBool($row, "read-access"),
        writeAccess: rowBool($row, "write-access"),
        disabled: rowBool($row, "disabled")
    };
}
