# Build in a clean source archive. Invoke with pwsh -File to isolate the build environment.
[CmdletBinding()]
param(
    [string]$Revision='HEAD',
    [string]$AndroidSdk='.local/android',
    [string]$Notes,
    [switch]$Publish
)
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$true
$root=(Resolve-Path "$PSScriptRoot/..").Path
Set-Location $root
$sha=git rev-parse --verify --end-of-options "$Revision^{commit}"
$folder=Join-Path $root ".local/publish/$($sha.Substring(0,10))-$([Guid]::NewGuid().ToString('N').Substring(0,8))"
New-Item -ItemType Directory -Force $folder | Out-Null
git archive --format=tar -o "$folder.tar" $sha
tar -xf "$folder.tar" -C $folder
$Version=(& .local/py/Scripts/python.exe -c 'import sys,tomllib; print(tomllib.load(open(sys.argv[1],"rb"))["workspace"]["package"]["version"])' "$folder/Cargo.toml")
if(!$Notes){$Notes="docs/releases/$Version.md"}
$Notes=(Resolve-Path -LiteralPath $Notes).Path
if($Publish -and $Version -notin @('1.0.0','1.1.0')){
    $remote=git ls-remote origin refs/heads/main
    if(!$remote -or $remote.Split()[0] -ne $sha){throw 'Publish the verified main commit only'}
    $checks=gh api "repos/buferu/apex-horizon/commits/$sha/check-runs" | ConvertFrom-Json
    foreach($check in 'verify (windows-latest)','verify (ubuntu-latest)'){
        $job=$checks.check_runs | Where-Object { $_.name -eq $check -and $_.app.slug -eq 'github-actions' } | Select-Object -First 1
        if($job.conclusion -ne 'success'){throw "Check not green: $check"}
    }
}
$env:CARGO_TARGET_DIR="$root\target\publish"
$env:GIT_CEILING_DIRECTORIES="$root\.local\publish"
$env:CARGO_BUILD_JOBS='2'
if(!$env:JAVA_HOME){throw 'Set JAVA_HOME to JDK 21'}
$env:PATH="$env:JAVA_HOME/bin;$env:PATH"
$env:ANDROID_HOME=(Resolve-Path -LiteralPath $AndroidSdk).Path
if(!$env:ANDROID_NDK_HOME){$env:ANDROID_NDK_HOME=(Resolve-Path "$env:ANDROID_HOME/ndk/27.2.12479018").Path}
$flags="-Dwarnings --remap-path-prefix=$HOME=/developer --remap-path-prefix=$root=/apex"
$godot="$root\.local\Godot_v4.8-stable_win64_console.exe"
Set-Location $folder
if((cargo metadata --no-deps --format-version 1 | ConvertFrom-Json).packages[0].version -ne $Version){throw 'Version mismatch'}
New-Item .local,bin,dist -ItemType Directory -Force | Out-Null
if(!(Test-Path .local/templates)){Copy-Item "$root\.local\templates" .local -Recurse}
# Keep the version stamp tied to the source archive without altering its files.
$gitmeta="$folder\.local\stamp"
git init -q --bare $gitmeta
$env:GIT_ALTERNATE_OBJECT_DIRECTORIES="$root\.git\objects"
$env:GIT_DIR=$gitmeta
git update-ref HEAD $sha
git rev-parse --short HEAD
$env:RUSTFLAGS=$flags
cargo build --locked --release -p apex-horizon -j 2
Copy-Item "$env:CARGO_TARGET_DIR\release\apex_horizon.dll" bin/ -Force
& "$root\.local\py\Scripts\python.exe" tools/mesh_qa/check.py
& $godot --headless --import *> .local/import.log
$output=& $godot --headless --quit-after 900 -- --qa 2>&1
$output
if (($output -match 'ERROR:|WARNING:|panic') -or !($output -match 'QA OK')){throw 'Godot QA failed'}
& ./tools/package.ps1 -Platform Windows -SkipCompile -Wix "$root\.local\wix" -Godot $godot *> .local/windows.log
$env:RUSTFLAGS=$flags
cargo ndk -p 24 -t arm64-v8a -t armeabi-v7a -t x86_64 -o bin build --locked --release -j 2 -p apex-horizon
& ./tools/package.ps1 -Platform Android -SkipCompile -Sdk $env:ANDROID_HOME -Godot $godot *> .local/android.log
Get-Content .local/android.log -Tail 10
$env:GIT_DIR=$null
$env:GIT_ALTERNATE_OBJECT_DIRECTORIES=$null
$env:GIT_CEILING_DIRECTORIES=$null
Set-Location $root
Write-Output "Built $folder\dist"
& "$PSScriptRoot/publish-preview.ps1" -Commit $sha -Version $Version -Folder "$folder\dist" -Notes $Notes -Sdk $env:ANDROID_HOME -Publish:$Publish
