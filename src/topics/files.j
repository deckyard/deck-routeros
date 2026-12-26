# SPDX-License-Identifier: LGPL-3.0-only
# SPDX-FileCopyrightText: Copyright (C) 2026 mplx <mplx@jennifer-lang.dev>
# pragma-jennifer-version: >=0.31.0

# routeros - files and backups.
# Spliced into routeros.j via include - not a standalone module.

/** RouterOS API path of the file list. */
export def const FILE_PATH as string init "/file";

/**
 * One file on the router's storage.
 *
 * @field name {string}         file name (with extension, e.g. "nightly.backup")
 * @field kind {string}         file type as reported ("backup", ".txt file", "directory", ...)
 * @field size {int}         size in bytes
 * @field creationTime {string} when it was created, as reported
 */
export def struct RouterFile {
    name as string,
    kind as string,
    size as int,
    creationTime as string
};

/**
 * List the files on the router.
 *
 * Only the four listed properties travel, not the contents RouterOS
 * attaches to small files.
 *
 * @param c {Client} an open client
 * @return {list of RouterFile} all files and directories
 */
export func files(c as Client) as list of RouterFile {
    def rows as list of map of string to string init apiPrintSelect(
        $c,
        FILE_PATH,
        ["name", "type", "size", "creation-time"],
        []);
    def out as list of RouterFile init [];
    for (def row in $rows) {
        $out[] = fileFromRow($row);
    }
    return $out;
}

# The password of a `BackupOptions` that sets none. No real password holds a
# NUL, so an empty one (an unset variable) is told apart and refused.
def const NO_PASSWORD as string init "\u0000";

/**
 * Options of `saveBackup`.
 *
 * @field password {string} encryption password, needed again to restore;
 *        left out, the backup is not encrypted; "" is refused
 */
export def struct BackupOptions {
    password as string init NO_PASSWORD
};

/**
 * Save a full configuration backup, encrypted when a password is given.
 *
 * Writes `<name>.backup` to the router's storage and checks that it
 * exists before returning. The backup holds the whole configuration,
 * password hashes and keys included: set `opts.password` for anything
 * that leaves the router. Restoring (`/system backup load`) is not
 * wrapped; it reboots into a possibly different identity.
 *
 * @param c {Client}    an open client
 * @param name {string} backup name without extension (e.g. "nightly")
 * @param opts? {BackupOptions} the encryption password; left out, the
 *        backup is not encrypted
 * @throws {Error} kind "routeros" on a bad name, an empty password, or
 *                 when the file did not appear (e.g. storage full)
 * @example
 *   mt.saveBackup($c, "nightly", mt.BackupOptions{password: "a strong password"});
 */
export func saveBackup(c as Client, name as string, opts? as BackupOptions) as null {
    ensureName($name, "backup");
    def attrs as map of string to string init {"name": $name};
    if ($opts.password != NO_PASSWORD) {
        ensureBackupPassword($opts.password);
        $attrs["password"] = $opts.password;
    }
    apiRun($c, "/system/backup/save", $attrs);
    ensureBackupExists($c, $name);
}

/**
 * `saveBackup` with a password.
 *
 * @param c {Client}        an open client
 * @param name {string}     backup name without extension
 * @param password {string} encryption password
 * @throws {Error} as `saveBackup`, kind "routeros" also on an empty password
 * @deprecated use `saveBackup`; removed in 0.10.0
 */
export func saveBackupWith(c as Client, name as string, password as string) as null {
    ensureBackupPassword($password);
    saveBackup($c, $name, BackupOptions{password: $password});
}

/**
 * Refuse a backup password that is empty or only spaces.
 *
 * @param password {string} the candidate
 * @throws {Error} kind "routeros" when it is
 * @internal
 */
func ensureBackupPassword(password as string) {
    if (strings.trim($password) == "") {
        raiseError("the backup password must not be empty - leave it out for an unencrypted " +
            "backup");
    }
}

/**
 * Read a small text file's contents.
 *
 * RouterOS exposes the contents of small files (a few KB) only, enough
 * for scripts, notes and PEMs; it is not a download mechanism.
 *
 * @param c {Client}    an open client
 * @param name {string} the file name (with extension)
 * @return {string} the contents ("" when the file is too large to expose)
 * @throws {Error} kind "routeros" when no such file exists
 */
export func readFileText(c as Client, name as string) as string {
    def row as map of string to string init fileRow($c, $name, []);
    if (len($row) == 0) {
        raiseError("the file \"" + $name + "\" was not found on the router");
    }
    return rowValue($row, "contents");
}

/**
 * Create or overwrite a small text file on the router (RouterOS v7).
 *
 * `importCertificatePem` uses it to transfer PEMs.
 *
 * @param c {Client}        an open client
 * @param name {string}     the file name (with extension)
 * @param contents {string} the text to write
 * @throws {Error} kind "routeros" on a bad name
 */
export func writeFileText(c as Client, name as string, contents as string) as null {
    ensureName($name, "file");
    def existing as map of string to string init fileRow($c, $name, [".id", "name"]);
    if (len($existing) > 0) {
        set($c, FILE_PATH, rowValue($existing, ".id"), {"contents": $contents});
    } else {
        add($c, FILE_PATH, {"name": $name, "contents": $contents});
    }
}

/**
 * Delete a file from the router's storage.
 *
 * @param c {Client}    an open client
 * @param name {string} the file name (with extension)
 * @throws {Error} kind "routeros" when no such file exists
 */
export func removeFile(c as Client, name as string) as null {
    if (not removeFileIfPresent($c, $name)) {
        raiseError("the file \"" + $name + "\" was not found on the router");
    }
}

/**
 * Delete a file when it exists.
 *
 * @param c {Client}    an open client
 * @param name {string} the file name (with extension)
 * @return {bool} true when a file was removed
 * @internal
 */
func removeFileIfPresent(c as Client, name as string) {
    def row as map of string to string init fileRow($c, $name, [".id", "name"]);
    if (len($row) == 0) {
        return false;
    }
    remove($c, FILE_PATH, rowValue($row, ".id"));
    return true;
}

/**
 * Read one file's row, filtered on the router by name.
 *
 * @param c {Client}    an open client
 * @param name {string} the file name
 * @param props {list of string} the properties to read, [] for all
 * @return {map of string to string} the row, or an empty map
 * @internal
 */
func fileRow(c as Client, name as string, props as list of string) {
    def none as map of string to string init {};
    if ($name == "") {
        return $none;
    }
    def rows as list of map of string to string init apiPrintSelect(
        $c,
        FILE_PATH,
        $props,
        ["?name=" + $name]);
    return findRowByField($rows, "name", $name);
}

/**
 * Verify a named backup file exists, or raise.
 *
 * @param c {Client}    an open client
 * @param name {string} the backup name without extension
 * @throws {Error} kind "routeros" when `<name>.backup` is missing
 * @internal
 */
func ensureBackupExists(c as Client, name as string) {
    def row as map of string to string init fileRow($c, $name + ".backup", [".id", "name"]);
    if (len($row) == 0) {
        raiseError("the backup \"" + $name + ".backup\" did not appear - check free storage");
    }
}

/**
 * Fold a reply row into a RouterFile.
 *
 * @param row {map of string to string} a "/file/print" row
 * @return {RouterFile} the typed file
 * @internal
 */
func fileFromRow(row as map of string to string) {
    return RouterFile{
        name: rowValue($row, "name"),
        kind: rowValue($row, "type"),
        size: rowInt($row, "size"),
        creationTime: rowValue($row, "creation-time")
    };
}
