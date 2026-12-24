//! Compare le processeur au C++ de référence, instruction par instruction :
//! registres, WZ, cycles et ordre des accès au bus. Les empreintes attendues
//! viennent de `reference/z80_trace.cpp`.

use trs80_core::z80::{Bus, Z80};

const GOLDEN: u64 = 0x9E37_79B9_7F4A_7C15;

fn mix(mut v: u64) -> u64 {
    v = (v ^ (v >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
    v = (v ^ (v >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
    v ^ (v >> 31)
}

struct Rng(u64);

impl Rng {
    fn next(&mut self) -> u64 {
        self.0 = self.0.wrapping_add(GOLDEN);
        mix(self.0)
    }

    /// Une valeur sur deux est proche d'une limite de calcul.
    fn byte(&mut self) -> u8 {
        const EDGES: [u8; 8] = [0x00, 0x01, 0x0F, 0x10, 0x7F, 0x80, 0x99, 0xFF];
        let v = self.next();
        if v & 0x100 != 0 {
            EDGES[(v >> 9) as usize & 7]
        } else {
            v as u8
        }
    }

    fn word(&mut self) -> u16 {
        let high = self.byte();
        u16::from_be_bytes([high, self.byte()])
    }
}

#[derive(Default)]
struct TraceBus {
    seed: u64,
    hash: u64,
    written: Vec<(u16, u8)>,
}

impl TraceBus {
    fn fold(&mut self, v: u64) {
        self.hash = mix(self.hash ^ v).wrapping_add(GOLDEN);
    }

    fn start(&mut self, seed: u64) {
        self.seed = seed;
        self.written.clear();
    }
}

impl Bus for TraceBus {
    fn read(&mut self, addr: u16) -> u8 {
        self.fold(0x100_0000 | u64::from(addr));
        self.written
            .iter()
            .rev()
            .find(|(a, _)| *a == addr)
            .map_or_else(
                || mix(self.seed.wrapping_add(addr.into())) as u8,
                |(_, v)| *v,
            )
    }

    fn write(&mut self, addr: u16, value: u8) {
        self.fold(0x200_0000 | u64::from(value) << 32 | u64::from(addr));
        self.written.push((addr, value));
    }

    fn input(&mut self, port: u16) -> u8 {
        self.fold(0x300_0000 | u64::from(port));
        (mix(self.seed ^ u64::from(port)) >> 8) as u8
    }

    fn output(&mut self, port: u16, value: u8, _now: u64) {
        self.fold(0x400_0000 | u64::from(value) << 32 | u64::from(port));
    }
}

fn random_cpu(rng: &mut Rng) -> Z80 {
    let mut cpu = Z80::new();
    for register in [
        &mut cpu.af,
        &mut cpu.bc,
        &mut cpu.de,
        &mut cpu.hl,
        &mut cpu.ix,
        &mut cpu.iy,
        &mut cpu.af2,
        &mut cpu.bc2,
        &mut cpu.de2,
        &mut cpu.hl2,
        &mut cpu.pc,
        &mut cpu.sp,
        &mut cpu.wz,
    ] {
        *register = rng.word();
    }
    cpu.i = rng.byte();
    cpu.r = rng.byte();
    let bits = rng.next();
    cpu.im = ((bits & 3) % 3) as u8;
    cpu.iff1 = bits & 4 != 0;
    cpu.iff2 = bits & 8 != 0;
    cpu
}

fn fold_state(bus: &mut TraceBus, cpu: &Z80) {
    for register in [
        cpu.af, cpu.bc, cpu.de, cpu.hl, cpu.ix, cpu.iy, cpu.af2, cpu.bc2, cpu.de2, cpu.hl2, cpu.pc,
        cpu.sp, cpu.wz,
    ] {
        bus.fold(register.into());
    }
    bus.fold(
        u64::from(cpu.i)
            | u64::from(cpu.r) << 8
            | u64::from(cpu.im) << 16
            | u64::from(cpu.iff1) << 24
            | u64::from(cpu.iff2) << 25
            | u64::from(cpu.halted) << 26,
    );
    bus.fold(cpu.cycles);
}

fn trace() -> Vec<String> {
    let prefixes: [(&str, &[u8], bool); 9] = [
        ("--", &[], false),
        ("CB", &[0xCB], false),
        ("ED", &[0xED], false),
        ("DD", &[0xDD], false),
        ("FD", &[0xFD], false),
        ("DDCB", &[0xDD, 0xCB], true),
        ("FDCB", &[0xFD, 0xCB], true),
        ("DDED", &[0xDD, 0xED], false),
        ("DDFD", &[0xDD, 0xFD], false),
    ];
    let mut lines = Vec::new();
    let mut bus = TraceBus::default();
    let mut rng = Rng(1980);

    for (name, prefix, displacement) in prefixes {
        for op in 0..=255u8 {
            bus.hash = 0;
            for _ in 0..1000 {
                bus.start(rng.next());
                let mut cpu = random_cpu(&mut rng);
                let mut code = prefix.to_vec();
                if displacement {
                    code.push(rng.byte());
                }
                code.push(op);
                for (offset, value) in (0..).zip(code) {
                    bus.written.push((cpu.pc.wrapping_add(offset), value));
                }
                cpu.step(&mut bus);
                fold_state(&mut bus, &cpu);
            }
            lines.push(format!("{name} {op:02X} {:016x}", bus.hash));
        }
    }

    for block in 0..64 {
        bus.hash = 0;
        for _ in 0..500 {
            bus.start(rng.next());
            let mut cpu = random_cpu(&mut rng);
            for _ in 0..40 {
                let event = rng.next();
                if event & 7 == 0 {
                    bus.written
                        .push((cpu.pc, if event & 8 != 0 { 0xFB } else { 0x76 }));
                }
                cpu.set_int(event & 0x30 == 0);
                if event & 0xFC0 == 0 {
                    cpu.trigger_nmi();
                }
                cpu.step(&mut bus);
                fold_state(&mut bus, &cpu);
            }
        }
        lines.push(format!("SUITE {block:02X} {:016x}", bus.hash));
    }
    lines
}

#[test]
fn matches_the_cpp_core() {
    let expected: Vec<&str> = include_str!("reference/z80_trace.txt").lines().collect();
    let actual = trace();
    assert_eq!(expected.len(), actual.len(), "nombre d'empreintes");
    let different: Vec<&String> = actual
        .iter()
        .zip(&expected)
        .filter(|(a, e)| a != *e)
        .map(|(a, _)| a)
        .collect();
    assert!(
        different.is_empty(),
        "{} écarts avec le C++ : {different:#?}",
        different.len()
    );
}
