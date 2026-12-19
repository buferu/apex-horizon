# PowerShell 7 from the repository root. A failed transfer leaves only a draft.
param(
    [Parameter(Mandatory)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version,
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-f]{40}$')][string]$Commit,
    [Parameter(Mandatory)][string]$Folder,
    [Parameter(Mandatory)][string]$Notes,
    [string]$Sdk='.local/android',
    [string]$Python='.local/py/Scripts/python.exe',
    [switch]$Publish
)
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$true
$repo='buferu/apex-horizon'
$tag="v$Version-preview.1"
$dist=(Resolve-Path -LiteralPath $Folder).Path
$notesFile=(Resolve-Path -LiteralPath $Notes).Path
$tools=Join-Path $Sdk 'build-tools/36.1.0'
$manifest=git show "${Commit}:Cargo.toml"
if(!($manifest -contains "version = `"$Version`"")){throw 'Wrong source version'}
$prefix=Join-Path $dist "apex-horizon-v$Version-preview"
$apk="$prefix-android-universal.apk"
$msi="$prefix-windows-x64.msi"
$files=@($msi,"$prefix-windows-x64.zip",$apk,"$dist\SHA256SUMS.txt")
$work=(New-Item -ItemType Directory -Force ".local/verify/$Version-$([Guid]::NewGuid().ToString('N'))").FullName
$admin=Start-Process msiexec.exe -ArgumentList "/a `"$msi`" /qn TARGETDIR=`"$work`" /L*v `"$work\msi.log`"" -PassThru -Wait -WindowStyle Hidden
if($admin.ExitCode){throw "MSI extraction failed, see $work\msi.log"}
$app=Join-Path $work 'Apex Horizon Preview'
& $Python "$PSScriptRoot/verify_preview.py" $dist $Version $app
& "$tools/zipalign.exe" -c -P 16 4 $apk
& "$tools/apksigner.bat" verify --verbose $apk
$info=& "$tools/aapt2.exe" dump badging $apk
if(!($info -match "versionName='$([regex]::Escape($Version))'")){throw 'APK version mismatch'}
$log=Join-Path $work 'portable.log'
$client=Start-Process -FilePath "$app\ApexHorizon.exe" -WorkingDirectory $app -WindowStyle Hidden -ArgumentList "--headless --log-file `"$log`" --quit-after 900 -- --qa" -PassThru -Wait
if ($client.ExitCode -or !(Select-String -Quiet 'QA OK' -Path $log) -or (Select-String -Quiet 'ERROR:|WARNING:|panic' -Path $log)) {throw "Game QA failed, see $log"}
Get-Content $log -Tail 6
if(!$Publish){return}
if((gh api user --jq .login) -ne 'buferu'){throw 'Check GitHub account'}
if((git remote get-url origin) -ne "https://github.com/$repo.git"){throw 'Unexpected remote'}
$existing=git ls-remote origin "refs/tags/$tag"
if($existing -and $existing.Split()[0] -ne $Commit){throw 'Tag points at another commit'}
if(!$existing){git push origin "${Commit}:refs/tags/$tag"}
$release=gh release list -R $repo --limit 100 --json tagName,isDraft | ConvertFrom-Json | Where-Object tagName -eq $tag
if(!$release){
    gh release create $tag -R $repo --draft --verify-tag --prerelease --title "Apex Horizon $Version Preview" --notes-file $notesFile
}
$state=gh release view $tag -R $repo --json isDraft,assets,isPrerelease | ConvertFrom-Json
if(!$state.isPrerelease){throw 'Refusing to edit a stable release'}
foreach($file in $files){
    $name=Split-Path -Leaf $file
    if($state.isDraft -and !($state.assets | Where-Object name -eq $name)){
        gh release upload $tag $file -R $repo
    }
}
$assets=gh release view $tag -R $repo --json assets --jq '.assets' | ConvertFrom-Json
if($assets.Count -ne $files.Count){throw 'Unexpected release contents'}
foreach($file in $files){
    $name=Split-Path -Leaf $file
    $digest=(Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
    $asset=$assets | Where-Object name -eq $name
    if($asset.digest -ne "sha256:$digest" -or $asset.state -ne 'uploaded'){throw "Upload mismatch for $name"}
}
if($state.isDraft){gh release edit $tag -R $repo --draft=false --prerelease --latest=false}
gh release view $tag -R $repo --json url,isDraft,isPrerelease,tagName
