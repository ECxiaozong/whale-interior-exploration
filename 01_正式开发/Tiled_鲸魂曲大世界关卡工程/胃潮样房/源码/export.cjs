const fs = require("fs"),
  path = require("path"),
  { render, png } = require("./draw.cjs");
const dstDir = path.join(__dirname, "..", "02_胃袋");
const artwork = path.resolve(dstDir, "../../tilesets/胃潮");
const frames = 64,
  ms = 80;
function save(file, doc) {
  fs.writeFileSync(file, JSON.stringify(doc) + "\n");
}
const prop = (name, type, value) => ({ name, type, value });
function bake(scene, file, layers, paintScene = render, directory = artwork) {
  const doc = JSON.parse(fs.readFileSync(file)),
    dst = path.dirname(file);
  if ((paintScene === render && (doc.width !== 32 || doc.height !== 18)) || doc.tilewidth !== 16 || doc.tileheight !== 16)
    throw Error("样房尺寸不匹配");
  const names = new Set(layers.map((l) => l[1]));
  const bindings = new Map(doc.tilesets.map(ref => [path.basename(ref.source), ref.firstgid]));
  const original = doc.layers.filter((l) => l.class === "Scenery" && names.has(l.name));
  doc.layers = doc.layers.filter((l) => !original.includes(l));
  doc.tilesets = doc.tilesets.filter((t) => !layers.some((l) => path.basename(t.source) === l[1] + ".scenery.tsj"));
  // The ordinary backing remains available when editing the physical blockout.
  if (paintScene === render && scene !== "vestibule") doc.layers.find((l) => l.name === "中景背景墙").visible = false;
  const snaps = [];
  for (let t = 0; t < frames; t++) snaps.push(paintScene(doc, (t * Math.PI * 2) / frames, scene));
  let offset = Math.max(
    ...doc.tilesets.map((e) => e.firstgid + JSON.parse(fs.readFileSync(path.resolve(dst, e.source))).tilecount),
  );
  for (const [key, name, z, exposure] of layers) {
    // The demo and formal worlds use the same baked artwork. Never renumber
    // the membrane sheet or an existing animation when regenerating a layer.
    const atlasName = name + ".scenery.tsj";
    offset = bindings.get(atlasName) ?? offset;
    const cells = Array(doc.width * doc.height).fill(null),
      animated = [],
      fixed = [];
    for (let i = 0; i < cells.length; i++) {
      const sx = (i % doc.width) * 16,
        sy = Math.floor(i / doc.width) * 16;
      let track = snaps.map((frame) => {
        const tile = new Uint32Array(256);
        for (let y = 0; y < 16; y++)
          tile.set(frame[key].subarray((y + sy) * doc.width * 16 + sx, (y + sy) * doc.width * 16 + sx + 16), y * 16);
        return tile;
      });
      if (!track.some((tile) => tile.some(Boolean))) continue;
      let motion = track.slice(1).some((tile) => tile.some((v, k) => v !== track[0][k]));
      (motion ? animated : fixed).push({ i, track });
    }
    const columns = animated.length ? frames * 3 : 16,
      stop = animated.length * frames;
    let rows = Math.ceil((stop + fixed.length) / columns),
      pixels = new Uint32Array(columns * rows * 256);
    const tiles = [];
    function paint(id, tile) {
      let start = (Math.floor(id / columns) * 16 * columns + (id % columns)) * 16;
      for (let k = 0; k < 16; k++) pixels.set(tile.subarray(k * 16, k * 16 + 16), start + columns * 16 * k);
    }
    animated.forEach(({ i, track }, index) => {
      const id = index * frames;
      tiles.push({
        id,
        animation: track.map((tile, t) => {
          paint(id + t, tile);
          return { duration: ms, tileid: id + t };
        }),
      });
      cells[i] = offset + id;
    });
    fixed.forEach(({ i, track }, index) => {
      paint(stop + index, track[0]);
      cells[i] = offset + stop + index;
    });
    const next = Math.min(...Array.from(bindings.values()).filter(first => first > offset));
    if (offset + columns*rows > next) throw Error(name + " 扩容后与下一图集重叠，请同步迁移两套世界的图块引用");
    console.log(name, animated.length, "moving", fixed.length, "fixed", columns * 16, rows * 16);
    png(path.join(directory, name + ".png"), columns * 16, rows * 16, pixels);
    save(path.join(directory, name + ".scenery.tsj"), {
      type: "tileset",
      name,
      image: name + ".png",
      imagewidth: columns * 16,
      imageheight: rows * 16,
      tilewidth: 16,
      tileheight: 16,
      columns,
      tilecount: columns * rows,
      spacing: 0,
      margin: 0,
      tiles,
    });
    doc.tilesets.push({ source: path.relative(dst, path.join(directory, atlasName)).split(path.sep).join("/"), firstgid: offset });
    offset += columns * rows;
    doc.layers.splice(
      doc.layers.findIndex((l) => l.name === "机关与实体"),
      0,
      {
        id: original.find((l) => l.name === name)?.id ?? doc.nextlayerid++,
        type: "tilelayer",
        class: "Scenery",
        name,
        width: doc.width,
        height: doc.height,
        x: 0,
        y: 0,
        visible: true,
        opacity: 1,
        data: cells.map((v) => v ?? 0),
        properties: [prop("z_index", "int", z), prop("exposure", "float", exposure),
          ...(original.find(l=>l.name===name)?.properties.filter(p=>p.name==="response") ?? [])],
      },
    );
  }
  doc.tilesets.sort((a,b)=>a.firstgid-b.firstgid);
  fs.writeFileSync(file, JSON.stringify(doc, null, file.startsWith(dstDir) || paintScene !== render ? 1 : 2) + "\n");
}
module.exports = { bake };
if (require.main !== module) return;

const formal = path.resolve(dstDir, "../../正式关卡/02_第二幕_胃袋");
if (process.argv.includes("--rims")) {
  bake("seal", path.join(formal,"A2_FOLD.tmj"), [["roots","幽门环肌",5,1.28]]);
  process.exit(0);
}
bake("hull", path.join(dstDir, "A2_HULK.tmj"), [
  ["rig", "折桅与帆索", -1, 1.32],
  ["hull", "舱壁与肋骨", -1, 1.07],
  ["trim", "甲板与龙骨", 1, 1.28],
  ["roots", "胃襞与吞噬边缘", 5, 1.34],
]);
bake("gland", path.join(dstDir, "A2_FOLD.tmj"), [
  ["hull", "幽门深腔", -1, 1.24],
  ["rig", "腺簇与毛细管", -1, 1.27],
  ["roots", "分泌褶壁", 5, 1.34],
]);
