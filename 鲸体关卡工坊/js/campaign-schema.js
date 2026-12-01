// The editor and command-line validator share this catalog (tools/wf_project.py).
export const CAMPAIGN_TYPES = {
  tongue: ['舌脊', 5, 2, {}],
  mural: ['潮痕壁画', 3, 4, { pattern: 'orange', flag: '' }],
  water: ['清水', 5, 3, {}],
  spirit: ['灵体神像', 2, 3, { ability: 'shrimp' }],
  orange: ['橘子', 1, 1, {}],
  heavy_anchor: ['巨型船锚', 2, 3, { channel: '', flag: '' }],
  trapdoor: ['沉重活板门', 3, 1, { channel: '', flag: '' }],
  valve: ['柔性肉瓣', 1, 3, { channel: '', flag: '' }],
  vent: ['三通风口', 2, 2, { channel: '', flag: '' }],
  lever: ['拉杆', 1, 2, { channel: '', flag: '' }],
  moving_platform: ['搏动平台', 3, 1, { axis: 'x', distance: 3, period: 3 }],
  crumble_platform: ['一次性踏板', 3, 1, {}],
  acid_rain: ['间歇酸雨', 2, 5, { period: 3 }],
  slick: ['覆膜墙', 1, 3, { hard: false }],
  fake_wall: ['藏有通道的墙', 2, 3, {}],
  mirror_platform: ['镜中桥', 4, 1, {}],
  mirror_wall: ['镜中硬壁', 1, 3, {}],
  brain: ['沉睡大脑', 3, 3, {}],
  final_tooth: ['透光的门牙', 2, 4, {}],
  spirit_echo: ['断后分身', 2, 2, { ability: 'octopus' }],
  lore: ['壁画线索', 2, 2, { text: '' }],
  whale_head: ['鲸魂头部', 3, 2, {}],
};
export const isCampaign = (project) =>
  project?.campaign?.id === 'whale-requiem-full';
