import sys, os, json, time, subprocess, struct, re, datetime
arm = sys.argv[1]; n_target = int(sys.argv[2]) if len(sys.argv) > 2 else 5
out_dir = '/tmp/h2_lid'; os.makedirs(out_dir, exist_ok=True)

def sh(args, t=30):
    try:
        r = subprocess.run(args, capture_output=True, text=True, timeout=t)
        return r.stdout
    except Exception as e:
        return ''

def props(cls):
    out = sh(['ioreg','-r','-c',cls,'-l','-w0'])
    d = {}
    for line in out.splitlines():
        s = line.strip()
        if s.startswith('|'): s = s.lstrip('|').strip()
        m = re.match(r'^"([^"]+)" = (.*)$', s)
        if m: d[m.group(1)] = m.group(2).strip()
    return d

def pdata(s):
    if s and s.startswith('<') and s.endswith('>'):
        try: return bytes.fromhex(re.sub(r'\s+','',s[1:-1]))
        except Exception: return b''
    return b''

def msr_deltas():
    p = props('PMCDump')
    pre, post = pdata(p.get('msr-regs-presleep','')), pdata(p.get('msr-regs',''))
    def u(b):
        r = {}
        for i in range(0, len(b)-15, 16):
            m, ok, v = struct.unpack_from('<IIQ', b, i)
            if ok: r[m] = v
        return r
    a, b = u(pre), u(post)
    dt = b.get(0x10,0) - a.get(0x10,0)
    res = {}
    for m, nm in ((0x60d,'PC2'),(0x3f8,'PC3'),(0x630,'PC8'),(0x632,'PC10')):
        if dt > 0 and m in a and m in b: res[nm] = round((b[m]-a[m])*100/dt, 2)
    return res

def decode_pmc(ab):
    if len(ab) < 0x0DE8: return {}
    u32 = lambda o: struct.unpack_from('<I', ab, o)[0]
    d0, d1, d2 = u32(0x0B4), u32(0x0B8), u32(0x0BC)
    return {'dbg0':hex(d0),'dbg1':hex(d1),'dbg2':hex(d2),
            'CLKREQS_OFF': bool(d1 & (1<<7)), 'LPC_GATED': bool(d1 & (1<<6)),
            'XOSC_OFF': bool(d1 & (1<<5)), 'MAIN_PLL_OFF': bool(d1 & (1<<4)),
            'USB2_PLL_OFF': bool(d1 & (1<<1)), 'PCIE_LP': bool(d2 & (1<<6)),
            'PMSYNC_IDLE': bool(d2 & (1<<12)), 'MPHY_CORE_PG': bool(d2 & 1),
            'pprsr0':hex(u32(0x0DE0)), 'pprsr1':hex(u32(0x0DE4))}

p0 = props('S0ixStandby')
last_sc = int(p0.get('Sleep count', '0'))
results = []
res_path = os.path.join(out_dir, f'{arm}.json')
# resume if partial file exists
if os.path.exists(res_path):
    try: results = json.load(open(res_path))
    except Exception: pass
seen_sc = set(r.get('sleep_count') for r in results)
print(f'{arm} collector started, last_sc={last_sc}, have={len(results)}', flush=True)
t_deadline = time.time() + 3600
while len(results) < n_target and time.time() < t_deadline:
    time.sleep(4)
    p = props('S0ixStandby')
    sc = int(p.get('Sleep count', last_sc))
    if sc == last_sc or sc in seen_sc:
        continue
    last_sc = sc; seen_sc.add(sc)
    time.sleep(8)
    p, hb, ab = props('S0ixStandby'), None, None
    pmc_ab = pdata(p.get('PMC page after halt', ''))
    logs = sh(['log','show','--last','3m','--style','compact','--predicate','process == "powerd"'], 30)
    wlines = [l.strip()[:190] for l in logs.splitlines() if 'Wake from ' in l]
    wt = re.findall(r'WakeTime:\s*([0-9.]+)', '\n'.join(wlines))
    rec = {
        'round': len(results) + 1, 'arm': arm,
        'detected_at': datetime.datetime.now().strftime('%F %T'),
        'sleep_count': sc, 'sleep_type': p.get('Last sleep type'),
        'last_wake_source': p.get('Last wake source'),
        'blockers_halt': p.get('Last SLP_S0 blockers at halt'),
        'gating_halt_hex': p.get('Last gating status at halt'),
        'hda_pm': p.get('HDA PCI power state'),
        'rpd3': p.get('Root port D3hot last sleep'),
        'pmc': decode_pmc(pmc_ab),
        'pc_residency': msr_deltas(),
        'powerd_wake_lines': wlines[-3:],
        'waketime_sec': wt[-1] if wt else None,
    }
    results.append(rec)
    tmp = res_path + '.tmp'
    json.dump(results, open(tmp,'w'), ensure_ascii=False, indent=2)
    os.replace(tmp, res_path)
    print(f"[{arm}] round {len(results)}/{n_target} OK: sc={sc} blockers={rec['blockers_halt']} wt={rec['waketime_sec']} pc={rec['pc_residency']} clkoff={rec['pmc'].get('CLKREQS_OFF')} xosc={rec['pmc'].get('XOSC_OFF')} pclelp={rec['pmc'].get('PCIE_LP')}", flush=True)
print(f'{arm} collector finished, total={len(results)}', flush=True)
