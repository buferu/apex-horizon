"""Cache small OSM XML extracts and Skadi elevation tiles, then bake local road and facade geometry."""
import gzip
import json
import math
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path
import numpy as np

CACHE=Path(".local")
OUT=Path("assets/worlds")
REGIONS={
    "kama":("51.800,55.615,51.840,55.646","N55E051","проспект Химиков"),
    "tokyo":("139.75,35.65,139.77,35.67","N35E139","Daiichi Keihin"),
}
STREETS={"проспект Химиков":"Khimikov Ave","проспект Строителей":"Stroiteley Ave",
          "проспект Мира":"Mira Ave","проспект Вахитова":"Vakhitova Ave",
          "Студенческая улица":"Studencheskaya St","улица Тукая":"Tukaya St",
          "Корабельная улица":"Korabelnaya St","Вокзальная улица":"Vokzalnaya St"}


def cache(name,url):
    file=CACHE/name
    if not file.exists():
        req=urllib.request.Request(url,headers={"User-Agent":"ApexHorizon/1.0 offline GIS builder"})
        with urllib.request.urlopen(req,timeout=90) as response:
            data=response.read()
        file.write_bytes(data)
    return file


def build(key,bbox,tile,avenue):
    raw=cache(key+".osm","https://api.openstreetmap.org/api/0.6/map?bbox="+bbox)
    dem=cache(tile+".hgt.gz",f"https://s3.amazonaws.com/elevation-tiles-prod/skadi/{tile[:3]}/{tile}.hgt.gz")
    with gzip.open(dem) as f:
        h=np.frombuffer(f.read(),dtype=">i2").reshape(3601,3601)
    left,bottom,right,top=map(float,bbox.split(","))
    lat,lon=(bottom+top)/2,(left+right)/2
    mx,mz=111320*math.cos(math.radians(lat)),111132
    size=80 if key=="kama" else 56
    step=24
    grid=np.arange(-size,size+1)*step
    rows=np.rint((int(lat)+1-lat+grid/mz)*3600).astype(int)
    cols=np.rint((lon-int(lon)+grid/mx)*3600).astype(int)
    terrain=h[np.ix_(rows,cols)].astype(float)
    if terrain.min()<-100: raise ValueError("Missing height samples")
    for _ in range(10):
        pad=np.pad(terrain,1,mode="edge")
        terrain=sum(pad[i:i+len(grid),j:j+len(grid)] for i in range(3) for j in range(3))/9
    terrain=np.round(terrain-terrain[size,size],3)
    root=ET.parse(raw).getroot()
    points={n.get("id"):[round((float(n.get("lon"))-lon)*mx,2),round((lat-float(n.get("lat")))*mz,2)] for n in root.findall("node")}
    roads,buildings,starts=[],[],[]
    for way in root.findall("way"):
        t={tag.get("k"):tag.get("v") for tag in way.findall("tag")}
        pts=[points[n.get("ref")] for n in way.findall("nd")]
        if len(pts)<2 or any(max(map(abs,p))>step*(size-2) for p in pts):continue
        if "building" in t and len(pts)>3 and pts[0]==pts[-1]:
            if t["building"] in ["garage","garages","shed","roof"]:continue
            try:
                height=float(t.get("height","").split(" ")[0] or 3.2*float(t.get("building:levels",5 if key=="kama" else 9)))
            except ValueError:height=14
            buildings.append([round(min(230,max(4,height)),2),pts])
        road=t.get("highway","").split("_link")[0]
        if road not in ["motorway","trunk","primary","secondary","tertiary","residential","living_street","service","unclassified"]:continue
        if t.get("tunnel")=="yes" or t.get("area")=="yes":continue
        lanes=t.get("lanes","")
        lanes=max(1,min(6,int(lanes))) if lanes.isdigit() else (1 if road in ("service","living_street") else 2)
        width=max(4.5,lanes*3.6+1.6)
        name=t.get("name:en","") if key=="tokyo" else t.get("name","")
        if t.get("oneway")=="-1":pts.reverse()
        if name==avenue:
            for a,b in zip(pts,pts[1:]):
                dist=math.dist(a,b)
                if dist>8: starts.append((dist,a,b))
        roads.append([name,t.get("name:en",STREETS.get(name,name)),width,lanes,pts])
    _,a,b=max(starts)
    spawn=[a[0]*.85+b[0]*.15,a[1]*.85+b[1]*.15,math.atan2(a[0]-b[0],a[1]-b[1])]
    data=dict(center=[lat,lon],step=step,terrain=terrain.tolist(),spawn=spawn,roads=roads,buildings=buildings)
    (OUT/(key+".json")).write_text(json.dumps(data,ensure_ascii=False,separators=(",",":")),encoding="utf-8")
    print(key,len(roads),"roads",len(buildings),"buildings",spawn)


if __name__=="__main__":
    CACHE.mkdir(exist_ok=True)
    OUT.mkdir(exist_ok=True,parents=True)
    for k,v in REGIONS.items():build(k,*v)
