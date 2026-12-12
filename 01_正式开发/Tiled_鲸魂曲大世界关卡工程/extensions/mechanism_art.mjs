const projectDir = FileInfo.path(FileInfo.path(__filename))
const tilesetPath = projectDir + "/tilesets/常用机关.tsj"
const bindingMap = projectDir + "/extensions/mechanism_tileset.tmj"
const actionText = "更新机关贴图"
const aliases = new Map([
    ["压力板", "Plate"], ["闸门", "Gate"], ["骨箱", "Crate"], ["交替开关", "ToggleSwitch"],
    ["鲸脑翻面拉杆", "ToggleSwitch"],
    ["钥匙宝箱", "KeyChest"], ["宝箱", "KeyChest"], ["钥匙锁门", "KeyDoor"], ["钥匙门", "KeyDoor"],
    ["交替方块", "ToggleBlock"], ["红蓝块", "ToggleBlock"], ["紫烛", "PurpleCandle"],
    ["盐块", "Salt"], ["酸液浮台", "AcidRaft"], ["重锚", "HeavyAnchor"], ["弹性骨栓", "LoosePlug"],
    ["凝视深渊眼", "GazeEye"], ["离屏害羞门", "ShyGate"], ["胃酸滴", "Act2AcidDrop"],
    ["祭坛", "Altar"], ["橘子", "Orange"], ["奇异橘子", "SpecialOrange"], ["尖刺", "Spike"],
    ["鱼骨刺", "Spike"], ["发光水母", "ElectricJelly"], ["垂吊鮟鱇灯", "AnglerLure"],
    ["镜像替身灵", "EchoMimic"], ["装饰与补充物", "DecorProp"], ["装饰物", "DecorProp"],
    ["滚动海胆", "RollingUrchin"], ["动物灵", "Spirit"], ["深渊巨眼", "AbyssalEye"],
    ["断后门", "HoldoutGate"], ["移动平台", "Act2Platform"],
])

function entityLayer(map) {
    if (!map?.isTileMap || map.readOnly)
        return null
    return map.layers.find(layer => layer.isObjectLayer && !layer.locked &&
        (layer.name === "机关与实体" || layer.className === "Entities"))
}

function mechanismKind(object) {
    // Template instances can inherit a tile with no local class name.
    return aliases.get(object.className) ?? (object.className || object.tile?.property("mechanism_kind"))
}

function plateTarget(plate) {
    const link = plate.resolvedProperty("linked_gate_id")
    const id = typeof link === "number" ? link : link?.id
    return id ? "gate:" + id : "channel:" + plate.resolvedProperty("channel")
}

function variantFor(object, kind, body, act, timedTargets, gateTargets) {
    const field = name => object.resolvedProperty(name)
    switch (kind) {
    case "Plate": {
        const echo = field("accepts_echo") ?? (object.name === "替身压板")
        const linked = field("show_link") && gateTargets.has(plateTarget(object))
        const mode = linked ? (echo ? "linked_echo" : "linked") : (echo ? "echo" : "plain")
        return mode + (field("high_visibility") ? "_bright" : "")
    }
    case "Gate": {
        // Tiled 1.12 的枚举返回 PropertyValue，未加载项目的旧地图返回字符串。
        const raw = field("gate_mode")
        const mode = raw?.typeName === "闸门行为"
            ? ["沿用旧配置", "持续门", "限时门", "解谜门", "永久捷径门"][raw.value] : raw
        if (mode && mode !== "沿用旧配置")
            return ["持续门", "限时门"].includes(mode) ? "energy" : "bone"
        return field("momentary") || (field("requires_plates") > 0 &&
            (timedTargets.has("gate:" + object.id) || timedTargets.has("channel:" + field("channel"))))
            ? "energy" : "bone"
    }
    case "Crate":
        return field("surface") || "hard_rough"
    case "ToggleSwitch":
        return field("lever_mode") || "touch"
    case "ToggleBlock":
        return String(Number(field("phase")) & 1)
    case "SpecialOrange":
        return String(Number(field("variant")) >= 1 && Number(field("variant")) <= 12 ? Math.trunc(Number(field("variant"))) : 1)
    case "Spike": {
        const direction = String(field("direction") ?? "up").toLowerCase()
        return ["up", "down", "left", "right"].includes(direction) ? direction : "up"
    }
    case "AnglerLure":
        return Math.max(12, Math.min(72, Number(field("stalk_px") ?? 28))) + (act === 2 ? "_stomach" : "")
    case "EchoMimic":
        return field("shy") ? "shy" : "echo"
    case "DecorProp": {
        const sprite = field("sprite") || field("kind")
        return sprite === "tendril_veil" ? sprite + "_" + act : sprite
    }
    case "Act2AcidDrop": {
        const mount = field("mount_y")
        return mount == null ? "idle" : "pipe_" + (mount - (body.y + body.height / 2))
    }
    case "Act2Platform": {
        const channel = field("channel")
        return ["orange", "cyan", "violet", "red"].includes(channel) ? channel : "idle"
    }
    case "Spirit":
        return String(field("animal") || "shrimp").toLowerCase()
    default:
        return "idle"
    }
}

function bodySize(tile) {
    return {width: tile.property("body_width") ?? tile.width, height: tile.property("body_height")}
}

function bodyRect(object, tile, hasArt) {
    if (!hasArt)
        return {x: object.x, y: object.y - (tile ? object.height : 0), width: object.width, height: object.height}
    const sx = object.width / tile.width
    const sy = object.height / tile.height
    const size = bodySize(tile)
    return {
        x: object.x - (tile.property("body_left_offset") ?? 0) * sx,
        y: object.y - (size.height + (tile.property("body_bottom_offset") ?? 0)) * sy,
        width: size.width * sx,
        height: size.height * sy,
    }
}

function chooseTile(tiles, kind, variant, body) {
    let best = null
    let bestDistance = Infinity
    for (const tile of tiles) {
        const mode = tile.property("mechanism_variant")
        let variantDistance = 0
        if (mode !== variant) {
            if (kind !== "AnglerLure" || mode.endsWith("_stomach") !== variant.endsWith("_stomach"))
                continue
            variantDistance = Math.abs(parseFloat(mode) - parseFloat(variant))
        }
        const size = bodySize(tile)
        const distance = Math.abs(size.width - body.width) + Math.abs(size.height - body.height) + variantDistance
        if (distance < bestDistance) {
            best = tile
            bestDistance = distance
        }
    }
    return best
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
    const act = Number(map.resolvedProperty("act") ?? 1)
    const tilesByKind = new Map()
    for (const tile of tileset.tiles) {
        const kind = tile.property("mechanism_kind")
        if (!tilesByKind.has(kind))
            tilesByKind.set(kind, [])
        tilesByKind.get(kind).push(tile)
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
        const candidates = tilesByKind.get(kind)
        if (!candidates)
            continue
        const original = object.tile
        const hasArt = original?.tileset.fileName === tileset.fileName
        const body = bodyRect(object, original, hasArt)
        const variant = variantFor(object, kind, body, act, timedTargets, gateTargets)
        if (hasArt && original.property("mechanism_kind") === kind &&
            original.property("mechanism_variant") === variant)
            continue
        const tile = chooseTile(candidates, kind, variant, body)
        if (!tile || (hasArt && tile.id === original.id))
            continue
        const size = bodySize(tile)
        const sx = body.width / size.width
        const sy = body.height / size.height
        changes.push({object, tile, pos: {
            x: body.x + (tile.property("body_left_offset") ?? 0) * sx,
            y: body.y + body.height + (tile.property("body_bottom_offset") ?? 0) * sy,
        }, size: {width: tile.width * sx, height: tile.height * sy}})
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
