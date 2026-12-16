import csv, hashlib, json, os, re, subprocess, sys
from collections import OrderedDict

ROOT = os.environ['HIDL_ROOT']
MANIFEST = os.environ['HIDL_MANIFEST']
LIBS = os.environ['HIDL_LIBS']
VENDOR = os.environ['HIDL_VENDOR']
SYS64 = os.environ['HIDL_SYS64']
SYS32 = os.environ['HIDL_SYS32']
SYSEXT64 = os.environ['HIDL_SYSEXT64']
SYSEXT32 = os.environ['HIDL_SYSEXT32']
APEX_DIRS64 = [p for p in os.environ['HIDL_APEX64'].split(':') if p]
APEX_DIRS32 = [p for p in os.environ['HIDL_APEX32'].split(':') if p]
JSON_OUT = os.environ['HIDL_JSON']

readelf_cache = {}
info_cache = {}

def run_readelf(path, args):
    key = (path, tuple(args))
    if key in readelf_cache: return readelf_cache[key]
    r = subprocess.run(['readelf', '-W'] + list(args) + [path],
                       capture_output=True, text=True, errors='replace')
    readelf_cache[key] = r.stdout
    return r.stdout

def is_elf(path):
    try:
        with open(path, 'rb') as f: return f.read(4) == b'\x7fELF'
    except OSError: return False

def elf_class(path):
    with open(path, 'rb') as f: h = f.read(20)
    if h[:4] != b'\x7fELF': return None
    return 64 if h[4] == 2 else 32

def elf_info(path):
    if path in info_cache: return info_cache[path]
    hdr = run_readelf(path, ['-h'])
    dyn = run_readelf(path, ['-d'])
    m = re.search(r'^\s*Class:\s+(\S+)', hdr, re.M)
    cls = m.group(1) if m else '?'
    m = re.search(r'^\s*Machine:\s+(.+?)\s*$', hdr, re.M)
    mach = m.group(1) if m else '?'
    needed = re.findall(r'\(NEEDED\)\s+Shared library: \[(.*?)\]', dyn)
    m = re.search(r'\(SONAME\)\s+Library soname: \[(.*?)\]', dyn)
    soname = m.group(1) if m else ''
    rpaths = []
    for mm in re.finditer(r'\((RPATH|RUNPATH)\)\s+Library (?:rpath|runpath): \[(.*?)\]', dyn):
        rpaths.append(mm.group(2))
    ri = {'class': cls, 'machine': mach, 'needed': needed, 'soname': soname, 'rpaths': rpaths}
    info_cache[path] = ri
    return ri

def dynsyms(path):
    key = ('SYMS', path)
    if key in readelf_cache: return readelf_cache[key]
    out = run_readelf(path, ['--dyn-syms'])
    defined, undef = {}, set()
    for line in out.splitlines():
        m = re.match(r'^\s*\d+:\s+[0-9a-fA-F]+\s+\d+\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s*(.*)$', line)
        if not m: continue
        typ, bind, vis, ndx, name = m.groups()
        name = name.strip().split()[0] if name.strip() else ''
        if '@' in name: name = name.split('@', 1)[0]
        if not name: continue
        if ndx == 'UND':
            if bind in ('GLOBAL', 'WEAK', 'UNIQUE'): undef.add(name)
        elif bind in ('GLOBAL', 'WEAK', 'UNIQUE'):
            defined[name] = {'type': typ, 'bind': bind, 'vis': vis}
    readelf_cache[key] = (defined, undef)
    return defined, undef

def parse_lib_version(name):
    m = re.match(r'^(android\.[^@]+?)@(\d+\.\d+)\.so$', name)
    if m: return m.group(1), m.group(2), 'HIDL'
    m = re.match(r'^(android\.[^@]+?)-(V\d+)-ndk(?:_platform)?\.so$', name)
    if m: return m.group(1), m.group(2), 'AIDL-NDK'
    return None, None, None

class Pool:
    def __init__(self, inject):
        self.dirs = {
            64: [('vendor', os.path.join(VENDOR, 'lib64'))],
            32: [('vendor', os.path.join(VENDOR, 'lib'))],
        }
        if SYSEXT64: self.dirs[64].append(('system_ext', SYSEXT64))
        if SYSEXT32: self.dirs[32].append(('system_ext', SYSEXT32))
        for p in APEX_DIRS64: self.dirs[64].append(('apex', p))
        for p in APEX_DIRS32: self.dirs[32].append(('apex', p))
        self.dirs[64].append(('system', SYS64))
        self.dirs[32].append(('system', SYS32))
        if inject:
            self.dirs[64].append(('system_injected', os.path.join(LIBS, 'lib64')))
            self.dirs[32].append(('system_injected', os.path.join(LIBS, 'lib')))
        self.index = {64: {}, 32: {}}
        self.symlinks = {64: {}, 32: {}}
        for cls in (64, 32):
            for label, d in self.dirs[cls]:
                if not d or not os.path.isdir(d): continue
                # Search every real library root, including vendor/lib64/vndk
                # and other subdirectories. Top-level files keep priority.
                for root, dirs, files in os.walk(d):
                    dirs.sort()
                    for fn in sorted(files):
                        p = os.path.join(root, fn)
                        if os.path.islink(p):
                            tgt = os.readlink(p)
                            if tgt.startswith('/apex/com.android.runtime/'):
                                self.symlinks[cls].setdefault(fn, (label, p, tgt))
                                continue
                            if label == 'vendor' and tgt.startswith('/vendor/'):
                                tp = os.path.join(VENDOR, tgt[len('/vendor/'):])
                                if os.path.isfile(tp) and is_elf(tp):
                                    self.index[cls].setdefault(fn, (label, tp))
                            continue
                        if os.path.isfile(p) and is_elf(p):
                            self.index[cls].setdefault(fn, (label, p))
    def resolve(self, cls, name):
        if name in self.index[cls]:
            label, p = self.index[cls][name]
            return {'status': 'resolved', 'source': label, 'path': p}
        if name in self.symlinks[cls]:
            label, p, tgt = self.symlinks[cls][name]
            return {'status': 'resolved-symlink', 'source': 'apex-runtime', 'path': p, 'target': tgt}
        return None

def closure(pool, binary):
    cls = elf_class(binary)
    direct = elf_info(binary)['needed']
    resolved = OrderedDict(); unresolved = OrderedDict()
    def visit(owner, name):
        if name in resolved or (name, owner) in unresolved: return
        r = pool.resolve(cls, name)
        if r is None:
            unresolved[name] = owner; return
        resolved[name] = dict(r, owner=owner)
        if r['status'] != 'resolved': return
        p = r['path']
        if not is_elf(p): return
        if r['source'] not in ('vendor', 'system_ext', 'system_injected'): return
        for dep in elf_info(p)['needed']:
            visit(name, dep)
    for n in direct: visit(os.path.basename(binary), n)
    return cls, direct, resolved, unresolved

def list_binaries():
    out = []
    base = os.path.join(VENDOR, 'bin')
    for root, _, files in os.walk(base):
        for fn in sorted(files):
            p = os.path.join(root, fn)
            if os.path.isfile(p) and is_elf(p): out.append(p)
    return sorted(set(out))
