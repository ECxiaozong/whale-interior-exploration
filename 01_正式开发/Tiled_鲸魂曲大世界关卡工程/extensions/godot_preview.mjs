const project = FileInfo.path(FileInfo.path(__filename))
const formal = project + "/正式关卡"
const worldFile = formal + "/正式大世界.world"
const cache = project + "/.godot-preview"
const engine = FileInfo.path(project) + "/Godot4_LDtk实时热重载无字主工程"

function jsonFile(path) {
    const file = new TextFile(path, TextFile.ReadOnly)
    try {
        return JSON.parse(file.readAll())
    } finally {
        file.close()
    }
}

function run(program, args, timeout) {
    const process = new Process()
    try {
        if (!process.start(program, args))
            return {code: -1, log: ""}
        if (!process.waitForFinished(timeout)) {
            process.kill()
            throw new Error("Godot 预览超时")
        }
        return {code: process.exitCode, log: process.readStdOut() + process.readStdErr()}
    } finally {
        process.close()
    }
}

function findGodot() {
    const env = new Process()
    const override = env.getEnv("GODOT_BIN")
    const home = env.getEnv("HOME")
    env.close()
    const candidates = override ? [override] : [
        home + "/Applications/Godot-4.4.1.app/Contents/MacOS/Godot",
        "/Applications/Godot-4.4.1.app/Contents/MacOS/Godot",
        "/Applications/Godot.app/Contents/MacOS/Godot", "godot", "godot4"
    ]
    for (const path of candidates) {
        const result = run(path, ["--headless", "--version"], 5000)
        if (result.code === 0 && /^4\.4\.1\b/m.test(result.log))
            return path
    }
    throw new Error("找不到 Godot 4.4.1。请设置 GODOT_BIN 为 Godot 的可执行文件路径。")
}

function isFormalRoom(map) {
    return !!map?.isTileMap && map.fileName.startsWith(formal + "/")
}

function snapshot(map, folder, filename) {
    const world = jsonFile(worldFile)
    const original = world.maps.find(entry => FileInfo.cleanPath(formal + "/" + entry.fileName) === filename)
    if (!original)
        throw new Error("请先把房间登记到正式大世界")
    const source = folder + "/编辑快照.tmj"
    const error = tiled.mapFormat("json").write(map, source)
    if (error)
        throw new Error(error)
    for (const entry of world.maps) {
        const path = entry === original ? source : formal + "/" + entry.fileName
        entry.fileName = FileInfo.relativePath(folder, path)
    }
    original.width = map.width * map.tileWidth
    original.height = map.height * map.tileHeight
    const path = folder + "/编辑快照.world"
    const file = new TextFile(path, TextFile.WriteOnly)
    file.write(JSON.stringify(world))
    file.commit()
    return path
}

function renderPreview(map, filename = map?.fileName || "", godot = findGodot()) {
    const id = map ? map.property("id") : ""
    if (map && (typeof id !== "string" || !/^[A-Za-z0-9_-]+$/.test(id)))
        throw new Error("请给房间填写有效的 ID")
    const folder = cache + "/" + (id || "全图")
    if (!File.makePath(folder))
        throw new Error("无法创建预览目录")
    const source = map ? snapshot(map, folder, filename) : worldFile
    const args = ["--audio-driver", "Dummy", "--path", engine,
        "--script", "res://scripts/capture_formal_gallery.gd", "--",
        "--tiled", "1", "--out", folder, "--world", source]
    if (id)
        args.push("--rooms", id)
    const result = run(godot, args, id ? 30000 : 90000)
    if (result.code !== 0 || !result.log.includes("GALLERY_CAPTURE_PASS"))
        throw new Error(result.log.trim() || "Godot 预览启动失败")
    return folder + "/" + (id ? id + ".tmj" : "实机预览.world")
}

function showPreview(map) {
    try {
        const path = renderPreview(map)
        if (!map) {
            if (tiled.worlds.some(world => world.fileName === path))
                tiled.unloadWorld(path)
            tiled.loadWorld(path)
            const first = jsonFile(path).maps[0]
            openPreview(FileInfo.path(path) + "/" + first.fileName)
        } else {
            openPreview(path)
        }
    } catch (error) {
        tiled.alert(String(error.message || error), "无法打开实机预览")
    }
}

function showObjectReference() {
    const file = cache + "/全图/实机对象图集.tsj"
    try {
        renderPreview(null)
        openPreview(file)
    } catch (error) {
        tiled.alert(String(error.message || error), "无法打开实机对象图集")
    }
}

function openPreview(path) {
    const open = tiled.openAssets.find(asset => asset.fileName === path)
    const asset = open ? tiled.reload(open) : tiled.open(path)
    if (!asset)
        throw new Error("Tiled 无法加载生成的预览")
    tiled.activeAsset = asset
}

if (tiled.menus.includes("Map")) {
    const room = tiled.registerAction("WhalePreviewRoom", () => showPreview(tiled.activeAsset))
    room.text = "预览当前房间实机"
    room.enabled = isFormalRoom(tiled.activeAsset)
    tiled.activeAssetChanged.connect(asset => { room.enabled = isFormalRoom(asset) })
    const world = tiled.registerAction("WhalePreviewWorld", () => showPreview(null))
    world.text = "预览正式大世界实机"
    const objects = tiled.registerAction("WhalePreviewObjects", showObjectReference)
    objects.text = "查看实机对象图集"
    tiled.extendMenu("Map", [{action: "WhalePreviewRoom"}, {action: "WhalePreviewWorld"},
        {action: "WhalePreviewObjects"}])
}
