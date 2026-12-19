pub const LENGTH: usize = 48;
#[repr(C, packed)]
#[derive(Clone, Copy, Debug, Default)]
pub struct Telemetry {
    pub id: u32,
    pub sequence: u32,
    pub position_mm: [i32; 3],
    pub orientation: [i16; 4],
    pub velocity_cm: [i16; 3],
    pub steering: i16,
    pub spin: i16,
    pub rpm: u16,
    pub lights: u16,
    pub panels: u16,
    pub elapsed_ms: u32,
}
const _: () = assert!(std::mem::size_of::<Telemetry>() == LENGTH);

impl Telemetry {
    pub fn encode(self) -> [u8; LENGTH] {
        let mut bytes = [0; LENGTH];
        bytes[..4].copy_from_slice(&self.id.to_le_bytes());
        bytes[4..8].copy_from_slice(&self.sequence.to_le_bytes());
        for (dst, src) in bytes[8..20].chunks_exact_mut(4).zip(self.position_mm) {
            dst.copy_from_slice(&src.to_le_bytes());
        }
        let fields = self.orientation.into_iter().chain(self.velocity_cm).chain([
            self.steering,
            self.spin,
            self.rpm as i16,
            self.lights as i16,
            self.panels as i16,
        ]);
        for (dst, src) in bytes[20..44].chunks_exact_mut(2).zip(fields) {
            dst.copy_from_slice(&src.to_le_bytes());
        }
        bytes[44..].copy_from_slice(&self.elapsed_ms.to_le_bytes());
        bytes
    }
}
#[derive(Clone, Copy, Debug)]
pub struct Sample {
    pub id: u32,
    pub sequence: u32,
    pub position: [f64; 3],
}
impl Sample {
    pub fn parse(bytes: &[u8]) -> Option<Self> {
        if bytes.len() != LENGTH {
            return None;
        }
        let field = |i: usize| u32::from_le_bytes(bytes[i..i + 4].try_into().unwrap());
        Some(Self {
            id: field(0),
            sequence: field(4),
            position: [8, 12, 16].map(|i| field(i) as i32 as f64 / 1000.),
        })
    }
    pub fn cell(self) -> (i32, i32) {
        (
            (self.position[0] / 256.).floor() as i32,
            (self.position[2] / 256.).floor() as i32,
        )
    }
    pub fn accepts(self, next: Self, seconds: f64) -> bool {
        let gap = next.sequence.wrapping_sub(self.sequence);
        let distance: f64 = self
            .position
            .into_iter()
            .zip(next.position)
            .map(|(x, y)| (x - y).powi(2))
            .sum();
        self.id == next.id
            && (1..=i32::MAX as u32).contains(&gap)
            && distance <= (1.5 + seconds.min(2.) * 140.).powi(2)
    }
}

#[test]
fn negative_coordinates_sequence_wrap_and_teleports() {
    let mut packet = Telemetry {
        id: 1,
        sequence: u32::MAX,
        position_mm: [-1, 0, 256001],
        ..Default::default()
    };
    let prev = Sample::parse(&packet.encode()).unwrap();
    assert_eq!(prev.cell(), (-1, 1));
    assert!(!prev.accepts(prev, 1.));
    packet.sequence = 0;
    assert!(prev.accepts(Sample::parse(&packet.encode()).unwrap(), 0.05));
    packet.position_mm = [2_000_000, 0, 0];
    assert!(!prev.accepts(Sample::parse(&packet.encode()).unwrap(), 1.));
    assert!(Sample::parse(&[0; 47]).is_none());
}
