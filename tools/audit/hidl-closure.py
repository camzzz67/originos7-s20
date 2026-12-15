from hidl_closure_lib import *

# Manifest
rows = []
with open(MANIFEST, newline='') as f:
    for r in csv.reader(f, delimiter='\t'):
        if not r or r[0].startswith('#') or len(r) < 8: continue
        rows.append({'name': r[0], 'abi': r[1], 'dest': r[2], 'size': int(r[3]),
                     'sha256': r[4], 'source': r[5], 'url': r[6], 'licence': r[7]})
if len(rows) != 48:
    print('FAIL manifest: expected 48 rows, found %d' % len(rows))
    sys.exit(1)

manifest_bad = []
for r in rows:
    p = os.path.join(LIBS, 'lib64' if r['abi'] == 'arm64' else 'lib', r['name'])
    try:
        data = open(p, 'rb').read()
        got = hashlib.sha256(data).hexdigest()
        ok = len(data) == r['size'] and got == r['sha256']
        err = ''
    except OSError as e:
        got = ''; ok = False; err = str(e); data = b''
    if not ok:
        manifest_bad.append({'name': r['name'], 'expected_size': r['size'],
                             'actual_size': len(data), 'expected_sha256': r['sha256'],
                             'actual_sha256': got, 'error': err})
print('MANIFEST %d/%d OK (%d bytes)' % (len(rows) - len(manifest_bad), len(rows), sum(r['size'] for r in rows)))
for b in manifest_bad:
    print('FAIL manifest %s: size %d/%d sha %s/%s %s' % (
        b['name'], b['actual_size'], b['expected_size'], b['actual_sha256'], b['expected_sha256'], b['error']))
if manifest_bad:
    print('RESULT FAIL (manifest mismatch)')
    sys.exit(1)

lib_props = []
for r in rows:
    p = os.path.join(LIBS, 'lib64' if r['abi'] == 'arm64' else 'lib', r['name'])
    i = elf_info(p)
    d, u = dynsyms(p)
    lib_props.append(dict(r, elf_class=i['class'], machine=i['machine'], soname=i['soname'],
                          needed=i['needed'], rpaths=i['rpaths'],
                          dynsym_defined=len(d), dynsym_undef=len(u)))

pool0 = Pool(False); pool1 = Pool(True)
bins = list_binaries()
baseline = []
for p in bins:
    cls, direct, resolved, unresolved = closure(pool0, p)
    if unresolved:
        rp = '/' + os.path.relpath(p, VENDOR)
        baseline.append({'path': rp, 'relpath': os.path.relpath(p, VENDOR),
                         'elf_class': cls, 'machine': elf_info(p)['machine'],
                         'direct_needed': direct,
                         'direct_missing_before': [n for n in direct if n in unresolved],
                         'unresolved_before': sorted(unresolved)})

target_rows = []
for b in sorted(baseline, key=lambda x: x['relpath']):
    p = os.path.join(VENDOR, b['relpath'])
    cls, direct, r0, u0 = closure(pool0, p)
    _, _, r1, u1 = closure(pool1, p)
    iface = []
    iface_names = []
    seen = set()
    for n in list(direct) + sorted(u0.keys()):
        if n in seen: continue
        seen.add(n)
        if parse_lib_version(n)[0]: iface_names.append(n)
    for n in iface_names:
        base, ver, kind = parse_lib_version(n)
        res = r1.get(n)
        prov = res['path'] if res else None
        prov_soname = elf_info(prov)['soname'] if prov and os.path.isfile(prov) else None
        p_ver = parse_lib_version(prov_soname or (n if res else ''))[1]
        iface.append({'needed': n, 'interface': base, 'kind': kind, 'requested': ver,
                      'was_missing': n in u0,
                      'resolved': bool(res), 'provided_version': p_ver,
                      'source': res['source'] if res else None,
                      'version_match': bool(res and p_ver == ver and (prov_soname in ('', n)))})
    abi_ok = all(elf_info(r1[n]['path'])['class'] == ('ELF64' if cls == 64 else 'ELF32')
                 and elf_info(r1[n]['path'])['machine'] == elf_info(p)['machine']
                 for n in direct if n in r1 and r1[n]['status'] == 'resolved')
    target_rows.append({'path': b['path'], 'relpath': b['relpath'],
                        'elf_class': cls, 'machine': b['machine'],
                        'direct_needed': direct,
                        'direct_missing_before': b['direct_missing_before'],
                        'unresolved_before': b['unresolved_before'],
                        'resolved_after': not u1,
                        'unresolved_after': sorted(u1),
                        'unresolved_after_owner': u1,
                        'closure_after_size': len(r1),
                        'abi_match': abi_ok, 'interfaces': iface})

# Interface symbols across all 24 repaired binaries.
all_iface_checks = []
for x in target_rows:
    p = os.path.join(VENDOR, x['relpath'])
    cls, direct, r1, u1 = closure(pool1, p)
    bdef, bund = dynsyms(p)
    exports = set()
    for n, rr in r1.items():
        if rr['status'] == 'resolved' and os.path.isfile(rr['path']):
            d, _ = dynsyms(rr['path']); exports.update(d.keys())
    iund = sorted(s for s in bund if s.startswith(('_ZN7android8hardware', '_ZN7android10frameworks', '_ZN7android6system')))
    missing = [s for s in iund if s not in exports]
    all_iface_checks.append({'path': x['path'], 'interface_undef': len(iund),
                             'interface_missing': len(missing), 'missing_sample': missing[:10]})

# Sample dynamic-symbol checks.
sample = ['bin/hw/android.hardware.wifi@1.0-service', 'bin/hw/wpa_supplicant',
          'bin/hw/android.hardware.cas@1.2-service-lazy',
          'bin/hw/vendor.samsung.hardware.camera.provider@4.0-service_64',
          'bin/hermesd', 'bin/wvkprov', 'bin/hw/mppserver', 'bin/hw/hostapd']
sample_checks = []
for rp in sample:
    p = os.path.join(VENDOR, rp)
    if not os.path.isfile(p): continue
    cls, direct, r1, u1 = closure(pool1, p)
    bdef, bund = dynsyms(p)
    exports = set()
    for n, rr in r1.items():
        if rr['status'] == 'resolved' and os.path.isfile(rr['path']):
            d, _ = dynsyms(rr['path']); exports.update(d.keys())
    missing_syms = sorted(s for s in bund if s not in exports)
    iund = sorted(s for s in bund if s.startswith(('_ZN7android8hardware', '_ZN7android10frameworks', '_ZN7android6system')))
    sample_checks.append({'path': '/' + rp, 'elf_class': cls, 'machine': elf_info(p)['machine'],
                          'needed': direct, 'defined_total': len(bdef), 'undef_total': len(bund),
                          'unresolved_undef_symbols': missing_syms,
                          'interface_undef': len(iund),
                          'interface_missing': len([s for s in iund if s not in exports])})

# Shared-library conflict check: vendor copies and recovered undefined symbols.
conflict_names = ['libc.so', 'liblog.so', 'libbase.so', 'libutils.so']
vendor_copies = {}
for n in conflict_names:
    found = []
    for root, _, files in os.walk(VENDOR):
        if n in files:
            p = os.path.join(root, n)
            found.append(os.path.relpath(p, VENDOR))
    vendor_copies[n] = found
provider = {}
for n in conflict_names:
    provider[n] = pool1.resolve(64, n) or pool1.resolve(32, n)
all_exports = set()
for cls in (64, 32):
    for fn, (lab, p) in pool1.index[cls].items():
        d, _ = dynsyms(p); all_exports.update(d.keys())
recovered_undef = set()
liblog_needed = set()
libc_versioned = set()
for r in rows:
    p = os.path.join(LIBS, 'lib64' if r['abi'] == 'arm64' else 'lib', r['name'])
    _, u = dynsyms(p); recovered_undef.update(u)
    out = run_readelf(p, ['--dyn-syms'])
    for line in out.splitlines():
        m = re.match(r'^\s*\d+:\s+[0-9a-fA-F]+\s+\d+\s+\S+\s+\S+\s+\S+\s+UND\s+(\S+?)(?:@(\S+))?\s*(?:\(\d+\))?\s*$', line)
        if not m: continue
        nm, ver = m.group(1), m.group(2) or ''
        if ver == 'LIBLOG': liblog_needed.add(nm)
        if ver.startswith('LIBC'): libc_versioned.add(nm + '@' + ver)
recovered_missing = sorted(s for s in recovered_undef if s not in all_exports)
liblog_info = pool1.resolve(64, 'liblog.so')
liblog_exports = set()
if liblog_info and os.path.isfile(liblog_info['path']):
    liblog_exports = set(dynsyms(liblog_info['path'])[0].keys())
liblog_missing = sorted(s for s in liblog_needed if s not in liblog_exports)

# Optional APEX payload scan for the vendor tree.
apex_libs = {}
apex_dir = os.path.join(VENDOR, 'apex')
if os.path.isdir(apex_dir):
    import tempfile
    for fn in sorted(os.listdir(apex_dir)):
        if not fn.endswith('.apex'): continue
        ap = os.path.join(apex_dir, fn); found = []
        if subprocess.run(['sh', '-c', 'command -v debugfs >/dev/null 2>&1'], capture_output=True).returncode == 0:
            tmpimg = tempfile.NamedTemporaryFile(delete=False)
            tmpimg.close()
            r = subprocess.run(f'unzip -p {ap!r} apex_payload.img > {tmpimg.name!r}', shell=True)
            if r.returncode == 0:
                for d in ('/lib64', '/lib'):
                    out = subprocess.run(['debugfs', '-R', 'ls -p ' + d, tmpimg.name],
                                         capture_output=True, text=True, errors='replace').stdout
                    for line in out.splitlines():
                        parts = line.split('/')
                        if len(parts) >= 6 and parts[-1].endswith('.so'):
                            found.append(d.strip('/') + '/' + parts[-1])
            try: os.unlink(tmpimg.name)
            except OSError: pass
        apex_libs[fn] = sorted(set(found))

all_iface_total = sum(x['interface_undef'] for x in all_iface_checks)
all_iface_missing = sum(x['interface_missing'] for x in all_iface_checks)
ifaces = [i for x in target_rows for i in x['interfaces']]
abi_bad = [x['name'] for x in lib_props if not (
    (x['abi'] == 'arm64' and x['elf_class'] == 'ELF64' and x['machine'] == 'AArch64') or
    (x['abi'] == 'arm' and x['elf_class'] == 'ELF32' and x['machine'] == 'ARM'))]
soname_bad = [x['name'] for x in lib_props if x['soname'] != x['name']]
baseline_names = sorted(set(n for x in baseline for n in x['unresolved_before']))
manifest_names = sorted(r['name'] for r in rows)
checks = {
    'manifest_48_ok': len(manifest_bad) == 0,
    'baseline_24_binaries_48_names': len(baseline) == 24 and baseline_names == manifest_names,
    'after_24_of_24_resolved': len(target_rows) == 24 and all(x['resolved_after'] for x in target_rows),
    'abi_48_ok': not abi_bad,
    'soname_48_ok': not soname_bad,
    'interfaces_all_match': all(i['resolved'] and i['version_match'] for i in ifaces),
    'interface_symbols_all_defined': all(x['interface_missing'] == 0 for x in all_iface_checks),
    'no_vendor_shared_lib_copies': all(not v for v in vendor_copies.values()),
}
result = {
    'manifest': {'rows': len(rows), 'ok': len(rows) - len(manifest_bad),
                 'bytes': sum(r['size'] for r in rows), 'bad': manifest_bad},
    'binaries_total_paths': len(bins),
    'binaries_real_elf_files': len({os.path.realpath(p) for p in bins}),
    'binaries_symlink_paths': len([p for p in bins if os.path.islink(p)]),
    'baseline_binaries': len(baseline), 'baseline_missing_edges': sum(len(x['unresolved_before']) for x in baseline),
    'baseline_names': baseline_names, 'baseline': baseline,
    'targets': target_rows, 'libs': lib_props,
    'all_interface_checks': all_iface_checks,
    'interface_summary': {'total': len(ifaces), 'matched': len([i for i in ifaces if i['resolved'] and i['version_match']]),
                          'r1_total': len([i for i in ifaces if i['was_missing']]),
                          'r1_matched': len([i for i in ifaces if i['was_missing'] and i['resolved'] and i['version_match']]),
                          'undefined_symbols': all_iface_total, 'undefined_missing': all_iface_missing},
    'samples': sample_checks,
    'conflict': {'vendor_copies': vendor_copies,
                 'providers': {k: ({kk: vv for kk, vv in v.items()} if v else None) for k, v in provider.items()},
                 'recovered_undefined_total': len(recovered_undef),
                 'recovered_undefined_missing': recovered_missing,
                 'liblog_versioned_symbols_needed': len(liblog_needed),
                 'liblog_versioned_symbols_missing': liblog_missing,
                 'libc_versioned_symbols_needed': len(libc_versioned),
                 'libc_binary_available': False},
    'apex_libs': apex_libs,
    'checks': checks,
}
if JSON_OUT:
    with open(JSON_OUT, 'w') as f: json.dump(result, f, indent=2)

print('BEFORE %d executables, %d unresolved links, %d names (match manifest: %s)' % (
    len(baseline), result['baseline_missing_edges'], len(baseline_names),
    'yes' if baseline_names == manifest_names else 'NO'))
print('AFTER %d/%d resolved, %d unresolved' % (
    len([x for x in target_rows if x['resolved_after']]), len(target_rows),
    sum(len(x['unresolved_after']) for x in target_rows)))
print('ABI 48/48: %s; SONAME 48/48: %s' % (
    'OK' if not abi_bad else 'FAIL ' + ','.join(abi_bad),
    'OK' if not soname_bad else 'FAIL ' + ','.join(soname_bad)))
print('INTERFACES %d/%d requested=provided (R1 missing %d/%d)' % (
    result['interface_summary']['matched'], len(ifaces),
    result['interface_summary']['r1_matched'], result['interface_summary']['r1_total']))
print('INTERFACE SYMBOLS %d resolved, %d missing' % (all_iface_total - all_iface_missing, all_iface_missing))
print('SHARED LIBS vendor copies: %s' % ('none' if checks['no_vendor_shared_lib_copies'] else json.dumps(vendor_copies)))
print('SHARED LIBS recovered undefined: %d total, %d not found in target providers (runtime symbols)' % (
    len(recovered_undef), len(recovered_missing)))
if recovered_missing:
    print('  unresolved runtime symbols: ' + ' '.join(recovered_missing))
print('LIBLOG versioned symbols: %d needed, %d missing in target liblog' % (len(liblog_needed), len(liblog_missing)))
print('LIBC versioned symbols: %d needed; actual runtime libc binary not present (unproven)' % len(libc_versioned))
for x in target_rows:
    print('BIN %s | direct_before=%s | closure_before=%s | remaining=%s | iface=%s' % (
        x['path'], ','.join(x['direct_missing_before']) or '-',
        ','.join(x['unresolved_before']), ','.join(x['unresolved_after']) or 'none',
        ','.join('%s@%s->%s%s' % (i['interface'], i['requested'], i['provided_version'], '*' if i['was_missing'] else '') for i in x['interfaces']) or '-'))
for x in sample_checks:
    print('SYM %s | dynsym defined=%d undef=%d | iface_undef=%d iface_missing=%d | runtime_undef=%d' % (
        x['path'], x['defined_total'], x['undef_total'], x['interface_undef'],
        x['interface_missing'], len(x['unresolved_undef_symbols'])))
failed = [k for k, v in checks.items() if not v]
print('RESULT %s%s' % ('PASS' if not failed else 'FAIL', '' if not failed else ' (' + ', '.join(failed) + ')'))
sys.exit(0 if not failed else 1)