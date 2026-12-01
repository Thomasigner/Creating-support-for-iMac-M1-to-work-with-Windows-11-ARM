#!/usr/bin/env python3
"""Phase A read-only capture for J457 (iMac21,2). DRAFT - review before use.

Run on the debug host (MacBook Pro) from the root of the windows-on-m1 checkout:
  M1N1DEVICE=/dev/cu.usbmodemXXXX CAPTURE_LABEL=stage1-direct \
    proxyenv/bin/python capture_j457_phase_a.py <facts.json> <private-dir>

Reads boot_args and the ADT over the m1n1 proxy. Writes nothing to the target
except what ProxyUtils() itself does (it reserves a heap address range in RAM).
Deliberately does NOT import m1n1.setup, which also clears the PMU panic counter.
facts.json contains no serial numbers, ECID, MAC addresses or UUIDs.
The raw ADT written to <private-dir> DOES contain them: never commit it.
"""
import datetime, hashlib, json, os, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / "m1n1_windows" / "proxyclient"))

from m1n1.proxy import M1N1Proxy, UartInterface  # noqa: E402
from m1n1.proxyutils import ProxyUtils, bootstrap_port  # noqa: E402


def conv(v):
    if isinstance(v, bool):
        return v
    if isinstance(v, int):
        return hex(v)
    if isinstance(v, (bytes, bytearray)):
        s = bytes(v)
        if s.endswith(b"\0") and all(32 <= c < 127 for c in s[:-1]):
            return s[:-1].decode("ascii")
        return s.hex() if len(s) <= 64 else f"<{len(s)} bytes>"
    if isinstance(v, dict):
        return {str(k): conv(x) for k, x in v.items() if not str(k).startswith("_")}
    if isinstance(v, (list, tuple)):
        return [conv(x) for x in v]
    return str(v)


def guarded(fn):
    try:
        return conv(fn())
    except Exception as e:  # record, never abort the whole capture
        return f"ERROR: {type(e).__name__}: {e}"


def main():
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    facts_path = pathlib.Path(sys.argv[1])
    private_dir = pathlib.Path(sys.argv[2])
    private_dir.mkdir(parents=True, exist_ok=True)

    iface = UartInterface()
    p = M1N1Proxy(iface, debug=False)
    bootstrap_port(iface, p)
    u = ProxyUtils(p)
    ba = u.ba

    f = {"captured_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
         "label": os.environ.get("CAPTURE_LABEL", "")}
    f["m1n1_base"] = guarded(lambda: u.base)
    f["proxyutils_heap_base"] = guarded(lambda: u.heap_base)
    f["bootargs_addr"] = guarded(lambda: u.ba_addr)
    f["bootargs_rev"] = guarded(lambda: u.ba_rev)
    f["boot_args"] = {k: guarded(lambda k=k: getattr(ba, k)) for k in (
        "revision", "version", "virt_base", "phys_base", "mem_size",
        "top_of_kernel_data", "machine_type", "devtree", "devtree_size",
        "cmdline", "boot_flags", "mem_size_actual")}
    f["video"] = {k: guarded(lambda k=k: getattr(ba.video, k)) for k in (
        "base", "display", "stride", "width", "height", "depth")}

    adt_base = (ba.devtree - ba.virt_base + ba.phys_base) & 0xffffffffffffffff
    raw = iface.readmem(adt_base, ba.devtree_size)
    f["adt_raw_size"] = hex(len(raw))
    f["adt_raw_sha256"] = hashlib.sha256(raw).hexdigest()
    raw_path = private_dir / f"adt-{f['label'] or 'capture'}.bin"
    raw_path.write_bytes(raw)
    os.chmod(raw_path, 0o600)

    built = u.adt.build()
    f["adt_built_size"] = hex(len(built))
    f["adt_built_sha256"] = hashlib.sha256(built).hexdigest()

    root = u.adt
    f["root"] = {k: guarded(lambda k=k: root.getprop(k)) for k in (
        "target-type", "target-sub-type", "compatible", "model")}
    chosen = u.adt["/chosen"]
    f["chosen"] = {k: guarded(lambda k=k: chosen.getprop(k)) for k in (
        "firmware-version", "system-firmware-version", "board-id", "chip-id",
        "dram-base", "dram-size")}
    f["memory_map"] = guarded(lambda: {k: v for k, v in
                                       u.adt["/chosen/memory-map"]._properties.items()
                                       if k != "name"})
    f["carveout_memory_map"] = guarded(lambda: {k: v for k, v in
                                                u.adt["/chosen/carveout-memory-map"]._properties.items()
                                                if k != "name"})
    f["cpus"] = guarded(lambda: len(list(u.adt["/cpus"])))

    devs = {}
    for path in ("/arm-io/usb-drd0", "/arm-io/usb-drd1", "/arm-io/atc-phy0",
                 "/arm-io/atc-phy1", "/arm-io/dart-usb0", "/arm-io/dart-usb1",
                 "/arm-io/uart0", "/arm-io/disp0", "/arm-io/dcp"):
        def one(path=path):
            n = u.adt[path]
            regs = [n.get_reg(i) for i in range(len(n.reg))] if n.getprop("reg") else []
            return {"reg": regs, "interrupts": n.getprop("interrupts")}
        devs[path] = guarded(one)
    f["devices"] = devs

    facts_path.write_text(json.dumps(f, indent=2, sort_keys=True) + "\n")
    print(json.dumps(f, indent=2, sort_keys=True))
    print(f"\nfacts -> {facts_path}\nraw ADT (PRIVATE) -> {raw_path}")


if __name__ == "__main__":
    main()
