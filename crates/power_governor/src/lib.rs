#[derive(Default)]
pub struct Governor {
    pressure: f32,
    recovery: f32,
    tier: usize,
}

#[derive(Debug, PartialEq)]
pub struct Budget {
    pub scale: f32,
    pub fps: u16,
    pub shadow_metres: f32,
    pub cloud_steps: u8,
    pub reflection_interval: u8,
}

impl Governor {
    /// Android thermal levels start at NONE=0, MODERATE=2, SEVERE=3.
    pub fn sample(
        &mut self,
        dt: f32,
        cap: u16,
        thermal: u8,
        battery_saver: bool,
        idle: bool,
    ) -> Budget {
        let limit = if cap == 0 { 144 } else { cap };
        let hot = thermal >= 2 || battery_saver;
        if hot || (!idle && dt > 1.18 / limit as f32) {
            self.pressure += dt.min(0.1);
            self.recovery = 0.;
            if self.pressure >= 0.5 {
                self.tier = (self.tier + 1).min(if thermal == 2 && !battery_saver { 3 } else { 4 });
                self.pressure = 0.;
            }
        } else {
            self.pressure = 0.;
            self.recovery += dt.min(0.1);
            if self.recovery >= 5. {
                self.tier = self.tier.saturating_sub(1);
                self.recovery = 0.;
            }
        }
        let tier = self.tier;
        Budget {
            scale: [1., 0.95, 0.88, 0.82, 0.7][tier],
            fps: if idle || tier == 4 {
                limit.min(30)
            } else {
                cap
            },
            shadow_metres: [180., 180., 110., 80., 50.][tier],
            cloud_steps: [32, 20, 16, 12, 8][tier],
            reflection_interval: [1, 1, 1, 2, 4][tier],
        }
    }
}
#[test]
fn throttle_before_fps_and_recover() {
    let mut g = Governor::default();
    for _ in 0..100 {
        assert_eq!(g.sample(0.02, 60, 2, false, false).fps, 60);
    }
    for _ in 0..40 {
        g.sample(0.02, 60, 3, false, false);
    }
    assert_eq!(g.sample(0.02, 60, 3, false, false).fps, 30);
    for _ in 0..1400 {
        g.sample(0.016, 60, 0, false, false);
    }
    assert_eq!(g.sample(0.016, 60, 0, false, false).scale, 1.);
    assert_eq!(g.sample(0.016, 0, 0, false, true).fps, 30);
}
