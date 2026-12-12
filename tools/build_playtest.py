"""Build a local test place. Run from repository root with Python and Rojo."""
import argparse
import json
import math
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument("--rojo", default="rojo")
parser.add_argument("--smoke", action="store_true")
parser.add_argument("--name",default="Smoke")
args = parser.parse_args()
if not re.fullmatch(r"[a-zA-Z0-9_-]+", args.name):
    parser.error("Use a simple test place name")
out = Path("Playtest")
out.mkdir(exist_ok=True)
project = json.loads(Path("default.project.json").read_text(encoding="utf-8-sig"))
tree = project["tree"]
world = tree["Workspace"] = {"$className": "Workspace"}

def part(name, kind, size, pos, color, **props):
    world[name] = {"$className": kind, "$properties": {
        "Anchored": True, "Size": size, "CFrame": [*pos,1,0,0,0,1,0,0,0,1], "Color": color, **props}}

part("Court","Part",[235,2,200],[0,-1,-25],[0.2,0.25,0.29], Material="Slate")
part("Entry","SpawnLocation",[10,0.2,8],[0,0.1,0],[0.32,0.45,0.5],Neutral=True,Duration=0)
for label,x,color in [("Duelist",-40,[0.95,0.7,0.31]),("Mage",40,[0.32,0.83,0.81])]:
    for i in range(48):
        t=i*math.pi/24
        part(label+str(i),"Part",[0.54,0.06,0.54],[x+35*math.cos(t),0.03,-36+35*math.sin(t)],
             color,CanCollide=False,CanQuery=False,Material="Neon")
    for j in [-1,1]:
        part(label+"Pillar"+str(j),"Part",[4,10,4],[x+j*17,5,-36],[0.28,0.31,0.34],Material="Slate")
    for k in range(5):
        part(label+"Step"+str(k),"Part",[12,k+1,2],[x,(k+1)/2,-54-2*k],[0.37,0.4,0.42],Material="Concrete")

with tempfile.TemporaryDirectory(dir=out) as d:
    stage=Path(d)
    shutil.copytree("src",stage/"src")
    # Offline snapshot only. Production Rojo sync leaves the Studio-owned folder intact.
    shutil.copytree("assets/StudioVFX", stage/"VFX")
    tree["ReplicatedStorage"]["VFX"] = {"$path": "VFX"}
    server=stage/"src/ServerScriptService"
    p=server/"Services/DataService.lua"
    data=p.read_text(encoding="utf-8-sig")
    p.write_text(data[:data.index("local PlayerStore =")]+"""-- Playtest only. JSON serialization isolates snapshots from live tables.
local memory = {}
local json = game:GetService("HttpService")
local PlayerStore = {}
function PlayerStore:UpdateAsync(key,transform)
    local value = transform(memory[key] and json:JSONDecode(memory[key]))
    if value ~= nil then memory[key] = json:JSONEncode(value) end
    return value
end

"""+data[data.index("local JOB_ID"):],encoding="utf8")
    if ":GetDataStore(" in p.read_text(encoding="utf8"):
        raise RuntimeError("Unexpected persistent storage in test place")
    p=stage/"src/ReplicatedStorage/Shared/Config/EnemyConfig.lua"
    config=p.read_text(encoding="utf-8-sig")
    p.write_text(config[:config.index("    Spawns =")]+"""    Spawns = {
        {Id="TrainingEnemy1", EnemyType="TrainingEnemy", AIProfile="Duelist",
            SpawnOffset=Vector3.new(-40,0,-36), Yaw=180, Respawn=true},
        {Id="TrainingMage", EnemyType="TrainingEnemy", AIProfile="Mage",
            SpawnOffset=Vector3.new(40,0,-36), Yaw=180, Respawn=true},
    },
}

"""+config[config.index("function EnemyConfig.Validate"):],encoding="utf8")
    if args.smoke:
        shutil.copy("tests/Smoke.server.luau",server)
        shutil.copy("tests/Smoke.client.luau",stage/"src/StarterPlayer/StarterPlayerScripts")
    desc=stage/"default.project.json"
    desc.write_text(json.dumps(project),encoding="utf8")
    path=out/(args.name+".rbxl" if args.smoke else "OudLagoon-Polish.rbxl")
    subprocess.run([args.rojo,"build",str(desc),"-o",str(path)],check=True)
