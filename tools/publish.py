#!/usr/bin/env python3
"""Puts a finished build on the `download` branch, where the launcher looks.

New version of the game (its number comes from project.godot):
    tools/publish.py --game build/SpaceCommander.exe --note "What's new" --note "More" --push
New version of the launcher (its number comes from launcher/app.go; build it first):
    tools/publish.py --launcher build/SpaceCommanderLauncher.exe --push

Without --push it does everything but the upload, and says so.
Notes are shown in the launcher: up to four short lines in a player's words.
Never force-push that branch: version.json links to files by commit.
"""
import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = "https://raw.githubusercontent.com/Arlati74/space-commander/"
PAGE = "https://github.com/Arlati74/space-commander/"
ZIP, EXE = "SpaceCommander.zip", "SpaceCommander.exe"
LAUNCHER = "SpaceCommanderLauncher.exe"
HISTORY = 30  # earlier versions whose notes the launcher shows
LIMIT = 100_000_000  # GitHub refuses files over 100 MB

README = """# Space Commander for Windows

**[Download the launcher]({page}raw/download/{launcher})** and run it. It installs the game, keeps it up to date and starts it.

Windows may warn that the launcher is not signed: choose *More info*, then *Run anyway*.

Without the launcher: [{zip}]({page}raw/download/{zip}) holds only the game, version {version}. Unzip it and run `{exe}`.

The source code is on the [main branch]({page}tree/main).
"""


def run(*args, data=None, cwd=None):
    return subprocess.run(args, input=data, cwd=cwd, check=True, stdout=subprocess.PIPE).stdout


def read(path):
    with open(path, "rb") as f:
        return f.read()


def entry(version, commit, name, data):
    return {"version": version, "url": f"{RAW}{commit}/{name}", "size": len(data),
            "sha256": hashlib.sha256(data).hexdigest()}


def number(version):
    parts = [int(n) for n in version.split(".")]
    while parts and parts[-1] == 0:
        parts.pop()
    return parts


def main():
    ask = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ask.add_argument("--game", help=f"{EXE}, or a zip that holds it")
    ask.add_argument("--launcher", help=LAUNCHER)
    ask.add_argument("--note", action="append", default=[], help="a line for What's new; repeat for more")
    ask.add_argument("--history", help="a JSON file with version and notes of earlier versions, newest first, to replace the ones there")
    ask.add_argument("--push", action="store_true")
    ask.add_argument("--remote", help="another repository, for tests")
    want = ask.parse_args()
    if not (want.game or want.launcher):
        ask.error("nothing to publish: give --game, --launcher or both")
    if want.game and not 1 <= len(want.note) <= 4:
        ask.error("give the game one to four --note lines")
    remote = want.remote or run("git", "remote", "get-url", "origin", cwd=ROOT).decode().strip()

    with tempfile.TemporaryDirectory() as work:
        repo = os.path.join(work, "repo")
        # Only the list of files is needed, not the old builds
        run("git", "clone", "--quiet", "--depth", "1", "--filter=blob:none", "--no-checkout",
            "--branch", "download", remote, repo)
        git = lambda *args, data=None: run("git", *args, data=data, cwd=repo).decode().strip()
        git("read-tree", "HEAD")
        names = git("ls-files").split("\n")
        known = json.loads(git("show", "HEAD:version.json")) if "version.json" in names else {}

        def put(name, data):
            blob = git("hash-object", "-w", "--stdin", data=data)
            git("update-index", "--add", "--cacheinfo", f"100644,{blob},{name}")

        def commit(message):
            made = git("-c", "user.name=Claude", "-c", "user.email=noreply@anthropic.com",
                       "commit-tree", git("write-tree"), "-p", "HEAD", "-m", message)
            git("update-ref", "HEAD", made)
            return made

        new = {}
        if want.game:
            version = re.search(r'^config/version="([\d.]+)"', read(f"{ROOT}/project.godot").decode(), re.M)[1]
            if known and number(version) < number(known["version"]):
                sys.exit(f"{version} is older than the published {known['version']}: launchers would ignore it")
            path = want.game
            if not path.endswith(".zip"):
                path = os.path.join(work, ZIP)
                with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
                    z.write(want.game, EXE)
            with zipfile.ZipFile(path) as z:
                if EXE not in z.namelist() or z.testzip():
                    sys.exit(f"{path} has no {EXE} in it, or is damaged")
            new[ZIP] = (version, read(path))
        if want.launcher:
            data = read(want.launcher)
            mark = re.search(rb"SPACE-COMMANDER-LAUNCHER=([\d.]+);", data)
            source = re.search(r'^const version = "([\d.]+)"', read(f"{ROOT}/launcher/app.go").decode(), re.M)[1]
            if not mark or mark[1].decode() != source:
                sys.exit(f"this launcher was not built from the current source ({source}): run launcher/build.sh")
            old = known.get("launcher")
            if old and number(source) <= number(old["version"]):
                sys.exit(f"launcher {source} is already out: raise `version` in launcher/app.go and build again")
            new[LAUNCHER] = (source, data)
        for name, (_, data) in new.items():
            if len(data) >= LIMIT:
                sys.exit(f"{name} is {len(data) / 1e6:.0f} MB, and GitHub takes less than 100 MB")
            put(name, data)
        if not known and ZIP not in new:
            sys.exit("the first time, publish the game too")

        # The files first, so that version.json can name their commit
        title = " and ".join(("Space Commander " if name == ZIP else "Launcher ") + version
                             for name, (version, _) in new.items())
        files = commit(f"{title} for Windows")
        if ZIP in new:
            # What was new before stays readable in the launcher
            history = known.get("history", [])
            if known and known["version"] != new[ZIP][0]:
                history = [{"version": known["version"], "notes": known["notes"]}] + history
            known = {**entry(new[ZIP][0], files, ZIP, new[ZIP][1]), "notes": want.note,
                     "launcher": known.get("launcher"), "history": history[:HISTORY]}
        if want.history:
            known["history"] = json.loads(read(want.history))[:HISTORY]
        if LAUNCHER in new:
            known["launcher"] = entry(new[LAUNCHER][0], files, LAUNCHER, new[LAUNCHER][1])
        put("version.json", (json.dumps(known, indent=2, ensure_ascii=False) + "\n").encode())
        put("README.md", README.format(page=PAGE, launcher=LAUNCHER, zip=ZIP, exe=EXE, version=known["version"]).encode())
        commit(f"Offer {title} in the launcher")
        print(git("show", "HEAD:version.json"))
        if want.push:
            git("push", "--quiet", "origin", "HEAD:refs/heads/download")
            print(f"Published {title}. Launchers see it within about five minutes.")
        else:
            print(f"{title} is ready, but NOT uploaded: add --push to publish it.")


if __name__ == "__main__":
    main()
