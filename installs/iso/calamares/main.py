#!/usr/bin/env python3
#
# Calamares job: install this machine as a flake in /etc/nix-config that
# follows the aviuos base on GitHub, instead of the stock job's standalone
# /etc/nixos.
#
# Calamares' earlier pages have already partitioned and mounted the target and
# collected the user's answers in globalstorage. This job turns those answers
# into machine.json and the Features page's choices into features.nix,
# generates the hardware configuration, then hands all three (and the base
# repo from the "Base configuration" page) to aviuos-install, a privileged
# script (see hosts/installer/configuration.nix) which lays out the flake
# and runs nixos-install --flake.
#
# Helpers are borrowed from the stock nixos job shipped alongside this one
# (btrfs subvolume fix, nix progress parsing, proxy passthrough), so they keep
# up with upstream instead of being copied here.

import importlib.util
import json
import os
import re
import subprocess
import tempfile

import libcalamares

# Replaced at build time with the store path of the install script.
AVIUOS_INSTALL = "@aviuosInstall@"

_spec = importlib.util.spec_from_file_location(
    "nixos_stock",
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "nixos", "main.py"),
)
stock = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(stock)

INSTALL_PROGRESS_START = 0.1
INSTALL_PROGRESS_END = 1.0

# Console keymaps for layouts whose name differs from the X11 one.
CONSOLE_KEYMAPS = {"gb": "uk"}

status = "Configuring NixOS"


def pretty_name():
    return "Installing aviuos NixOS"


def pretty_status_message():
    return status


def page_answers(gs, key, valid):
    """One of the "Features" page's answers from globalstorage, as
    {option path under aviuos: value}: aviuos_features holds booleans
    ({"graphics.nvidia": True}), aviuos_choices names
    ({"features.browsers.selected": "firefox"}) or times
    ({"autoUpdate.time": "04:00"}). Anything malformed is
    dropped rather than written into the machine's config."""
    try:
        raw = json.loads(gs.value(key) or "{}")
    except ValueError:
        return {}
    if not isinstance(raw, dict):
        return {}
    return {
        k: v for k, v in raw.items()
        if isinstance(k, str) and valid(v)
        and all(part.isidentifier() for part in k.split("."))
    }


def is_bool(v):
    return isinstance(v, bool)


def is_name(v):
    """A choice: a name ("firefox") or a time of day ("04:00")."""
    return isinstance(v, str) and (
        v.isidentifier() or re.fullmatch(r"([01][0-9]|2[0-3]):[0-5][0-9]", v) is not None)


NIX_KEYWORDS = {"assert", "else", "if", "in", "inherit", "let", "or", "rec", "then", "with"}


def features_nix(features, choices):
    """The Features page's answers as Nix: hosts/<hostname>/features.nix,
    every option the page showed set explicitly, so they can be read and
    changed in the machine's config like anything else. Keys are dotted
    identifiers and values booleans, names or times (see page_answers), so
    nothing here can produce broken Nix."""
    def attr(path):
        return ".".join('"{}"'.format(p) if p in NIX_KEYWORDS else p for p in path.split("."))

    def value(v):
        return ("true" if v else "false") if isinstance(v, bool) else json.dumps(v)

    settings = {"{}.enable".format(k): v for k, v in features.items()}
    settings.update(choices)
    modules = sorted(k for k in settings if not k.startswith("features."))
    apps = sorted(k for k in settings if k.startswith("features."))

    lines = [
        "# What was chosen on the installer's Features page. Every option the",
        "# page showed is set here, so the base's defaults can't change them;",
        "# anything added to the base later follows its defaults. Change a line",
        "# and run `rebuild` to apply it.",
        "{",
        "  aviuos = {",
    ]
    for group in (modules, apps):
        if group and lines[-1] != "  aviuos = {":
            lines.append("")
        lines += ["    {} = {};".format(attr(k), value(settings[k])) for k in group]
    lines += ["  };", "}", ""]
    return "\n".join(lines)


def machine_settings(gs):
    """The installer's answers, as written to installs/<hostname>/machine.json."""
    bootloader = gs.value("bootLoader")
    layout = gs.value("keyboardLayout") or "gb"

    locale = "en_GB.UTF-8"
    locale_conf = gs.value("localeConf")
    if locale_conf is not None and locale_conf.get("LANG"):
        locale = locale_conf["LANG"].split("/")[0]

    timezone = "Europe/London"
    if gs.value("locationRegion") and gs.value("locationZone"):
        timezone = "{}/{}".format(gs.value("locationRegion"), gs.value("locationZone"))

    console = gs.value("keyboardVConsoleKeymap")
    console = console.strip() if console else CONSOLE_KEYMAPS.get(layout, layout)

    # Encrypted swap: nixos-generate-config misses it, so the host config adds
    # it to the initrd from this list.
    encrypted_swap = [
        {"name": p["luksMapperName"], "uuid": p["uuid"]}
        for p in gs.value("partitions")
        if p.get("claimed") is True
        and p.get("fsName") in ("luks", "luks2")
        and p.get("device") is not None
        and p.get("fs") == "linuxswap"
    ]

    version = subprocess.getoutput("nixos-version")

    return {
        "hostname": gs.value("hostname") or "nixos",
        "username": gs.value("username"),
        "fullname": gs.value("fullname") or gs.value("username"),
        "timezone": timezone,
        "locale": locale,
        "keyboardLayout": layout,
        "keyboardVariant": gs.value("keyboardVariant") or "",
        "consoleKeyMap": console,
        "firmware": "efi" if gs.value("firmwareType") == "efi" else "bios",
        "bootDevice": "nodev" if bootloader is None else bootloader["installPath"],
        "encryptedSwap": encrypted_swap,
        "stateVersion": ".".join(version.split(".")[:2])[:5],
    }


def run():
    global status
    gs = libcalamares.globalstorage
    root = gs.value("rootMountPoint")
    libcalamares.job.setprogress(0.01)

    if not gs.value("username"):
        return ("No user account", "The users page did not record a username.")

    machine = machine_settings(gs)
    features = features_nix(
        page_answers(gs, "aviuos_features", is_bool),
        page_answers(gs, "aviuos_choices", is_name),
    )

    status = "Detecting hardware"
    libcalamares.job.setprogress(0.05)
    try:
        hardware = subprocess.check_output(
            ["pkexec", "nixos-generate-config", "--root", root, "--show-hardware-config"],
            stderr=subprocess.PIPE,
        ).decode("utf8")
    except subprocess.CalledProcessError as e:
        return ("nixos-generate-config failed", e.stderr.decode("utf8"))
    hardware = stock.fix_btrfs_subvolumes(hardware, gs.value("partitions"))

    workdir = tempfile.mkdtemp(prefix="aviuos-install-")
    machine_file = os.path.join(workdir, "machine.json")
    hardware_file = os.path.join(workdir, "hardware-configuration.nix")
    features_file = os.path.join(workdir, "features.nix")
    with open(machine_file, "w") as f:
        json.dump(machine, f, indent=2)
        f.write("\n")
    with open(hardware_file, "w") as f:
        f.write(hardware)
    with open(features_file, "w") as f:
        f.write(features)

    status = "Installing NixOS"
    libcalamares.job.setprogress(INSTALL_PROGRESS_START)

    # From the "Base configuration" page; empty means the default.
    base_repo = gs.value("aviuos_base_repo") or ""

    cmd = ["pkexec"] + stock.generateProxyStrings() + [
        AVIUOS_INSTALL, root, machine_file, hardware_file, features_file, base_repo,
    ]
    progress = stock.NixProgress()
    output = ""
    try:
        proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        for raw in proc.stdout:
            line = raw.decode("utf-8", errors="replace")
            was_json = progress.handle(line)
            if not was_json:
                output += line
                libcalamares.utils.debug("aviuos-install: {}".format(line.rstrip()))
            for log_line in progress.log_messages:
                output += log_line + "\n"
                libcalamares.utils.debug("nixos-install: {}".format(log_line))
            progress.log_messages.clear()
            libcalamares.job.setprogress(
                INSTALL_PROGRESS_START
                + progress.fraction * (INSTALL_PROGRESS_END - INSTALL_PROGRESS_START)
            )
        if proc.wait() != 0:
            return ("Installation failed", output[-8000:])
    except Exception as e:
        return ("Installation failed", "{}\n\n{}".format(e, output[-8000:]))

    libcalamares.job.setprogress(INSTALL_PROGRESS_END)
    return None
