import {refreshMechanismArt} from "./extensions/mechanism_art.mjs"

const [source, output, expected, reference] = tiled.scriptArguments
const format = tiled.mapFormat("json")
const map = format.read(source)
const layer = map.layers.find(layer => layer.name === "机关与实体")
// Tiled serializes doubles to a finite number of significant digits.
const snapshot = layer => layer.objects.map(obj => [obj.id, obj.className, obj.x, obj.y, obj.width,
    obj.height, obj.tile?.id, obj.tile?.tileset.fileName].map(v => typeof v === "number" ? +v.toFixed(8) : v))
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
// Exercise changes after save/reopen so the saved fixture still represents the source room.
const cases = {
    Gate: ["momentary", value => !value],
    ToggleBlock: ["phase", value => 1 - Number(value ?? 0)],
    Spike: ["direction", value => value === "up" ? "down" : "up"],
    SpecialOrange: ["variant", value => Number(value) === 12 ? 1 : 12],
}
for (const [kind, [field, change]] of Object.entries(cases)) {
    const object = reloaded.objects.find(obj => obj.tile?.property("mechanism_kind") === kind &&
        (kind !== "Gate" || !obj.resolvedProperty("momentary")))
    if (!object)
        continue
    const old = object.tile.id
    object.setProperty(field, change(object.resolvedProperty(field)))
    if (refreshMechanismArt(saved, reference) !== 1 || object.tile.id === old)
        throw new Error(`Updating ${kind}.${field} did not select a new tile`)
}
tiled.log("TILED_MECHANISM_CANVAS_PASS")
