#!/usr/bin/env python3
#
# Calamares job: install this machine as a flake in /etc/nix-config that
# follows the aviuos base on GitHub, instead of the stock job's standalone
# /etc/nixos.
#
# Calamares' earlier pages have already partitioned and mounted the target and
# collected the user's answers in globalstorage. This job turns those answers
# into machine.json, the Features page's choices into features.nix and the
# "Accounts and configuration" page's into install.json, generates the
# hardware configuration, then hands them all to aviuos-install, a
# privileged script (see hosts/installer/configuration.nix) which lays out
# the flake (from the template, or an existing repository) and runs
# nixos-install --flake.
#
# Helpers are borrowed from the stock nixos job shipped alongside this one
# (btrfs subvolume fix, nix progress parsing, proxy passthrough), so they keep
# up with upstream instead of being copied here.

import importlib.util
import json
import math
import os
import re
import subprocess
import tempfile
import time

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

# The install's share of the bar, between START and END, comes from two
# signals so it keeps moving and never sits near the end: Nix's own progress
# (counted in store paths, which races ahead because most paths are copied
# from the disc in moments, then waits on a few slow builds) for up to
# NIX_SHARE of it, and time for up to TIME_SHARE, rising quickly at first and
# more slowly as a typical install (TYPICAL_SECONDS) goes by. Together they
# stop short of the end until the install really finishes.
NIX_SHARE = 0.6
TIME_SHARE = 0.35
TYPICAL_SECONDS = 600


def blended_progress(nix_fraction, elapsed):
    """Fraction of the install done, for the bar: never 1 before the end."""
    by_time = 1 - math.exp(-elapsed / TYPICAL_SECONDS)
    return NIX_SHARE * nix_fraction + TIME_SHARE * by_time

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


EMAIL = re.compile(r"^[A-Za-z0-9._%+'-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$")


def sign_in(gs):
    """The account asked for on the Users page (aviuos.installer.signIn),
    lower-cased, or "" when it wasn't asked or isn't an email address."""
    email = (gs.value("aviuos_signin") or "").strip().lower()
    return email if EMAIL.match(email) else ""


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
        "signIn": sign_in(gs),
        "stateVersion": ".".join(version.split(".")[:2])[:5],
    }


GITHUB_REPO = re.compile(
    r"^(?:github:|https://github\.com/|git@github\.com:)?([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+?)(?:\.git)?/?$")
OTHER_REPO = re.compile(r"^(?:https://|ssh://|git@)[A-Za-z0-9._~:/@%+-]+$")
HOST_NAME = re.compile(r"^[A-Za-z0-9][A-Za-z0-9-]{0,62}$")
GITHUB_USER = re.compile(r"^[A-Za-z0-9](?:[A-Za-z0-9-]{0,37}[A-Za-z0-9])?$")


def install_settings(gs, hostname):
    """The "Accounts and configuration" page's answers, checked, for
    aviuos-install's install.json. Returns (settings, error)."""
    github = (gs.value("aviuos_github") or "").strip()
    if github and not GITHUB_USER.match(github):
        return None, "\"{}\" isn't a GitHub username.".format(github)

    settings = {"github": github, "repo": "", "private": False, "hostMode": "new", "host": hostname}
    if gs.value("aviuos_repo_mode") != "existing":
        return settings, None

    url = (gs.value("aviuos_repo_url") or "").strip()
    private = gs.value("aviuos_repo_private") is True
    host = (gs.value("aviuos_host_name") or "").strip()
    gh = GITHUB_REPO.match(url)
    if gh:
        owner, name = gh.groups()
        url = ("git@github.com:{}/{}.git" if private else "https://github.com/{}/{}.git").format(owner, name)
    elif not OTHER_REPO.match(url):
        return None, "\"{}\" isn't a repository address (github:owner/repo, https://…, or git@host:path).".format(url)
    if not HOST_NAME.match(host):
        return None, "\"{}\" isn't a valid host name.".format(host)

    settings.update(repo=url, private=private, host=host,
                    hostMode="existing" if gs.value("aviuos_host_mode") == "existing" else "new")
    return settings, None


def run():
    global status
    gs = libcalamares.globalstorage
    root = gs.value("rootMountPoint")
    libcalamares.job.setprogress(0.01)

    if not gs.value("username"):
        return ("No user account", "The users page did not record a username.")

    machine = machine_settings(gs)
    settings, problem = install_settings(gs, machine["hostname"])
    if problem:
        return ("Accounts and configuration", problem)
    machine["hostname"] = settings["host"]
    # With an existing repository it decides what's installed; a new host in
    # it starts with the base's defaults.
    if settings["repo"]:
        features = features_nix({}, {})
    else:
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
    settings_file = os.path.join(workdir, "install.json")
    with open(machine_file, "w") as f:
        json.dump(machine, f, indent=2)
        f.write("\n")
    with open(hardware_file, "w") as f:
        f.write(hardware)
    with open(features_file, "w") as f:
        f.write(features)
    with open(settings_file, "w") as f:
        json.dump(settings, f, indent=2)

    status = "Installing (usually 5 to 15 minutes)"
    libcalamares.job.setprogress(INSTALL_PROGRESS_START)

    cmd = ["pkexec"] + stock.generateProxyStrings() + [
        AVIUOS_INSTALL, root, machine_file, hardware_file, features_file, settings_file,
    ]
    progress = stock.NixProgress()
    output = ""
    started = time.monotonic()
    shown = 0.0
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
            # Never backwards.
            shown = max(shown, blended_progress(progress.fraction, time.monotonic() - started))
            libcalamares.job.setprogress(
                INSTALL_PROGRESS_START + shown * (INSTALL_PROGRESS_END - INSTALL_PROGRESS_START)
            )
        if proc.wait() != 0:
            return ("Installation failed", output[-8000:])
    except Exception as e:
        return ("Installation failed", "{}\n\n{}".format(e, output[-8000:]))

    libcalamares.job.setprogress(INSTALL_PROGRESS_END)
    return None
