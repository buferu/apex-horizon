use rusqlite::{Connection, OptionalExtension, params};
use std::path::Path;
type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;

#[derive(Clone, Debug, PartialEq, rkyv::Archive, rkyv::Serialize, rkyv::Deserialize)]
pub struct Snapshot {
    pub map: u8,
    pub vehicle: String,
    pub x: f64,
    pub z: f64,
    pub heading: f32,
    pub distance: f64,
    pub rain: bool,
    pub hour: f32,
}

impl Snapshot {
    fn validate(&self) -> Result<()> {
        if self.map > 1
            || self.vehicle.is_empty()
            || self.vehicle.len() > 80
            || !self.x.is_finite()
            || !self.z.is_finite()
            || !self.heading.is_finite()
            || !self.distance.is_finite()
            || self.distance < 0.
            || !(0.0..24.0).contains(&self.hour)
        {
            return Err("invalid world snapshot".into());
        }
        Ok(())
    }
}

pub struct Saves(Connection);

impl Saves {
    pub fn open(path: &Path) -> Result<Self> {
        let db = Connection::open(path)?;
        db.pragma_update(None, "journal_mode", "WAL")?;
        db.execute_batch(
            "CREATE TABLE IF NOT EXISTS slots (
            id INTEGER PRIMARY KEY, version INTEGER NOT NULL, snapshot BLOB NOT NULL
        )",
        )?;
        Ok(Self(db))
    }

    pub fn save(&self, id: u32, snapshot: &Snapshot) -> Result<()> {
        snapshot.validate()?;
        let bytes = rkyv::to_bytes::<rkyv::rancor::Error>(snapshot)?;
        let changes = self.0.execute(
            "INSERT INTO slots VALUES (?1,1,?2)
            ON CONFLICT(id) DO UPDATE SET snapshot=excluded.snapshot WHERE version=1",
            params![id, bytes.as_slice()],
        )?;
        if changes == 0 {
            return Err("unknown save format".into());
        }
        Ok(())
    }

    pub fn load(&self, id: u32) -> Result<Option<Snapshot>> {
        let row: Option<(u32, Vec<u8>)> = self
            .0
            .query_row(
                "SELECT version,snapshot FROM slots WHERE id=?1",
                [id],
                |row| Ok((row.get(0)?, row.get(1)?)),
            )
            .optional()?;
        let Some((version, bytes)) = row else {
            return Ok(None);
        };
        if version != 1 {
            return Err("unknown save format".into());
        }
        let mut aligned = rkyv::util::AlignedVec::<16>::with_capacity(bytes.len());
        aligned.extend_from_slice(&bytes);
        let state = rkyv::from_bytes::<Snapshot, rkyv::rancor::Error>(&aligned)?;
        state.validate()?;
        Ok(Some(state))
    }

    pub fn delete(&self, id: u32) -> Result<bool> {
        Ok(self.0.execute("DELETE FROM slots WHERE id=?1", [id])? == 1)
    }
}

#[test]
fn reopen_and_isolate_slots() -> Result<()> {
    let dir = tempfile::tempdir()?;
    let path = dir.path().join("garage.sqlite");
    let state = Snapshot {
        map: 1,
        vehicle: "muscle68".into(),
        x: 2.,
        z: -3.,
        heading: 0.,
        distance: 42.,
        rain: true,
        hour: 21.,
    };
    let saves = Saves::open(&path)?;
    saves.save(1, &state)?;
    saves.save(2, &state)?;
    drop(saves);
    let saves = Saves::open(&path)?;
    assert!(saves.delete(1)?);
    assert!(saves.load(1)?.is_none());
    assert_eq!(saves.load(2)?, Some(state.clone()));
    saves.0.execute("UPDATE slots SET version=2", [])?;
    assert!(saves.load(2).is_err());
    assert!(saves.save(2, &state).is_err());
    saves
        .0
        .execute("UPDATE slots SET version=1,snapshot=x'01'", [])?;
    assert!(saves.load(2).is_err());
    Ok(())
}
