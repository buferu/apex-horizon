use godot::{
    classes::{Engine, Input},
    global::Key,
    prelude::*,
};
use persistence::{Saves, Snapshot};
use physics::{Car, Spec};
use settings::{Locale, Settings};
use std::path::PathBuf;
use ui::motion::{CINEMATIC, FLUID, MICRO, Motion};

#[global_allocator]
static ALLOC: mimalloc::MiMalloc = mimalloc::MiMalloc;
struct Apex;
#[gdextension]
unsafe impl ExtensionLibrary for Apex {}

#[derive(GodotClass)]
#[class(base=Node)]
struct DriveCore {
    base: Base<Node>,
    car: Car,
    spec: Spec,
    controls: physics::Input,
    map: Option<world::Map>,
    japan: bool,
    driving: bool,
    paused: bool,
    night: bool,
    garage: f32,
    zoom: f32,
    yaw: Motion,
    camera: Motion,
    door: Motion,
    open: bool,
    rev: bool,
    rpm: Motion,
    prefs: Settings,
    file: PathBuf,
    text: i18n::Messages,
    saves: Option<Saves>,
    elapsed: f32,
    governor: power_governor::Governor,
    cached_cap: i32,
}

#[godot_api]
impl INode for DriveCore {
    fn init(base: Base<Node>) -> Self {
        Self {
            base,
            car: Car::default(),
            spec: Spec::fastback(),
            controls: physics::Input::default(),
            map: None,
            japan: false,
            driving: false,
            paused: false,
            night: false,
            garage: -0.68,
            zoom: 6.4,
            yaw: Motion::default(),
            camera: Motion::default(),
            door: Motion::default(),
            open: false,
            rev: false,
            rpm: Motion::default(),
            prefs: Settings::default(),
            file: PathBuf::new(),
            text: i18n::Messages::new(false),
            saves: None,
            elapsed: 0.,
            governor: Default::default(),
            cached_cap: -1,
        }
    }

    fn physics_process(&mut self, _dt: f64) {
        if !self.driving || self.paused {
            return;
        }
        let keyboard = Input::singleton();
        let pressed = |k| keyboard.is_physical_key_pressed(k);
        let mut input = self.controls;
        let axis = |p: bool, n: bool| {
            if p == n {
                0.
            } else if p {
                1.
            } else {
                -1.
            }
        };
        input.steer += axis(
            pressed(Key::A) || pressed(Key::LEFT),
            pressed(Key::D) || pressed(Key::RIGHT),
        );
        input.pedal += axis(
            pressed(Key::W) || pressed(Key::UP),
            pressed(Key::S) || pressed(Key::DOWN),
        );
        input.brake |= pressed(Key::SPACE);
        input.tcs = self.prefs.tcs;
        self.car.tick(&self.spec, input);
        self.elapsed += physics::STEP;
        if self.elapsed >= 60. {
            self.elapsed = 0.;
            if !self.save_world() {
                godot_error!("world autosave failed");
            }
        }
    }

    fn process(&mut self, delta: f64) {
        let dt = delta as f32;
        let budget =
            self.governor
                .sample(dt, self.prefs.fps, 0, false, !self.driving || self.paused);
        if self.cached_cap != budget.fps as i32 {
            self.cached_cap = budget.fps as i32;
            Engine::singleton().set_max_fps(self.cached_cap);
        }
        let c = &self.car;
        let x = c.x as f32;
        let z = c.z as f32;
        let (y, pitch) = if let Some(map) = self.map.as_ref().filter(|_| self.driving) {
            let (s, k) = c.yaw.sin_cos();
            let grade = (map.height(x - s, z - k) - map.height(x + s, z + k)) * 0.5;
            (map.height(x, z) + 0.018, grade.atan())
        } else {
            (0., 0.)
        };
        let reduced = self.prefs.reduced_motion;
        if !self.driving && !reduced && !self.open {
            self.garage += dt * 0.058;
        }
        let target = if self.driving { c.yaw } else { self.garage };
        if reduced {
            self.yaw.jump(target);
            self.camera.jump(self.zoom);
            self.door.jump(u8::from(self.open) as f32);
        }
        let yaw = self
            .yaw
            .advance(target, if self.driving { FLUID } else { CINEMATIC }, dt);
        let distance = self.camera.advance(self.zoom, CINEMATIC, dt);
        let doors = self.door.advance(u8::from(self.open) as f32, FLUID, dt);
        let rpm = self.rpm.advance(
            if self.driving {
                c.rpm
            } else if self.rev {
                5500.
            } else {
                850.
            },
            MICRO,
            dt,
        );
        let [left, right] = c.ackermann(&self.spec);
        let gear = if c.speed < -0.05 {
            -1.
        } else if c.speed.abs() < 0.05 {
            0.
        } else {
            (c.gear + 1) as f32
        };
        let speed = c.speed.abs() * if self.prefs.mph { 2.236936 } else { 3.6 };
        let frame = PackedFloat32Array::from(
            &[
                x, y, z, c.yaw, yaw, distance, doors, c.spin, left, right, speed, rpm, gear, pitch,
                c.ax, c.ay,
            ][..],
        );
        let base = self.base_mut();
        if let Some(mut parent) = base.get_parent() {
            parent.call("present", &[frame.to_variant()]);
        }
    }
}

#[godot_api]
impl DriveCore {
    #[func]
    fn setup(&mut self, folder: GString) -> bool {
        let path = PathBuf::from(folder.to_string());
        self.file = path.join("settings.toml");
        self.saves = Saves::open(&path.join("worlds.sqlite")).ok();
        self.yaw.jump(self.garage);
        self.camera.jump(self.zoom);
        let Ok(prefs) = Settings::load(&self.file) else {
            self.file.clear();
            return false;
        };
        self.prefs = prefs;
        self.text = i18n::Messages::new(self.prefs.language == Locale::En);
        self.saves.is_some()
    }
    #[func]
    fn label(&self, key: GString) -> GString {
        self.text
            .text(&key.to_string())
            .map(|s| GString::from(&s))
            .unwrap_or(key)
    }
    #[func]
    fn build_id(&self) -> GString {
        env!("APEX_BUILD").into()
    }
    #[func]
    fn specs(&self) -> Vector3i {
        let (ps, nm) = self.spec.peak();
        Vector3i::new(ps, nm, self.spec.mass as i32)
    }
    #[func]
    fn enabled(&self, key: GString) -> bool {
        match key.to_string().as_str() {
            "language" => self.prefs.language == Locale::En,
            "motion" => self.prefs.reduced_motion,
            "units" => self.prefs.mph,
            "sound" => self.prefs.master_volume > 0.,
            "assist" => self.prefs.tcs,
            "rain" => self.controls.wet,
            "night" => self.night,
            "doors" => self.open,
            _ => false,
        }
    }
    #[func]
    fn toggle(&mut self, key: GString) -> bool {
        let mut next = self.prefs.clone();
        match key.to_string().as_str() {
            "language" => {
                next.language = if next.language == Locale::En {
                    Locale::Ru
                } else {
                    Locale::En
                }
            }
            "motion" => next.reduced_motion = !next.reduced_motion,
            "units" => next.mph = !next.mph,
            "sound" => next.master_volume = if next.master_volume > 0. { 0. } else { 0.75 },
            "assist" => next.tcs = !next.tcs,
            "doors" => {
                self.open = !self.open;
                return true;
            }
            "rain" => {
                self.controls.wet = !self.controls.wet;
                return true;
            }
            "night" => {
                self.night = !self.night;
                return true;
            }
            _ => return false,
        }
        if self.file.as_os_str().is_empty() || next.save(&self.file).is_err() {
            return false;
        }
        self.prefs = next;
        self.text = i18n::Messages::new(self.prefs.language == Locale::En);
        true
    }
    #[func]
    fn orbit(&mut self, dx: f32, zoom: f32) {
        self.garage += dx;
        self.zoom = (self.zoom + zoom).clamp(4.6, 10.);
    }
    #[func]
    fn revving(&mut self, value: bool) {
        self.rev = value;
    }
    #[func]
    fn control(&mut self, steer: f32, pedal: f32, brake: bool) {
        self.controls.steer = steer;
        self.controls.pedal = pedal;
        self.controls.brake = brake;
    }
    #[func]
    fn start(&mut self, japan: bool, resume: bool) -> bool {
        let mut map = world::Map::load(japan);
        let mut distance = 0.;
        if resume {
            match self.saves.as_ref().map(|s| s.load(japan as u32)) {
                Some(Ok(Some(snapshot)))
                    if snapshot.map == japan as u8 && snapshot.vehicle == "muscle68" =>
                {
                    map.spawn = [snapshot.x as f32, snapshot.z as f32, snapshot.heading];
                    distance = snapshot.distance;
                }
                _ => return false,
            }
        }
        let [x, z, yaw] = map.spawn;
        self.car = Car {
            x: x as f64,
            z: z as f64,
            yaw,
            distance,
            ..Default::default()
        };
        self.map = Some(map);
        self.japan = japan;
        self.yaw.jump(yaw);
        self.camera.jump(6.4);
        self.zoom = 6.4;
        self.open = false;
        self.door.jump(0.);
        self.driving = true;
        self.paused = false;
        self.elapsed = 0.;
        true
    }
    #[func]
    fn has_save(&self, japan: bool) -> bool {
        self.saves
            .as_ref()
            .is_some_and(|db| matches!(db.load(japan as u32), Ok(Some(_))))
    }
    #[func]
    fn save_world(&self) -> bool {
        if !self.driving {
            return true;
        }
        let snap = Snapshot {
            map: self.japan as u8,
            vehicle: "muscle68".into(),
            x: self.car.x,
            z: self.car.z,
            heading: self.car.yaw,
            distance: self.car.distance,
            rain: self.controls.wet,
            hour: if self.night { 22. } else { 18. },
        };
        self.saves
            .as_ref()
            .is_some_and(|db| db.save(self.japan as u32, &snap).is_ok())
    }
    #[func]
    fn pause_run(&mut self, paused: bool) {
        self.paused = paused;
        self.control(0., 0., false);
    }
    #[func]
    fn garage(&mut self) {
        self.map = None;
        self.driving = false;
        self.paused = false;
        self.car = Car::default();
        self.control(0., 0., false);
        self.garage = -0.68;
        self.yaw.jump(self.garage);
    }
    #[func]
    fn recover(&mut self) {
        if let Some(m) = &self.map {
            let [x, z, yaw] = m
                .nearest([self.car.x as f32, self.car.z as f32], false)
                .map(|p| p.0)
                .unwrap_or(m.spawn);
            self.car = Car {
                x: x as f64,
                z: z as f64,
                yaw,
                distance: self.car.distance,
                ..Default::default()
            };
            self.yaw.jump(yaw);
        }
    }
    #[func]
    fn road_name(&self) -> GString {
        self.map
            .as_ref()
            .and_then(|m| {
                m.nearest(
                    [self.car.x as f32, self.car.z as f32],
                    self.prefs.language == Locale::En,
                )
            })
            .map(|pair| GString::from(pair.1))
            .unwrap_or_default()
    }
    #[func]
    fn lines(&self) -> PackedVector2Array {
        self.map
            .as_ref()
            .unwrap()
            .lines()
            .map(|[x, y]| Vector2::new(x, y))
            .collect()
    }
    #[func]
    fn geometry(&self, layer: i32) -> VariantArray {
        let map = self.map.as_ref().unwrap();
        let mesh = match layer {
            0 => map.terrain(),
            1 => map.roads(),
            _ => map.facades(),
        };
        let v: PackedVector3Array = mesh
            .vertices
            .iter()
            .map(|p| Vector3::new(p.x, p.y, p.z))
            .collect();
        let n: PackedVector3Array = mesh
            .normals
            .iter()
            .map(|p| Vector3::new(p.x, p.y, p.z))
            .collect();
        let uv: PackedVector2Array = mesh.uv.iter().map(|p| Vector2::new(p.x, p.y)).collect();
        let detail: PackedVector2Array =
            mesh.detail.iter().map(|p| Vector2::new(p.x, p.y)).collect();
        varray![v, n, uv, detail]
    }
}
