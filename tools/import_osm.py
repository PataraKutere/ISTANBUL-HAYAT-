import argparse, json, math, pathlib, urllib.request, urllib.parse, time
def convert(data):
    nodes={e["id"]:e for e in data["elements"] if e["type"]=="node"}
    lat0,lon0=40.981,29.164
    def point(n):
        return [round((n["lon"]-lon0)*111320*math.cos(math.radians(lat0)),2),round(-(n["lat"]-lat0)*111320,2)]
    roads=[]; buildings=[]
    for e in data["elements"]:
        if e["type"]!="way": continue
        tags=e.get("tags",{})
        ids=e.get("nodes",[])
        if not ids or any(i not in nodes for i in ids): continue
        p=[point(nodes[i]) for i in ids]
        if "highway" in tags and len(p)>=2:
            roads.append({"id":e["id"],"nodes":ids,"points":p,"tags":tags})
        if "building" in tags and len(p)>=4 and ids[0]==ids[-1]:
            buildings.append({"id":e["id"],"points":p,"tags":tags})
    if not roads or not buildings: raise ValueError("Incomplete OSM district")
    return {"origin":[lat0,lon0],"attribution":"© OpenStreetMap contributors, ODbL","roads":roads,"buildings":buildings}
def main():
    p=argparse.ArgumentParser(); p.add_argument("--input"); p.add_argument("--output",default="data/kayisdagi.json"); a=p.parse_args()
    if a.input: data=json.loads(pathlib.Path(a.input).read_text())
    else:
        query='[out:json][timeout:90];(way["highway"](40.974,29.154,40.988,29.174);way["building"](40.974,29.154,40.988,29.174););out body;>;out skel qt;'
        last_error=None
        for endpoint in ("https://overpass-api.de/api/interpreter","https://overpass.kumi.systems/api/interpreter","https://overpass.private.coffee/api/interpreter"):
            try:
                req=urllib.request.Request(endpoint,data=urllib.parse.urlencode({"data":query}).encode(),headers={"User-Agent":"IstanbulHayatMapImporter/0.1"})
                with urllib.request.urlopen(req,timeout=100) as response: data=json.load(response)
                convert(data)
                break
            except (OSError,ValueError) as exc:
                last_error=exc
                print(endpoint,exc,flush=True)
                time.sleep(5)
        else:
            raise RuntimeError("All OSM endpoints failed") from last_error
    out=pathlib.Path(a.output); out.parent.mkdir(parents=True,exist_ok=True); out.write_text(json.dumps(convert(data),ensure_ascii=False))
if __name__=="__main__": main()
