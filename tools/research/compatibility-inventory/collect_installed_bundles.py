#!/usr/bin/env python3
"""Copy only executable images from selected installed app bundles over SSH."""
import argparse
import json
import plistlib
import subprocess
import tarfile
from pathlib import Path, PurePosixPath

from bundle_inventory import scan

APP_ROOT = "/var/containers/Bundle/Application"


def ssh(host, *args, stdout=subprocess.PIPE):
    return subprocess.run(["ssh", host, *args], check=True, stdout=stdout, stderr=subprocess.PIPE)


def safe_extract(stream, destination):
    destination = destination.resolve()
    with tarfile.open(fileobj=stream, mode="r|") as archive:
        for member in archive:
            path = PurePosixPath(member.name)
            if path.is_absolute() or ".." in path.parts or not member.isfile():
                continue
            target = (destination / Path(*path.parts)).resolve()
            if target != destination and destination not in target.parents:
                raise ValueError(f"archive path escaped destination: {member.name}")
            target.parent.mkdir(parents=True, exist_ok=True)
            source = archive.extractfile(member)
            if source is None:
                continue
            with source, target.open("wb") as output:
                while chunk := source.read(1024 * 1024):
                    output.write(chunk)


def remote_text(host, *args):
    return ssh(host, *args).stdout.decode("utf-8", errors="replace")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--host", default="ipad")
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--bundle-id", action="append", required=True,
                        help="Installed app bundle ID; may be supplied more than once")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)

    roots = remote_text(args.host, "find", APP_ROOT, "-mindepth", "2", "-maxdepth", "2", "-type", "d", "-name", "*.app", "-print").splitlines()
    available = {}
    for root in roots:
        raw_plist = ssh(args.host, "cat", f"{root}/Info.plist").stdout
        try:
            info = plistlib.loads(raw_plist)
        except Exception:
            continue
        bundle_id = info.get("CFBundleIdentifier")
        if bundle_id:
            available[bundle_id] = (root, raw_plist, info)

    missing = sorted(set(args.bundle_id) - set(available))
    if missing:
        raise SystemExit("not installed: " + ", ".join(missing))

    for bundle_id in args.bundle_id:
        remote_root, raw_plist, info = available[bundle_id]
        label = f"{bundle_id}-{info.get('CFBundleShortVersionString', 'unknown')}-{info.get('CFBundleVersion', 'unknown')}"
        destination = args.output / f"{label}.app"
        destination.mkdir(parents=True, exist_ok=False)
        (destination / "Info.plist").write_bytes(raw_plist)

        listing = remote_text(args.host, "find", remote_root, "-type", "f", "\\(", "-perm", "-111", "-o", "-name", "'*.dylib'", "\\)", "-print")
        remote_files = sorted({line for line in listing.splitlines() if line.startswith(remote_root + "/")})
        executable = info.get("CFBundleExecutable")
        if isinstance(executable, str) and executable and "/" not in executable:
            remote_files.append(remote_root + "/" + executable)
            remote_files = sorted(set(remote_files))
        relative_files = [str(PurePosixPath(path).relative_to(PurePosixPath(remote_root))) for path in remote_files]
        command = ["tar", "-C", remote_root, "-cf", "-", *relative_files]
        remote = subprocess.Popen(["ssh", args.host, *command], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        try:
            safe_extract(remote.stdout, destination)
        finally:
            remote.stdout.close()
        stderr = remote.stderr.read()
        status = remote.wait()
        if status != 0:
            raise RuntimeError(f"remote tar failed for {bundle_id}: {stderr.decode(errors='replace')}")

        report = scan(destination)
        report["collection"] = {
            "method": "read-only SSH TAR of executable files and .dylib files",
            "bundle_path": remote_root,
            "copied_candidates": len(relative_files),
            "app_binary_modified": False
        }
        (destination / "inventory.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
        print(f"{bundle_id} {report['version']} ({report['build']}): {len(report['images'])} Mach-O images, {len(report['errors'])} errors -> {destination}")


if __name__ == "__main__":
    main()
