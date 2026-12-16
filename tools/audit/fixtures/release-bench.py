#!/usr/bin/env python3
"""Build the synthetic bench used by tools/audit/selftest-verify-release.sh.

It creates two small fake EROFS images (system and vendor) packed in a raw
liblp super.img, then a zip that carries super.img.  The 48 libraries, 24
executables and runtime libraries are tiny synthetic ELF files; the manifest
is generated for this bench so size and SHA-256 checks are real checks.

Options:
  --out DIR         bench directory (created)
  --repo DIR        repository root
  --drop-lib NAME   omit one library from system (negative test)
  --tamper-lib NAME append one byte to one library after writing the manifest
                    (negative test)

It prints the expected super.img size and SHA-256 in DIR/expected.txt.
"""

import argparse
import hashlib
import importlib.util
import os
import shutil
import struct
import subprocess
import sys
import zipfile


def load_domains(repo):
    path = os.path.join(repo, "tools", "audit", "verify-release.py")
    spec = importlib.util.spec_from_file_location("verify_release", path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return list(mod.PERMISSIVE_DOMAINS)


def align(n, a):
    return (n + a - 1) // a * a


def make_elf(path, bits, soname, needed=(), defines=(), undefs=()):
    """Minimal ELF64 AArch64 / ELF32 ARM with dynamic section and symbols."""
    assert bits in (32, 64)
    is64 = bits == 64
    machine = 183 if is64 else 40
    strings = bytearray(b"\0")
    soff = {}

    def addstr(s):
        if s not in soff:
            soff[s] = len(strings)
            strings.extend(s.encode() + b"\0")
        return soff[s]

    soname_off = addstr(soname)
    need_offs = [addstr(n) for n in needed]
    symbols = [(n, True) for n in defines] + [(n, False) for n in undefs]
    sym_offs = [addstr(n) for n, _ in symbols]

    ehsize = 64 if is64 else 52
    phentsize = 56 if is64 else 32
    shentsize = 64 if is64 else 40
    syment = 24 if is64 else 16
    dynent = 16 if is64 else 8
    phnum = 2
    phoff = ehsize
    dynstr_off = align(phoff + phnum * phentsize, 16)
    # dynsym starts with the mandatory null symbol
    nsyms = 1 + len(symbols)
    dynsym_off = align(dynstr_off + len(strings), 8)
    dynsym_size = nsyms * syment
    dynamic_off = align(dynsym_off + dynsym_size, 8)
    dyn_entries = []
    for off in need_offs:
        dyn_entries.append((1, off))
    dyn_entries += [(14, soname_off), (5, dynstr_off), (10, len(strings)),
                    (6, dynsym_off), (11, syment), (0, 0)]
    dynamic_size = len(dyn_entries) * dynent
    shoff = align(dynamic_off + dynamic_size, 16)
    total = shoff + 4 * shentsize

    buf = bytearray(total)
    if is64:
        ident = b"\x7fELF" + bytes([2, 1, 1, 0]) + b"\0" * 8
        ehdr = ident + struct.pack(
            "<HHIQQQIHHHHHH", 3, machine, 1, 0, phoff, shoff, 0,
            ehsize, phentsize, phnum, shentsize, 4, 0)
        buf[0:ehsize] = ehdr
        ph_load = struct.pack("<IIQQQQQQ", 1, 5, 0, 0, 0, total, total, 0x1000)
        ph_dyn = struct.pack("<IIQQQQQQ", 2, 6, dynamic_off, dynamic_off,
                             dynamic_off, dynamic_size, dynamic_size, 8)
    else:
        ident = b"\x7fELF" + bytes([1, 1, 1, 0]) + b"\0" * 8
        ehdr = ident + struct.pack(
            "<HHIIIIIHHHHHH", 3, machine, 1, 0, phoff, shoff, 0,
            ehsize, phentsize, phnum, shentsize, 4, 0)
        buf[0:ehsize] = ehdr
        ph_load = struct.pack("<IIIIIIII", 1, 0, 0, 0, total, total, 5, 0x1000)
        ph_dyn = struct.pack("<IIIIIIII", 2, dynamic_off, dynamic_off,
                             dynamic_off, dynamic_size, dynamic_size, 6, 4)
    buf[phoff:phoff + phentsize] = ph_load
    buf[phoff + phentsize:phoff + 2 * phentsize] = ph_dyn
    buf[dynstr_off:dynstr_off + len(strings)] = strings

    for i, ((name, defined), name_off) in enumerate(zip(symbols, sym_offs), 1):
        info = (1 << 4) | 2  # STB_GLOBAL | STT_FUNC
        ndx = 1 if defined else 0
        at = dynsym_off + i * syment
        if is64:
            buf[at:at + syment] = struct.pack(
                "<IBBHQQ", name_off, info, 0, ndx, 0, 0)
        else:
            buf[at:at + syment] = struct.pack(
                "<IIIBBH", name_off, 0, 0, info, 0, ndx)
    for i, (tag, val) in enumerate(dyn_entries):
        at = dynamic_off + i * dynent
        if is64:
            buf[at:at + dynent] = struct.pack("<qQ", tag, val)
        else:
            buf[at:at + dynent] = struct.pack("<iI", tag, val)

    # Section headers: 0 null, 1 .dynstr, 2 .dynsym, 3 .dynamic.
    def shdr(idx, typ, flags, off, size, link, info, al, entsize):
        at = shoff + idx * shentsize
        if is64:
            buf[at:at + shentsize] = struct.pack(
                "<IIQQQQIIQQ", 0, typ, flags, 0, off, size, link, info, al, entsize)
        else:
            buf[at:at + shentsize] = struct.pack(
                "<IIIIIIIIII", 0, typ, flags, 0, off, size, link, info, al, entsize)

    shdr(1, 3, 2, dynstr_off, len(strings), 0, 0, 1, 0)
    shdr(2, 11, 2, dynsym_off, dynsym_size, 1, 1, 8 if is64 else 4, syment)
    shdr(3, 6, 2, dynamic_off, dynamic_size, 1, 0, 8 if is64 else 4, dynent)

    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(buf)


def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        raise SystemExit("bench: command failed: %s\n%s%s"
                         % (" ".join(cmd), r.stdout, r.stderr))


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--repo", required=True)
    ap.add_argument("--drop-lib", default="")
    ap.add_argument("--tamper-lib", default="")
    args = ap.parse_args(argv)

    repo = os.path.abspath(args.repo)
    out = os.path.abspath(args.out)
    if os.path.exists(out):
        shutil.rmtree(out)
    os.makedirs(out)

    # Read the real manifest only for the 48 names, ABI and destination.
    rows = []
    with open(os.path.join(repo, "assets", "hidl-libs.manifest.tsv")) as f:
        for line in f:
            if not line.strip() or line.startswith("#"):
                continue
            c = line.rstrip("\n").split("\t")
            rows.append({"name": c[0], "abi": c[1], "dest": c[2],
                         "source": c[5], "url": c[6], "licence": c[7]})
    assert len(rows) == 48, len(rows)

    sysroot = os.path.join(out, "sysroot")
    vendorroot = os.path.join(out, "vendorroot")
    os.makedirs(os.path.join(sysroot, "lib64"))
    os.makedirs(os.path.join(sysroot, "lib"))
    os.makedirs(os.path.join(vendorroot, "bin", "hw"))
    os.makedirs(os.path.join(vendorroot, "lib64"))
    os.makedirs(os.path.join(vendorroot, "lib"))
    os.makedirs(os.path.join(vendorroot, "etc", "selinux"))
    os.makedirs(os.path.join(vendorroot, "etc", "vintf", "manifest"))
    os.makedirs(os.path.join(vendorroot, "etc", "init"))

    manifest_rows = []
    for r in rows:
        abidir = "lib64" if r["abi"] == "arm64" else "lib"
        p = os.path.join(sysroot, abidir, r["name"])
        make_elf(p, 64 if r["abi"] == "arm64" else 32, r["name"])
        data = open(p, "rb").read()
        manifest_rows.append((r["name"], r["abi"], "/system/" + abidir,
                              len(data), hashlib.sha256(data).hexdigest(),
                              r["source"], r["url"], r["licence"]))
    # Runtime providers, plus libcrypto.so exporting sk_dup.
    for abidir, bits in (("lib64", 64), ("lib", 32)):
        for name in ("libc.so", "libdl.so", "libm.so"):
            make_elf(os.path.join(sysroot, abidir, name), bits, name)
    make_elf(os.path.join(sysroot, "lib64", "libcrypto.so"), 64,
             "libcrypto.so", defines=("sk_dup", "OPENSSL_sk_dup"))
    make_elf(os.path.join(sysroot, "lib", "libcrypto.so"), 32,
             "libcrypto.so", defines=("sk_dup", "OPENSSL_sk_dup"))

    # One vendor library, and one under vendor/lib64/vndk to exercise the
    # recursive vendor NEEDED root search.
    make_elf(os.path.join(vendorroot, "lib64", "libtestvendor.so"), 64,
             "libtestvendor.so")
    os.makedirs(os.path.join(vendorroot, "lib64", "vndk"), exist_ok=True)
    make_elf(os.path.join(vendorroot, "lib64", "vndk", "libvndkbench.so"),
             64, "libvndkbench.so")

    manifest_path = os.path.join(out, "manifest.tsv")
    with open(manifest_path, "w") as f:
        f.write("# synthetic bench manifest, 48 rows\n")
        f.write("# name\tabi\tdest\tsize\tsha256\tsource\turl\tlicence\n")
        for r in manifest_rows:
            f.write("\t".join(str(x) for x in r) + "\n")

    # 24 vendor executables: 22 arm64 and 2 arm32.
    arm64 = [r["name"] for r in rows if r["abi"] == "arm64"]
    arm = [r["name"] for r in rows if r["abi"] == "arm"]
    arm64_bins = [
        "bin/hermesd",
        "bin/hw/android.hardware.biometrics.face-service.facehal",
        "bin/hw/android.hardware.bluetooth@1.0-service",
        "bin/hw/android.hardware.configstore@1.1-service",
        "bin/hw/android.hardware.dumpstate@1.1-service-lazy",
        "bin/hw/android.hardware.health@2.1-service-samsung",
        "bin/hw/android.hardware.memtrack@1.0-service",
        "bin/hw/android.hardware.neuralnetworks@1.3-service.eden-drv",
        "bin/hw/android.hardware.power.samsung-service",
        "bin/hw/android.hardware.usb@1.3-service.coral",
        "bin/hw/android.hardware.wifi@1.0-service",
        "bin/hw/hostapd",
        "bin/hw/mppserver",
        "bin/hw/rild",
        "bin/hw/sec.android.hardware.nfc@1.2-service",
        "bin/hw/vendor.samsung.hardware.biometrics.face@3.0-service",
        "bin/hw/vendor.samsung.hardware.biometrics.fingerprint@3.0-service",
        "bin/hw/vendor.samsung.hardware.camera.provider@4.0-service_64",
        "bin/hw/vendor.samsung.hardware.thermal@1.0-service",
        "bin/hw/vendor.samsung.hardware.vibrator-service",
        "bin/hw/wpa_supplicant",
        "bin/wvkprov",
    ]
    arm_bins = ["bin/hw/android.hardware.cas@1.2-service-lazy",
                "bin/hw/vendor.samsung.hardware.wifi@2.0-service"]
    assert len(arm64_bins) == 22 and len(arm_bins) == 2

    assign64 = {b: [] for b in arm64_bins}
    for i, name in enumerate(arm64):
        assign64[arm64_bins[i % len(arm64_bins)]].append(name)
    assign32 = {b: [] for b in arm_bins}
    for i, name in enumerate(arm):
        assign32[arm_bins[i % len(arm_bins)]].append(name)

    for b in arm64_bins:
        needed = list(assign64[b]) + ["libc.so", "libdl.so", "libm.so"]
        if b == "bin/hermesd":
            needed.append("libtestvendor.so")
            needed.append("libvndkbench.so")
        undefs = []
        if b == "bin/hw/wpa_supplicant":
            needed.append("libcrypto.so")
            undefs.append("sk_dup")
        bp = os.path.join(vendorroot, b)
        make_elf(bp, 64, b.rsplit("/", 1)[-1],
                 needed=needed, undefs=undefs)
        os.chmod(bp, 0o755)
    for b in arm_bins:
        needed = list(assign32[b]) + ["libc.so", "libdl.so", "libm.so"]
        bp = os.path.join(vendorroot, b)
        make_elf(bp, 32, b.rsplit("/", 1)[-1], needed=needed)
        os.chmod(bp, 0o755)

    with open(os.path.join(vendorroot, "etc", "init",
                           "android.hardware.wifi.supplicant-service.rc"), "w") as f:
        f.write("service wpa_supplicant /vendor/bin/hw/wpa_supplicant \\\n"
                "    -O/data/vendor/wifi/wpa/sockets -dd\n"
                "    class main\n"
                "    disabled\n"
                "    oneshot\n")

    domains = load_domains(repo)
    with open(os.path.join(vendorroot, "etc", "selinux",
                           "vendor_sepolicy.cil"), "w") as f:
        f.write("; synthetic vendor policy for the bench\n")
        for d in domains:
            f.write("(type %s)\n" % d)
        f.write("(type vendor_file)\n")
        f.write("(typeattributeset domain (hal_audio_default))\n")
        for d in domains:
            f.write("(typepermissive %s)\n" % d)

    vintf = os.path.join(vendorroot, "etc", "vintf")
    with open(os.path.join(vintf, "manifest.xml"), "w") as f:
        f.write('<?xml version="1.0" encoding="UTF-8"?>\n'
                '<manifest version="2.0" type="device" target-level="4">\n'
                '  <hal format="hidl"><name>android.hardware.audio</name>'
                '<transport>hwbinder</transport><version>6.0</version></hal>\n'
                '</manifest>\n')
    with open(os.path.join(vintf, "compatibility_matrix.xml"), "w") as f:
        f.write('<?xml version="1.0" encoding="UTF-8"?>\n'
                '<compatibility-matrix version="2.0" type="device">\n'
                '  <hal format="hidl" optional="true">'
                '<name>android.hardware.audio</name></hal>\n'
                '</compatibility-matrix>\n')
    with open(os.path.join(vintf, "manifest", "deviceManifest.xml"), "w") as f:
        f.write('<?xml version="1.0" encoding="UTF-8"?>\n'
                '<manifest version="2.0" type="device">\n'
                '  <hal format="hidl"><name>vendor.samsung.hardware.camera'
                '.provider</name><transport>hwbinder</transport>'
                '<version>4.0</version></hal>\n'
                '</manifest>\n')

    # Negative test mutations: remove one library, corrupt another.
    if args.drop_lib:
        abidir = "lib64" if any(r["name"] == args.drop_lib and r["abi"] == "arm64"
                                for r in rows) else "lib"
        p = os.path.join(sysroot, abidir, args.drop_lib)
        if not os.path.exists(p):
            raise SystemExit("bench: --drop-lib not found: %s" % args.drop_lib)
        os.unlink(p)
    if args.tamper_lib:
        abidir = "lib64" if any(r["name"] == args.tamper_lib and r["abi"] == "arm64"
                                for r in rows) else "lib"
        p = os.path.join(sysroot, abidir, args.tamper_lib)
        if not os.path.exists(p):
            raise SystemExit("bench: --tamper-lib not found: %s" % args.tamper_lib)
        with open(p, "ab") as f:
            f.write(b"\0")

    mkfs = os.path.join(repo, "ci", "rehearse", "bin", "mkfs.erofs")
    sys_img = os.path.join(out, "system.img")
    ven_img = os.path.join(out, "vendor.img")
    run([mkfs, "-zlz4hc,12", "--mount-point=/system", sys_img, sysroot])
    run([mkfs, "-zlz4hc,12", "--mount-point=/vendor", ven_img, vendorroot])

    sys_sz = align(os.path.getsize(sys_img), 512)
    ven_sz = align(os.path.getsize(ven_img), 512)
    group_max = sys_sz + ven_sz + 2 * 1048576
    device = 1048576 + sys_sz + ven_sz + 1048576
    super_img = os.path.join(out, "super.img")
    lpwrite = os.path.join(repo, "ci", "rehearse", "lp-write.py")
    run([sys.executable, lpwrite,
         "--device", "super:%d" % device,
         "--metadata-size", "65536", "--metadata-slots", "2",
         "--group", "main:%d" % group_max,
         "--partition", "system:readonly:%d:main" % sys_sz,
         "--partition", "vendor:readonly:%d:main" % ven_sz,
         "--image", "system=" + sys_img,
         "--image", "vendor=" + ven_img,
         "--output", super_img])

    data = open(super_img, "rb").read()
    digest = hashlib.sha256(data).hexdigest()
    archive = os.path.join(out, "archive.zip")
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as zf:
        zf.write(super_img, "super.img")
    with open(os.path.join(out, "expected.txt"), "w") as f:
        f.write("%d %s\n" % (len(data), digest))
    print("bench: %s, super.img %d bytes, sha256 %s" % (archive, len(data), digest))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
