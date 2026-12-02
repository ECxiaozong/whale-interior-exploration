import {
  dimensions,
  initialBoard,
  neighbor,
  rotate,
  solved,
} from '../js/instruments.js';

// Arc consistency eliminates orientations incompatible with adjoining pieces.
function pipes(board) {
  const [w, h] = dimensions(board);
  const domains = board.pipes.map((p) => [
    ...new Set([p, rotate(p), rotate(rotate(p)), rotate(rotate(rotate(p)))]),
  ]);
  function search(options) {
    let changed = true;
    while (changed) {
      changed = false;
      for (let i = 0; i < options.length; i++) {
        const keep = options[i].filter((p) =>
          [0, 1, 2, 3].every((d) => {
            const n = neighbor(i, d, w, h);
            const edge = Boolean(p & (1 << d));
            return n < 0
              ? !edge
              : options[n].some(
                  (q) => edge === Boolean(q & (1 << ((d + 2) % 4))),
                );
          }),
        );
        if (!keep.length) return null;
        if (keep.length !== options[i].length) {
          options[i] = keep;
          changed = true;
        }
      }
    }
    const fork = options.findIndex((set) => set.length > 1);
    if (fork === -1) {
      const cells = options.flat();
      return solved(board, { cells }) ? cells : null;
    }
    for (const option of options[fork]) {
      const branch = options.slice();
      branch[fork] = [option];
      const result = search(branch);
      if (result) return result;
    }
    return null;
  }
  const answer = search(domains);
  if (!answer) throw Error('Open circuit ' + board.title);
  const actions = [];
  board.pipes.forEach((p, cell) => {
    while (p !== answer[cell]) {
      actions.push({ cell });
      p = rotate(p);
    }
  });
  return actions;
}

function candidates(length, clues) {
  const result = [];
  function place(at, index, mask) {
    if (index === clues.length) {
      result.push(mask);
      return;
    }
    const run = clues[index];
    for (let start = at; start + run <= length; start++)
      place(start + run + 1, index + 1, mask | (((1 << run) - 1) << start));
  }
  place(0, 0, 0);
  return result;
}
function carving(board) {
  const [w, h] = dimensions(board);
  const domains = [
    ...board.rows.map((c) => candidates(w, c)),
    ...board.cols.map((c) => candidates(h, c)),
  ];
  function search(options) {
    let changed = true;
    while (changed) {
      changed = false;
      for (let i = 0; i < w + h; i++) {
        const row = i < h,
          len = row ? w : h,
          self = row ? i : i - h;
        const keep = options[i].filter((mask) => {
          for (let j = 0; j < len; j++) {
            const adjacent = options[row ? h + j : j];
            if (!adjacent.some((m) => ((mask >> j) & 1) === ((m >> self) & 1)))
              return false;
          }
          return true;
        });
        if (!keep.length) return null;
        if (keep.length !== options[i].length) {
          options[i] = keep;
          changed = true;
        }
      }
    }
    const fork = options.findIndex((s) => s.length > 1);
    if (fork < 0) return options.slice(0, h).flat();
    for (const choice of options[fork]) {
      const branch = options.slice();
      branch[fork] = [choice];
      const result = search(branch);
      if (result) return result;
    }
    return null;
  }
  const rows = search(domains);
  if (!rows) throw Error('Illegible carving ' + board.title);
  return rows.flatMap((row, y) =>
    Array.from({ length: w }, (_, x) =>
      row & (1 << x) ? { cell: y * w + x, mark: 1 } : null,
    ).filter(Boolean),
  );
}

function hold(board) {
  const [w, h] = dimensions(board);
  const walkable = board.layout
    .join('')
    .split('')
    .map((c) => c !== '#');
  const start = initialBoard(board);
  const queue = [{ ...start, parent: null, moves: [] }],
    seen = new Set();
  const targets = new Set(board.targets);
  for (let index = 0; index < queue.length; index++) {
    const state = queue[index];
    if (state.boxes.every((b) => targets.has(b))) {
      const path = [];
      for (let s = state; s.parent; s = s.parent) path.push(s.moves);
      return path
        .reverse()
        .flat()
        .map((direction) => ({ direction }));
    }
    const boxes = new Set(state.boxes),
      paths = new Map([[state.player, []]]),
      flood = [state.player];
    for (const at of flood)
      for (let d = 0; d < 4; d++) {
        const to = neighbor(at, d, w, h);
        if (walkable[to] && !boxes.has(to) && !paths.has(to)) {
          flood.push(to);
          paths.set(to, [...paths.get(at), d]);
        }
      }
    const key = state.boxes.join(',') + ';' + Math.min(...flood);
    if (seen.has(key)) continue;
    seen.add(key);
    for (const box of boxes)
      for (let d = 0; d < 4; d++) {
        const behind = neighbor(box, (d + 2) % 4, w, h),
          to = neighbor(box, d, w, h);
        if (!paths.has(behind) || !walkable[to] || boxes.has(to)) continue;
        if (
          !targets.has(to) &&
          (!walkable[to - 1] || !walkable[to + 1]) &&
          (!walkable[to - w] || !walkable[to + w])
        )
          continue;
        const next = state.boxes
          .map((b) => (b === box ? to : b))
          .sort((a, b) => a - b);
        queue.push({
          player: box,
          boxes: next,
          parent: state,
          moves: [...paths.get(behind), d],
        });
      }
  }
  throw Error('Sealed ballast hold ' + board.title);
}
export function solution(board) {
  return { organ: pipes, carving, hold }[board.kind](board);
}
