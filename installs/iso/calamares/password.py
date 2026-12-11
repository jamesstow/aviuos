#!/usr/bin/env python3
#
# aviuos: the user's password from Azure Key Vault (aviuos.installer
# passwordFromKeyVault). The Users page signs in and fetches a password hash
# into globalstorage (aviuos_password_hash), and sets a random password so
# Calamares' own users job has one to write; this job runs after that one
# and puts the hash in the new system's /etc/shadow in its place. Without a
# fetched hash it does nothing.

import os
import re

import libcalamares

# crypt(5) hashes: yescrypt, gost-yescrypt, scrypt, bcrypt, sha512, sha256.
HASH = re.compile(r"^\$(y|gy|7|2[aby]|6|5)\$[./A-Za-z0-9$]{8,}$")


def pretty_name():
    return "Setting the administrator password"


def run():
    gs = libcalamares.globalstorage
    hashed = (gs.value("aviuos_password_hash") or "").strip()
    if not hashed:
        return None
    if not HASH.match(hashed):
        return ("Administrator password",
                "What Key Vault returned isn't a password hash. Check the secret holds the output of "
                "`mkpasswd -m yescrypt`.")

    user = gs.value("username")
    shadow = os.path.join(gs.value("rootMountPoint"), "etc/shadow")
    with open(shadow) as f:
        lines = f.read().splitlines(True)

    found = False
    for i, line in enumerate(lines):
        fields = line.rstrip("\n").split(":")
        if fields[0] == user and len(fields) > 1:
            fields[1] = hashed
            lines[i] = ":".join(fields) + "\n"
            found = True
    if not found:
        return ("Administrator password", "The new system has no account {}.".format(user))

    st = os.stat(shadow)
    tmp = shadow + ".aviuos"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        f.writelines(lines)
    os.chown(tmp, st.st_uid, st.st_gid)
    os.chmod(tmp, st.st_mode & 0o7777)
    os.replace(tmp, shadow)
    return None
