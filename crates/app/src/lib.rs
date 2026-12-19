use godot::{
    classes::{Engine, Input},
    global::{JoyAxis, JoyButton, Key},
    prelude::*,
};
use persistence::{Saves, Snapshot};
use physics::{CATALOG, Car, ENGINES, Spec};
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
    controller: i32,
    braking: bool,
    map: Option<world::Map>,
    japan: bool,
    driving: bool,
    paused: bool,
    night: bool,
    garage: f32,
    zoom: f32,
    yaw: Motion,
    camera: Motion,
    hinges: [Motion; 6],
    opened: [bool; 6],
    inspect: bool,
    macro_view: Motion,
    plate_view: Motion,
    editing: bool,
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
            controller: -1,
            braking: false,
            map: None,
            japan: false,
            driving: false,
            paused: false,
            night: false,
            garage: -0.68,
            zoom: 6.4,
            yaw: Motion::default(),
            camera: Motion::default(),
            hinges: [Motion::default(); 6],
            opened: [false; 6],
            inspect: false,
            macro_view: Motion::default(),
            plate_view: Motion::default(),
            editing: false,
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
        if self.controller >= 0 {
            let pad = |axis| keyboard.get_joy_axis(self.controller, axis);
            input.steer -= physics::analog(pad(JoyAxis::LEFT_X), 0.12);
            input.pedal += physics::analog(pad(JoyAxis::TRIGGER_RIGHT), 0.04)
                - physics::analog(pad(JoyAxis::TRIGGER_LEFT), 0.04);
            input.brake |= keyboard.is_joy_button_pressed(self.controller, JoyButton::A);
        }
        input.pedal = input.pedal.clamp(-1., 1.);
        self.braking = input.brake || self.car.speed * input.pedal < -0.05;
        input.tcs = self.prefs.tcs;
        input.abs = self.prefs.abs;
        input.esc = self.prefs.esc;
        let distance = self.car.distance;
        let (x, z) = (self.car.x, self.car.z);
        self.car.tick(&self.spec, input);
        if let Some(map) = &self.map {
            for _ in 0..4 {
                let Some((normal, depth)) = map.contact(
                    [self.car.x as f32, self.car.z as f32],
                    self.car.yaw,
                    self.spec.length * 0.5,
                    self.spec.width * 0.5,
                ) else {
                    break;
                };
                self.car.resolve_contact(normal, depth);
                self.car.distance = distance + (x - self.car.x).hypot(z - self.car.z);
            }
        }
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
        if !self.driving
            && !reduced
            && !self.editing
            && !self.inspect
            && !self.opened.contains(&true)
        {
            self.garage += dt * 0.058;
        }
        let target = if self.driving { c.yaw } else { self.garage };
        if reduced {
            self.yaw.jump(target);
            self.camera.jump(self.zoom);
            self.macro_view.jump(u8::from(self.opened[4]) as f32);
        }
        let yaw = self
            .yaw
            .advance(target, if self.driving { FLUID } else { CINEMATIC }, dt);
        let distance = self.camera.advance(self.zoom, CINEMATIC, dt);
        let view = self
            .macro_view
            .advance(u8::from(self.opened[4]) as f32, CINEMATIC, dt);
        let hinge: [f32; 6] = std::array::from_fn(|i| {
            let goal = u8::from(self.opened[i]) as f32;
            if reduced {
                self.hinges[i].jump(goal);
            }
            self.hinges[i].advance(goal, FLUID, dt)
        });
        let rpm = self.rpm.advance(
            if self.driving {
                c.rpm
            } else if self.rev {
                self.spec.engine.redline * 0.96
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
        let plate = u8::from(self.editing) as f32;
        if reduced || self.driving {
            self.plate_view.jump(plate);
        }
        let frame = PackedFloat32Array::from(
            &[
                x,
                y,
                z,
                c.yaw,
                yaw,
                distance,
                view,
                c.spin,
                left,
                right,
                speed,
                rpm,
                gear,
                pitch,
                c.ax,
                c.ay,
                hinge[0],
                hinge[1],
                hinge[2],
                hinge[3],
                hinge[4],
                hinge[5],
                self.spec.engine.redline,
                budget.scale * self.prefs.render_scale,
                self.prefs.master_volume,
                self.prefs.fov as f32,
                c.distance as f32,
                self.plate_view.advance(plate, CINEMATIC, dt),
                u8::from(self.driving && self.braking) as f32,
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
        self.configure();
        self.text = i18n::Messages::new(self.prefs.language == Locale::En);
        self.saves.is_some()
    }
    fn configure(&mut self) {
        let entry = CATALOG
            .iter()
            .find(|e| e.id == self.prefs.vehicle)
            .unwrap_or(&CATALOG[0]);
        self.prefs.vehicle = entry.id.to_string();
        self.spec = Spec::configured(entry, self.prefs.engines.get(entry.id).map(String::as_str));
    }
    #[func]
    fn catalog(&self) -> PackedStringArray {
        CATALOG.iter().map(|e| GString::from(e.id)).collect()
    }
    #[func]
    fn vehicle(&self) -> GString {
        GString::from(&self.prefs.vehicle)
    }
    #[func]
    fn engine_id(&self) -> GString {
        GString::from(&self.spec.engine.id)
    }
    #[func]
    fn engine_list(&self) -> PackedStringArray {
        ENGINES.iter().map(|e| GString::from(&e.id)).collect()
    }
    #[func]
    fn cylinders(&self) -> i32 {
        self.spec.engine.cylinders.into()
    }
    #[func]
    fn paint_index(&self) -> i32 {
        let v = CATALOG
            .iter()
            .find(|v| v.id == self.prefs.vehicle)
            .unwrap_or(&CATALOG[0]);
        i32::from(*self.prefs.paints.get(v.id).unwrap_or(&v.paint))
    }
    #[func]
    fn dyno(&self) -> PackedVector2Array {
        (800..=self.spec.engine.redline as i32)
            .step_by(100)
            .map(|rpm| {
                let t = self.spec.torque(rpm as f32);
                Vector2::new(t, t * rpm as f32 / 7023.5)
            })
            .collect()
    }
    #[func]
    fn customize(&mut self, key: GString, value: GString) -> bool {
        if self.driving {
            return false;
        }
        let mut next = self.prefs.clone();
        let val = value.to_string();
        match key.to_string().as_str() {
            "vehicle" if CATALOG.iter().any(|e| e.id == val) => next.vehicle = val,
            "engine" if ENGINES.iter().any(|e| e.id == val) => {
                next.engines.insert(next.vehicle.clone(), val);
            }
            "paint" => {
                let Ok(index) = val.parse::<u8>() else {
                    return false;
                };
                next.paints.insert(next.vehicle.clone(), index);
            }
            _ => return false,
        }
        if self.file.as_os_str().is_empty() || next.save(&self.file).is_err() {
            return false;
        }
        self.prefs = next;
        self.configure();
        true
    }
    #[func]
    fn inspection(&mut self, active: bool) {
        self.inspect = active;
        self.opened = [false; 6];
        self.rev = false;
    }
    #[func]
    fn panel(&mut self, id: i32) -> bool {
        if !self.inspect || !(0..6).contains(&id) {
            return false;
        }
        let open = &mut self.opened[id as usize];
        *open = !*open;
        *open
    }
    #[func]
    fn edit_plate(&mut self, active: bool) {
        self.editing = active && !self.driving;
    }
    #[func]
    fn registration(&self) -> PackedStringArray {
        let p = self
            .prefs
            .registrations
            .get(&self.prefs.vehicle)
            .cloned()
            .unwrap_or_default();
        [p.style.to_string(), p.code, p.region]
            .iter()
            .map(GString::from)
            .collect()
    }
    #[func]
    fn stamp(&self, style: i32, code: GString, region: GString) -> PackedByteArray {
        let Some(p) = u8::try_from(style)
            .ok()
            .and_then(|s| plates::Plate::parse(s, &code.to_string(), &region.to_string()))
        else {
            return PackedByteArray::new();
        };
        PackedByteArray::from(p.raster().as_slice())
    }
    #[func]
    fn register_plate(&mut self, style: i32, code: GString, region: GString) -> bool {
        let Some(plate) = u8::try_from(style)
            .ok()
            .and_then(|s| plates::Plate::parse(s, &code.to_string(), &region.to_string()))
        else {
            return false;
        };
        let mut next = self.prefs.clone();
        next.registrations.insert(next.vehicle.clone(), plate);
        if self.driving || self.file.as_os_str().is_empty() || next.save(&self.file).is_err() {
            return false;
        }
        self.prefs = next;
        true
    }
    #[func]
    fn setting(&self, key: GString) -> i32 {
        match key.to_string().as_str() {
            "fps" => self.prefs.fps.into(),
            "volume" => (self.prefs.master_volume * 100.).round() as i32,
            "resolution" => (self.prefs.render_scale * 100.).round() as i32,
            "fov" => self.prefs.fov.into(),
            _ => 0,
        }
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
            "abs" => self.prefs.abs,
            "esc" => self.prefs.esc,
            "overlay" => self.prefs.telemetry,
            "vsync" => self.prefs.vsync,
            "reflections" => self.prefs.reflections,
            "haptics" => self.prefs.haptics,
            "rain" => self.controls.wet,
            "night" => self.night,
            "hood" => self.opened[4],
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
            "abs" => next.abs = !next.abs,
            "esc" => next.esc = !next.esc,
            "overlay" => next.telemetry = !next.telemetry,
            "haptics" => next.haptics = !next.haptics,
            "vsync" => next.vsync = !next.vsync,
            "reflections" => next.reflections = !next.reflections,
            "fps" => {
                next.fps = match next.fps {
                    30 => 60,
                    60 => 90,
                    90 => 120,
                    120 => 144,
                    _ => 30,
                }
            }
            "volume" => {
                next.master_volume = if next.master_volume >= 1. {
                    0.
                } else {
                    (next.master_volume + 0.25).min(1.)
                }
            }
            "resolution" => {
                next.render_scale = match (next.render_scale * 100.).round() as u16 {
                    70 => 85,
                    85 => 100,
                    _ => 70,
                } as f32
                    / 100.
            }
            "fov" => {
                next.fov = match next.fov {
                    55 => 61,
                    61 => 70,
                    70 => 80,
                    _ => 55,
                }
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
    fn gamepad(&mut self, device: i32) {
        self.controller = device;
    }
    #[func]
    fn control(&mut self, steer: f32, pedal: f32, brake: bool) {
        self.controls.steer = steer;
        self.controls.pedal = pedal;
        self.controls.brake = brake;
    }
    #[func]
    fn start(&mut self, japan: bool, resume: bool) -> bool {
        let map = world::Map::load(japan);
        let mut origin = map.spawn;
        let mut distance = 0.;
        if resume {
            match self.saves.as_ref().map(|s| s.load(japan as u32)) {
                Some(Ok(Some(snapshot)))
                    if snapshot.map == japan as u8
                        && CATALOG.iter().any(|v| v.id == snapshot.vehicle) =>
                {
                    self.prefs.vehicle = snapshot.vehicle;
                    self.configure();
                    self.controls.wet = snapshot.rain;
                    self.night = snapshot.hour >= 20. || snapshot.hour < 6.;
                    let (x, z) = (snapshot.x as f32, snapshot.z as f32);
                    if map.inside(x, z) && snapshot.heading.is_finite() {
                        origin = [x, z, snapshot.heading];
                    }
                    distance = snapshot.distance;
                }
                _ => return false,
            }
        }
        let [x, z, yaw] = origin;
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
        self.inspection(false);
        self.hinges = [Motion::default(); 6];
        self.macro_view.jump(0.);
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
            vehicle: self.prefs.vehicle.clone(),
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
                .filter(|&[x, z, yaw]| {
                    m.inside(x, z)
                        && m.contact([x, z], yaw, self.spec.length * 0.5, self.spec.width * 0.5)
                            .is_none()
                })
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
