//! Plate rasterization happens on edit or vehicle change, never in the physics loop.
//! The fourth texture channel stores stamp height, not transparency.
use fontdue::{Font, FontSettings};
use serde::{Deserialize, Serialize};
use std::sync::LazyLock;
pub const WIDTH: usize = 768;
pub const HEIGHT: usize = 384;
const JP: [&str; 4] = ["品川", "横浜", "大阪", "群馬"];
static MONO: LazyLock<Font> = LazyLock::new(|| {
    Font::from_bytes(
        include_bytes!("../../../assets/fonts/JetBrainsMono.ttf") as &[u8],
        FontSettings::default(),
    )
    .unwrap()
});
static KANJI: LazyLock<Font> = LazyLock::new(|| {
    Font::from_bytes(
        include_bytes!("../../../assets/fonts/PlateJP.ttf") as &[u8],
        FontSettings::default(),
    )
    .unwrap()
});
type Tint = [u8; 4];

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Plate {
    pub style: u8,
    pub code: String,
    pub region: String,
}

impl Default for Plate {
    fn default() -> Self {
        Self {
            style: 0,
            code: "A777AA".into(),
            region: "116".into(),
        }
    }
}

impl Plate {
    pub fn parse(style: u8, code: &str, region: &str) -> Option<Self> {
        let mut code = code.trim().to_uppercase();
        let region = region.trim();
        match style {
            0 => {
                code = code
                    .chars()
                    .map(|c| {
                        "АВЕКМНОРСТУХ"
                            .chars()
                            .position(|v| v == c)
                            .map_or(c, |index| "ABEKMHOPCTYX".as_bytes()[index] as char)
                    })
                    .collect();
                if code.len() != 6
                    || !code.is_ascii()
                    || ![0, 4, 5]
                        .iter()
                        .all(|i| b"ABEKMHOPCTYX".contains(&code.as_bytes()[*i]))
                    || !digits(&code[1..4])
                    || &code[1..4] == "000"
                    || !(2..=3).contains(&region.len())
                    || !digits(region)
                    || region.starts_with("00")
                {
                    return None;
                }
            }
            1..=3 => {
                if code.len() != 4 || !digits(&code) || code == "0000" || !JP.contains(&region) {
                    return None;
                }
            }
            4..=5 => {
                if !(1..=7).contains(&code.len())
                    || !code.bytes().all(|c| c.is_ascii_alphanumeric())
                {
                    return None;
                }
            }
            _ => return None,
        }
        Some(Self {
            style,
            code,
            region: if style > 3 {
                String::new()
            } else {
                region.into()
            },
        })
    }
    pub fn valid(&self) -> bool {
        Self::parse(self.style, &self.code, &self.region).as_ref() == Some(self)
    }

    pub fn raster(&self) -> Vec<u8> {
        let (paper, ink) = match self.style {
            1 => ([245, 246, 236, 36], [12, 64, 50, 229]),
            2 => ([255, 199, 26, 36], [16, 21, 22, 229]),
            3 => ([12, 68, 49, 36], [243, 249, 230, 229]),
            4 => ([37, 43, 51, 36], [223, 231, 242, 229]),
            5 => ([25, 22, 18, 36], [252, 188, 77, 229]),
            _ => ([245, 247, 249, 36], [12, 16, 19, 229]),
        };
        let mut sheet = Sheet(paper.repeat(WIDTH * HEIGHT));
        for (x, y, w, h) in [
            (7, 9, 754, 10),
            (7, 365, 754, 10),
            (7, 10, 5, 364),
            (756, 10, 5, 364),
        ] {
            sheet.fill(x, y, w, h, ink);
        }
        let mut stamp = |f: &Font, s: &str, x, y, w, h| sheet.lettering(f, s, [x, y, w, h], ink);
        match self.style {
            0 => {
                stamp(&MONO, &self.code[..1], 43, 121, 79, 185);
                stamp(&MONO, &self.code[1..4], 135, 62, 229, 248);
                stamp(&MONO, &self.code[4..], 378, 121, 155, 185);
                stamp(&MONO, &self.region, 566, 58, 162, 154);
                stamp(&MONO, "RUS", 568, 245, 88, 58);
                sheet.fill(548, 15, 5, 352, ink);
                for (i, c) in [[255, 255, 255, 37], [17, 65, 161, 37], [206, 34, 41, 37]]
                    .into_iter()
                    .enumerate()
                {
                    sheet.fill(666, 244 + 20 * i, 57, 20, c);
                }
            }
            1..=3 => {
                stamp(&KANJI, self.region.as_str(), 165, 43, 180, 77);
                stamp(
                    &MONO,
                    if self.style == 2 { "580" } else { "330" },
                    377,
                    45,
                    208,
                    74,
                );
                stamp(
                    &KANJI,
                    ["", "さ", "ゆ", "あ"][self.style as usize],
                    51,
                    217,
                    77,
                    74,
                );
                let mut serial = self.code.clone();
                serial.insert(2, '-');
                stamp(&MONO, &serial, 162, 149, 535, 173);
            }
            _ => stamp(&MONO, &self.code, 56, 85, 656, 214),
        }
        let (left, right, y) = if (1..=3).contains(&self.style) {
            (94, 674, 74)
        } else {
            (26, 742, 192)
        };
        for x in [left, right] {
            for i in -10i32..=10 {
                for j in -14i32..=14 {
                    let d = i * i * 2 + j * j;
                    if d < 188 {
                        let c = if d > 145 || (i == 0 && j.abs() < 9) {
                            [50, 55, 61, 72]
                        } else {
                            [172, 181, 190, 255]
                        };
                        sheet.set((x + i) as usize, (y + j) as usize, c);
                    }
                }
            }
        }
        sheet.0
    }
}
fn digits(s: &str) -> bool {
    s.bytes().all(|d| d.is_ascii_digit())
}

struct Sheet(Vec<u8>);
impl Sheet {
    fn set(&mut self, x: usize, y: usize, color: Tint) {
        let start = 4 * (y * WIDTH + x);
        self.0[start..start + 4].copy_from_slice(&color);
    }
    fn fill(&mut self, x: usize, y: usize, w: usize, h: usize, c: Tint) {
        for j in y..y + h {
            for i in x..x + w {
                self.set(i, j, c);
            }
        }
    }
    fn lettering(&mut self, font: &Font, txt: &str, [x, y, w, h]: [usize; 4], ink: Tint) {
        let count = txt.chars().count();
        let step = (w / count).min(h * 4 / 5);
        let x = x + (w - step * count) / 2;
        for (pos, c) in txt.chars().enumerate() {
            let (m, pixels) = font.rasterize(c, 224.);
            let cw = step * 86 / 100;
            let ch = if c == '-' { h / 11 } else { h };
            for j in 0..ch {
                for i in 0..cw {
                    let alpha = pixels[(j * m.height / ch) * m.width + i * m.width / cw] as u32;
                    if alpha == 0 {
                        continue;
                    }
                    let col = x + pos * step + (step - cw) / 2 + i;
                    let row = y + (h - ch) / 2 + j;
                    let start = 4 * (row * WIDTH + col);
                    let color = std::array::from_fn(|k| {
                        ((alpha * u32::from(ink[k]) + (255 - alpha) * u32::from(self.0[start + k]))
                            / 255) as u8
                    });
                    self.set(col, row, color);
                }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn normalize_and_reject_malformed() {
        assert_eq!(Plate::parse(0, "а777аа", "116"), Some(Plate::default()));
        for (style, code, region) in [
            (0, "Я777ВА", "16"),
            (0, "E000XX", "77"),
            (0, "A100BA", "00"),
            (1, "0000", "品川"),
            (1, "9876", "16"),
            (4, "A/B", ""),
            (5, "12345678", ""),
        ] {
            assert!(Plate::parse(style, code, region).is_none());
        }
    }
    #[test]
    fn stamps_and_kanji() {
        for c in "品川横浜大阪群馬あさゆ".chars() {
            assert_ne!(KANJI.lookup_glyph_index(c), 0);
        }
        for i in 0..6 {
            let plate = match i {
                0 => Plate::default(),
                1..=3 => Plate::parse(i, "1968", "横浜").unwrap(),
                _ => Plate::parse(i, "APEX", "").unwrap(),
            };
            let img = plate.raster();
            assert_eq!(img.len(), WIDTH * HEIGHT * 4);
            assert!(img.chunks_exact(4).filter(|p| p[3] > 200).count() > 35000);
        }
    }
}
