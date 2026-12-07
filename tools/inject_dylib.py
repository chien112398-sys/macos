#!/usr/bin/env python3
"""inject_dylib.py — add @executable_path/Frameworks/<name>.dylib to an .ipa.

Usage: python3 inject_dylib.py in.ipa out.ipa path/to/ChapGate.dylib

Pure stdlib. Adds LC_LOAD_DYLIB to the main Mach-O (arm64), copies the dylib
into the app bundle, leaves everything else byte-identical at the zip level.
eSign/other signer must re-sign nested binaries afterwards.
"""
import os
import plistlib
import struct
import sys
import zipfile

LC_LOAD_DYLIB = 0x0C
LC_SEGMENT_64 = 0x19
MH_MAGIC_64 = 0xFEEDFACF


def find_app(names):
    apps = sorted({n.split('/')[1] for n in names if n.startswith('Payload/') and n.count('/') >= 2})
    if len(apps) != 1:
        raise SystemExit("expected exactly one .app, got %r" % apps)
    return "Payload/" + apps[0]


def macho_add_dylib(data, dylib_path):
    magic, cpu, subtype, ftype, ncmds, sizeofcmds, flags, _ = struct.unpack('<IiiIIIII', data[:32])
    if magic != MH_MAGIC_64:
        raise SystemExit("not a 64-bit Mach-O: %#x" % magic)

    off = 32
    first_data = None
    cmds = []
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack('<II', data[off:off + 8])
        cmds.append((off, cmd, cmdsize))
        if cmd == LC_SEGMENT_64:
            nsects = struct.unpack('<I', data[off + 64:off + 68])[0]
            so = off + 72
            for _i in range(nsects):
                s_off = struct.unpack('<I', data[so + 48:so + 52])[0]
                s_size = struct.unpack('<Q', data[so + 40:so + 48])[0]
                if s_size > 0 and s_off > 0:
                    if first_data is None or s_off < first_data:
                        first_data = s_off
                so += 80
        off += cmdsize

    # already present?
    for (o, cmd, cmdsize) in cmds:
        if cmd == LC_LOAD_DYLIB:
            noff = struct.unpack('<I', data[o + 8:o + 12])[0]
            name = data[o + noff:o + cmdsize].split(b'\0')[0].decode(errors='replace')
            if name.endswith('/' + os.path.basename(dylib_path)):
                print("[i] LC_LOAD_DYLIB already present:", name)
                return data

    name_b = dylib_path.encode() + b'\0'
    name_b += b'\0' * ((8 - len(name_b) % 8) % 8)
    cmdsize = 24 + len(name_b)
    lc = struct.pack('<IIIIII', LC_LOAD_DYLIB, cmdsize, 24, 2, 0x10000, 0x10000) + name_b

    end = 32 + sizeofcmds
    if end + len(lc) > (first_data or end + len(lc)):
        raise SystemExit("no header padding for new load command")

    data = bytearray(data)
    data[end:end + len(lc)] = lc
    struct.pack_into('<II', data, 16, ncmds + 1, sizeofcmds + len(lc))
    print("[+] added LC_LOAD_DYLIB %s (ncmds %d -> %d)" % (dylib_path, ncmds, ncmds + 1))
    return bytes(data)


def main(src, dst, dylib, carrier=None):
    zin = zipfile.ZipFile(src)
    names = zin.namelist()
    app = find_app(names)

    info = plistlib.loads(zin.read(app + '/Info.plist'))
    exe = info.get('CFBundleExecutable')
    if not exe:
        raise SystemExit("CFBundleExecutable missing in Info.plist")
    exe_path = app + '/' + exe
    carrier_path = carrier or exe_path
    if carrier_path not in names:
        raise SystemExit("carrier not in ipa: " + carrier_path)
    dylib_name = os.path.basename(dylib)
    bundle_dylib = app + '/Frameworks/' + dylib_name
    load_path = '@executable_path/Frameworks/' + dylib_name

    blob = open(dylib, 'rb').read()
    patched = macho_add_dylib(zin.read(carrier_path), load_path)

    have_fw = any(n.startswith(app + '/Frameworks/') for n in names)
    with zipfile.ZipFile(dst, 'w', zipfile.ZIP_DEFLATED, allowZip64=True, compresslevel=6) as zout:
        for zi in zin.infolist():
            data = zin.read(zi.filename)
            if zi.filename == carrier_path:
                data = patched
            elif zi.filename == bundle_dylib:
                data = blob
            nzi = zipfile.ZipInfo(zi.filename, zi.date_time)
            nzi.external_attr = zi.external_attr
            nzi.internal_attr = zi.internal_attr
            nzi.create_system = zi.create_system
            nzi.compress_type = zipfile.ZIP_DEFLATED
            zout.writestr(nzi, data)
        if bundle_dylib not in names:
            if not have_fw:
                nzi = zipfile.ZipInfo(app + '/Frameworks/')
                nzi.external_attr = (0o40755 << 16) | 0x10
                zout.writestr(nzi, b'')
            nzi = zipfile.ZipInfo(bundle_dylib)
            nzi.external_attr = 0o100755 << 16
            nzi.compress_type = zipfile.ZIP_DEFLATED
            zout.writestr(nzi, blob)
            print("[+] copied", bundle_dylib)
    print("[*] written", dst, os.path.getsize(dst))


if __name__ == '__main__':
    if len(sys.argv) not in (4, 5):
        raise SystemExit(__doc__)
    main(sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4] if len(sys.argv) == 5 else None)
