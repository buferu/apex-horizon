use serde::Deserialize;

#[derive(Deserialize)]
pub struct Spec {
    pub mass: f32,
    pub wheelbase: f32,
    pub track: f32,
    pub radius: f32,
    pub redline: f32,
    pub final_drive: f32,
    ratios: Vec<f32>,
    curve: Vec<(f32, f32)>,
}
impl Spec {
    pub fn fastback() -> Self {
        ron::from_str(include_str!("../../../assets/vehicles/muscle68.veh.ron"))
            .expect("invalid vehicle spec")
    }
    pub fn torque(&self, rpm: f32) -> f32 {
        for pair in self.curve.windows(2) {
            let [(a, x), (b, y)] = [pair[0], pair[1]];
            if rpm <= b {
                return x + (y - x) * ((rpm - a) / (b - a)).clamp(0., 1.);
            }
        }
        0.
    }
    pub fn peak(&self) -> (i32, i32) {
        let mut ps = 0_f32;
        let mut torque = 0_f32;
        for rpm in (800..=self.redline as i32).step_by(10) {
            let t = self.torque(rpm as f32);
            ps = ps.max(t * rpm as f32 / 7023.5);
            torque = torque.max(t);
        }
        (ps.round() as i32, torque.round() as i32)
    }
}

#[derive(Default)]
pub struct Car {
    pub x: f64,
    pub z: f64,
    pub yaw: f32,
    pub speed: f32,
    pub lateral: f32,
    pub yaw_rate: f32,
    pub steer: f32,
    pub spin: f32,
    pub rpm: f32,
    pub gear: usize,
    pub distance: f64,
    pub ax: f32,
    pub ay: f32,
    pub shift: f32,
}

#[derive(Default, Clone, Copy)]
pub struct Input {
    pub pedal: f32,
    pub steer: f32,
    pub brake: bool,
    pub wet: bool,
    pub tcs: bool,
}

fn magic(slip: f32, b: f32, c: f32, e: f32) -> f32 {
    let x = b * slip;
    (c * (x - e * (x - x.atan())).atan()).sin()
}

pub const STEP: f32 = 1. / 120.;
impl Car {
    pub fn ackermann(&self, spec: &Spec) -> [f32; 2] {
        let tan = self.steer.tan();
        let delta = 0.5 * spec.track * tan / spec.wheelbase;
        [(tan / (1. - delta)).atan(), (tan / (1. + delta)).atan()]
    }

    /// Bicycle model in the car frame. Positive yaw and positive lateral force point left.
    pub fn tick(&mut self, s: &Spec, input: Input) {
        let v = self.speed;
        let target = input.steer.clamp(-1., 1.) * 0.59 / (1. + v.abs() * 0.055);
        self.steer += (target - self.steer).clamp(-1.75 * STEP, 1.75 * STEP);
        let mut ratio = s.ratios[self.gear] * s.final_drive;
        let factor = 60. / (std::f32::consts::TAU * s.radius);
        self.rpm = (v.abs() * ratio * factor).max(850. + input.pedal.abs() * 600.);
        self.shift = (self.shift - STEP).max(0.);
        if self.shift == 0. {
            let last = self.gear;
            if self.rpm > s.redline - 230. && self.gear + 1 < s.ratios.len() {
                self.gear += 1;
            } else if self.rpm < 2280. && self.gear > 0 {
                self.gear -= 1;
            }
            if self.gear != last {
                self.shift = 0.14;
            }
        }
        if v < 0. {
            ratio = 3. * s.final_drive;
        }
        let braking = input.brake || v * input.pedal < -0.05;
        let throttle = if braking || self.shift > 0. {
            0.
        } else {
            input.pedal.clamp(-1., 1.)
        };
        let mu = if input.wet { 0.78 } else { 1.08 };
        let weight = s.mass * 9.81;
        let front = (weight * 0.54 - s.mass * self.ax * 0.51 / s.wheelbase)
            .clamp(weight * 0.22, weight * 0.82);
        let rear = weight - front;
        let demand = throttle * s.torque(self.rpm) * ratio * 0.89 / s.radius;
        let peak = mu * rear;
        let slip = (demand / peak) * 0.115;
        let drive = peak
            * magic(
                if input.tcs {
                    slip.clamp(-0.15, 0.15)
                } else {
                    slip
                },
                11.,
                1.85,
                0.94,
            );
        let brake = if braking && v.abs() > 0.0001 {
            v.signum() * weight * mu * 0.96
        } else {
            0.
        };
        let roll = if v.abs() > 0.01 {
            v.signum() * weight * 0.014
        } else {
            0.
        };
        let fx = drive - brake - roll - 0.44 * v * v.abs();
        let a = s.wheelbase * 0.46;
        let b = s.wheelbase - a;
        let divisor = v.abs().max(3.5);
        let front_slip =
            self.steer * v / divisor - ((self.lateral + a * self.yaw_rate) / divisor).atan();
        let rear_slip = -((self.lateral - b * self.yaw_rate) / divisor).atan();
        let remaining =
            |vertical: f32, long: f32| ((mu * vertical).powi(2) - long.powi(2)).max(0.).sqrt();
        let fyf = remaining(front, brake * 0.6) * magic(front_slip, 9.5, 1.34, -0.5);
        let fyr = remaining(rear, drive - brake * 0.4) * magic(rear_slip, 10., 1.35, -0.5);
        self.ax = (fx - fyf * self.steer.sin()) / s.mass;
        self.ay = (fyf * self.steer.cos() + fyr) / s.mass;
        self.speed += (self.ax + self.lateral * self.yaw_rate) * STEP;
        if v * self.speed < 0. && (braking || throttle == 0.) {
            self.speed = 0.;
        }
        self.speed = self.speed.clamp(-16., 85.);
        self.lateral += (self.ay - v * self.yaw_rate) * STEP;
        self.yaw_rate += (a * fyf * self.steer.cos() - b * fyr) / (s.mass * 1.68) * STEP;
        if self.speed.abs() < 0.05 && (braking || throttle == 0.) {
            self.speed = 0.;
            self.lateral = 0.;
            self.yaw_rate = 0.;
            self.ax = 0.;
        }
        self.yaw += self.yaw_rate * STEP;
        let (sin, cos) = self.yaw.sin_cos();
        self.x -= ((self.speed * sin + self.lateral * cos) * STEP) as f64;
        self.z -= ((self.speed * cos - self.lateral * sin) * STEP) as f64;
        self.distance += (self.speed.abs() * STEP) as f64;
        self.spin = (self.spin - self.speed / s.radius * STEP) % std::f32::consts::TAU;
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn launch_stop_and_reverse() {
        let spec = Spec::fastback();
        for wet in [false, true] {
            let mut car = Car::default();
            let mut input = Input {
                pedal: 1.,
                wet,
                tcs: true,
                ..Default::default()
            };
            for _ in 0..1800 {
                car.tick(&spec, input);
                if car.speed >= 27.78 {
                    break;
                }
            }
            assert!(car.speed >= 27.78);
            let start = car.distance;
            input.brake = true;
            for _ in 0..650 {
                car.tick(&spec, input);
            }
            assert_eq!(car.speed, 0.);
            assert!((33.0..58.0).contains(&(car.distance - start)));
            input.brake = false;
            input.pedal = -1.;
            for _ in 0..120 {
                car.tick(&spec, input);
            }
            assert!(car.speed < 0.);
        }
    }
    #[test]
    fn inside_wheel_steers_more() {
        let car = Car {
            steer: 0.25,
            ..Default::default()
        };
        let [left, right] = car.ackermann(&Spec::fastback());
        assert!(left > right);
    }
}
