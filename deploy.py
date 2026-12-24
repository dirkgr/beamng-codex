"""Install or remove just our local BeamNG user mod. Run with the game closed."""

import argparse
import os
from pathlib import Path
import secrets
import tempfile
import zipfile


SOURCE = Path(__file__).resolve().parent / "mod"
NAME = "codexdrive.zip"
KEY = "scripts/codexdrive/access.txt"
MARKER = b"codexdrive local installation v1"
TRAIN_MARKER = b"codexdrive road train companion v1"


def roadtrain(path, remove=False):
    return companion(path, "codexroadtrain", "roadtrain", TRAIN_MARKER, remove)


def cargo(path, remove=False):
    return companion(path, "codexcargo", "cargo", b"codexdrive cargo companion v1", remove)


def hay(path, remove=False):
    return companion(path, "codexhay", "hay", b"codexdrive hay companion v1", remove)


def freight(path, remove=False):
    return companion(path, "codexfreight", "freight", b"codexdrive freight companion v1", remove)


def van(path, remove=False):
    return companion(path, "codexvan", "van", b"codexdrive van companion v1", remove)


def circuit(path, remove=False):
    return companion(path, "codexcircuit", "circuit", b"codexdrive circuit companion v1", remove)


def hitch(path, remove=False):
    return companion(path, "codexhitch", "hitch", b"codexdrive hitch companion v1", remove)


def carrier(path, remove=False):
    return companion(path, "codexcarrier", "carrier", b"codexdrive carrier companion v1", remove)


def wagon(path, remove=False):
    return companion(path, "codexwagon", "wagon", b"codexdrive wagon companion v1", remove)


def seats(path, remove=False):
    return companion(path, "codexseats", "seats", b"codexdrive seats companion v1", remove)


def sprint(path, remove=False):
    return companion(path, "codexrunup", "sprint", b"codexdrive sprint companion v1", remove)


def companion(path, name, folder, marker, remove):
    target = path.with_name(name + ".zip")
    if target.is_symlink():
        raise ValueError(f"Refusing to modify symlink {target}")
    if target.exists():
        with zipfile.ZipFile(target) as archive:
            if archive.comment != marker:
                raise ValueError(f"Unrecognized archive, leaving {target} alone")
    if remove:
        target.unlink(missing_ok=True)
        return
    access_key(path)
    source = SOURCE.parent / folder
    script = f"scripts/{name}/modScript.lua"
    with tempfile.NamedTemporaryFile(dir=target.parent, delete=False) as out:
        staging = Path(out.name)
    try:
        with zipfile.ZipFile(staging, "w", zipfile.ZIP_DEFLATED) as archive:
            archive.comment = marker
            archive.write(source / script, script)
        staging.replace(target)
    finally:
        staging.unlink(missing_ok=True)


def mod_path():
    # Sandboxed Windows processes may have a redirected LOCALAPPDATA.
    default = Path.home() / "AppData/Local/BeamNG/BeamNG.drive/current"
    return Path(os.environ.get("BEAMNG_USER", default)) / "mods" / NAME


def access_key(path):
    with zipfile.ZipFile(path) as archive:
        if archive.comment != MARKER or KEY not in archive.namelist():
            raise ValueError(f"Unrecognized archive, leaving {path} alone")
        return archive.read(KEY).decode("ascii")


def deploy(path, remove=False):
    if path.is_symlink():
        raise ValueError(f"Refusing to modify symlink {path}")
    if path.exists():
        access_key(path)  # Never overwrite or remove a different mod.
    if remove:
        path.unlink(missing_ok=True)
        return
    if not path.parent.is_dir():
        raise ValueError("Cannot find the BeamNG mods folder. Check BEAMNG_USER.")
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as out:
        staging = Path(out.name)
    try:
        with zipfile.ZipFile(staging, "w", zipfile.ZIP_DEFLATED) as archive:
            archive.comment = MARKER
            for src in sorted(SOURCE.rglob("*.lua")):
                archive.write(src, src.relative_to(SOURCE).as_posix())
            archive.writestr(KEY, secrets.token_hex(32))
        staging.replace(path)
    finally:
        staging.unlink(missing_ok=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["install", "uninstall", "train-install", "train-remove",
                                           "cargo-install", "cargo-remove", "hay-install", "hay-remove",
                                           "freight-install", "freight-remove", "van-install", "van-remove",
                                           "circuit-install", "circuit-remove", "sprint-install", "sprint-remove",
                                           "seats-install", "seats-remove", "wagon-install", "wagon-remove",
                                           "carrier-install", "carrier-remove", "hitch-install", "hitch-remove"])
    args = parser.parse_args()
    target = mod_path()
    try:
        if args.action.startswith("hitch-"):
            hitch(target, args.action == "hitch-remove")
            target = target.with_name("codexhitch.zip")
        elif args.action.startswith("carrier-"):
            carrier(target, args.action == "carrier-remove")
            target = target.with_name("codexcarrier.zip")
        elif args.action.startswith("wagon-"):
            wagon(target, args.action == "wagon-remove")
            target = target.with_name("codexwagon.zip")
        elif args.action.startswith("seats-"):
            seats(target, args.action == "seats-remove")
            target = target.with_name("codexseats.zip")
        elif args.action.startswith("sprint-"):
            sprint(target, args.action == "sprint-remove")
            target = target.with_name("codexrunup.zip")
        elif args.action.startswith("circuit-"):
            circuit(target, args.action == "circuit-remove")
            target = target.with_name("codexcircuit.zip")
        elif args.action.startswith("van-"):
            van(target, args.action == "van-remove")
            target = target.with_name("codexvan.zip")
        elif args.action.startswith("freight-"):
            freight(target, args.action == "freight-remove")
            target = target.with_name("codexfreight.zip")
        elif args.action.startswith("hay-"):
            hay(target, args.action == "hay-remove")
            target = target.with_name("codexhay.zip")
        elif args.action.startswith("cargo-"):
            cargo(target, args.action == "cargo-remove")
            target = target.with_name("codexcargo.zip")
        elif args.action.startswith("train-"):
            roadtrain(target, args.action == "train-remove")
            target = target.with_name("codexroadtrain.zip")
        else:
            if args.action == "uninstall":
                hitch(target, remove=True)
                carrier(target, remove=True)
                wagon(target, remove=True)
                seats(target, remove=True)
                sprint(target, remove=True)
                circuit(target, remove=True)
                van(target, remove=True)
                freight(target, remove=True)
                hay(target, remove=True)
                cargo(target, remove=True)
                roadtrain(target, remove=True)
            deploy(target, args.action == "uninstall")
    except (OSError, ValueError, zipfile.BadZipFile) as error:
        parser.exit(1, f"{error}\n")
    print(f"{args.action} complete for {target}")
