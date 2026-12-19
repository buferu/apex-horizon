param(
    [ValidateSet('Windows','Android')][string]$Platform='Windows',
    [string]$Godot='.local/Godot_v4.8-stable_win64_console.exe',
    [string]$Wix='.local/wix',
    [string]$Sdk="",
    [switch]$SkipCompile
)
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$true
Set-Location "$PSScriptRoot/.."
$env:RUSTFLAGS='-D warnings'
if(!$Sdk){
    $Sdk=if(Test-Path .local/android/build-tools/36.1.0){'.local/android'}else{"$env:LOCALAPPDATA/Android/Sdk"}
}
if(!$env:ANDROID_NDK_HOME -and (Test-Path .local/android/ndk/27.2.12479018)){
    $env:ANDROID_NDK_HOME=(Resolve-Path .local/android/ndk/27.2.12479018).Path
}
$version=(cargo metadata --no-deps --format-version 1 | ConvertFrom-Json).packages[0].version
$parts=$version.Split('.')
$code=1000000*[int]$parts[0]+1000*[int]$parts[1]+[int]$parts[2]
$preset=(Get-Content export_presets.cfg -Raw) -replace 'version/code=\d+', "version/code=$code" -replace 'version/name="[^"]+"', "version/name=`"$version`"" -replace 'application/(file|product)_version="[^"]+"', "application/`$1_version=`"$version.0`""
[IO.File]::WriteAllText((Resolve-Path export_presets.cfg),$preset)
New-Item bin,dist,dist/windows -ItemType Directory -Force | Out-Null
New-Item dist/.gdignore,target/.gdignore -ItemType File -Force | Out-Null
if(!$SkipCompile){
    if($Platform -eq 'Windows'){
        cargo build --locked -p apex-horizon -j 2
        Copy-Item target/debug/apex_horizon.dll bin/ -Force
    }else{
        $env:CARGO_PROFILE_DEV_DEBUG='0'
        cargo ndk -p 24 -t arm64-v8a -t armeabi-v7a -t x86_64 -o bin build --locked -j 2 -p apex-horizon
    }
}
& $Godot --headless --import
$prefix="dist/apex-horizon-v$version-preview"
if($Platform -eq 'Windows'){
    & $Godot --headless --export-release Windows dist/windows/ApexHorizon.exe
    Copy-Item LICENSE-CODE,LICENSE-ASSETS,assets/CREDITS_AND_LICENSES.md,assets/elevation-attribution.md,assets/fonts/*OFL.txt dist/windows -Force
    & "$Wix/candle.exe" "-dVersion=$version" -out .local/installer.wixobj platforms/windows/installer.wxs
    & "$Wix/light.exe" -out "$prefix-windows-x64.msi" -spdb .local/installer.wixobj
    Compress-Archive dist/windows/* "$prefix-windows-x64.zip" -Force
}else{
    $tools="$Sdk/build-tools/36.1.0"
    if(!(Test-Path "$tools/aapt2.exe")) { throw "Android Build Tools 36.1.0 required in $Sdk" }
    $apk="$prefix-android-universal.apk"
    & $Godot --headless --export-debug Android .local/unsigned.apk
    # Godot moves the adaptive icon into icon.xml but resources.arsc also references the original name.
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $source=[IO.Compression.ZipFile]::OpenRead((Resolve-Path .local/templates/android_debug.apk))
    $unsigned=[IO.Compression.ZipFile]::Open((Resolve-Path .local/unsigned.apk),'Update')
    try {
        $icon="res/mipmap-anydpi-v26/themed_icon.xml"
        if(!$unsigned.GetEntry($icon) -and $source.GetEntry($icon)){
            $inputStream=$source.GetEntry($icon).Open()
            $outputStream=$unsigned.CreateEntry($icon).Open()
            try { $inputStream.CopyTo($outputStream) } finally { $inputStream.Dispose(); $outputStream.Dispose() }
        }
    } finally { $unsigned.Dispose(); $source.Dispose() }
    & "$tools/zipalign.exe" -f -P 16 4 .local/unsigned.apk .local/aligned.apk
    & "$tools/apksigner.bat" sign --ks "$HOME/.android/debug.keystore" --ks-key-alias androiddebugkey --ks-pass pass:android --v4-signing-enabled false --out $apk .local/aligned.apk
    & "$tools/apksigner.bat" verify --verbose $apk
    $info=& "$tools/aapt2.exe" dump badging $apk
    $info | Select-String 'package:|native-code:'
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip=[IO.Compression.ZipFile]::OpenRead((Resolve-Path $apk))
    try{
        foreach($abi in 'arm64-v8a','armeabi-v7a','x86_64'){
            foreach($lib in 'libapex_horizon.so','libgodot_android.so'){
                if(!$zip.GetEntry("lib/$abi/$lib")){throw "Missing $abi $lib"}
            }
        }
    }finally{$zip.Dispose()}
}
Get-ChildItem "$prefix-*.msi","$prefix-*.zip","$prefix-*.apk" | Get-FileHash -Algorithm SHA256 |
    ForEach-Object {"$($_.Hash.ToLower())  $(Split-Path -Leaf $_.Path)"} | Set-Content dist/SHA256SUMS.txt -Encoding ascii
