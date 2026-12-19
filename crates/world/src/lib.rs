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
        map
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
        let [x, z, _] = map.spawn;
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
