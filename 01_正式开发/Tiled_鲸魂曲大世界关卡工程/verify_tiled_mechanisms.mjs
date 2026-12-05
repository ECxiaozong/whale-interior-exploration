import {refreshMechanismArt} from "./extensions/mechanism_art.mjs"

const [source, output, expected, reference] = tiled.scriptArguments
const format = tiled.mapFormat("json")
const map = format.read(source)
const layer = map.layers.find(layer => layer.name === "机关与实体")
const snapshot = layer => layer.objects.map(obj => [obj.id, obj.className, obj.x, obj.y, obj.width,
    obj.height, obj.tile?.id, obj.tile?.tileset.fileName])
refreshMechanismArt(map, reference)
const count = layer.objects.filter(obj => obj.tile?.tileset.name === "常用机关").length
if (count !== Number(expected))
    throw new Error(`${source} shows ${count} mechanisms, expected ${expected}`)
const after = JSON.stringify(snapshot(layer))
if (refreshMechanismArt(map, reference) !== 0)
    throw new Error("Refreshing twice changed the objects")
const failure = format.write(map, output)
if (failure)
    throw new Error(failure)
const saved = format.read(output)
const reloaded = saved.layers.find(candidate => candidate.name === layer.name)
if (JSON.stringify(snapshot(reloaded)) !== after)
    throw new Error("Saving and reopening the room changed the objects")
tiled.log("TILED_MECHANISM_CANVAS_PASS")
