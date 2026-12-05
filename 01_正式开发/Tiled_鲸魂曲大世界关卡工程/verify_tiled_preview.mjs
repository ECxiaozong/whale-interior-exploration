const [fixture, reference] = tiled.scriptArguments
const format = tiled.mapFormat("json")
const map = format.read(fixture)
const layer = map.layers[0]
for (const [index, set] of map.tilesets.entries()) {
    const field = index ? "fluid_kind" : "terrain_kind"
    for (const [x, terrain] of set.wangSets.entries()) {
        const brush = layer.wangEdit(terrain)
        brush.erasingEnabled = false
        for (let bit = 0; bit < 8; bit++)
            brush.setWangIndex(x, index, bit, 1)
        brush.apply()
        const stamp = layer.tileAt(x, index)
        if (!stamp || stamp.property(field) !== terrain.imageTile.property(field) ||
                stamp.id !== terrain.imageTile.id)
            throw new Error(terrain.name + " did not paint its displayed tile")
    }
}
const error = format.write(map, fixture)
if (error)
    throw new Error(error)
const objects = tiled.tilesetFormat("json").read(reference)
if (!objects || !objects.tileCount || objects.tiles.some(tile => !tile.imageFileName))
    throw new Error("The in-game object atlas did not open in Tiled")
tiled.log("TILED_PREVIEW_BRUSH_PASS " + objects.tileCount)
