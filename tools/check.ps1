param([string]$Godot='.local/Godot_v4.8-stable_win64_console.exe',[string]$Python='.local/py/Scripts/python.exe')
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$true
Set-Location "$PSScriptRoot/.."
$env:RUSTFLAGS='-D warnings'
cargo fmt --all -- --check
cargo check --workspace --locked
cargo clippy --workspace --all-targets --all-features -- -D warnings
cargo test --workspace --locked
cargo run --locked -p i18n_check
& $Python tools/mesh_qa/check.py
cargo build --locked -p apex-horizon
New-Item bin -ItemType Directory -Force | Out-Null
New-Item target/.gdignore -ItemType File -Force | Out-Null
Copy-Item target/debug/apex_horizon.dll bin/ -Force
& $Godot --headless --import
foreach($layout in 'desktop','mobile'){
    $output=& $Godot --headless --quit-after 900 -- --qa "--$layout" 2>&1
    $output
    if (($output -match 'ERROR:|WARNING:|panic') -or !($output -match 'QA OK')){throw "Godot QA failed for $layout"}
}
