"""Verify the exact byte set to be uploaded, including privacy of native builds."""
from pathlib import Path
import hashlib
import re
import sys
import zipfile


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def inspect(archive):
    private=[str(Path.home()), str(Path.cwd())]
    patterns=[p.lower().encode(codec) for p in private for codec in ("utf-8","utf-16-le")]
    require(archive.testzip() is None,"CRC failure")
    for item in archive.infolist():
        name=item.filename
        require(not name.startswith(("/","\\")) and ".." not in name.split("/"),"unexpected path")
        require(not name.lower().endswith((".keystore",".jks",".p12",".key",".pdb",".env")),"private file")
        data=archive.read(item).lower()
        require(not any(p in data for p in patterns), f"local path in {name}")
        # The stock Godot templates contain PEM marker strings for their parser.
        pem=rb"-----begin (?:[a-z0-9 ]+ )?private key-----\s+[a-z0-9+/=\s]{64,}"
        require(not re.search(pem,data), f"private material in {name}")


def verify(folder,version,admin):
    prefix="apex-horizon-v"+version+"-preview-"
    names={prefix+target for target in ["android-universal.apk","windows-x64.msi","windows-x64.zip"]}
    hashes=(folder/"SHA256SUMS.txt").read_text(encoding="ascii").splitlines()
    require(len(hashes)==3 and {row.split()[1] for row in hashes}==names,"unexpected manifest")
    for row in hashes:
        value,name=row.split()
        require(digest(folder/name)==value,"SHA-256 mismatch "+name)
        print(name,value)
    with zipfile.ZipFile(folder/(prefix+"windows-x64.zip")) as windows:
        inspect(windows)
        require({"ApexHorizon.exe","ApexHorizon.pck","apex_horizon.dll","LICENSE-ASSETS",
                 "LICENSE-CODE","CREDITS_AND_LICENSES.md"}.issubset(windows.namelist()),"missing Windows components")
        require(set(windows.namelist())=={p.name for p in admin.iterdir()},"installer contents differ")
        for name in windows.namelist():
            require(windows.read(name)==(admin/name).read_bytes(),"installer mismatch "+name)
    with zipfile.ZipFile(folder/(prefix+"android-universal.apk")) as android:
        inspect(android)
        for abi in ("arm64-v8a","armeabi-v7a","x86_64"):
            for lib in ("libapex_horizon.so","libgodot_android.so"):
                require(android.getinfo(f"lib/{abi}/{lib}").file_size>10000,"missing Android component")
    print("Archive, install image, CRC and path checks passed")


if __name__=="__main__":
    verify(Path(sys.argv[1]),sys.argv[2],Path(sys.argv[3]))
