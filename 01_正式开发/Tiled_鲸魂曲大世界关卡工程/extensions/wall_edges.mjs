const projectDir = FileInfo.path(FileInfo.path(__filename))
const wallTilesetPath = projectDir + "/tilesets/墙面2x2材质.tsj"
const fluidTilesetPath = projectDir + "/tilesets/流体与风道.tsj"
const offsets = [[0, -1], [1, -1], [1, 0], [1, 1], [0, 1], [-1, 1], [-1, 0], [-1, -1]]

function wallMask(grid, width, height, x, y, kind) {
    let mask = 0
    for (const [bit, [dx, dy]] of offsets.entries()) {
        const nx = x + dx
        const ny = y + dy
        if (nx < 0 || nx >= width || ny < 0 || ny >= height) {
            mask |= 1 << bit
            continue
        }
        const neighbor = grid[ny * width + nx]
        // 和 Godot 的 RoomGrid 一致，硬骨与脆岩能接成一面墙。
        if (neighbor === kind || (kind <= 2 && neighbor > 0 && neighbor <= 2))
            mask |= 1 << bit
    }
    for (const corner of [1, 3, 5, 7]) {
        if (!(mask & (1 << (corner - 1))) || !(mask & (1 << ((corner + 1) % 8))))
            mask &= ~(1 << corner)
    }
    return mask
}

function isFormalRoom(asset) {
    return !!asset?.isTileMap && asset.fileName.startsWith(projectDir + "/正式关卡/")
}

function applyActPalette(map, fileName) {
    const tint = {A2: "#4dff52", A3: "#a8f0ff"}[fileName.split("_")[0]]
    if (!tint || map.readOnly)
        return
    // 空地图提供无效 QColor，Tiled 保存时会省略 backgroundcolor。
    map.backgroundColor = new TileMap().backgroundColor
    const terrain = map.layers.find(layer => layer.isTileLayer && layer.name === "地形墙体")
    if (terrain && String(terrain.tintColor) !== tint)
        terrain.tintColor = tint
}

function refreshWalls(map) {
    if (isFormalRoom(map)) {
        applyActPalette(map, FileInfo.fileName(map.fileName))
        for (const layer of map.layers) {
            if (isGround(layer))
                retileWalls(map, layer)
            if (isFluid(layer))
                retileFluids(map, layer)
        }
    }
}

function isGround(layer) {
    return layer?.isTileLayer && (layer.name === "地形墙体" || layer.className === "Terrain")
}

function isFluid(layer) {
    return layer?.isTileLayer && (layer.name === "流体与风道" || layer.className === "Fluids")
}

function paintedCells(width, height, region, margin) {
    if (!region)
        return Array.from({length: width * height}, (_, i) => i)
    const cells = new Set()
    for (const rect of region.rects) {
        for (let y = Math.max(0, rect.y - margin); y < Math.min(height, rect.y + rect.height + margin); y++) {
            for (let x = Math.max(0, rect.x - margin); x < Math.min(width, rect.x + rect.width + margin); x++)
                cells.add(y * width + x)
        }
    }
    return cells
}

function retileWalls(map, layer = map.layers.find(isGround), region = null) {
    if (map.readOnly || map.infinite)
        return
    const tileset = map.tilesets.find(tileset => tileset.fileName === wallTilesetPath)
    if (!layer || layer.locked || !tileset)
        return

    const variants = new Map()
    for (const tile of tileset.tiles) {
        const kind = tile.property("terrain_kind")
        if (!Number.isInteger(kind) || kind < 1 || (kind > 4 && kind !== 6))
            continue
        const tileX = tile.id % 20
        const tileY = Math.floor(tile.id / 20)
        if (kind <= 4 && tileX % 10 >= 7 && tileY % 5 === 4)
            continue
        const wangId = tileset.wangSets.find(set => set.name === tile.className)?.wangId(tile)
        if (!wangId || wangId.length !== 8)
            continue
        const mask = wangId.reduce((bits, digit, bit) => bits | (digit << bit), 0)
        variants.set(kind * 256 + mask, tile)
    }

    const {width, height} = map
    const tiles = []
    const kinds = []
    for (let y = 0; y < height; y++) {
        for (let x = 0; x < width; x++) {
            const tile = layer.tileAt(x, y)
            const wall = tile?.tileset.fileName === wallTilesetPath ? tile : null
            tiles.push(wall)
            kinds.push(wall?.property("terrain_kind") ?? 0)
        }
    }

    const edit = layer.edit()
    let changed = false
    for (const i of paintedCells(width, height, region, 1)) {
        const kind = kinds[i]
        if (kind < 1 || (kind > 4 && kind !== 6))
            continue
        const x = i % width
        const y = Math.floor(i / width)
        const tile = variants.get(kind * 256 + wallMask(kinds, width, height, x, y, kind))
        if (tile && (tile.id !== tiles[i].id || layer.flagsAt(x, y))) {
            edit.setTile(x, y, tile)
            changed = true
        }
    }
    if (changed) {
        edit.mergeable = !!region
        edit.apply()
    }
}

function retileFluids(map, layer, region = null) {
    const tileset = map.tilesets.find(tileset => tileset.fileName === fluidTilesetPath)
    if (!tileset || map.readOnly || map.infinite || layer.locked)
        return
    const {width, height} = map
    const edit = layer.edit()
    let changed = false
    for (const i of paintedCells(width, height, region, 1)) {
        const x = i % width
        const y = Math.floor(i / width)
        const old = layer.tileAt(x, y)
        if (old?.tileset.fileName !== fluidTilesetPath)
            continue
        const kind = old.property("fluid_kind")
        if (kind !== 1 && kind !== 2)
            continue
        const above = y > 0 ? layer.tileAt(x, y - 1) : null
        const belowSurface = above?.tileset.fileName === fluidTilesetPath && above.property("fluid_kind") === kind
        const tile = tileset.findTile(kind === 1 ? (belowSurface ? 4 : 0) : (belowSurface ? 9 : 5))
        if (tile.id !== old.id || layer.flagsAt(x, y)) {
            edit.setTile(x, y, tile)
            changed = true
        }
    }
    if (changed) {
        edit.mergeable = !!region
        edit.apply()
    }
}

function watchRoom(map) {
    if (!isFormalRoom(map))
        return
    map.regionEdited.connect((region, layer) => {
        if (isGround(layer))
            retileWalls(map, layer, region)
        else if (isFluid(layer))
            retileFluids(map, layer, region)
    })
}

tiled.openAssets.forEach(watchRoom)
tiled.assetOpened.connect(watchRoom)
tiled.assetAboutToBeSaved.connect(refreshWalls)
const refreshAction = tiled.registerAction("WhaleRefreshWallEdges", () => refreshWalls(tiled.activeAsset))
refreshAction.text = "刷新墙面接边"
refreshAction.enabled = isFormalRoom(tiled.activeAsset)
tiled.activeAssetChanged.connect(asset => { refreshAction.enabled = isFormalRoom(asset) })
if (tiled.menus.includes("Map")) {
    tiled.extendMenu("Map", [{action: "WhaleRefreshWallEdges"}])
    const labels = tiled.registerAction("WhaleShowObjectNames", () => tiled.trigger("LabelsForAllObjects"))
    labels.text = "显示机关名称"
    tiled.extendMenu("Map", [{action: "WhaleShowObjectNames"}])
}
