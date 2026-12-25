import json, math, time, urllib.request, urllib.parse
from pathlib import Path

def main():
    n = 81
    points = [(40.970 + y * .022/(n-1), 29.148 + x * .032/(n-1)) for y in range(n) for x in range(n)]
    values = []
    for start in range(0, len(points), 100):
        batch = points[start:start+100]
        query = urllib.parse.urlencode({"locations": "|".join(f"{a:.7f},{b:.7f}" for a,b in batch)})
        with urllib.request.urlopen("https://api.opentopodata.org/v1/srtm30m?"+query, timeout=45) as response:
            data = json.load(response)
        if data["status"] != "OK" or len(data["results"]) != len(batch):
            raise RuntimeError("Invalid elevation response")
        for row in data["results"]:
            h = row["elevation"]
            if h is None or not math.isfinite(h): raise ValueError("Missing elevation")
            values.append(h)
        time.sleep(1.1)
    assert max(values)-min(values)>5
    path = Path("data/elevation.json")
    path.parent.mkdir(exist_ok=True)
    path.write_text(json.dumps({"source":"SRTMGL1 v3 via Open Topo Data","bounds":[40.970,29.148,40.992,29.180],"size":n,"elevation":values}))
    print("Validated elevation samples:",len(values))

if __name__ == "__main__":
    main()
