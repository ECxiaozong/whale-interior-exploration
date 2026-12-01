import { tr } from './requiem-i18n.js';
import { dimensions, flow } from './instruments.js';
const names = { organ: '经络风琴', hold: '压舱沙盘', carving: '航海拓片' };
const help = {
  organ: '转动管节，把每一支细管接回发光的源头。所有管口都要闭合。',
  hold: '方向键或 WASD 推动骨箱，把每只箱子留在铜环上。一次只能推一只。',
  carving:
    '数字是这一行或列连续亮格的长度，按顺序排列，两段之间至少空一格。左键涂亮，右键标空。',
};
const pipes = [
  '',
  '╵',
  '╶',
  '└',
  '╷',
  '│',
  '┌',
  '├',
  '╴',
  '┘',
  '─',
  '┴',
  '┐',
  '┤',
  '┬',
  '┼',
];
export function mountInstrument(host, game, act, close) {
  const { board } = game.panel,
    [w, h] = dimensions(board),
    kind = board.kind;
  host.innerHTML =
    '<div class="rq-instrument"><div class="rq-paper-head"><div><small></small><h2></h2></div><button data-close>收起 ×</button></div><p></p><div class="rq-board-wrap"><div class="rq-board"></div></div><div class="rq-board-actions"><span></span><button data-undo>撤回一步 Z</button><button data-restart>复原盘面</button></div></div>';
  host.querySelector('h2').textContent = tr(board.title);
  host.querySelector('small').textContent = tr(names[kind]);
  host.querySelector('p').textContent = tr(help[kind]);
  const grid = host.querySelector('.rq-board'),
    counter = host.querySelector('.rq-board-actions span');
  grid.classList.add('rq-' + kind);
  grid.style.setProperty('--columns', w);
  grid.style.setProperty('--rows', h);
  const cell = (tag, cls, content) => {
    const el = document.createElement(tag);
    el.className = cls;
    el.textContent = content;
    grid.append(el);
    return el;
  };
  if (kind === 'carving') {
    cell('span', 'rq-blank', '');
    for (const run of board.cols)
      cell('span', 'rq-clue col', (run.length ? run : [0]).join('\n'));
  }
  const cells = [];
  for (let y = 0; y < h; y++) {
    if (kind === 'carving')
      cell(
        'span',
        'rq-clue row',
        (board.rows[y].length ? board.rows[y] : [0]).join(' '),
      );
    for (let x = 0; x < w; x++) {
      const i = y * w + x,
        el = cell('button', 'rq-cell', '');
      el.dataset.cell = i;
      el.setAttribute(
        'aria-label',
        tr(`第 ${y + 1} 行第 ${x + 1} 列`, `Row ${y + 1}, column ${x + 1}`),
      );
      cells.push(el);
    }
  }
  let brush = null;
  function paint() {
    const state = game.progress.rubbings[game.room.id];
    const stream = kind === 'organ' ? flow(board, state.cells) : null;
    cells.forEach((el, i) => {
      let cls = 'rq-cell',
        symbol = '';
      if (kind === 'organ') {
        if (!state.cells[i]) cls += ' void';
        if (stream.filled.has(i)) cls += ' live';
        if (i === board.root) cls += ' source';
        symbol = pipes[state.cells[i]];
      } else if (kind === 'hold') {
        if (board.layout[Math.floor(i / w)][i % w] === '#') cls += ' bulkhead';
        else if (board.targets.includes(i)) {
          cls += ' target';
          symbol = '◎';
        }
        if (state.boxes.includes(i)) {
          cls += ' box';
          symbol = '▣';
        }
        if (state.player === i) {
          cls += ' sailor';
          symbol = '●';
        }
      } else {
        if (state.cells[i] === 1) cls += ' ink';
        if (state.cells[i] === -1) symbol = '×';
        if ((i % w) % 5 === 4) cls += ' rule-x';
        if (Math.floor(i / w) % 5 === 4) cls += ' rule-y';
      }
      el.className = cls;
      el.textContent = symbol;
    });
    counter.textContent =
      kind === 'organ'
        ? `${tr('通气', 'Flow')} ${stream.filled.size} / ${board.pipes.filter(Boolean).length}`
        : kind === 'hold'
          ? `${tr('归位', 'Docked')} ${board.targets.filter((i) => state.boxes.includes(i)).length} / ${board.targets.length}`
          : tr('拓印会在图案吻合时显现');
  }
  function change(a) {
    act(a);
    if (game.panel) paint();
  }
  host.querySelector('[data-close]').onclick = close;
  host.querySelector('[data-undo]').onclick = () => change({ undo: true });
  host.querySelector('[data-restart]').onclick = () =>
    change({ restart: true });
  grid.oncontextmenu = (e) => e.preventDefault();
  function use(i, secondary = false) {
    if (kind === 'carving') {
      const mark = secondary ? -1 : 1;
      brush = game.progress.rubbings[game.room.id].cells[i] === mark ? 0 : mark;
      change({ cell: i, mark: brush });
    } else if (kind === 'organ') change({ cell: i });
    else {
      const at = game.progress.rubbings[game.room.id].player;
      const dir = [-w, 1, w, -1].indexOf(i - at);
      if (dir >= 0) change({ direction: dir });
    }
  }
  grid.onpointerdown = (e) => {
    const el = e.target.closest('[data-cell]');
    if (!el) return;
    e.preventDefault();
    el.focus();
    use(+el.dataset.cell, e.button === 2);
  };
  grid.onpointerover = (e) => {
    const el = e.target.closest('[data-cell]');
    if (kind === 'carving' && e.buttons && brush !== null && el && game.panel)
      change({ cell: +el.dataset.cell, mark: brush });
  };
  grid.onclick = (e) => {
    if (e.detail === 0 && e.target.dataset.cell !== undefined)
      use(+e.target.dataset.cell);
  };
  paint();
  return (event) => {
    if (event.code === 'KeyZ') {
      change({ undo: true });
      return true;
    }
    const dir = ['ArrowUp', 'ArrowRight', 'ArrowDown', 'ArrowLeft'].indexOf(
      event.code,
    );
    const wasd = ['KeyW', 'KeyD', 'KeyS', 'KeyA'].indexOf(event.code);
    if (kind === 'hold' && (dir >= 0 || wasd >= 0)) {
      change({ direction: Math.max(dir, wasd) });
      return true;
    }
    return false;
  };
}
