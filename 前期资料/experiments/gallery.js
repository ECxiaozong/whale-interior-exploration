const review = document.getElementById("review");
document.getElementById("review-button").addEventListener("click", () => review.showModal());
review.addEventListener("click", event => {
  const bounds = review.getBoundingClientRect();
  if (event.clientX < bounds.left || event.clientX > bounds.right ||
      event.clientY < bounds.top || event.clientY > bounds.bottom) review.close();
});

// Draw an original bathymetric survey from a continuous depth field.
const chart = document.getElementById("survey");
const ctx = chart.getContext("2d");
function drawSurvey() {
  const w = chart.clientWidth, h = chart.clientHeight;
  const scale = Math.min(window.devicePixelRatio || 1, 2);
  chart.width = w * scale;
  chart.height = h * scale;
  ctx.setTransform(scale * w / 520, 0, 0, scale * h / 250, 0, 0);
  const depth = (x, y) => {
    const bend = Math.sin(x * .018 + y * .012) * 18 + Math.sin(x * .047 - y * .01) * 5;
    const ridge = y - bend - 110 + (x - 268) * .40;
    return 1.34 * Math.exp(-(((x - 278) / 146) ** 2 + (ridge / 65) ** 2))
      + .53 * Math.exp(-(((x - 180) / 70) ** 2 + ((y - 178) / 56) ** 2))
      + .47 * Math.exp(-(((x - 485) / 81) ** 2 + ((y + 23) / 60) ** 2))
      + .032 * Math.sin(x * .046 + y * .060) + .016 * Math.sin(x * .098 - y * .085);
  };
  function line(x1, y1, x2, y2) {
    ctx.moveTo(x1, y1);
    ctx.lineTo(x2, y2);
  }
  ctx.strokeStyle = "#cdd5c7";
  ctx.lineWidth = .55;
  ctx.beginPath();
  for (let x = 4; x < 520; x += 20) for (let y = 4; y < 250; y += 20) {
    line(x-1.8, y, x+1.8, y);
    line(x, y-1.8, x, y+1.8);
  }
  ctx.stroke();
  const size = 4, cols = 131, rows = 64;
  const samples = Array.from({ length: rows }, (_, y) =>
    Array.from({ length: cols }, (_, x) => depth(x * size, y * size)));
  for (let level = 1; level <= 32; level++) {
    const threshold = level * .043;
    ctx.beginPath();
    for (let y = 0; y < rows-1; y++) for (let x = 0; x < cols-1; x++) {
      const a = samples[y][x], b = samples[y][x+1];
      const c = samples[y+1][x+1], d = samples[y+1][x];
      if (Math.min(a,b,c,d) > threshold || Math.max(a,b,c,d) < threshold) continue;
      const points = [];
      if ((a < threshold) !== (b < threshold)) points.push([x + (threshold-a)/(b-a), y]);
      if ((b < threshold) !== (c < threshold)) points.push([x+1, y + (threshold-b)/(c-b)]);
      if ((d < threshold) !== (c < threshold)) points.push([x + (threshold-d)/(c-d), y+1]);
      if ((a < threshold) !== (d < threshold)) points.push([x, y + (threshold-a)/(d-a)]);
      for (let i=1; i<points.length; i+=2) {
        line(points[i-1][0]*size, points[i-1][1]*size, points[i][0]*size, points[i][1]*size);
      }
    }
    ctx.strokeStyle = level % 5 === 0 ? "#779383" : "#b0c1af";
    ctx.lineWidth = level % 5 === 0 ? 1 : .75;
    ctx.stroke();
  }
  const x = 287, y = 102;
  ctx.strokeStyle = "#ba673f";
  ctx.lineWidth = 1;
  ctx.beginPath();
  ctx.arc(x, y, 7, 0, Math.PI * 2);
  line(x-12,y,x-4,y); line(x+4,y,x+12,y);
  line(x,y-12,x,y-4); line(x,y+4,x,y+12);
  ctx.stroke();
}
new ResizeObserver(drawSurvey).observe(chart);
