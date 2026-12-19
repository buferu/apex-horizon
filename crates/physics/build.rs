use std::{env, fs, path::PathBuf};
fn main() {
    let root = PathBuf::from("../../assets/vehicles");
    let path = root.join("catalog.toml");
    println!("cargo:rerun-if-changed={}", path.display());
    let doc: toml::Table = toml::from_str(&fs::read_to_string(path).unwrap()).unwrap();
    let mut source = String::from("pub const CATALOG: &[Entry] = &[\n");
    for car in doc["vehicle"].as_array().unwrap() {
        let id = car["id"].as_str().unwrap();
        let file = root.join(car["spec"].as_str().unwrap());
        println!("cargo:rerun-if-changed={}", file.display());
        let spec = fs::read_to_string(file).unwrap();
        assert_eq!(car["model"].as_str().unwrap(), format!("{id}.glb"));
        let engine = car["engine"].as_str().unwrap();
        let paint = car["paint"].as_integer().unwrap();
        source += &format!("Entry{{id:{id:?}, engine:{engine:?},paint:{paint}, data:{spec:?}}},\n");
    }
    source += "];";
    fs::write(
        PathBuf::from(env::var_os("OUT_DIR").unwrap()).join("catalog.rs"),
        source,
    )
    .unwrap();
}
