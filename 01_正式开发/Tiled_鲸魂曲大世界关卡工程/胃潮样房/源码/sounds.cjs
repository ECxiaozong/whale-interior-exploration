process.chdir(require("node:path").resolve(__dirname, "../../tilesets/胃潮"));
const fs = require("node:fs");
fs.mkdirSync("sounds", { recursive: true });
let seed = 13;
const noise = () => (seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0) / 2147483648 - 1;
const tau = Math.PI * 2,
  { sin, exp } = Math;
function voice(name, duration, fn) {
  const data = Buffer.alloc(2 * Math.round(duration * 22050));
  let v = 0,
    phi = 0;
  for (let i = 0; i < data.length / 2; i++) {
    let t = i / 22050;
    v += 0.11 * (noise() - v);
    let value = fn(t, v, (f) => sin((phi += (tau * f) / 22050))) * Math.min(1, t * 180, (duration - t) * 40);
    data.writeInt16LE(Math.round(26500 * Math.tanh(value)), 2 * i);
  }
  fs.writeFileSync("sounds/" + name + ".pcm", data);
}
voice("drop", 0.16, (t, n, tone) => exp(-31 * t) * (0.32 * tone(960 - 3100 * t) + 0.42 * n));
voice("bubble", 0.27, (t, n, tone) => exp(-17 * t) * (0.5 * tone(310 + 1200 * t) + 0.24 * n));
voice("wood", 0.22, (t, n, tone) => exp(-23 * t) * (0.36 * tone(180 - 250 * t) + 0.5 * n));
voice(
  "gland",
  1.6,
  (t, n, tone) =>
    sin((Math.PI * t) / 1.6) ** 2 *
    (0.28 * tone(55 + 14 * sin(3 * t)) + 0.15 * sin(tau * 96 * t + sin(t * 17)) + 0.24 * n),
);
voice(
  "timber",
  1.35,
  (t, n, tone) =>
    sin((Math.PI * t) / 1.35) ** 2 *
    (0.13 * tone(157 - 35 * t + 6 * sin(51 * t)) +
      0.23 * sin(tau * t * 65 + sin(9 * t)) +
      0.46 * n * (0.6 + 0.4 * sin(91 * t))),
);

// A long pressure front, with a quiet upper harmonic for small speakers.
voice("surge", 4.2, (t, n, tone) => {
  const envelope = (1 - exp(-4*t)) * exp(-0.65*t) * Math.min(1, 4.2-t);
  return envelope * (0.57*tone(49 + 10*sin(2*t) - 2*t) +
    0.22*sin(tau*89*t + 4*sin(8*t)) + 0.4*n*(0.72+0.28*sin(16*t)));
});
