export function wellCenters({ count, diameter, pitch, depth }, {canvas, stock}) {
  if (!Number.isInteger(count) || count < 2 || count > 64) throw new Error("Choose 2–64 wells.");
  if (![diameter, pitch, depth].every(v => Number.isFinite(v) && v >= 0.001)) throw new Error("Enter dimensions of at least 0.001 mm.");
  if (depth > stock.thickness) throw new Error("Well depth exceeds stock thickness.");
  if (pitch * Math.sin(Math.PI / count) <= diameter) throw new Error("Wells touch or overlap. Increase pitch or reduce well diameter.");
  if (pitch + diameter > Math.min(canvas.width, canvas.height)) throw new Error("The pattern exceeds the design canvas.");
  return Array.from({length: count}, (_, i) => {
    const angle = 2 * Math.PI * i / count;
    return {x: canvas.width / 2 + pitch * Math.cos(angle) / 2, y: canvas.height / 2 - pitch * Math.sin(angle) / 2};
  });
}
