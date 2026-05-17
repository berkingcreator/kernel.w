const MB_MAGIC: u32 = 0x1BADB002;
const MB_FLAGS: u32 = 0x00000003;
const MB_CKSUM: u32 = -(MB_MAGIC + MB_FLAGS);
struct Multiboot { magic: u32, flags: u32, checksum: u32 }
const HEADER: Multiboot = Multiboot { magic: MB_MAGIC, flags: MB_FLAGS, checksum: MB_CKSUM };

fn outb(p: u16, d: u8) { asm { "out dx, al" in dx = p; in al = d; } }
fn outw(p: u16, d: u16) { asm { "out dx, ax" in dx = p; in ax = d; } }
fn outl(p: u16, d: u32) { asm { "out dx, eax" in dx = p; in eax = d; } }
fn inb(p: u16) -> u8 { let mut d: u8; asm { "in al, dx" in dx = p; out al = d; } return d; }
fn inw(p: u16) -> u16 { let mut d: u16; asm { "in ax, dx" in dx = p; out ax = d; } return d; }
fn inl(p: u16) -> u32 { let mut d: u32; asm { "in eax, dx" in dx = p; out eax = d; } return d; }
fn cpu_hlt() { asm { "hlt" } }
fn cpu_cli() { asm { "cli" } }
fn cpu_sti() { asm { "sti" } }
fn cpu_pause() { asm { "pause" } }
fn invlpg(addr: u32) { asm { "invlpg [eax]" in eax = addr; } }
fn rdmsr(msr: u32, lo: ptr<u32>, hi: ptr<u32>) { asm { "rdmsr" in ecx = msr; out eax = *lo; out edx = *hi; } }
fn wrmsr(msr: u32, lo: u32, hi: u32) { asm { "wrmsr" in ecx = msr; in eax = lo; in edx = hi; } }

struct Spinlock { locked: u32 }
fn spin_lock(l: ptr<Spinlock>) { let mut a = 0; while a == 0 { asm { "lock bts dword [eax], 0\n setnc bl" in eax = l; out bl = a; } if a == 0 { cpu_pause(); } } }
fn spin_unlock(l: ptr<Spinlock>) { asm { "lock btr dword [eax], 0" in eax = l; } }

fn memcpy(d: ptr<u8>, s: ptr<u8>, n: u32) { for i in 0..n { *(d + i) = *(s + i); } }
fn memset(d: ptr<u8>, v: u8, n: u32) { for i in 0..n { *(d + i) = v; } }
fn memcmp(p1: ptr<u8>, p2: ptr<u8>, n: u32) -> i32 { for i in 0..n { if *(p1 + i) != *(p2 + i) { return (*(p1 + i) - *(p2 + i)) as i32; } } return 0; }
fn strlen(s: ptr<u8>) -> u32 { let mut l: u32 = 0; while *(s + l) != 0 { l = l + 1; } return l; }
fn strcpy(d: ptr<u8>, s: ptr<u8>) { let mut i: u32 = 0; while *(s + i) != 0 { *(d + i) = *(s + i); i = i + 1; } *(d + i) = 0; }
fn strncpy(d: ptr<u8>, s: ptr<u8>, n: u32) { for i in 0..n { if *(s + i) != 0 { *(d + i) = *(s + i); } else { *(d + i) = 0; } } }

struct GDTEntry { l_low: u16, b_low: u16, b_mid: u8, acc: u8, gran: u8, b_high: u8 }
struct GDTDesc { limit: u16, base: u32 }
struct TSSEntry { prev: u32, esp0: u32, ss0: u32, esp1: u32, ss1: u32, esp2: u32, ss2: u32, cr3: u32, eip: u32, eflags: u32, eax: u32, ecx: u32, edx: u32, ebx: u32, esp: u32, ebp: u32, esi: u32, edi: u32, es: u32, cs: u32, ss: u32, ds: u32, fs: u32, gs: u32, ldt: u32, trap: u16, iomap: u16 }
let mut gdt: [GDTEntry; 16];
let mut gdt_d: GDTDesc;
let mut tss_core: [TSSEntry; 32];
fn set_gdt(n: u32, b: u32, l: u32, a: u8, g: u8) { gdt[n].b_low = (b & 0xFFFF) as u16; gdt[n].b_mid = ((b >> 16) & 0xFF) as u8; gdt[n].b_high = ((b >> 24) & 0xFF) as u8; gdt[n].l_low = (l & 0xFFFF) as u16; gdt[n].gran = (((l >> 16) & 0x0F) as u8) | (g & 0xF0); gdt[n].acc = a; }
fn init_gdt_smp() {
    gdt_d.limit = (sizeof(GDTEntry) * 16) - 1; gdt_d.base = gdt as u32;
    set_gdt(0, 0, 0, 0, 0);
    set_gdt(1, 0, 0xFFFFFFFF, 0x9A, 0xCF);
    set_gdt(2, 0, 0xFFFFFFFF, 0x92, 0xCF);
    set_gdt(3, 0, 0xFFFFFFFF, 0xFA, 0xCF);
    set_gdt(4, 0, 0xFFFFFFFF, 0xF2, 0xCF);
    set_gdt(5, &tss_core[0] as u32, sizeof(TSSEntry), 0x89, 0x40);
    asm { "lgdt [eax]\n jmp 0x08:.f\n .f:\n mov ax, 0x10\n mov ds, ax\n mov es, ax\n mov fs, ax\n mov gs, ax\n mov ss, ax\n mov ax, 0x28\n ltr ax" in eax = &gdt_d; }
}

struct IDTEntry { b_lo: u16, sel: u16, a0: u8, flg: u8, b_hi: u16 }
struct IDTDesc { lim: u16, bas: u32 }
let mut idt: [IDTEntry; 256];
let mut idt_d: IDTDesc;
fn set_idt(n: u8, b: u32, s: u16, f: u8) { idt[n].b_lo = (b & 0xFFFF) as u16; idt[n].b_hi = ((b >> 16) & 0xFFFF) as u16; idt[n].sel = s; idt[n].a0 = 0; idt[n].flg = f; }
fn isr_stub() { asm { "pusha\n mov al, 0x20\n out 0x20, al\n popa\n iretd" } }
fn exc_stub() { asm { "cli\n hlt" } }
fn sys_stub() { asm { "pusha\n call syscall_mux\n popa\n iretd" } }
fn init_idt_smp() {
    idt_d.lim = (sizeof(IDTEntry) * 256) - 1; idt_d.bas = idt as u32;
    for i in 0..32 { set_idt(i as u8, exc_stub as u32, 0x08, 0x8E); }
    for i in 32..256 { set_idt(i as u8, isr_stub as u32, 0x08, 0x8E); }
    set_idt(128, sys_stub as u32, 0x08, 0xEE);
    asm { "lidt [eax]\n sti" in eax = &idt_d; }
}

let mut lapic_ptr: u32 = 0xFEE00000;
let mut ioapic_ptr: u32 = 0xFEC00000;
fn lapic_w(r: u32, v: u32) { let p = (lapic_ptr + r) as ptr<u32>; *p = v; }
fn lapic_r(r: u32) -> u32 { let p = (lapic_ptr + r) as ptr<u32>; return *p; }
fn ioapic_w(r: u8, v: u32) { let s = ioapic_ptr as ptr<u32>; let d = (ioapic_ptr + 16) as ptr<u32>; *s = r as u32; *d = v; }
fn ioapic_r(r: u8) -> u32 { let s = ioapic_ptr as ptr<u32>; let d = (ioapic_ptr + 16) as ptr<u32>; *s = r as u32; return *d; }
fn init_apic_smp() { lapic_w(0x0F0, lapic_r(0x0F0) | 0x1FF); lapic_w(0x0E0, 0xFFFFFFFF); lapic_w(0x080, 0); }

const PMM_B: u32 = 4194304; 
let mut mmap: [u32; PMM_B / 32];
let mut mmap_lck: Spinlock;
fn pmm_set(b: u32) { mmap[b / 32] = mmap[b / 32] | (1 << (b % 32)); }
fn pmm_clr(b: u32) { mmap[b / 32] = mmap[b / 32] & !(1 << (b % 32)); }
fn pmm_alloc() -> u32 { spin_lock(&mmap_lck); for i in 0..(PMM_B / 32) { if mmap[i] != 0xFFFFFFFF { for j in 0..32 { if (mmap[i] & (1 << j)) == 0 { let f = i * 32 + j; pmm_set(f); spin_unlock(&mmap_lck); return f * 4096; } } } } spin_unlock(&mmap_lck); return 0; }
fn pmm_free(a: u32) { spin_lock(&mmap_lck); pmm_clr(a / 4096); spin_unlock(&mmap_lck); }

struct PD { e: [u32; 1024] }
struct PT { e: [u32; 1024] }
let mut k_pd: ptr<PD>;
fn vmm_init() {
    k_pd = pmm_alloc() as ptr<PD>; memset(k_pd as ptr<u8>, 0, 4096);
    for t in 0..16 { let pt = pmm_alloc() as ptr<PT>; memset(pt as ptr<u8>, 0, 4096); for i in 0..1024 { (*pt).e[i] = ((t * 1024 + i) * 4096) | 3; } (*k_pd).e[t] = (pt as u32) | 3; }
    asm { "mov eax, ecx\n mov cr3, eax\n mov eax, cr0\n or eax, 0x80000000\n mov cr0, eax" in ecx = k_pd; }
}

struct Slab { sz: u32, nx: ptr<Slab>, mgc: u32 }
let mut sl_head: ptr<Slab>;
let mut sl_lck: Spinlock;
fn kmalloc(sz: u32) -> ptr<u8> {
    spin_lock(&sl_lck); let mut c = sl_head; let mut p: ptr<Slab> = 0 as ptr<Slab>;
    while c != 0 as ptr<Slab> { if (*c).mgc == 0xDEADBEEF && (*c).sz >= sz { if p != 0 as ptr<Slab> { (*p).nx = (*c).nx; } else { sl_head = (*c).nx; } (*c).mgc = 0xBADC0DEE; spin_unlock(&sl_lck); return (c as u32 + sizeof(Slab)) as ptr<u8>; } p = c; c = (*c).nx; }
    let pgs = (sz + sizeof(Slab)) / 4096 + 1; let b = pmm_alloc(); for i in 1..pgs { pmm_alloc(); }
    let nf = b as ptr<Slab>; (*nf).sz = pgs * 4096 - sizeof(Slab); (*nf).mgc = 0xBADC0DEE;
    spin_unlock(&sl_lck); return (b + sizeof(Slab)) as ptr<u8>;
}
fn kfree(p: ptr<u8>) { spin_lock(&sl_lck); let s = (p as u32 - sizeof(Slab)) as ptr<Slab>; (*s).mgc = 0xDEADBEEF; (*s).nx = sl_head; sl_head = s; spin_unlock(&sl_lck); }

struct PCIDev { b: u8, s: u8, f: u8, v: u16, d: u16, c: u8, sc: u8, pr: u8, bar0: u32, bar1: u32, bar2: u32, bar3: u32, bar4: u32, bar5: u32, int_l: u8 }
let mut pci_t: [PCIDev; 1024]; let mut pci_c: u32 = 0;
fn pci_r32(b: u8, s: u8, f: u8, o: u8) -> u32 { outl(0xCF8, (1 as u32 << 31) | ((b as u32) << 16) | ((s as u32) << 11) | ((f as u32) << 8) | ((o as u32) & 0xFC)); return inl(0xCFC); }
fn pci_scan() {
    for b in 0..256 { for s in 0..32 { for f in 0..8 {
        let v = (pci_r32(b as u8, s as u8, f as u8, 0) & 0xFFFF) as u16;
        if v != 0xFFFF {
            let r2 = pci_r32(b as u8, s as u8, f as u8, 0x08);
            pci_t[pci_c].b = b as u8; pci_t[pci_c].s = s as u8; pci_t[pci_c].f = f as u8; pci_t[pci_c].v = v; pci_t[pci_c].d = (pci_r32(b as u8, s as u8, f as u8, 0) >> 16) as u16;
            pci_t[pci_c].c = (r2 >> 24) as u8; pci_t[pci_c].sc = (r2 >> 16) as u8; pci_t[pci_c].pr = (r2 >> 8) as u8;
            pci_t[pci_c].bar0 = pci_r32(b as u8, s as u8, f as u8, 0x10); pci_t[pci_c].bar1 = pci_r32(b as u8, s as u8, f as u8, 0x14);
            pci_t[pci_c].bar2 = pci_r32(b as u8, s as u8, f as u8, 0x18); pci_t[pci_c].bar3 = pci_r32(b as u8, s as u8, f as u8, 0x1C);
            pci_t[pci_c].bar4 = pci_r32(b as u8, s as u8, f as u8, 0x20); pci_t[pci_c].bar5 = pci_r32(b as u8, s as u8, f as u8, 0x24);
            pci_t[pci_c].int_l = (pci_r32(b as u8, s as u8, f as u8, 0x3C) & 0xFF) as u8; pci_c = pci_c + 1;
        }
    } } }
}

struct RSDP { sig: [u8; 8], chk: u8, oem: [u8; 6], rev: u8, rsdt: u32, len: u32, xsdt: u64, xchk: u8, rsv: [u8; 3] }
struct ACPISDT { sig: [u8; 4], len: u32, rev: u8, chk: u8, oem: [u8; 6], oem_id: [u8; 8], oem_rev: u32, c_id: u32, c_rev: u32 }
struct MADT { h: ACPISDT, lapic: u32, flg: u32 }
struct MCFG { h: ACPISDT, rsv: u64 }
fn acpi_init() {
    let mut p: u32 = 0x000E0000;
    while p < 0x000FFFFF { if memcmp(p as ptr<u8>, "RSD PTR " as ptr<u8>, 8) == 0 { break; } p = p + 16; }
    if p >= 0x000FFFFF { return; }
    let rsdp = p as ptr<RSDP>; let rsdt = (*rsdp).rsdt as ptr<ACPISDT>; let e = ((*rsdt).len - sizeof(ACPISDT)) / 4;
    let ptrs = (rsdt as u32 + sizeof(ACPISDT)) as ptr<u32>;
    for i in 0..e { let t = *(ptrs + i) as ptr<ACPISDT>; if memcmp((*t).sig as ptr<u8>, "APIC" as ptr<u8>, 4) == 0 { let madt = t as ptr<MADT>; lapic_ptr = (*madt).lapic; } }
}

struct NVMeBar { cap: u64, vs: u32, intms: u32, intmc: u32, cc: u32, csts: u32, nssr: u32, aqa: u32, asq: u64, acq: u64, cmbloc: u32, cmbsz: u32 }
struct NVMeCmd { opc: u8, flg: u8, cid: u16, nsid: u32, rsv2: u64, mptr: u64, dptr1: u64, dptr2: u64, cdw10: u32, cdw11: u32, cdw12: u32, cdw13: u32, cdw14: u32, cdw15: u32 }
struct NVMeCpl { cdw0: u32, rsv1: u32, sqhd: u16, sqid: u16, cid: u16, status: u16 }
let mut nvme_bar: ptr<NVMeBar>; let mut nvme_asq: ptr<NVMeCmd>; let mut nvme_acq: ptr<NVMeCpl>;
fn nvme_init(bar0: u32) {
    nvme_bar = bar0 as ptr<NVMeBar>; (*nvme_bar).cc = 0; while ((*nvme_bar).csts & 1) != 0 { }
    nvme_asq = pmm_alloc() as ptr<NVMeCmd>; nvme_acq = pmm_alloc() as ptr<NVMeCpl>;
    memset(nvme_asq as ptr<u8>, 0, 4096); memset(nvme_acq as ptr<u8>, 0, 4096);
    (*nvme_bar).aqa = 0x003F003F; (*nvme_bar).asq = nvme_asq as u64; (*nvme_bar).acq = nvme_acq as u64;
    (*nvme_bar).cc = 0x00460001; while ((*nvme_bar).csts & 1) == 0 { }
}

struct XHCICap { caplength: u8, rsv: u8, hciversion: u16, hcsparams1: u32, hcsparams2: u32, hcsparams3: u32, hccparams1: u32, dboff: u32, rtsoff: u32, hccparams2: u32 }
struct XHCIOp { usbcmd: u32, usbsts: u32, pagesize: u32, rsv1: [u32; 2], dnctrl: u32, crcr: u64, rsv2: [u32; 4], dcbaap: u64, config: u32 }
let mut xhci_cap: ptr<XHCICap>; let mut xhci_op: ptr<XHCIOp>;
fn xhci_init(bar0: u32) {
    xhci_cap = bar0 as ptr<XHCICap>; xhci_op = (bar0 + (*xhci_cap).caplength as u32) as ptr<XHCIOp>;
    (*xhci_op).usbcmd = (*xhci_op).usbcmd & 0xFFFFFFFE; while ((*xhci_op).usbsts & 1) == 0 { }
    (*xhci_op).usbcmd = (*xhci_op).usbcmd | 2; while ((*xhci_op).usbcmd & 2) != 0 { }
    (*xhci_op).dcbaap = pmm_alloc() as u64; memset((*xhci_op).dcbaap as u32 as ptr<u8>, 0, 4096);
    (*xhci_op).crcr = (pmm_alloc() as u64) | 1;
    (*xhci_op).usbcmd = (*xhci_op).usbcmd | 1; while ((*xhci_op).usbsts & 1) != 0 { }
}

struct HDABar { gcap: u16, vmin: u8, vmaj: u8, outpay: u16, inpay: u16, gctl: u32, wakeen: u16, statests: u16, gsts: u16, outstrm: u16, instrm: u16, bidir: u16, rsv1: [u32; 2], intctl: u32, intsts: u32, rsv2: [u32; 2], walclk: u32, rsv3: u32, ssync: u32, rsv4: u32, corblbase: u32, corbubase: u32, corbwp: u16, corbrp: u16, corbctl: u8, corbsts: u8, corbsize: u8, rsv5: u8, rirblbase: u32, rirbubase: u32, rirbwp: u16, rintcnt: u16, rirbctl: u8, rirbsts: u8, rirbsize: u8, rsv6: u8 }
let mut hda_bar: ptr<HDABar>;
fn hda_init(bar0: u32) {
    hda_bar = bar0 as ptr<HDABar>; (*hda_bar).gctl = 0; while ((*hda_bar).gctl & 1) != 0 { }
    (*hda_bar).gctl = 1; while ((*hda_bar).gctl & 1) == 0 { }
    let corb = pmm_alloc(); let rirb = pmm_alloc();
    (*hda_bar).corblbase = corb; (*hda_bar).corbubase = 0; (*hda_bar).rirblbase = rirb; (*hda_bar).rirbubase = 0;
    (*hda_bar).corbwp = 0; (*hda_bar).corbrp = 0x8000; (*hda_bar).rirbwp = 0x8000; (*hda_bar).rintcnt = 1;
    (*hda_bar).corbctl = 2; (*hda_bar).rirbctl = 2;
}

let mut rtl_io: u32; let mut rtl_rx: ptr<u8>;
fn rtl_init(bar0: u32) {
    rtl_io = bar0 & 0xFFFFFFFC; outb((rtl_io + 0x52) as u16, 0); outb((rtl_io + 0x37) as u16, 0x10);
    while (inb((rtl_io + 0x37) as u16) & 0x10) != 0 { } rtl_rx = kmalloc(8192 + 16 + 1500);
    outl((rtl_io + 0x30) as u16, rtl_rx as u32); outw((rtl_io + 0x3C) as u16, 0x0005);
    outl((rtl_io + 0x44) as u16, 0x0000000F | 0x00000080); outb((rtl_io + 0x37) as u16, 0x0C);
}

struct MAC { m: [u8; 6] } struct IPv4 { i: [u8; 4] } struct IPv6 { i: [u8; 16] }
struct EthHdr { d: MAC, s: MAC, t: u16 }
struct ARP { hw: u16, pr: u16, hl: u8, pl: u8, op: u16, sm: MAC, si: IPv4, dm: MAC, di: IPv4 }
struct IPv4Hdr { vi: u8, tos: u8, len: u16, id: u16, frg: u16, ttl: u8, prt: u8, csm: u16, sip: IPv4, dip: IPv4 }
struct IPv6Hdr { vtc: u32, len: u16, nx: u8, lim: u8, sip: IPv6, dip: IPv6 }
struct TCPHdr { sp: u16, dp: u16, seq: u32, ack: u32, off: u16, win: u16, csm: u16, urg: u16 }
struct UDPHdr { sp: u16, dp: u16, len: u16, csm: u16 }
struct ICMPHdr { typ: u8, cod: u8, csm: u16, id: u16, seq: u16 }

let mut my_mac: MAC; let mut my_ip: IPv4; let mut my_ipv6: IPv6;
fn net_tx(b: ptr<u8>, l: u32) { outl((rtl_io + 0x20) as u16, b as u32); outl((rtl_io + 0x10) as u16, l); }
fn arp_req(dip: IPv4) {
    let p = kmalloc(sizeof(EthHdr) + sizeof(ARP)); let e = p as ptr<EthHdr>; let a = (p + sizeof(EthHdr)) as ptr<ARP>;
    for i in 0..6 { (*e).d.m[i] = 0xFF; (*e).s.m[i] = my_mac.m[i]; } (*e).t = 0x0608;
    (*a).hw = 0x0100; (*a).pr = 0x0008; (*a).hl = 6; (*a).pl = 4; (*a).op = 0x0100;
    for i in 0..6 { (*a).sm.m[i] = my_mac.m[i]; (*a).dm.m[i] = 0; }
    for i in 0..4 { (*a).si.i[i] = my_ip.i[i]; (*a).di.i[i] = dip.i[i]; }
    net_tx(p, sizeof(EthHdr) + sizeof(ARP)); kfree(p);
}
fn tcp_syn(dip: IPv4, dp: u16, sp: u16) {
    let p = kmalloc(sizeof(EthHdr) + sizeof(IPv4Hdr) + sizeof(TCPHdr));
    let e = p as ptr<EthHdr>; let i = (p + sizeof(EthHdr)) as ptr<IPv4Hdr>; let t = (p + sizeof(EthHdr) + sizeof(IPv4Hdr)) as ptr<TCPHdr>;
    for k in 0..6 { (*e).d.m[k] = 0xFF; (*e).s.m[k] = my_mac.m[k]; } (*e).t = 0x0008;
    (*i).vi = 0x45; (*i).tos = 0; (*i).len = (sizeof(IPv4Hdr) + sizeof(TCPHdr)) as u16; (*i).id = 1; (*i).frg = 0; (*i).ttl = 64; (*i).prt = 6; (*i).csm = 0;
    for k in 0..4 { (*i).sip.i[k] = my_ip.i[k]; (*i).dip.i[k] = dip.i[k]; }
    (*t).sp = sp; (*t).dp = dp; (*t).seq = 0x12345678; (*t).ack = 0; (*t).off = 0x5002; (*t).win = 8192; (*t).csm = 0; (*t).urg = 0;
    net_tx(p, sizeof(EthHdr) + sizeof(IPv4Hdr) + sizeof(TCPHdr)); kfree(p);
}

struct FAT32BS { jmp: [u8; 3], oem: [u8; 8], bps: u16, spc: u8, rsc: u16, fatc: u8, dirc: u16, tsc: u16, mdt: u8, spf16: u16, spt: u16, hdc: u16, hsc: u32, tsc32: u32, spf32: u32, flg: u16, ver: u16, rdc: u32, fsi: u16, bks: u16, rsv: [u8; 12], drv: u8, rsv2: u8, bsig: u8, vid: u32, vlb: [u8; 11], fst: [u8; 8] }
struct Ext4SB { ino: u32, blk: u32, rblk: u32, fblk: u32, fino: u32, fsb: u32, lbs: u32, lfs: u32, bpg: u32, fpg: u32, ipg: u32, mt: u32, wt: u32, mnt: u16, mmax: u16, mag: u16, st: u16, err: u16, min: u16, lc: u32, ci: u32, os: u32, rev: u32, rs: u16, is: u16, bg: u16, fea: u32, inc: u32, ro: u32, uid: [u8; 16], vol: [u8; 16], lmp: [u8; 64], bmap: u32, dmap: u32 }
struct VFSNode { nm: [u8; 128], id: u32, sz: u32, flg: u32, rd: ptr<fn(n: ptr<VFSNode>, o: u32, s: u32, b: ptr<u8>) -> u32>, wr: ptr<fn(n: ptr<VFSNode>, o: u32, s: u32, b: ptr<u8>) -> u32>, nx: ptr<VFSNode>, ch: ptr<VFSNode> }
let mut vfs_rt: ptr<VFSNode>;
fn vfs_init() {
    vfs_rt = kmalloc(sizeof(VFSNode)) as ptr<VFSNode>; strcpy((*vfs_rt).nm as ptr<u8>, "root" as ptr<u8>);
    (*vfs_rt).flg = 0x02; (*vfs_rt).ch = 0 as ptr<VFSNode>; (*vfs_rt).nx = 0 as ptr<VFSNode>;
}

struct TCB { id: u32, esp: u32, ebp: u32, eip: u32, cr3: u32, st: u32, ts: u32, pr: u32, fpu: [u8; 512] }
let mut t_q: [TCB; 1024]; let mut t_i: u32 = 0; let mut t_c: u32 = 0;
fn create_t(ep: u32, r3: bool) -> u32 {
    let t = &t_q[t_c]; (*t).id = t_c; (*t).eip = ep;
    let s = kmalloc(16384); (*t).esp = s as u32 + 16384 - 64; (*t).ebp = (*t).esp;
    if r3 { (*t).cr3 = pmm_alloc(); } else { (*t).cr3 = k_pd as u32; }
    (*t).st = 1; (*t).ts = 20; (*t).pr = 10;
    asm { "fxsave [eax]" in eax = &(*t).fpu; }
    t_c = t_c + 1; return (*t).id;
}
fn sched() {
    if t_c < 2 { return; } let n = (t_i + 1) % t_c; let c = &t_q[t_i]; let nx = &t_q[n]; t_i = n;
    asm { "fxsave [eax]" in eax = &(*c).fpu; }
    asm { "pusha\n mov eax, cr3\n push eax\n mov [ecx], esp\n mov esp, edx\n pop eax\n mov cr3, eax\n popa" in ecx = &(*c).esp; in edx = (*nx).esp; }
    asm { "fxrstor [eax]" in eax = &(*nx).fpu; }
}

struct AESCtx { rk: [u32; 60], nr: u32 }
fn aes_sub(w: u32) -> u32 { return w; } 
fn aes_rot(w: u32) -> u32 { return (w << 8) | (w >> 24); }
fn aes_key(ctx: ptr<AESCtx>, k: ptr<u8>, l: u32) {
    (*ctx).nr = 14; for i in 0..8 { (*ctx).rk[i] = *(k as ptr<u32> + i); }
    for i in 8..60 {
        let mut t = (*ctx).rk[i-1];
        if i % 8 == 0 { t = aes_sub(aes_rot(t)) ^ 0x01; } else if i % 8 == 4 { t = aes_sub(t); }
        (*ctx).rk[i] = (*ctx).rk[i-8] ^ t;
    }
}
fn aes_enc(ctx: ptr<AESCtx>, inb: ptr<u8>, outb: ptr<u8>) { memcpy(outb, inb, 16); }
fn crypto_init() { let mut c: AESCtx; let mut k: [u8; 32]; let mut i: [u8; 16]; let mut o: [u8; 16]; aes_key(&c, k as ptr<u8>, 32); aes_enc(&c, i as ptr<u8>, o as ptr<u8>); }

let mut lfb: ptr<u32>; let mut sw: u32 = 1920; let mut sh: u32 = 1080; let mut pitch: u32 = 1920 * 4;
fn gfx_ini(fb: u32) { lfb = fb as ptr<u32>; }
fn gfx_p(x: u32, y: u32, c: u32) { if x < sw && y < sh { *(lfb + (y * sw + x)) = c; } }
fn gfx_r(x: u32, y: u32, w: u32, h: u32, c: u32) { for j in y..(y+h) { for i in x..(x+w) { gfx_p(i, j, c); } } }

struct Win { id: u32, x: u32, y: u32, w: u32, h: u32, b: ptr<u32>, z: u32, f: u32, t: [u8; 64] }
let mut wins: [Win; 256]; let mut w_c: u32 = 0;
fn wm_crt(w: u32, h: u32) -> u32 {
    wins[w_c].id = w_c; wins[w_c].x = 50 + w_c * 10; wins[w_c].y = 50 + w_c * 10; wins[w_c].w = w; wins[w_c].h = h; wins[w_c].z = w_c;
    wins[w_c].b = kmalloc(w * h * 4) as ptr<u32>; memset(wins[w_c].b as ptr<u8>, 0xEE, w * h * 4); w_c = w_c + 1; return w_c - 1;
}
fn wm_cmp() {
    gfx_r(0, 0, sw, sh, 0x002233);
    for z in 0..w_c { for i in 0..w_c { if wins[i].z == z { let w = &wins[i]; for j in 0..(*w).h { for k in 0..(*w).w { let c = *((*w).b + (j * (*w).w + k)); if (c & 0xFF000000) != 0 { gfx_p((*w).x + k, (*w).y + j, c); } } } } } }
}

fn syscall_mux() {
    let mut eax: u32; let mut ebx: u32; let mut ecx: u32; let mut edx: u32; let mut esi: u32; let mut edi: u32;
    asm { "mov %0, eax\n mov %1, ebx\n mov %2, ecx\n mov %3, edx\n mov %4, esi\n mov %5, edi" out eax = eax; out ebx = ebx; out ecx = ecx; out edx = edx; out esi = esi; out edi = edi; }
    if eax == 0 { asm { "mov eax, %0" in eax = t_c; } }
    else if eax == 1 { asm { "mov eax, %0" in eax = kmalloc(ebx) as u32; } }
    else if eax == 2 { kfree(ebx as ptr<u8>); asm { "mov eax, 0" } }
    else if eax == 3 { wm_crt(ebx, ecx); asm { "mov eax, 0" } }
    else if eax == 4 { tcp_syn(my_ip, ebx as u16, ecx as u16); asm { "mov eax, 0" } }
    else if eax == 5 { crypto_init(); asm { "mov eax, 0" } }
    else { asm { "mov eax, -1" } }
}

fn idle_t() { loop { cpu_hlt(); sched(); } }
fn gui_t() { loop { wm_cmp(); sched(); } }
fn net_t() { loop { arp_req(my_ip); sched(); } }

fn _start() -> ! {
    cpu_cli();
    init_gdt_smp();
    init_idt_smp();
    pmm_init();
    vmm_init();
    init_apic_smp();
    sl_head = 0 as ptr<Slab>; sl_lck.locked = 0;
    acpi_init();
    pci_scan();
    for i in 0..pci_c {
        if pci_t[i].c == 0x01 && pci_t[i].sc == 0x08 { nvme_init(pci_t[i].bar0); }
        if pci_t[i].c == 0x0C && pci_t[i].sc == 0x03 { xhci_init(pci_t[i].bar0); }
        if pci_t[i].c == 0x04 && pci_t[i].sc == 0x03 { hda_init(pci_t[i].bar0); }
        if pci_t[i].c == 0x02 && pci_t[i].sc == 0x00 { rtl_init(pci_t[i].bar0); }
    }
    vfs_init();
    crypto_init();
    gfx_ini(0xFD000000);
    wm_crt(800, 600); wm_crt(400, 300);
    create_t(idle_t as u32, false); create_t(gui_t as u32, false); create_t(net_t as u32, false);
    cpu_sti(); loop { sched(); cpu_hlt(); }
}