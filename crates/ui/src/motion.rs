#[derive(Clone, Copy)]
pub struct Spring(f32, f32, f32);
pub const MICRO: Spring = Spring(620., 38., 0.8);
pub const SNAPPY: Spring = Spring(460., 34., 1.);
pub const FLUID: Spring = Spring(260., 28., 1.);
pub const CINEMATIC: Spring = Spring(150., 24., 1.3);
pub const ELASTIC: Spring = Spring(340., 18., 1.);
#[derive(Clone, Copy, Default)]
pub struct Motion {
    pub value: f32,
    velocity: f32,
}
impl Motion {
    pub fn jump(&mut self, x: f32) {
        self.value = x;
        self.velocity = 0.;
    }
    pub fn advance(&mut self, target: f32, Spring(k, d, m): Spring, dt: f32) -> f32 {
        let n = (dt.clamp(0., 0.25) * 240.).ceil() as usize;
        let h = dt.min(0.25) / n.max(1) as f32;
        let a = |x: f32, v: f32| (k * (target - x) - d * v) / m;
        for _ in 0..n {
            let (x, v) = (self.value, self.velocity);
            let a1 = a(x, v);
            let v2 = v + h * a1 / 2.;
            let a2 = a(x + h * v / 2., v2);
            let v3 = v + h * a2 / 2.;
            let a3 = a(x + h * v2 / 2., v3);
            let v4 = v + h * a3;
            let a4 = a(x + h * v3, v4);
            self.value += h * (v + 2. * v2 + 2. * v3 + v4) / 6.;
            self.velocity += h * (a1 + 2. * a2 + 2. * a3 + a4) / 6.;
        }
        self.value
    }
}
#[test]
fn same_motion_at_different_refresh_rates() {
    for spring in [MICRO, SNAPPY, FLUID, CINEMATIC, ELASTIC] {
        let run = |fps| {
            let mut x = Motion::default();
            for _ in 0..fps / 2 {
                x.advance(1., spring, 1. / fps as f32);
            }
            x.value
        };
        for fps in [30, 60, 90, 120, 144] {
            assert!((run(fps) - run(240)).abs() < 0.0001);
        }
    }
}
