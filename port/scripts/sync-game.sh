#!/bin/bash
# Resumable copy of game/Data Files to the RG DS+ over flaky Wi-Fi.
# Compares file names and sizes, then streams only missing/different files in
# small tar chunks so a dropped connection costs only one chunk.
#
# Usage: port/scripts/sync-game.sh
set -euo pipefail

DEV="${DEV:-root@192.168.0.49}"
DEST="${DEST:-/mnt/sdcard/Ports/morrowind}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
export COPYFILE_DISABLE=1

python3 - "$ROOT" "$DEV" "$DEST" <<'PY'
import os
import subprocess
import sys
import time

root, dev, dest = sys.argv[1:4]
local_dir = os.path.join(root, "game")
remote_dir = f"{dest}/game"


def ssh(cmd, attempts=5):
    for attempt in range(1, attempts + 1):
        p = subprocess.run(["ssh", "-o", "ConnectTimeout=6", dev, cmd],
                           text=True, capture_output=True)
        if p.returncode == 0:
            return p.stdout
        print(f"ssh attempt {attempt}/{attempts} failed: {p.stderr.strip()}", flush=True)
        time.sleep(3)
    raise SystemExit("ssh failed repeatedly")


print("==> removing macOS AppleDouble files on device", flush=True)
ssh(f'find "{remote_dir}" -type f -name "._*" -exec rm -f {{}} +')

print("==> reading local manifest", flush=True)
local = {}
for dirpath, _, filenames in os.walk(os.path.join(local_dir, "Data Files")):
    for name in filenames:
        if name.startswith("._"):
            continue
        path = os.path.join(dirpath, name)
        rel = os.path.relpath(path, local_dir)
        local[rel] = os.path.getsize(path)
print(f"    {len(local)} files, {sum(local.values())/1e9:.2f} GB")

print("==> reading remote manifest", flush=True)
out = ssh(f'cd "{remote_dir}" && find "Data Files" -type f ! -name "._*" '
          f'-exec stat -c "%s %n" {{}} +')
remote = {}
for line in out.splitlines():
    size, _, rel = line.partition(" ")
    remote[rel] = int(size)
print(f"    {len(remote)} files, {sum(remote.values())/1e9:.2f} GB")

missing = sorted(rel for rel, size in local.items() if remote.get(rel) != size)
print(f"==> {len(missing)} files to copy", flush=True)

chunk_size = 400
for offset in range(0, len(missing), chunk_size):
    chunk = missing[offset:offset + chunk_size]
    list_path = os.path.join(root, "port", "build", "sync-list.txt")
    os.makedirs(os.path.dirname(list_path), exist_ok=True)
    with open(list_path, "w") as f:
        f.write("\n".join(chunk) + "\n")

    for attempt in range(1, 6):
        tar = subprocess.Popen(
            ["tar", "-C", local_dir, "-cf", "-", "-T", list_path],
            stdout=subprocess.PIPE)
        sshp = subprocess.Popen(
            ["ssh", "-o", "ConnectTimeout=6", dev,
             f'tar -C "{remote_dir}" -xf -'],
            stdin=tar.stdout)
        tar.stdout.close()
        tar_rc = tar.wait()
        ssh_rc = sshp.wait()
        if tar_rc == 0 and ssh_rc == 0:
            print(f"    chunk {offset//chunk_size + 1}/"
                  f"{(len(missing)+chunk_size-1)//chunk_size}: {len(chunk)} files", flush=True)
            break
        print(f"    chunk failed (tar {tar_rc}, ssh {ssh_rc}), retry {attempt}", flush=True)
        time.sleep(3)
    else:
        raise SystemExit("chunk failed repeatedly; rerun the script to resume")

print("==> done; rerun the script to verify", flush=True)
PY
