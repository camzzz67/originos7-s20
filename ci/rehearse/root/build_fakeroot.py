#!/usr/bin/env python3
"""Build the fake OriginOS tree that ci/rehearse.sh feeds to the CI stages.

See ci/rehearse/fakeroot.sh for the list of outputs. Everything is written
with fixed content, fixed modes and fixed timestamps, so two runs compare.

The boot image is header version 2, page 2048, exactly what
hw/boot/lib/bootimg_ramdisk.py reads: kernel, ramdisk, second, recovery_dtbo
and dtb, each section padded to the page. The ramdisk is a gzip newc archive
(fstab.exynos990, prop.default, init) that hw/boot/lib/ramdisk_cpio.py parses.
The kernel section carries an IKCFG_ST/IKCFG_ED block so
tools/erofs-compat/check-system-erofs.sh can read a config out of it.
"""

import argparse
import gzip
import hashlib
import io
import os
import shutil
import stat
import struct
import sys
import tarfile
import zipfile

PAGE = 2048
HEADER_V2 = 1660
MTIME = 0

# ---------------------------------------------------------------- cpio newc


def cpio_header(name, mode, size, ino):
    fields = (ino, mode, 0, 0, 1, MTIME, size, 0, 0, 0, 0, len(name) + 1, 0)
    return b"070701" + b"".join(b"%08X" % (f & 0xFFFFFFFF) for f in fields)


def cpio_entry(name, mode, data, ino):
    out = cpio_header(name, mode, len(data), ino)
    nb = name.encode() + b"\0"
    out += nb + b"\0" * ((4 - (110 + len(nb)) % 4) % 4)
    out += data + b"\0" * ((4 - len(data) % 4) % 4)
    return out


def cpio_archive(entries):
    out, ino = b"", 300000
    for name, mode, data in entries:
        out += cpio_entry(name, mode, data, ino)
        ino += 1
    trailer = "TRAILER!!!"
    out += cpio_header(trailer, 0, 0, ino)
    nb = trailer.encode() + b"\0"
    out += nb + b"\0" * ((4 - (110 + len(nb)) % 4) % 4)
    return out


# ---------------------------------------------------------------- boot image

KERNEL_CONFIG = """\
CONFIG_EXT4_FS=y
CONFIG_EXT4_FS_SECURITY=y
CONFIG_EROFS_FS=y
CONFIG_EROFS_FS_XATTR=y
CONFIG_EROFS_FS_SECURITY=y
CONFIG_EROFS_FS_ZIP=y
CONFIG_EROFS_FS_CLUSTER_PAGE_LIMIT=2
# CONFIG_EROFS_FS_ZIP_LZMA is not set
"""

STOCK_FSTAB = """\
# Android fstab file, x1s stock shape: the logical partitions are not all
# here, and /system is f2fs. hw/boot/05-ramdisk-fstab.sh rewrites these rows
# from hw/ref/fstab.exynos990.s20plus.
system\t/system\tf2fs\tro\twait,logical,first_stage_mount
vendor\t/vendor\terofs\tro\twait,logical,first_stage_mount
/dev/block/by-name/userdata\t/data\tf2fs\tnoatime,nosuid,nodev\ttwait
/dev/block/by-name/metadata\t/metadata\text4\tnoatime,nosuid,nodev\twait,check,formattable
"""

STOCK_PROP = """\
ro.hardware=exynos990
ro.boot.hardware=exynos990
ro.sf.lcd_density=480
ro.debuggable=0
"""


def kernel_blob():
    cfg = gzip.compress(KERNEL_CONFIG.encode(), 9, mtime=MTIME)
    return b"\0" * 64 + b"IKCFG_ST" + cfg + b"IKCFG_ED" + b"\0" * 512


def ramdisk_blob():
    """The stock ramdisk: a short x1s-shaped fstab, not the reference one.

    It must NOT be the reference fstab, or hw/boot/05-ramdisk-fstab.sh would
    be a no-op and the dry run would prove nothing: /system is f2fs here, and
    /product, /system_ext and /odm have no row at all.
    """
    fstab = STOCK_FSTAB.encode()
    entries = [
        ("fstab.exynos990", 0o100644, fstab),
        ("prop.default", 0o100644, STOCK_PROP.encode()),
        ("init", 0o100755, b"#!/system/bin/sh\n# stand-in for first stage init\n"),
    ]
    raw = cpio_archive(entries)
    return gzip.compress(raw, 9, mtime=MTIME)


def pad(blob):
    rest = len(blob) % PAGE
    return blob if rest == 0 else blob + b"\0" * (PAGE - rest)


def build_boot(kernel, ramdisk, dtbo):
    head = bytearray(PAGE)
    struct.pack_into("<8s", head, 0, b"ANDROID!")
    struct.pack_into("<I", head, 8, len(kernel))
    struct.pack_into("<I", head, 12, 0x10008000)
    struct.pack_into("<I", head, 16, len(ramdisk))
    struct.pack_into("<I", head, 20, 0x11000000)
    struct.pack_into("<I", head, 24, 0)          # second
    struct.pack_into("<I", head, 28, 0x10F00000)
    struct.pack_into("<I", head, 32, 0x10000100)
    struct.pack_into("<I", head, 36, PAGE)
    struct.pack_into("<I", head, 40, 2)          # header version
    struct.pack_into("<I", head, 44, 0x0C000000)  # os_version 12.0.0
    struct.pack_into("<16s", head, 48, b"rehearse")
    struct.pack_into("<512s", head, 64, b"console=null androidboot.hardware=exynos990")
    struct.pack_into("<I", head, 1632, 0)        # recovery_dtbo size
    struct.pack_into("<Q", head, 1636, 0)
    struct.pack_into("<I", head, 1644, HEADER_V2)
    struct.pack_into("<I", head, 1648, len(dtbo))
    struct.pack_into("<Q", head, 1652, 0x1F000000)
    sha = hashlib.sha1()
    for blob in (kernel, ramdisk, b"", b"", dtbo):
        sha.update(blob)
        sha.update(struct.pack("<I", len(blob)))
    head[576:608] = sha.digest() + b"\0" * 12
    return bytes(head) + pad(kernel) + pad(ramdisk) + pad(dtbo)


# --------------------------------------------------------------------- files

BUILD_PROP = """\
ro.build.version.release=17
ro.build.version.sdk=37
ro.system.build.fingerprint=vivo/PD1955/PD1955:17/UP1A.260101.001/1:user/release-keys
ro.build.id=UP1A.260101.001
ro.product.model=PD1955
ro.product.device=x1s
ro.product.system.model=PD1955
ro.product.vendor.model=PD1955
ro.product.first_api_level_shipped_by_hand=33
ro.hardware=exynos990
ro.boot.hardware=exynos990
ro.build.flavor=vivo_x1s-user
ro.control_privapp_permissions=enforce
"""

PLAT_CTX = """\
/system(/.*)?\tu:object_r:system_file:s0
/system/bin/init\tu:object_r:init_exec:s0
/system/bin/app_process64\tu:object_r:zygote_exec:s0
/system/framework(/.*)?\tu:object_r:system_file:s0
/system/lib64(/.*)?\tu:object_r:system_lib_file:s0
/system/etc(/.*)?\tu:object_r:system_file:s0
/system/app(/.*)?\tu:object_r:system_file:s0
/system/priv-app(/.*)?\tu:object_r:system_file:s0
/system/apex(/.*)?\tu:object_r:system_file:s0
/system/etc/selinux(/.*)?\tu:object_r:system_file:s0
/system/custom(/.*)?\tu:object_r:system_file:s0
"""

PRODUCT_CTX = """\
/product(/.*)?\tu:object_r:system_file:s0
/system/product/app/WebViewGoogle64/WebViewGoogle64.apk\tu:object_r:system_file:s0
/system/product/priv-app/Phonesky/Phonesky.apk\tu:object_r:system_file:s0
/product/etc/build.prop\tu:object_r:system_file:s0
"""

SYSTEM_EXT_CTX = """\
/system_ext(/.*)?\tu:object_r:system_file:s0
/system_ext/app/HTMLViewer/HTMLViewer.apk\tu:object_r:system_file:s0
"""

VENDOR_MANIFEST = """\
<manifest version="1.0" type="device" target-level="4">
    <hal format="hidl">
        <name>android.hardware.audio</name>
        <transport>hwbinder</transport>
        <version>6.0</version>
        <interface>
            <name>IDevicesFactory</name>
            <instance>default</instance>
        </interface>
    </hal>
    <sepolicy>
        <kernel-sepolicy-version>30</kernel-sepolicy-version>
        <sepolicy-version>30.0</sepolicy-version>
    </sepolicy>
</manifest>
"""

APNS = """\
<?xml version="1.0" encoding="utf-8"?>
<apns version="8">
  <apn carrier="Orange FR" mcc="208" mnc="01" apn="orange" type="default,supl" />
  <apn carrier="Free FR" mcc="208" mnc="15" apn="free" type="default,supl" />
  <apn carrier="SFR FR" mcc="208" mnc="10" apn="sl2sfr" type="default,supl" />
</apns>
"""

UPDATER = """\
#!/sbin/sh
# stand-in update-binary: the real zip never runs it in a dry run.
ui_print("rehearse")
exit 0
"""


def w(path, data, mode=0o644):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as fh:
        fh.write(data if isinstance(data, bytes) else data.encode())
    os.chmod(path, mode)


def mkdir(path, mode=0o755):
    os.makedirs(path, exist_ok=True)
    os.chmod(path, mode)


def filler(size, seed):
    """Fixed bytes, no randomness: a repeatable stand-in for a big file."""
    unit = (("%s-" % seed) * 64).encode()[:256]
    return (unit * (size // len(unit) + 1))[:size]


def build_system(root):
    """The system partition root, as ci/build14.sh resolves it: bin/init."""
    w(f"{root}/bin/init", "#!/system/bin/sh\n# rehearse: stand-in for /system/bin/init\n", 0o755)
    w(f"{root}/bin/app_process64", filler(2048, "app_process64"), 0o755)
    w(f"{root}/bin/toybox", filler(1024, "toybox"), 0o755)
    w(f"{root}/build.prop", BUILD_PROP)
    w(f"{root}/etc/selinux/plat_file_contexts", PLAT_CTX)
    w(f"{root}/etc/selinux/plat_sepolicy_and_mapping.sha256",
      "b" * 64 + "\n")
    mkdir(f"{root}/etc/selinux/mapping")
    mkdir(f"{root}/etc/vintf")
    w(f"{root}/etc/init/init.rc", """\
# AOSP file: never rewritten by ci/vivo-neutralize.sh.
import /init.environ.rc
on early-init
    write /proc/1/oom_score_adj -1000
service rehearse_neutral /system/bin/true
    class core
on boot
    start rehearse_neutral
""")
    w(f"{root}/etc/init/vivonrtservice.rc", """\
service vivo_nrt_service /system/bin/vivo_nrt_service
    class core
    user root
    oneshot

on boot
    start vivo_nrt_service
""")
    w(f"{root}/etc/init/aisealhostservice.rc", """\
service aisealhostservice /system/bin/aisealhostservice
    class main
    disabled

on late-init
    start aisealhostservice
""")
    w(f"{root}/etc/init/persist_vivo.rc", """\
service vendor.vivo.persist /system/bin/hw/vivo_persist
    class hal
    user system

service rehearse_reader /system/bin/reader
    class main
    requires vendor.vivo.persist
""")
    mkdir(f"{root}/etc/init/hw")
    # hw/vivo/neutralize-boot-services.sh identifies the vivo image with this
    # file, so the fake tree carries it.
    w(f"{root}/etc/init/hw/init.rc", "# rehearse: the hw init.rc of the vivo image\n")
    w(f"{root}/etc/init/gapps.rc", """\
on property:sys.boot_completed=1
    setprop ro.com.google.gmsversion 12
""")
    mkdir(f"{root}/etc/permissions")
    w(f"{root}/etc/build.prop", "ro.build.version.sdk=36\n")
    w(f"{root}/framework/framework.jar", filler(4096, "framework.jar"))
    w(f"{root}/framework/services.jar", filler(3072, "services.jar"))
    w(f"{root}/framework/oat/arm64/services.odex", filler(1024, "services.odex"))
    w(f"{root}/lib64/libc.so", filler(2048, "libc.so"))
    w(f"{root}/lib64/libutils.so", filler(1024, "libutils.so"))
    mkdir(f"{root}/apex")
    mkdir(f"{root}/overlay")
    for name in ("Settings", "VivoAppStore", "BBKAppStore", "IqooSecure", "Phonesky"):
        w(f"{root}/priv-app/{name}/{name}.apk", filler(1024, name))
    for name in ("Launcher3", "VivoVideo", "JoviCopilot", "WebViewGoogle64"):
        w(f"{root}/app/{name}/{name}.apk", filler(1024, name))
    # The paths ci/fit.txt cuts: ci/fit.sh must find them and remove them.
    for path, size in (("custom/app/JoviCopilot", 4096),
                       ("custom/priv-app/Baidu", 2048),
                       ("custom/app/vivogame", 2048),
                       ("custom/app/IqooSecure", 2048)):
        w(f"{root}/{path}/payload.bin", filler(size, path))
    w(f"{root}/custom/app/vivogame/data/asset.bin", filler(1024, "vivogame"))
    w(f"{root}/etc/camzzz-rom.txt", "Origin OS 7 for S20 by camzzz\n")


def build_product(root):
    w(f"{root}/app/WebViewGoogle64/WebViewGoogle64.apk", filler(2048, "webview"))
    w(f"{root}/app/Contacts/Contacts.apk", filler(1024, "contacts"))
    w(f"{root}/app/VivoGallery/VivoGallery.apk", filler(1024, "gallery"))
    w(f"{root}/priv-app/Phonesky/Phonesky.apk", filler(2048, "phonesky"))
    w(f"{root}/etc/build.prop", "ro.product.model=PD1955\n")
    w(f"{root}/build.prop", "ro.product.model=PD1955\n")
    w(f"{root}/etc/selinux/product_file_contexts", PRODUCT_CTX)
    w(f"{root}/etc/apns-conf.xml", APNS)
    w(f"{root}/etc/media_profiles_V1_0.xml", "<MediaSettings/>\n")
    w(f"{root}/etc/permissions/privapp-permissions-google.xml",
      "<permissions>\n  <privapp-permissions package=\"com.google.android.gms\">\n"
      "    <permission name=\"android.permission.INTERACT_ACROSS_USERS\"/>\n"
      "  </privapp-permissions>\n</permissions>\n")


def build_system_ext(root):
    w(f"{root}/app/HTMLViewer/HTMLViewer.apk", filler(1024, "htmlviewer"))
    w(f"{root}/etc/build.prop", "ro.system_ext.build.version.sdk=36\n")
    w(f"{root}/etc/selinux/system_ext_file_contexts", SYSTEM_EXT_CTX)
    w(f"{root}/lib64/libvivoext.so", filler(1024, "libvivoext"))


def build_vendor(root):
    w(f"{root}/build.prop", "ro.vendor.build.version.sdk=30\nro.product.vendor.model=PD1955\n")
    w(f"{root}/etc/build.prop", "ro.vendor.build.version.sdk=30\n")
    w(f"{root}/etc/vintf/manifest.xml", VENDOR_MANIFEST)
    w(f"{root}/etc/vintf/manifest.xml.bak", VENDOR_MANIFEST)
    w(f"{root}/etc/selinux/plat_sepolicy_vers.txt", "30.0\n")
    w(f"{root}/bin/hw/android.hardware.audio.service", filler(1024, "audio"), 0o755)
    w(f"{root}/bin/init_sec_hw", filler(1024, "init_sec"), 0o755)


def build_odm(root):
    w(f"{root}/build.prop", "ro.odm.build.version.sdk=30\n")
    w(f"{root}/etc/build.prop", "ro.odm.build.version.sdk=30\n")
    w(f"{root}/etc/selinux/precompiled_sepolicy.plat_sepolicy_and_mapping.sha256",
      "b" * 64 + "\n")


# ----------------------------------------------------------------------- tar

def tar_dir(src, dst):
    """Plain tar of a directory, the .img stand-in of the fake OTA."""
    with tarfile.open(dst, "w", format=tarfile.GNU_FORMAT) as tf:
        for base, dirs, files in os.walk(src):
            dirs.sort()
            rel = os.path.relpath(base, src)
            if rel != ".":
                ti = tf.gettarinfo(base, rel)
                ti.mtime = MTIME
                ti.uid = ti.gid = 0
                ti.uname = ti.gname = ""
                tf.addfile(ti)
            for name in sorted(files):
                full = os.path.join(base, name)
                relf = os.path.relpath(full, src)
                ti = tf.gettarinfo(full, relf)
                ti.mtime = MTIME
                ti.uid = ti.gid = 0
                ti.uname = ti.gname = ""
                with open(full, "rb") as fh:
                    tf.addfile(ti, fh)


def zip_fixed(path, entries):
    """Write a zip with fixed timestamps so two runs give the same bytes."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with zipfile.ZipFile(path, "w", zipfile.ZIP_STORED) as zf:
        for name, data in entries:
            zi = zipfile.ZipInfo(name, date_time=(2026, 1, 1, 0, 0, 0))
            zi.external_attr = 0o644 << 16
            zi.compress_type = zipfile.ZIP_STORED
            zf.writestr(zi, data if isinstance(data, bytes) else data.encode())


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--repo", required=True)
    args = ap.parse_args()
    out, repo = os.path.abspath(args.out), os.path.abspath(args.repo)
    if os.path.isdir(out):
        shutil.rmtree(out)
    tree = os.path.join(out, "tree")
    mkdir(out)

    # --- partitions -------------------------------------------------------
    flat = os.path.join(tree, "system")
    nested = os.path.join(flat, "system")
    mkdir(nested)
    build_system(nested)
    # vdfs.rc is the file hw/vivo/neutralize-boot-services.sh uses to prove the
    # tree is still the vivo one after an --apply.
    w(f"{nested}/etc/init/vdfs.rc", "on boot\n    # rehearse: vivo file the stage never touches\n")
    # Every .rc and every package hw/vivo/targets/*.tsv names must exist: the
    # stage treats an absent target as an error, so a tree without them would
    # fail for the wrong reason.
    for tsv in ("services-off.tsv", "packages-off.tsv"):
        p = os.path.join(repo, "hw/vivo/targets", tsv)
        if not os.path.isfile(p):
            continue
        for line in open(p, encoding="utf-8"):
            if line.startswith("#") or "|" not in line:
                continue
            rel = line.split("|", 1)[0].strip()
            if not rel:
                continue
            # services-off.tsv names a file of /system/etc/init;
            # packages-off.tsv names a path relative to the system root.
            if tsv.startswith("services"):
                dst = os.path.join(nested, "etc/init", rel)
                if not os.path.exists(dst):
                    w(dst, "on boot\n    # rehearse: %s\n" % rel)
            else:
                # packages-off.tsv names the path from the tree that holds
                # `system/`: system/priv-app/X is nested/priv-app/X here.
                rel2 = rel[len("system/"):] if rel.startswith("system/") else rel
                dst = os.path.join(nested, rel2)
                if not os.path.exists(dst):
                    mkdir(dst)
    # A thin flat root too: the stages must pick the nested one, and this is
    # what tells them apart (it holds no priv-app).
    w(f"{flat}/bin/init", "#!/system/bin/sh\n# rehearse: flat copy, not packed\n", 0o755)
    w(f"{flat}/build.prop", "ro.product.model=FLAT-COPY\n")
    build_product(os.path.join(tree, "product"))
    build_system_ext(os.path.join(tree, "system_ext"))
    build_vendor(os.path.join(tree, "vendor"))
    build_odm(os.path.join(tree, "odm"))

    # --- boot image -------------------------------------------------------
    boot = build_boot(kernel_blob(), ramdisk_blob(),
                      b"\0" * 1024 + b"rehearse-dtb\n")
    w(os.path.join(out, "boot.img"), boot, 0o644)
    dtbo = b"\0" * 512 + b"rehearse-dtbo\n"
    w(os.path.join(out, "dtbo.img"), dtbo, 0o644)
    # The boot.img our own kernel build would give ci/kernel-boot.sh: same
    # shape as the ArtisanROM one, other bytes, so the pin and the guards can
    # tell the two apart. It carries the same IKCFG block, so the EROFS guard
    # reads a real config from it.
    kboot = build_boot(kernel_blob() + b"rehearse-our-kernel\n", ramdisk_blob(),
                       b"\0" * 1024 + b"rehearse-dtb\n")
    w(os.path.join(out, "kernel-boot.img"), kboot, 0o644)

    # --- image stand-ins --------------------------------------------------
    imgs = os.path.join(out, "img")
    mkdir(imgs)
    # The real OTA image holds a `system/` directory above the files, so the
    # extracted tree is root/system/system/... . Pack the flat parent: the
    # rehearsal then exercises the nesting the build has to resolve.
    # Pack system and system_ext as images (8 KiB EROFS header + tar), so the
    # EROFS guard and ci/build9.sh read a format, not a bare tar.
    sys.path.insert(0, os.path.join(repo, "ci/rehearse"))
    import mkimg
    mkimg.pack(os.path.join(imgs, "system.img"), flat)
    tar_dir(os.path.join(tree, "product"), os.path.join(imgs, "product.img"))
    mkimg.pack(os.path.join(imgs, "system_ext.img"), os.path.join(tree, "system_ext"))
    tar_dir(os.path.join(tree, "vendor"), os.path.join(imgs, "vendor.img"))
    tar_dir(os.path.join(tree, "odm"), os.path.join(imgs, "odm.img"))
    w(os.path.join(tree, "system_ext.img"), b"REHEARSE-IMG\n" + b"\0" * (1 << 20))

    # --- OTA --------------------------------------------------------------
    zip_fixed(os.path.join(out, "ota.zip"), [
        ("payload.bin", "REHEARSE payload: the stand-in dumper reads the .img entries\n"),
        ("system.img", open(os.path.join(imgs, "system.img"), "rb").read()),
        ("product.img", open(os.path.join(imgs, "product.img"), "rb").read()),
        ("system_ext.img", open(os.path.join(imgs, "system_ext.img"), "rb").read()),
    ])

    # --- ArtisanROM -------------------------------------------------------
    zip_fixed(os.path.join(out, "artisan.zip"), [
        ("META-INF/com/google/android/update-binary", UPDATER),
        ("dynamic_partitions_op_list", "add_group main 1000\n"),
        ("vendor.transfer.list", "4\n0\n0\n0\n"),
        ("vendor.new.dat.br", b"REHEARSE-vendor\n"),
        ("odm.transfer.list", "4\n0\n0\n0\n"),
        ("odm.new.dat.br", b"REHEARSE-odm\n"),
        ("boot.img", boot),
        ("dtbo.img", dtbo),
    ])

    # --- base zip ---------------------------------------------------------
    zip_fixed(os.path.join(out, "base.zip"), [
        ("vendor.img", open(os.path.join(imgs, "vendor.img"), "rb").read()),
        ("odm.img", open(os.path.join(imgs, "odm.img"), "rb").read()),
        ("boot.img", boot),
        ("dtbo.img", dtbo),
    ])

    # --- report -----------------------------------------------------------
    total = 0
    for base, _dirs, files in os.walk(out):
        for name in files:
            total += os.path.getsize(os.path.join(base, name))
    files = sum(len(f) for _b, _d, f in os.walk(out))
    print("fakeroot: %s" % out)
    print("  files %d, total %d bytes (%.1f MiB)" % (files, total, total / 1048576.0))
    print("  tree/system/system/bin/init      %d bytes" % os.path.getsize(f"{nested}/bin/init"))
    print("  tree/system/system/etc/init      %d .rc files"
          % len([n for n in os.listdir(f"{nested}/etc/init") if n.endswith(".rc")]))
    print("  tree/product/app/WebViewGoogle64 yes")
    print("  tree/vendor/etc/vintf/manifest.xml target-level=4")
    print("  boot.img %d bytes (page 2048, header v2)" % len(boot))
    print("  ota.zip, artisan.zip, base.zip, tree/system_ext.img")
    return 0


if __name__ == "__main__":
    sys.exit(main())
