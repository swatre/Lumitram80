//! Processeur Z80, porté de `src/core/z80.h`.
//!
//! Le temps est compté en cycles (T-states) par instruction. Les drapeaux non
//! documentés (X et Y), le registre interne WZ et les opcodes IXH, IXL, IYH et
//! IYL sont émulés.

/// Mémoire et ports vus par le processeur.
pub trait Bus {
    fn read(&mut self, addr: u16) -> u8;
    fn write(&mut self, addr: u16, value: u8);
    fn input(&mut self, port: u16) -> u8;
    /// `now` est le nombre de cycles au moment de l'écriture.
    fn output(&mut self, port: u16, value: u8, now: u64);
}

const S: u8 = 0x80;
const Z: u8 = 0x40;
const Y: u8 = 0x20;
const H: u8 = 0x10;
const X: u8 = 0x08;
const P: u8 = 0x04;
const N: u8 = 0x02;
const C: u8 = 0x01;
const XY: u8 = X | Y;
const SXY: u8 = S | X | Y;

/// Drapeaux S, Z, Y, X et parité de chaque valeur.
const SZP: [u8; 256] = {
    let mut table = [0; 256];
    let mut v = 0;
    while v < 256 {
        let value = v as u8;
        table[v] = (value & SXY)
            | if value == 0 { Z } else { 0 }
            | if value.count_ones().is_multiple_of(2) {
                P
            } else {
                0
            };
        v += 1;
    }
    table
};

const fn sz(v: u8) -> u8 {
    (v & SXY) | if v == 0 { Z } else { 0 }
}

const fn hi(v: u16) -> u8 {
    (v >> 8) as u8
}

const fn lo(v: u16) -> u8 {
    v as u8
}

const fn word(hi: u8, lo: u8) -> u16 {
    u16::from_be_bytes([hi, lo])
}

fn set_hi(pair: &mut u16, v: u8) {
    *pair = word(v, lo(*pair));
}

fn set_lo(pair: &mut u16, v: u8) {
    *pair = word(hi(*pair), v);
}

/// Registre désigné par HL, selon le préfixe DD ou FD de l'instruction.
#[derive(Clone, Copy, PartialEq, Eq)]
enum Index {
    Hl,
    Ix,
    Iy,
}

/// Champs d'un opcode : `xx yyy zzz`, avec `yyy = ppq`.
#[derive(Clone, Copy)]
struct Fields {
    x: u8,
    y: u8,
    z: u8,
    p: u8,
    q: bool,
}

impl Fields {
    fn new(op: u8) -> Self {
        let y = (op >> 3) & 7;
        Self {
            x: op >> 6,
            y,
            z: op & 7,
            p: y >> 1,
            q: y & 1 != 0,
        }
    }
}

#[derive(Clone)]
pub struct Z80 {
    pub af: u16,
    pub bc: u16,
    pub de: u16,
    pub hl: u16,
    pub ix: u16,
    pub iy: u16,
    pub af2: u16,
    pub bc2: u16,
    pub de2: u16,
    pub hl2: u16,
    pub pc: u16,
    pub sp: u16,
    pub wz: u16,
    pub i: u8,
    pub r: u8,
    pub im: u8,
    pub iff1: bool,
    pub iff2: bool,
    pub halted: bool,
    /// Cycles écoulés depuis la création. `reset` ne les remet pas à zéro.
    pub cycles: u64,
    index: Index,
    ei_delay: bool,
    int_line: bool,
    nmi_pending: bool,
}

impl Default for Z80 {
    fn default() -> Self {
        Self::new()
    }
}

impl Z80 {
    pub const fn new() -> Self {
        Self {
            af: 0xFFFF,
            bc: 0xFFFF,
            de: 0xFFFF,
            hl: 0xFFFF,
            ix: 0xFFFF,
            iy: 0xFFFF,
            af2: 0xFFFF,
            bc2: 0xFFFF,
            de2: 0xFFFF,
            hl2: 0xFFFF,
            pc: 0,
            sp: 0xFFFF,
            wz: 0,
            i: 0,
            r: 0,
            im: 0,
            iff1: false,
            iff2: false,
            halted: false,
            cycles: 0,
            index: Index::Hl,
            ei_delay: false,
            int_line: false,
            nmi_pending: false,
        }
    }

    pub fn reset(&mut self) {
        *self = Self {
            cycles: self.cycles,
            ..Self::new()
        };
    }

    /// Ligne /INT, active tant que le niveau est maintenu.
    pub fn set_int(&mut self, level: bool) {
        self.int_line = level;
    }

    /// Impulsion sur la ligne /NMI.
    pub fn trigger_nmi(&mut self) {
        self.nmi_pending = true;
    }

    /// Exécute une instruction, ou accepte une interruption.
    pub fn step(&mut self, bus: &mut impl Bus) {
        if self.nmi_pending {
            self.nmi_pending = false;
            self.halted = false;
            self.iff1 = false;
            self.inc_r();
            self.push(bus, self.pc);
            self.jump(0x0066);
            self.cycles += 11;
            return;
        }
        if self.int_line && self.iff1 && !self.ei_delay {
            self.halted = false;
            self.iff1 = false;
            self.iff2 = false;
            self.inc_r();
            self.push(bus, self.pc);
            if self.im == 2 {
                let target = Self::read16(bus, word(self.i, 0xFF));
                self.jump(target);
                self.cycles += 19;
            } else {
                // En IM 0, le bus flottant donne 0xFF, c'est-à-dire RST 38h.
                self.jump(0x0038);
                self.cycles += 13;
            }
            return;
        }
        self.ei_delay = false;
        if self.halted {
            self.inc_r();
            self.cycles += 4;
            return;
        }
        self.index = Index::Hl;
        let mut op = self.fetch_opcode(bus);
        while op == 0xDD || op == 0xFD {
            self.index = if op == 0xDD { Index::Ix } else { Index::Iy };
            self.cycles += 4;
            op = self.fetch_opcode(bus);
        }
        self.execute(bus, op);
    }

    // ---- Registres ------------------------------------------------------

    fn a(&self) -> u8 {
        hi(self.af)
    }

    fn set_a(&mut self, v: u8) {
        set_hi(&mut self.af, v);
    }

    fn f(&self) -> u8 {
        lo(self.af)
    }

    fn set_f(&mut self, v: u8) {
        set_lo(&mut self.af, v);
    }

    fn carry(&self) -> u8 {
        self.f() & C
    }

    fn indexed(&self) -> bool {
        self.index != Index::Hl
    }

    /// HL, ou IX ou IY après un préfixe.
    fn xy(&self) -> u16 {
        match self.index {
            Index::Hl => self.hl,
            Index::Ix => self.ix,
            Index::Iy => self.iy,
        }
    }

    fn xy_mut(&mut self) -> &mut u16 {
        match self.index {
            Index::Hl => &mut self.hl,
            Index::Ix => &mut self.ix,
            Index::Iy => &mut self.iy,
        }
    }

    /// Registre 8 bits désigné par un opcode, avec prise en compte du préfixe
    /// (IXH, IXL...). Le numéro 6 désigne la mémoire et n'est pas valide ici.
    fn reg(&self, n: u8) -> u8 {
        match n {
            4 => hi(self.xy()),
            5 => lo(self.xy()),
            _ => self.plain_reg(n),
        }
    }

    fn set_reg(&mut self, n: u8, v: u8) {
        match n {
            4 => set_hi(self.xy_mut(), v),
            5 => set_lo(self.xy_mut(), v),
            _ => self.set_plain_reg(n, v),
        }
    }

    /// Comme `reg`, mais 4 et 5 désignent toujours H et L.
    fn plain_reg(&self, n: u8) -> u8 {
        match n {
            0 => hi(self.bc),
            1 => lo(self.bc),
            2 => hi(self.de),
            3 => lo(self.de),
            4 => hi(self.hl),
            5 => lo(self.hl),
            _ => self.a(),
        }
    }

    fn set_plain_reg(&mut self, n: u8, v: u8) {
        match n {
            0 => set_hi(&mut self.bc, v),
            1 => set_lo(&mut self.bc, v),
            2 => set_hi(&mut self.de, v),
            3 => set_lo(&mut self.de, v),
            4 => set_hi(&mut self.hl, v),
            5 => set_lo(&mut self.hl, v),
            _ => self.set_a(v),
        }
    }

    /// Paire BC, DE, HL (ou IX, IY) ou SP.
    fn pair(&self, p: u8) -> u16 {
        match p {
            0 => self.bc,
            1 => self.de,
            2 => self.xy(),
            _ => self.sp,
        }
    }

    fn set_pair(&mut self, p: u8, v: u16) {
        match p {
            0 => self.bc = v,
            1 => self.de = v,
            2 => *self.xy_mut() = v,
            _ => self.sp = v,
        }
    }

    fn inc_r(&mut self) {
        self.r = (self.r & 0x80) | (self.r.wrapping_add(1) & 0x7F);
    }

    fn jump(&mut self, target: u16) {
        self.pc = target;
        self.wz = target;
    }

    fn jump_relative(&mut self, d: i8) {
        self.jump(self.pc.wrapping_add_signed(d.into()));
    }

    /// Recule sur une instruction de bloc à répéter.
    fn repeat_block(&mut self) {
        self.pc = self.pc.wrapping_sub(2);
        self.cycles += 5;
    }

    fn condition(&self, y: u8) -> bool {
        let mask = match y >> 1 {
            0 => Z,
            1 => C,
            2 => P,
            _ => S,
        };
        (self.f() & mask != 0) == (y & 1 != 0)
    }

    // ---- Mémoire --------------------------------------------------------

    fn read16(bus: &mut impl Bus, addr: u16) -> u16 {
        let low = bus.read(addr);
        word(bus.read(addr.wrapping_add(1)), low)
    }

    fn write16(bus: &mut impl Bus, addr: u16, v: u16) {
        bus.write(addr, lo(v));
        bus.write(addr.wrapping_add(1), hi(v));
    }

    fn fetch(&mut self, bus: &mut impl Bus) -> u8 {
        let v = bus.read(self.pc);
        self.pc = self.pc.wrapping_add(1);
        v
    }

    fn fetch_signed(&mut self, bus: &mut impl Bus) -> i8 {
        self.fetch(bus) as i8
    }

    fn fetch16(&mut self, bus: &mut impl Bus) -> u16 {
        let low = self.fetch(bus);
        word(self.fetch(bus), low)
    }

    fn fetch_opcode(&mut self, bus: &mut impl Bus) -> u8 {
        self.inc_r();
        self.fetch(bus)
    }

    fn push(&mut self, bus: &mut impl Bus, v: u16) {
        self.sp = self.sp.wrapping_sub(1);
        bus.write(self.sp, hi(v));
        self.sp = self.sp.wrapping_sub(1);
        bus.write(self.sp, lo(v));
    }

    fn pop(&mut self, bus: &mut impl Bus) -> u16 {
        let v = Self::read16(bus, self.sp);
        self.sp = self.sp.wrapping_add(2);
        v
    }

    /// Adresse de l'opérande (HL), ou (IX+d) et (IY+d) qui coûtent 8 cycles.
    fn operand_address(&mut self, bus: &mut impl Bus) -> u16 {
        if !self.indexed() {
            return self.hl;
        }
        let d = self.fetch_signed(bus);
        self.wz = self.xy().wrapping_add_signed(d.into());
        self.cycles += 8;
        self.wz
    }

    fn operand(&mut self, bus: &mut impl Bus, z: u8) -> u8 {
        if z != 6 {
            return self.reg(z);
        }
        self.cycles += 3;
        let addr = self.operand_address(bus);
        bus.read(addr)
    }

    // ---- Calcul ---------------------------------------------------------

    fn add8(&mut self, v: u8, carry: u8) {
        let x = self.a();
        let sum = u16::from(x) + u16::from(v) + u16::from(carry);
        let res = lo(sum);
        let overflow = ((x ^ v ^ 0x80) & (v ^ res) & 0x80) >> 5;
        self.set_f(sz(res) | ((x ^ v ^ res) & H) | overflow | hi(sum));
        self.set_a(res);
    }

    /// Calcule A - v - retenue et les drapeaux, sans modifier A.
    fn sub8(&mut self, v: u8, carry: u8) -> u8 {
        let x = self.a();
        let diff = u16::from(x)
            .wrapping_sub(u16::from(v))
            .wrapping_sub(u16::from(carry));
        let res = lo(diff);
        let overflow = ((x ^ v) & (x ^ res) & 0x80) >> 5;
        self.set_f(sz(res) | ((x ^ v ^ res) & H) | overflow | N | (hi(diff) & C));
        res
    }

    fn logic(&mut self, res: u8, half: u8) {
        self.set_a(res);
        self.set_f(SZP[usize::from(res)] | half);
    }

    fn alu(&mut self, op: u8, v: u8) {
        match op {
            0 => self.add8(v, 0),
            1 => self.add8(v, self.carry()),
            2 => {
                let res = self.sub8(v, 0);
                self.set_a(res);
            }
            3 => {
                let res = self.sub8(v, self.carry());
                self.set_a(res);
            }
            4 => self.logic(self.a() & v, H),
            5 => self.logic(self.a() ^ v, 0),
            6 => self.logic(self.a() | v, 0),
            _ => {
                // CP prend X et Y dans l'opérande.
                self.sub8(v, 0);
                self.set_f((self.f() & !XY) | (v & XY));
            }
        }
    }

    fn inc8(&mut self, v: u8) -> u8 {
        let res = v.wrapping_add(1);
        let half = if res & 0x0F == 0 { H } else { 0 };
        let overflow = if res == 0x80 { P } else { 0 };
        self.set_f(self.carry() | sz(res) | half | overflow);
        res
    }

    fn dec8(&mut self, v: u8) -> u8 {
        let res = v.wrapping_sub(1);
        let half = if res & 0x0F == 0x0F { H } else { 0 };
        let overflow = if res == 0x7F { P } else { 0 };
        self.set_f(self.carry() | N | sz(res) | half | overflow);
        res
    }

    fn add_hl(&mut self, v: u16) {
        let x = self.xy();
        let (res, carry) = x.overflowing_add(v);
        self.wz = x.wrapping_add(1);
        self.set_f(
            (self.f() & (S | Z | P)) | (hi(res) & XY) | (hi(x ^ v ^ res) & H) | u8::from(carry),
        );
        *self.xy_mut() = res;
    }

    fn adc_hl(&mut self, v: u16) {
        let x = self.hl;
        let sum = u32::from(x) + u32::from(v) + u32::from(self.carry());
        let res = sum as u16;
        let overflow = hi((x ^ v ^ 0x8000) & (v ^ res) & 0x8000) >> 5;
        self.finish_hl16(res, hi(x ^ v ^ res) & H | overflow | u8::from(sum > 0xFFFF));
    }

    fn sbc_hl(&mut self, v: u16) {
        let x = self.hl;
        let subtrahend = u32::from(v) + u32::from(self.carry());
        let res = x.wrapping_sub(subtrahend as u16);
        let overflow = hi((x ^ v) & (x ^ res) & 0x8000) >> 5;
        let borrow = u8::from(subtrahend > u32::from(x));
        self.finish_hl16(res, hi(x ^ v ^ res) & H | overflow | N | borrow);
    }

    fn finish_hl16(&mut self, res: u16, flags: u8) {
        self.wz = self.hl.wrapping_add(1);
        self.set_f((hi(res) & SXY) | if res == 0 { Z } else { 0 } | flags);
        self.hl = res;
    }

    fn daa(&mut self) {
        let (x, f) = (self.a(), self.f());
        let mut diff = 0;
        let mut carry = f & C;
        if f & H != 0 || x & 0x0F > 9 {
            diff = 0x06;
        }
        if carry != 0 || x > 0x99 {
            diff |= 0x60;
            carry = C;
        }
        let res = if f & N != 0 {
            x.wrapping_sub(diff)
        } else {
            x.wrapping_add(diff)
        };
        self.set_f(SZP[usize::from(res)] | carry | (f & N) | ((x ^ res) & H));
        self.set_a(res);
    }

    /// Rotations et décalages : résultat et retenue sortante.
    fn rotate(&self, y: u8, v: u8) -> (u8, u8) {
        match y {
            0 => (v.rotate_left(1), v >> 7),
            1 => (v.rotate_right(1), v & 1),
            2 => ((v << 1) | self.carry(), v >> 7),
            3 => ((v >> 1) | (self.carry() << 7), v & 1),
            4 => (v << 1, v >> 7),
            5 => ((v >> 1) | (v & 0x80), v & 1),
            6 => ((v << 1) | 1, v >> 7),
            _ => (v >> 1, v & 1),
        }
    }

    /// Opérations CB autres que BIT : rotation, RES ou SET.
    fn modify(&mut self, op: Fields, v: u8) -> u8 {
        match op.x {
            0 => {
                let (res, carry) = self.rotate(op.y, v);
                self.set_f(SZP[usize::from(res)] | carry);
                res
            }
            2 => v & !(1 << op.y),
            _ => v | (1 << op.y),
        }
    }

    fn bit(&mut self, y: u8, v: u8, xy_source: u8) {
        let res = v & (1 << y);
        let zero = if res == 0 { Z | P } else { 0 };
        self.set_f(self.carry() | H | (res & S) | zero | (xy_source & XY));
    }

    // ---- Opcodes sans préfixe -------------------------------------------

    fn execute(&mut self, bus: &mut impl Bus, opcode: u8) {
        let op = Fields::new(opcode);
        match op.x {
            0 => self.execute_x0(bus, op),
            1 => self.load_or_halt(bus, op),
            2 => {
                self.cycles += 4;
                let v = self.operand(bus, op.z);
                self.alu(op.y, v);
            }
            _ => self.execute_x3(bus, op),
        }
    }

    fn load_or_halt(&mut self, bus: &mut impl Bus, op: Fields) {
        match (op.y, op.z) {
            (6, 6) => {
                self.halted = true;
                self.cycles += 4;
            }
            (y, 6) => {
                let addr = self.operand_address(bus);
                self.set_plain_reg(y, bus.read(addr));
                self.cycles += 7;
            }
            (6, z) => {
                let addr = self.operand_address(bus);
                bus.write(addr, self.plain_reg(z));
                self.cycles += 7;
            }
            (y, z) => {
                self.set_reg(y, self.reg(z));
                self.cycles += 4;
            }
        }
    }

    fn execute_x0(&mut self, bus: &mut impl Bus, op: Fields) {
        match op.z {
            0 => self.relative_jumps(bus, op.y),
            1 if op.q => {
                self.add_hl(self.pair(op.p));
                self.cycles += 11;
            }
            1 => {
                let v = self.fetch16(bus);
                self.set_pair(op.p, v);
                self.cycles += 10;
            }
            2 => self.indirect_loads(bus, op),
            3 => {
                let step = if op.q { u16::MAX } else { 1 };
                self.set_pair(op.p, self.pair(op.p).wrapping_add(step));
                self.cycles += 6;
            }
            4 | 5 if op.y == 6 => {
                let addr = self.operand_address(bus);
                let v = bus.read(addr);
                let res = if op.z == 4 {
                    self.inc8(v)
                } else {
                    self.dec8(v)
                };
                bus.write(addr, res);
                self.cycles += 11;
            }
            4 | 5 => {
                let v = self.reg(op.y);
                let res = if op.z == 4 {
                    self.inc8(v)
                } else {
                    self.dec8(v)
                };
                self.set_reg(op.y, res);
                self.cycles += 4;
            }
            6 if op.y == 6 => {
                let addr = self.operand_address(bus);
                if self.indexed() {
                    self.cycles -= 3; // LD (IX+d),n dure 19 cycles et non 22
                }
                let v = self.fetch(bus);
                bus.write(addr, v);
                self.cycles += 10;
            }
            6 => {
                let v = self.fetch(bus);
                self.set_reg(op.y, v);
                self.cycles += 7;
            }
            _ => self.accumulator_ops(op.y),
        }
    }

    /// NOP, EX AF,AF', DJNZ, JR et JR cc.
    fn relative_jumps(&mut self, bus: &mut impl Bus, y: u8) {
        match y {
            0 => self.cycles += 4,
            1 => {
                core::mem::swap(&mut self.af, &mut self.af2);
                self.cycles += 4;
            }
            _ => {
                let d = self.fetch_signed(bus);
                let taken = if y == 2 {
                    self.cycles += 8;
                    let b = hi(self.bc).wrapping_sub(1);
                    set_hi(&mut self.bc, b);
                    b != 0
                } else {
                    self.cycles += 7;
                    y == 3 || self.condition(y - 4)
                };
                if taken {
                    self.jump_relative(d);
                    self.cycles += 5;
                }
            }
        }
    }

    fn indirect_loads(&mut self, bus: &mut impl Bus, op: Fields) {
        if op.p == 2 {
            let addr = self.fetch16(bus);
            if op.q {
                *self.xy_mut() = Self::read16(bus, addr);
            } else {
                Self::write16(bus, addr, self.xy());
            }
            self.wz = addr.wrapping_add(1);
            self.cycles += 16;
            return;
        }
        let addr = match op.p {
            0 => self.bc,
            1 => self.de,
            _ => {
                self.cycles += 6;
                self.fetch16(bus)
            }
        };
        if op.q {
            self.set_a(bus.read(addr));
            self.wz = addr.wrapping_add(1);
        } else {
            bus.write(addr, self.a());
            self.wz = word(self.a(), lo(addr).wrapping_add(1));
        }
        self.cycles += 7;
    }

    /// RLCA, RRCA, RLA, RRA, DAA, CPL, SCF et CCF.
    fn accumulator_ops(&mut self, y: u8) {
        let x = self.a();
        let f = self.f();
        let keep = f & (S | Z | P);
        match y {
            0..=3 => {
                let (res, carry) = self.rotate(y, x);
                self.set_a(res);
                self.set_f(keep | (res & XY) | carry);
            }
            4 => self.daa(),
            5 => {
                self.set_a(!x);
                self.set_f(keep | (f & C) | H | N | (!x & XY));
            }
            6 => self.set_f(keep | C | (x & XY)),
            _ => self.set_f(keep | if f & C != 0 { H } else { C } | (x & XY)),
        }
        self.cycles += 4;
    }

    fn execute_x3(&mut self, bus: &mut impl Bus, op: Fields) {
        match op.z {
            0 => {
                self.cycles += 5;
                if self.condition(op.y) {
                    let target = self.pop(bus);
                    self.jump(target);
                    self.cycles += 6;
                }
            }
            1 if !op.q => {
                let v = self.pop(bus);
                if op.p == 3 {
                    self.af = v;
                } else {
                    self.set_pair(op.p, v);
                }
                self.cycles += 10;
            }
            1 => match op.p {
                0 => {
                    let target = self.pop(bus);
                    self.jump(target);
                    self.cycles += 10;
                }
                1 => {
                    core::mem::swap(&mut self.bc, &mut self.bc2);
                    core::mem::swap(&mut self.de, &mut self.de2);
                    core::mem::swap(&mut self.hl, &mut self.hl2);
                    self.cycles += 4;
                }
                2 => {
                    self.pc = self.xy(); // JP (HL) ne touche pas à WZ
                    self.cycles += 4;
                }
                _ => {
                    self.sp = self.xy();
                    self.cycles += 6;
                }
            },
            2 => {
                self.wz = self.fetch16(bus);
                if self.condition(op.y) {
                    self.pc = self.wz;
                }
                self.cycles += 10;
            }
            3 => self.execute_x3_z3(bus, op.y),
            4 => {
                self.wz = self.fetch16(bus);
                self.cycles += 10;
                if self.condition(op.y) {
                    self.push(bus, self.pc);
                    self.pc = self.wz;
                    self.cycles += 7;
                }
            }
            5 if !op.q => {
                let v = if op.p == 3 { self.af } else { self.pair(op.p) };
                self.push(bus, v);
                self.cycles += 11;
            }
            5 if op.p == 0 => {
                self.wz = self.fetch16(bus);
                self.push(bus, self.pc);
                self.pc = self.wz;
                self.cycles += 17;
            }
            // Seul ED arrive ici : `step` consomme déjà DD et FD.
            5 => self.execute_ed(bus),
            6 => {
                self.cycles += 7;
                let v = self.fetch(bus);
                self.alu(op.y, v);
            }
            _ => {
                self.push(bus, self.pc);
                self.jump(u16::from(op.y) * 8);
                self.cycles += 11;
            }
        }
    }

    fn execute_x3_z3(&mut self, bus: &mut impl Bus, y: u8) {
        match y {
            0 => {
                let target = self.fetch16(bus);
                self.jump(target);
                self.cycles += 10;
            }
            1 if self.indexed() => self.execute_indexed_cb(bus),
            1 => self.execute_cb(bus),
            2 => {
                let n = self.fetch(bus);
                bus.output(word(self.a(), n), self.a(), self.cycles);
                self.wz = word(self.a(), n.wrapping_add(1));
                self.cycles += 11;
            }
            3 => {
                let port = word(self.a(), self.fetch(bus));
                self.set_a(bus.input(port));
                self.wz = port.wrapping_add(1);
                self.cycles += 11;
            }
            4 => {
                let v = Self::read16(bus, self.sp);
                Self::write16(bus, self.sp, self.xy());
                *self.xy_mut() = v;
                self.wz = v;
                self.cycles += 19;
            }
            5 => {
                // EX DE,HL ignore le préfixe DD ou FD.
                core::mem::swap(&mut self.de, &mut self.hl);
                self.cycles += 4;
            }
            _ => {
                let enable = y == 7;
                self.iff1 = enable;
                self.iff2 = enable;
                self.ei_delay = enable;
                self.cycles += 4;
            }
        }
    }

    // ---- Préfixe CB -----------------------------------------------------

    fn execute_cb(&mut self, bus: &mut impl Bus) {
        let op = Fields::new(self.fetch_opcode(bus));
        match (op.x, op.z) {
            (1, 6) => {
                let v = bus.read(self.hl);
                self.bit(op.y, v, hi(self.wz));
                self.cycles += 12;
            }
            (_, 6) => {
                let v = bus.read(self.hl);
                let res = self.modify(op, v);
                bus.write(self.hl, res);
                self.cycles += 15;
            }
            (1, z) => {
                let v = self.plain_reg(z);
                self.bit(op.y, v, v);
                self.cycles += 8;
            }
            (_, z) => {
                let res = self.modify(op, self.plain_reg(z));
                self.set_plain_reg(z, res);
                self.cycles += 8;
            }
        }
    }

    /// DD CB d op : l'opcode vient après le déplacement.
    fn execute_indexed_cb(&mut self, bus: &mut impl Bus) {
        let d = self.fetch_signed(bus);
        let addr = self.xy().wrapping_add_signed(d.into());
        self.wz = addr;
        let op = Fields::new(self.fetch(bus));
        let v = bus.read(addr);
        if op.x == 1 {
            self.bit(op.y, v, hi(addr));
            self.cycles += 16;
            return;
        }
        let res = self.modify(op, v);
        bus.write(addr, res);
        if op.z != 6 {
            self.set_plain_reg(op.z, res); // copie non documentée
        }
        self.cycles += 19;
    }

    // ---- Préfixe ED -----------------------------------------------------

    fn execute_ed(&mut self, bus: &mut impl Bus) {
        self.index = Index::Hl; // DD et FD n'ont pas d'effet sur ED
        let op = Fields::new(self.fetch_opcode(bus));
        if op.x == 1 {
            self.execute_ed_x1(bus, op);
        } else if op.x == 2 && op.y >= 4 && op.z <= 3 {
            let step = if op.q { u16::MAX } else { 1 };
            let repeat = op.y >= 6;
            match op.z {
                0 => self.block_load(bus, step, repeat),
                1 => self.block_compare(bus, step, repeat),
                2 => self.block_input(bus, step, repeat),
                _ => self.block_output(bus, step, repeat),
            }
        } else {
            self.cycles += 8; // opcode ED non défini : deux NOP
        }
    }

    fn execute_ed_x1(&mut self, bus: &mut impl Bus, op: Fields) {
        match op.z {
            0 => {
                let v = bus.input(self.bc);
                if op.y != 6 {
                    self.set_plain_reg(op.y, v);
                }
                self.set_f(self.carry() | SZP[usize::from(v)]);
                self.wz = self.bc.wrapping_add(1);
                self.cycles += 12;
            }
            1 => {
                let v = if op.y == 6 { 0 } else { self.plain_reg(op.y) };
                bus.output(self.bc, v, self.cycles);
                self.wz = self.bc.wrapping_add(1);
                self.cycles += 12;
            }
            2 => {
                let v = self.pair(op.p);
                if op.q {
                    self.adc_hl(v);
                } else {
                    self.sbc_hl(v);
                }
                self.cycles += 15;
            }
            3 => {
                let addr = self.fetch16(bus);
                if op.q {
                    let v = Self::read16(bus, addr);
                    self.set_pair(op.p, v);
                } else {
                    Self::write16(bus, addr, self.pair(op.p));
                }
                self.wz = addr.wrapping_add(1);
                self.cycles += 20;
            }
            4 => {
                let v = self.a();
                self.set_a(0);
                let res = self.sub8(v, 0);
                self.set_a(res);
                self.cycles += 8;
            }
            5 => {
                let target = self.pop(bus);
                self.jump(target);
                self.iff1 = self.iff2;
                self.cycles += 14;
            }
            6 => {
                self.im = [0, 0, 1, 2][usize::from(op.y & 3)];
                self.cycles += 8;
            }
            _ => self.execute_ed_z7(bus, op.y),
        }
    }

    /// Échanges avec I et R, RRD et RLD.
    fn execute_ed_z7(&mut self, bus: &mut impl Bus, y: u8) {
        match y {
            0 => {
                self.i = self.a();
                self.cycles += 9;
            }
            1 => {
                self.r = self.a();
                self.cycles += 9;
            }
            2 | 3 => {
                let v = if y == 2 { self.i } else { self.r };
                self.set_a(v);
                self.set_f(self.carry() | sz(v) | if self.iff2 { P } else { 0 });
                self.cycles += 9;
            }
            4 | 5 => {
                let (v, a) = (bus.read(self.hl), self.a());
                let (stored, digit) = if y == 4 {
                    ((a << 4) | (v >> 4), v & 0x0F)
                } else {
                    ((v << 4) | (a & 0x0F), v >> 4)
                };
                bus.write(self.hl, stored);
                let res = (a & 0xF0) | digit;
                self.set_a(res);
                self.set_f(self.carry() | SZP[usize::from(res)]);
                self.wz = self.hl.wrapping_add(1);
                self.cycles += 18;
            }
            _ => self.cycles += 8,
        }
    }

    /// Drapeaux P, X et Y communs à LDI et CPI, tirés d'une somme interne.
    fn block_flags(&self, n: u8) -> u8 {
        (if self.bc != 0 { P } else { 0 }) | (n & X) | ((n << 4) & Y)
    }

    fn block_load(&mut self, bus: &mut impl Bus, step: u16, repeat: bool) {
        let v = bus.read(self.hl);
        bus.write(self.de, v);
        self.hl = self.hl.wrapping_add(step);
        self.de = self.de.wrapping_add(step);
        self.bc = self.bc.wrapping_sub(1);
        let n = self.a().wrapping_add(v);
        self.set_f((self.f() & (S | Z | C)) | self.block_flags(n));
        self.cycles += 16;
        if repeat && self.bc != 0 {
            self.repeat_block();
            self.wz = self.pc.wrapping_add(1);
        }
    }

    fn block_compare(&mut self, bus: &mut impl Bus, step: u16, repeat: bool) {
        let v = bus.read(self.hl);
        let a = self.a();
        let res = a.wrapping_sub(v);
        let half = (a ^ v ^ res) & H;
        let n = res.wrapping_sub(u8::from(half != 0));
        self.hl = self.hl.wrapping_add(step);
        self.bc = self.bc.wrapping_sub(1);
        self.wz = self.wz.wrapping_add(step);
        let zero = if res == 0 { Z } else { 0 };
        self.set_f(self.carry() | N | half | (res & S) | zero | self.block_flags(n));
        self.cycles += 16;
        if repeat && self.bc != 0 && res != 0 {
            self.repeat_block();
            self.wz = self.pc.wrapping_add(1);
        }
    }

    /// Drapeaux de INI, OUTI et de leurs variantes. `other` est ajouté à
    /// l'octet transféré pour former la retenue.
    fn block_io_flags(&mut self, v: u8, other: u8) {
        let b = hi(self.bc);
        let (k, carry) = v.overflowing_add(other);
        self.set_f(
            sz(b)
                | if v & 0x80 != 0 { N } else { 0 }
                | if carry { H | C } else { 0 }
                | (SZP[usize::from((k & 7) ^ b)] & P),
        );
    }

    fn block_input(&mut self, bus: &mut impl Bus, step: u16, repeat: bool) {
        let v = bus.input(self.bc);
        self.wz = self.bc.wrapping_add(step);
        bus.write(self.hl, v);
        self.bc = self.bc.wrapping_sub(0x100);
        self.hl = self.hl.wrapping_add(step);
        self.block_io_flags(v, lo(self.bc.wrapping_add(step)));
        self.cycles += 16;
        if repeat && hi(self.bc) != 0 {
            self.repeat_block();
        }
    }

    fn block_output(&mut self, bus: &mut impl Bus, step: u16, repeat: bool) {
        let v = bus.read(self.hl);
        self.bc = self.bc.wrapping_sub(0x100);
        bus.output(self.bc, v, self.cycles);
        self.wz = self.bc.wrapping_add(step);
        self.hl = self.hl.wrapping_add(step);
        self.block_io_flags(v, lo(self.hl));
        self.cycles += 16;
        if repeat && hi(self.bc) != 0 {
            self.repeat_block();
        }
    }
}
