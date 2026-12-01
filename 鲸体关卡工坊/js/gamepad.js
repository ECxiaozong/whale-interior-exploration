// Standard Gamepad layout. Directions use canvas coordinates (+y points down).
const deadzone = 0.24;
const directions = ['right', 'downRight', 'down', 'downLeft', 'left', 'upLeft', 'up', 'upRight'];
const diagonal = Math.SQRT1_2;
const vectors = [[1, 0], [diagonal, diagonal], [0, 1], [-diagonal, diagonal],
  [-1, 0], [-diagonal, -diagonal], [0, -1], [diagonal, -diagonal]];

export function aim8(x, y) {
  return directions[(Math.round(Math.atan2(y, x) / (Math.PI / 4)) + 8) % 8];
}
export function aimVector(direction, facing) {
  return vectors[directions.indexOf(direction)] ?? [Math.sign(facing) || 1, 0];
}

export class GamepadInput {
  constructor() {
    this.held = new Set();
  }

  // Poll at physics ticks so an edge is consumed once, even during frame catch-up.
  read() {
    let pad;
    try {
      pad = Array.from(globalThis.navigator?.getGamepads?.() ?? [])
        .find((p) => p && p.connected !== false);
    } catch {} // Embedded documents can disable gamepad access.
    if (!pad) {
      this.held.clear();
      this.index = null;
      return {};
    }
    if (this.index !== pad.index) this.held.clear();
    this.index = pad.index;
    const down = (i) => Boolean(pad.buttons[i]?.pressed || pad.buttons[i]?.value > 0.5);
    const edge = (action, pressed) => {
      const wasDown = this.held.has(action);
      if (pressed) this.held.add(action);
      else this.held.delete(action);
      return Boolean(pressed && !wasDown);
    };
    const axis = (i) => Math.abs(pad.axes[i]) > deadzone ? pad.axes[i] : 0;
    const leftX = axis(0), leftY = axis(1);
    const x = (Number(down(15)) - Number(down(14))) || leftX;
    const y = (Number(down(13)) - Number(down(12))) || leftY;
    const rightX = axis(2), rightY = axis(3);
    const [aimX, aimY] = rightX || rightY ? [rightX, rightY] : [x, y];
    const aim = aimX || aimY ? aim8(aimX, aimY) : undefined;
    return {
      x, y, aim,
      jump: down(0),
      jumpPressed: edge('jump', down(0)),
      firePressed: edge('fire', down(7) || down(5)),
      puffPressed: edge('puff', down(1) || down(3)),
      tentacle: down(6) || down(4),
      resetPressed: edge('reset', down(8)),
      interactPressed: edge('interact', down(2)),
    };
  }
}
