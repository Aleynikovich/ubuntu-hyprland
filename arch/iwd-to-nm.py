#!/usr/bin/env python3
"""Copy the Wi-Fi networks iwd knows into NetworkManager profiles, so Wi-Fi still works after switching to NetworkManager.
Only home networks (password or open). Existing profiles are kept. Prints names, never passwords."""
import os
import pathlib
import re
import sys

SRC = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "/var/lib/iwd")
DST = pathlib.Path(sys.argv[2] if len(sys.argv) > 2 else "/etc/NetworkManager/system-connections")


def ssid_of(stem):  # iwd writes unusual names as =<hex>
    return bytes.fromhex(stem[1:]) if stem.startswith("=") else stem.encode()


def main():
    if not SRC.is_dir():
        return
    for f in sorted(SRC.iterdir()):
        if f.suffix not in (".psk", ".open"):
            if f.suffix == ".8021x":
                print(f"NOT copied (enterprise Wi-Fi, join it again with nmtui): {f.stem}")
            continue
        ssid = ssid_of(f.stem)
        name = re.sub(r"[^A-Za-z0-9 _.-]", "_", ssid.decode(errors="replace"))
        out = DST / f"{name}.nmconnection"
        if out.exists():
            continue
        text = f"[connection]\nid={name}\ntype=wifi\n\n[wifi]\nmode=infrastructure\nssid={''.join(f'{b};' for b in ssid)}\n"
        if f.suffix == ".psk":
            keys = dict(re.findall(r"^(Passphrase|PreSharedKey)=(.*)$", f.read_text(), re.M))
            # iwd and NetworkManager keyfiles use the same escapes (\\ and \s), so a passphrase is copied as written
            psk = keys.get("Passphrase") or keys.get("PreSharedKey")
            if not psk:
                print(f"NOT copied (no password stored): {name}")
                continue
            text += f"\n[wifi-security]\nkey-mgmt=wpa-psk\npsk={psk}\n"
        text += "\n[ipv4]\nmethod=auto\n\n[ipv6]\nmethod=auto\n"
        DST.mkdir(parents=True, exist_ok=True)
        fd = os.open(out, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)  # NetworkManager ignores profiles others can read
        with os.fdopen(fd, "w", newline="\n") as o:
            o.write(text)
        print(f"Wi-Fi network copied from iwd: {name}")


main()
