const projectDir = FileInfo.path(FileInfo.path(__filename))
const tilesetPath = projectDir + "/tilesets/常用机关.tsj"
const bindingMap = projectDir + "/extensions/mechanism_tileset.tmj"
const actionText = "更新机关贴图"
const aliases = new Map([["压力板", "Plate"], ["闸门", "Gate"], ["骨箱", "Crate"],
    ["交替开关", "ToggleSwitch"]])

function entityLayer(map) {
    if (!map?.isTileMap || map.readOnly)
        return null
    return map.layers.find(layer => layer.isObjectLayer && !layer.locked &&
        (layer.name === "机关与实体" || layer.className === "Entities"))
}

function mechanismKind(object) {
    return aliases.get(object.className) ?? object.className
}

function plateTarget(plate) {
    const link = plate.resolvedProperty("linked_gate_id")
    const id = typeof link === "number" ? link : link?.id
    return id ? "gate:" + id : "channel:" + plate.resolvedProperty("channel")
}

function variantFor(object, kind, timedTargets, gateTargets) {
    switch (kind) {
    case "Plate": {
        const echo = object.resolvedProperty("accepts_echo") ?? (object.name === "替身压板")
        const linked = object.resolvedProperty("show_link") && gateTargets.has(plateTarget(object))
        return linked ? (echo ? "linked_echo" : "linked") : (echo ? "echo" : "plain")
    }
    case "Gate":
        return object.resolvedProperty("momentary") || (object.resolvedProperty("requires_plates") > 0 &&
            (timedTargets.has("gate:" + object.id) || timedTargets.has("channel:" + object.resolvedProperty("channel"))))
            ? "energy" : "bone"
    case "Crate":
        return object.resolvedProperty("surface") || "hard_rough"
    case "ToggleSwitch":
        return object.resolvedProperty("lever_mode")
    }
    return null
}

export function refreshMechanismArt(map, reference = bindingMap) {
    const layer = entityLayer(map)
    if (!layer)
        return 0
    // A map read resolves the external TSJ. A standalone tileset read produces an embedded set.
    const tileset = map.tilesets.find(set => set.fileName === tilesetPath) ??
        tiled.mapFormat("json").read(reference)?.tilesets[0]
    if (!tileset) {
        tiled.alert("缺少「常用机关」图集。")
        return 0
    }
    const timedTargets = new Set()
    const gateTargets = new Set()
    for (const object of layer.objects) {
        const kind = mechanismKind(object)
        if (kind === "Plate" && object.resolvedProperty("hold_seconds") > 0)
            timedTargets.add(plateTarget(object))
        if (kind === "Gate") {
            gateTargets.add("gate:" + object.id)
            gateTargets.add("channel:" + object.resolvedProperty("channel"))
        }
    }

    const changes = []
    for (const object of layer.objects) {
        if (object.rotation || object.width <= 0 || object.height <= 0 || object.shape !== MapObject.Rectangle)
            continue
        const kind = mechanismKind(object)
        const variant = variantFor(object, kind, timedTargets, gateTargets)
        const original = object.tile
        const hasArt = original?.tileset.fileName === tileset.fileName
        const bodyHeight = hasArt ?
            object.height * (original.property("body_height") / original.height) : object.height
        let best = null
        let bestDistance = Infinity
        for (const tile of tileset.tiles) {
            if (tile.property("mechanism_kind") !== kind || tile.property("mechanism_variant") !== variant)
                continue
            const distance = Math.abs(tile.width - object.width) + Math.abs(tile.property("body_height") - bodyHeight)
            if (distance < bestDistance) {
                best = tile
                bestDistance = distance
            }
        }
        if (best && (!hasArt || best.id !== original.id)) {
            changes.push({object, tile: best, pos: {x: object.x, y: object.y + (original ? 0 : object.height)},
                size: {width: object.width, height: bodyHeight * (best.height / best.property("body_height"))}})
        }
    }

    if (changes.length) {
        map.macro(actionText, () => {
            if (!map.tilesets.includes(tileset))
                map.addTileset(tileset)
            for (const {object, tile, pos, size} of changes) {
                object.tile = tile
                object.pos = pos
                object.size = size
            }
        })
    }
    return changes.length
}

if (tiled.menus.includes("Map")) {
    const isProjectRoom = map => !!entityLayer(map) && map.fileName.startsWith(projectDir + "/正式关卡/")
    const action = tiled.registerAction("WhaleRefreshMechanismArt", () => refreshMechanismArt(tiled.activeAsset))
    action.text = actionText
    action.enabled = isProjectRoom(tiled.activeAsset)
    tiled.activeAssetChanged.connect(map => { action.enabled = isProjectRoom(map) })
    tiled.extendMenu("Map", [{action: "WhaleRefreshMechanismArt"}])
}
