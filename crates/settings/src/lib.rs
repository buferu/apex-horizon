use serde::{Deserialize, Serialize};
use std::{io, path::Path};

#[derive(Default, Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum Locale {
    #[default]
    #[serde(rename = "ru-RU")]
    Ru,
    #[serde(rename = "en-US")]
    En,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default, deny_unknown_fields)]
pub struct Settings {
    pub language: Locale,
    pub reduced_motion: bool,
    pub fps: u16,
    pub render_scale: f32,
    pub vsync: bool,
    pub abs: bool,
    pub tcs: bool,
    pub esc: bool,
    pub mph: bool,
    pub master_volume: f32,
    pub haptics: bool,
    pub auto_update: bool,
    pub show_names: bool,
    pub show_plates: bool,
    pub nickname: String,
    pub vehicle: String,
    pub paints: std::collections::BTreeMap<String, u8>,
    pub registrations: std::collections::BTreeMap<String, plates::Plate>,
    pub telemetry: bool,
    pub reflections: bool,
    pub fov: u8,
    pub engines: std::collections::BTreeMap<String, String>,
}

impl Default for Settings {
    fn default() -> Self {
        Self {
            language: Locale::Ru,
            reduced_motion: false,
            fps: 60,
            render_scale: 1.,
            vsync: true,
            abs: true,
            tcs: true,
            esc: true,
            mph: false,
            master_volume: 0.75,
            haptics: true,
            auto_update: true,
            show_names: true,
            show_plates: true,
            nickname: String::new(),
            vehicle: "muscle68".into(),
            paints: Default::default(),
            registrations: Default::default(),
            telemetry: false,
            reflections: true,
            fov: 61,
            engines: Default::default(),
        }
    }
}

impl Settings {
    fn validate(&self) -> io::Result<()> {
        if !matches!(self.fps, 0 | 30 | 60 | 90 | 120 | 144)
            || !(0.5..=1.5).contains(&self.render_scale)
            || !(0.0..=1.0).contains(&self.master_volume)
            || !(50..=90).contains(&self.fov)
            || self.registrations.values().any(|p| !p.valid())
            || self.paints.values().any(|&v| v >= 5)
            || self.nickname.chars().count() > 32
            || self.nickname.chars().any(char::is_control)
        {
            return Err(io::Error::new(
                io::ErrorKind::InvalidData,
                "settings outside limits",
            ));
        }
        Ok(())
    }

    pub fn load(path: &Path) -> io::Result<Self> {
        let data = match std::fs::read_to_string(path) {
            Err(e) if e.kind() == io::ErrorKind::NotFound => return Ok(Self::default()),
            result => result?,
        };
        let settings: Self =
            toml::from_str(&data).map_err(|e| io::Error::new(io::ErrorKind::InvalidData, e))?;
        settings.validate()?;
        Ok(settings)
    }

    pub fn save(&self, path: &Path) -> io::Result<()> {
        use io::Write;
        self.validate()?;
        let mut file = tempfile::NamedTempFile::new_in(path.parent().unwrap_or(Path::new(".")))?;
        file.write_all(
            toml::to_string_pretty(self)
                .map_err(io::Error::other)?
                .as_bytes(),
        )?;
        file.as_file().sync_all()?;
        file.persist(path).map_err(|e| e.error)?;
        Ok(())
    }
}

#[test]
fn atomic_edit_and_bad_input() {
    let dir = tempfile::tempdir().unwrap();
    let path = dir.path().join("settings.toml");
    let mut prefs = Settings::load(&path).unwrap();
    assert_eq!(prefs.language, Locale::Ru);
    prefs.save(&path).unwrap();
    prefs.language = Locale::En;
    prefs.nickname = "Кама".into();
    prefs.vehicle = "saloon68".into();
    prefs.registrations.insert(
        prefs.vehicle.clone(),
        plates::Plate::parse(1, "1234", "大阪").unwrap(),
    );
    prefs.paints.insert(prefs.vehicle.clone(), 2);
    prefs.engines.insert(prefs.vehicle.clone(), "sport".into());
    prefs.save(&path).unwrap();
    prefs.render_scale = f32::NAN;
    assert!(prefs.save(&path).is_err());
    let saved = Settings::load(&path).unwrap();
    assert_eq!(saved.language, Locale::En);
    assert_eq!(saved.render_scale, 1.);
    assert_eq!(saved.registrations[&saved.vehicle].region, "大阪");
    assert_eq!(saved.paints[&saved.vehicle], 2);
    assert_eq!(saved.engines[&saved.vehicle], "sport");
    std::fs::write(&path, "language = \"ru-RU\"").unwrap();
    assert_eq!(Settings::load(&path).unwrap().vehicle, "muscle68");
    std::fs::write(&path, "fps = 19").unwrap();
    assert!(Settings::load(&path).is_err());
}
