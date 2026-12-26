//! Compare la machine au C++ de référence : affichage, plan mémoire, clavier,
//! cassette et son. Les empreintes viennent de `reference/machine_trace.cpp`.

use trs80_core::keyboard::Key;
use trs80_core::video::{SCREEN_H, SCREEN_W};
use trs80_core::Trs80;

const GOLDEN: u64 = 0x9E37_79B9_7F4A_7C15;

fn mix(mut v: u64) -> u64 {
    v = (v ^ (v >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
    v = (v ^ (v >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
    v ^ (v >> 31)
}

struct Tracer {
    random: u64,
    hash: u64,
    lines: Vec<String>,
}

impl Tracer {
    fn next(&mut self) -> u64 {
        self.random = self.random.wrapping_add(GOLDEN);
        mix(self.random)
    }

    fn bytes(&mut self, count: usize) -> Vec<u8> {
        (0..count).map(|_| self.next() as u8).collect()
    }

    fn fold(&mut self, v: impl Into<u64>) {
        self.hash = mix(self.hash ^ v.into()).wrapping_add(GOLDEN);
    }

    fn report(&mut self, name: &str) {
        self.lines.push(format!("{name} {:016x}", self.hash));
        self.hash = 0;
    }

    fn video(&mut self) {
        let mut pixels = vec![0; SCREEN_W * SCREEN_H];
        for mode in [0, 8] {
            for base in 0..2 {
                let rom = [
                    0x21, 0x00, 0x3C, 0x3E, base, 0x77, 0x3C, 0x23, 0xCB, 0x74, 0x28, 0xF9, 0x3E,
                    mode, 0xD3, 0xFF, 0x18, 0xFE,
                ];
                let mut m = Trs80::new(0x4000);
                m.load_rom(&rom, 0);
                m.run(100_000);
                m.video().iter().for_each(|v| self.fold(*v));
                self.fold(m.wide_mode());
                m.render(&mut pixels);
                pixels.iter().for_each(|p| self.fold(*p));
                self.report("VIDEO");
            }
        }
    }

    fn memory(&mut self) {
        let mut m = Trs80::new(0x4000);
        let rom = self.bytes(0x3100);
        m.load_rom(&rom[..0x2000], 0);
        m.load_rom(&rom[0x100..], 0x2000); // dépasse la zone de ROM
        (0..=0xFFFF).for_each(|addr| self.fold(m.peek(addr)));
        self.report("MEMOIRE");
    }

    fn keyboard(&mut self) {
        let mut m = Trs80::new(0x4000);
        for key in 0..64u8 {
            m.set_key(Key::at(key >> 3, key), true);
            if key % 3 == 0 {
                m.set_key(Key::at(key >> 4, key / 2), false);
            }
            (0x3800..0x3C00).for_each(|addr| self.fold(m.peek(addr)));
        }
        self.report("TOUCHES");

        for _ in 0..2 {
            m.load_rom(&[0x18, 0xFE], 0);
            m.reset();
            for c in 0..256 + 128u32 {
                let typed = m.type_char(char::from((c & 0x7F) as u8));
                self.fold(typed);
            }
            self.fold(m.type_queue_full());
            for _ in 0..6000 {
                m.run(9999);
                (0..8).for_each(|row| self.fold(m.peek(0x3800 + (1 << row))));
                self.fold(m.type_queue_empty());
            }
            self.report("FRAPPE");
        }
    }

    fn tape_and_audio(&mut self) {
        let rom = [
            0x21, 0x00, 0x40, 0xDB, 0xFF, 0x77, 0x2C, 0x7D, 0x0F, 0x0F, 0x0F, 0xD3, 0xFF, 0x45,
            0x10, 0xFE, 0x18, 0xF1,
        ];
        for rate in [44100, 48000, 22050] {
            let tape = self.bytes(300);
            let mut samples = vec![0; 5000];
            let mut m = Trs80::new(0x4000);
            m.load_rom(&rom, 0);
            m.insert_tape(tape);
            m.enable_audio(rate);
            for slice in 0..900 {
                m.run((self.next() % 40000) as u32);
                self.fold(m.cycles());
                self.fold(m.tape_position() as u64);
                self.fold(m.tape_length() as u64);
                self.fold(
                    u8::from(m.tape_motor())
                        | u8::from(m.tape_running()) << 1
                        | u8::from(m.wide_mode()) << 2,
                );
                (0x4000..0x4100).for_each(|addr| self.fold(m.peek(addr)));
                if slice % 50 < 45 {
                    let count = m.read_audio(&mut samples);
                    self.fold(count as u64);
                    samples[..count].iter().for_each(|s| self.fold(*s as u16));
                }
                match slice {
                    300 => m.rewind_tape(),
                    500 => m.reset(),
                    700 => m.eject_tape(),
                    _ => {}
                }
            }
            self.report("CASSETTE");
        }
    }
}

#[test]
fn matches_the_cpp_machine() {
    let mut tracer = Tracer {
        random: 1978,
        hash: 0,
        lines: Vec::new(),
    };
    tracer.video();
    tracer.memory();
    tracer.keyboard();
    tracer.tape_and_audio();
    let expected: Vec<&str> = include_str!("reference/machine_trace.txt")
        .lines()
        .collect();
    assert_eq!(expected, tracer.lines);
}

/// Activer le son à un instant quelconque ne doit jamais diviser par zéro.
#[test]
fn audio_can_start_at_any_cycle() {
    let mut m = Trs80::new(0x4000);
    m.load_rom(&[0x18, 0xFE], 0);
    for _ in 0..2000 {
        m.run(1);
        m.enable_audio(44100);
        m.run(100);
        assert!(m.read_audio(&mut [0; 16]) > 0);
    }
}

/// Le port 254 ne répond qu'au programme qui a demandé la vitesse.
#[test]
fn a_program_can_ask_for_speed_and_read_the_clock() {
    // LD A,v ; OUT (254),A ; IN A,(254) ; LD (3C00H),A ; JR $
    let run = |value: u8, clock: Option<u8>| {
        let mut machine = Trs80::new(0x4000);
        let code = [
            0x3E, value, 0xD3, 0xFE, 0xDB, 0xFE, 0x32, 0, 0x3C, 0x18, 0xFE,
        ];
        machine.load_rom(&code, 0);
        if let Some(tenths) = clock {
            machine.set_clock(tenths);
        }
        machine.run(200);
        let state = (machine.wants_speed(), machine.peek(0x3C00));
        machine.reset();
        assert!(!machine.wants_speed());
        state
    };
    assert_eq!(run(0x4C, Some(0x35)), (true, 0x35));
    assert_eq!(run(0x4C, None), (true, 0xBF)); // FF, sans le bit 6 de la vidéo
    assert_eq!(run(0x01, Some(0x35)), (false, 0xBF));
}
