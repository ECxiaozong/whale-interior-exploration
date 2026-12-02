export const rotate = (mask) => ((mask << 1) | (mask >> 3)) & 15;
export function dimensions(board) {
  if (board.kind === 'organ') return [board.width, board.height];
  if (board.kind === 'hold')
    return [board.layout[0].length, board.layout.length];
  return [board.cols.length, board.rows.length];
}
export function initialBoard(board) {
  const [w, h] = dimensions(board);
  if (board.kind === 'organ') return { cells: [...board.pipes] };
  if (board.kind === 'hold')
    return { boxes: [...board.boxes], player: board.player };
  return { cells: Array(w * h).fill(0) };
}
export function neighbor(cell, d, w, h) {
  if (
    (d === 0 && cell < w) ||
    (d === 1 && cell % w === w - 1) ||
    (d === 2 && cell >= w * (h - 1)) ||
    (d === 3 && cell % w === 0)
  )
    return -1;
  return cell + [-w, 1, w, -1][d];
}
export function flow(board, cells) {
  const [w, h] = dimensions(board),
    filled = new Set([board.root]),
    queue = [board.root];
  let leaks = 0;
  for (const cell of queue)
    for (let d = 0; d < 4; d++) {
      if (!(cells[cell] & (1 << d))) continue;
      const next = neighbor(cell, d, w, h);
      if (next < 0 || !(cells[next] & (1 << ((d + 2) % 4)))) {
        leaks++;
        continue;
      }
      if (!filled.has(next)) {
        filled.add(next);
        queue.push(next);
      }
    }
  return { filled, leaks };
}
const groups = (values) =>
  values
    .map((n) => (n === 1 ? '#' : '.'))
    .join('')
    .split(/\.+/)
    .filter(Boolean)
    .map((s) => s.length)
    .join(',');
export function solved(board, state) {
  if (board.kind === 'hold')
    return board.targets.every((t) => state.boxes.includes(t));
  if (board.kind === 'organ') {
    const { filled, leaks } = flow(board, state.cells);
    return !leaks && filled.size === board.pipes.filter(Boolean).length;
  }
  const [w, h] = dimensions(board);
  return (
    board.rows.every(
      (clue, y) =>
        groups(state.cells.slice(y * w, (y + 1) * w)) === clue.join(','),
    ) &&
    board.cols.every(
      (clue, x) =>
        groups(Array.from({ length: h }, (_, y) => state.cells[x + y * w])) ===
        clue.join(','),
    )
  );
}
export function operate(board, state, action) {
  const [w, h] = dimensions(board);
  if (board.kind === 'hold') {
    const d = action.direction;
    if (!Number.isInteger(d) || d < 0 || d > 3) return false;
    const free = (i) =>
      i >= 0 && board.layout[Math.floor(i / w)]?.[i % w] !== '#';
    const next = neighbor(state.player, d, w, h);
    if (!free(next)) return false;
    const box = state.boxes.indexOf(next);
    if (box >= 0) {
      const to = neighbor(next, d, w, h);
      if (!free(to) || state.boxes.includes(to)) return false;
      state.boxes[box] = to;
    }
    state.player = next;
  } else {
    const i = action.cell;
    if (!Number.isInteger(i) || i < 0 || i >= w * h) return false;
    if (board.kind === 'organ') {
      if (!state.cells[i] || rotate(state.cells[i]) === state.cells[i])
        return false;
      state.cells[i] = rotate(state.cells[i]);
    } else {
      if (![-1, 0, 1].includes(action.mark) || state.cells[i] === action.mark)
        return false;
      state.cells[i] = action.mark;
    }
  }
  return true;
}
