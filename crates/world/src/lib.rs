use glam::{Vec2, Vec3};
use serde::Deserialize;
use std::collections::HashMap;

#[derive(Deserialize)]
struct Road(String, String, f32, u8, Vec<[f32; 2]>);
#[derive(Deserialize)]
pub struct Map {
    pub spawn: [f32; 3],
    terrain: Vec<Vec<f32>>,
    step: f32,
    roads: Vec<Road>,
    buildings: Vec<(f32, Vec<[f32; 2]>)>,
    #[serde(skip)]
    cells: HashMap<(i32, i32), Vec<(usize, usize)>>,
    #[serde(skip)]
    walls: HashMap<(i32, i32), Vec<Wall>>,
}

#[derive(Default)]
pub struct Surface {
    pub vertices: Vec<Vec3>,
    pub normals: Vec<Vec3>,
    pub uv: Vec<Vec2>,
    pub detail: Vec<Vec2>,
}
impl Surface {
    fn quad(&mut self, points: [Vec3; 4], uv: [Vec2; 4], detail: Vec2, normal: Vec3) {
        for i in [0, 1, 2, 0, 2, 3] {
            self.vertices.push(points[i]);
            self.uv.push(uv[i]);
            self.detail.push(detail);
            self.normals.push(normal);
        }
    }
}

fn cell(p: Vec2) -> (i32, i32) {
    let origin = (p / 256.).floor();
    (origin.x as i32, origin.y as i32)
}

#[derive(Clone, Copy)]
struct Wall {
    origin: Vec2,
    span: Vec2,
    inv_length_sq: f32,
}

fn wall_cell(p: Vec2) -> (i32, i32) {
    (p / 32.).floor().as_ivec2().into()
}

impl Map {
    pub fn load(japan: bool) -> Self {
        let data = if japan {
            include_str!("../../../assets/worlds/tokyo.json")
        } else {
            include_str!("../../../assets/worlds/kama.json")
        };
        let mut map: Self = serde_json::from_str(data).expect("invalid map");
        for (index, road) in map.roads.iter().enumerate() {
            for (i, pair) in road.4.windows(2).enumerate() {
                let a = Vec2::from(pair[0]);
                let b = Vec2::from(pair[1]);
                let min = cell(a.min(b));
                let max = cell(a.max(b));
                for x in min.0..=max.0 {
                    for y in min.1..=max.1 {
                        map.cells.entry((x, y)).or_default().push((index, i));
                    }
                }
            }
        }
        let buildings = std::mem::take(&mut map.buildings);
        for (_, polygon) in &buildings {
            for pair in polygon.windows(2) {
                map.index_wall(pair[0].into(), pair[1].into());
            }
        }
        map.buildings = buildings;
        let edge = (map.terrain.len() / 2) as f32 * map.step - 1.;
        for sign in [-1., 1.] {
            map.index_wall(Vec2::new(-edge, sign * edge), Vec2::new(edge, sign * edge));
            map.index_wall(Vec2::new(sign * edge, -edge), Vec2::new(sign * edge, edge));
        }
        map
    }

    fn index_wall(&mut self, a: Vec2, b: Vec2) {
        let span = b - a;
        if span.length_squared() < 0.01 {
            return;
        }
        let wall = Wall {
            origin: a,
            span,
            inv_length_sq: span.length_squared().recip(),
        };
        // Expand at load time so each physics probe needs just one bucket.
        let min = wall_cell(a.min(b) - Vec2::splat(1.25));
        let max = wall_cell(a.max(b) + Vec2::splat(1.25));
        for x in min.0..=max.0 {
            for y in min.1..=max.1 {
                self.walls.entry((x, y)).or_default().push(wall);
            }
        }
    }

    pub fn inside(&self, x: f32, z: f32) -> bool {
        x.abs().max(z.abs()) < (self.terrain.len() / 2) as f32 * self.step - 1.
            && x.is_finite()
            && z.is_finite()
    }

    /// Deepest contact against a five-disc approximation of the car footprint.
    /// The caller resolves the normal component, preserving tangential travel.
    pub fn contact(
        &self,
        center: [f32; 2],
        yaw: f32,
        half_length: f32,
        radius: f32,
    ) -> Option<([f32; 2], f32)> {
        let (s, c) = yaw.sin_cos();
        let stride = Vec2::new(s, c) * (half_length - radius) * 0.5;
        let mut closest = radius * radius;
        let mut hit = None;
        for i in -2..=2 {
            let at = Vec2::from(center) + stride * i as f32;
            let Some(walls) = self.walls.get(&wall_cell(at)) else {
                continue;
            };
            for wall in walls {
                let v = at - wall.origin;
                let offset = v - wall.span * (v.dot(wall.span) * wall.inv_length_sq).clamp(0., 1.);
                let d = offset.length_squared();
                if d < closest {
                    closest = d;
                    let normal = if d > 1e-10 {
                        offset.normalize()
                    } else {
                        wall.span.perp().normalize()
                    };
                    hit = Some((normal.to_array(), radius - d.sqrt()));
                }
            }
        }
        hit
    }

    pub fn nearest(&self, point: [f32; 2], english: bool) -> Option<([f32; 3], &str)> {
        let p = Vec2::from(point);
        let (x, y) = cell(p);
        let mut best = f32::MAX;
        let mut result = None;
        for i in x - 1..=x + 1 {
            for j in y - 1..=y + 1 {
                let Some(segments) = self.cells.get(&(i, j)) else {
                    continue;
                };
                for &(road, segment) in segments {
                    let r = &self.roads[road];
                    let a = Vec2::from(r.4[segment]);
                    let v = Vec2::from(r.4[segment + 1]) - a;
                    if v.length_squared() < 0.01 {
                        continue;
                    }
                    let at = a + v * ((p - a).dot(v) / v.length_squared()).clamp(0., 1.);
                    let d = at.distance_squared(p);
                    if d < best {
                        best = d;
                        result = Some((
                            [at.x, at.y, (-v.x).atan2(-v.y)],
                            if english { r.1.as_str() } else { r.0.as_str() },
                        ));
                    }
                }
            }
        }
        result
    }

    pub fn height(&self, x: f32, z: f32) -> f32 {
        let size = self.terrain.len();
        let coord =
            |p: f32| (p / self.step + (size / 2) as f32).clamp(0., (size - 1) as f32 - 0.001);
        let (u, v) = (coord(x), coord(z));
        let (i, j) = (u as usize, v as usize);
        let sample = |row: usize| {
            self.terrain[row][i] * (1. - u.fract()) + self.terrain[row][i + 1] * u.fract()
        };
        sample(j) * (1. - v.fract()) + sample(j + 1) * v.fract()
    }
    fn pos(&self, p: Vec2, h: f32) -> Vec3 {
        Vec3::new(p.x, self.height(p.x, p.y) + h, p.y)
    }

    pub fn terrain(&self) -> Surface {
        let mut mesh = Surface::default();
        let n = (self.terrain.len() / 2) as i32;
        for i in -n..n {
            for j in -n..n {
                let p = Vec2::new(i as f32, j as f32) * self.step;
                let uv = [Vec2::ZERO, Vec2::Y, Vec2::ONE, Vec2::X];
                mesh.quad(
                    uv.map(|d| self.pos(p + d * self.step, -0.16)),
                    uv,
                    Vec2::ONE,
                    Vec3::Y,
                );
            }
        }
        mesh
    }

    pub fn roads(&self) -> Surface {
        let mut mesh = Surface::default();
        for r in &self.roads {
            let mut length = 0.;
            for pair in r.4.windows(2) {
                let a = Vec2::from(pair[0]);
                let b = Vec2::from(pair[1]);
                let d = b - a;
                let len = d.length();
                if len < 0.1 {
                    continue;
                }
                let across = d.perp() / len * r.2 * 0.5;
                let n = (len / 8.).ceil() as i32;
                let h = r.2 * 0.001;
                for i in 0..n {
                    let start = a + d * (i as f32 / n as f32) - d / len * 0.18;
                    let end = a + d * ((i + 1) as f32 / n as f32) + d / len * 0.18;
                    let next = length + len / n as f32;
                    mesh.quad(
                        [start - across, start + across, end + across, end - across]
                            .map(|p| self.pos(p, h)),
                        [
                            Vec2::new(0., length),
                            Vec2::new(1., length),
                            Vec2::new(1., next),
                            Vec2::new(0., next),
                        ],
                        Vec2::new(r.2, r.3 as f32),
                        Vec3::Y,
                    );
                    length = next;
                }
            }
        }
        mesh
    }
    pub fn facades(&self) -> Surface {
        let mut mesh = Surface::default();
        for (id, (height, points)) in self.buildings.iter().enumerate() {
            let roof = self.height(points[0][0], points[0][1]) + height;
            for pair in points.windows(2) {
                let a = Vec2::from(pair[0]);
                let b = Vec2::from(pair[1]);
                let side = (b - a).normalize_or_zero().perp();
                let normal = Vec3::new(side.x, 0., side.y);
                let base = roof - height - 2.;
                let width = a.distance(b);
                if width < 0.1 {
                    continue;
                }
                let at = |p: Vec2, h: f32| Vec3::new(p.x, h, p.y);
                let uv = [Vec2::ZERO, Vec2::X, Vec2::ONE, Vec2::Y];
                let info = Vec2::new((id % 127) as f32, *height);
                mesh.quad(
                    [at(a, base), at(b, base), at(b, roof), at(a, roof)],
                    uv.map(|p| p * Vec2::new(width, roof - base)),
                    info,
                    normal,
                );
                let ledge = normal * 0.24;
                mesh.quad(
                    [
                        at(a, roof - 0.35) - ledge,
                        at(b, roof - 0.35) - ledge,
                        at(b, roof) + ledge,
                        at(a, roof) + ledge,
                    ],
                    uv,
                    Vec2::ZERO,
                    Vec3::Y,
                );
            }
        }
        mesh
    }
    pub fn lines(&self) -> impl Iterator<Item = [f32; 2]> + '_ {
        self.roads
            .iter()
            .flat_map(|r| r.4.windows(2).flat_map(|w| [w[0], w[1]]))
    }
}
#[test]
fn spawn_on_real_road() {
    for japan in [false, true] {
        let map = Map::load(japan);
        let [x, z, yaw] = map.spawn;
        assert!(map.contact([x, z], yaw, 2.5, 1.).is_none());
        let edge = (map.terrain.len() / 2) as f32 * map.step - 1.;
        let (n, d) = map.contact([0., edge - 2.], 0., 2.5, 1.).unwrap();
        assert_eq!(n, [0., -1.]);
        assert!((d - 0.5).abs() < 0.001);
        assert!(!map.inside(edge + 0.1, 0.));
        let wall = &map.buildings[0].1;
        let mid = (Vec2::from(wall[0]) + Vec2::from(wall[1])) * 0.5;
        assert!(map.contact(mid.to_array(), 0., 2.4, 0.9).is_some());
        let (pos, name) = map.nearest([x, z], true).unwrap();
        assert!(!name.is_empty());
        assert!((pos[0] - x).abs() < 0.1);
        assert!(map.height(x, z).is_finite());
        for mesh in [map.terrain(), map.roads(), map.facades()] {
            assert!(mesh.vertices.len() > 1000);
            assert!(mesh.vertices.iter().all(|p| p.is_finite()));
        }
    }
}
