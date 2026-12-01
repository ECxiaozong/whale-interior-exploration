(() => {
  'use strict';
  const $ = id => document.getElementById(id);
  const canvas = document.querySelector('canvas');
  const ctx = canvas.getContext('2d');
  const W = canvas.width, H = canvas.height;
  const chunks = [
    [0, 355, 360], [397, 526, 332, 'echo'], [578, 704, 300, 'echo'],
    [761, 988, 328], [1043, 1184, 307, 'stone'], [1240, 1363, 280, 'stone'],
    [1420, 1650, 308], [1710, 1862, 283, 'echo'], [1830, 1880, 283],
    [1936, 2065, 253, 'stone'], [2120, 2600, 311],
    [2661, 2793, 292, 'stone'], [2853, 3220, 307]
  ].map(([left,right,top,type = 'rock']) => ({left,right,top,bottom: type === 'rock' && right-left>75 ? 550 : top+26,type}));
  const bulkheads = [
    {left:925,right:953,top:68,bottom:328,type:'stone'},
    {left:2268,right:2302,top:67,bottom:311,type:'stone'}
  ];
  const terrain = [...chunks, ...bulkheads];
  const anchors = [
    {x:130,y:360,name:'裂隙入口'}, {x:817,y:328,name:'褪色门廊'},
    {x:1485,y:308,name:'换相脊'}, {x:2172,y:311,name:'返航阀庭'}
  ];
  const signs = [
    [300,360,'Q　切换认知'],[975,328,'◇　褪去回声'],[1590,308,'✧　折光岩架'],
    [1855,283,'◇　换相支点'],[2352,311,'◇　荆棘滩'],[2980,307,'返 航 舱　→']
  ];
  const player = {x:0,y:0,w:18,h:31,vx:0,vy:0,facing:1,ground:false,grace:0};
  const keys = new Set();
  let phase, mode, checkpoint, camera, switches, falls, elapsed, jumpBuffer, wave, noticeLeft, landing, respawnGlow, time=0;
  const active = o => o.type === 'rock' || o.type === phase;
  const overlap = (a,b) => a.x < b.right-.01 && a.x+a.w > b.left+.01 && a.y < b.bottom-.01 && a.y+a.h > b.top+.01;
  function notice(message,seconds=2.6) {
    $('notice').textContent=message; $('notice').classList.toggle('visible',Boolean(message)); noticeLeft=seconds;
  }
  function setPhase(next) {
    phase=next;
    $('phase').textContent=phase==='stone'?'◇　正常认知':'✧　污染认知';
    $('phase').style.color=phase==='stone'?'#caddad':'#efb7eb';
  }
  function place() {
    const a=anchors[checkpoint];
    Object.assign(player,{x:a.x,y:a.y-player.h,vx:0,vy:0,ground:true,grace:.11,facing:1});
    camera=Math.max(0,player.x-285); jumpBuffer=0;
    $('zone').textContent=a.name;
  }
  function reset() {
    checkpoint=0;switches=0;falls=0;elapsed=0;wave=0;landing=0;respawnGlow=0;
    keys.clear();notice('');setPhase('stone');place();updateProgress();
  }
  function display(which) {
    mode=which;keys.clear();jumpBuffer=0;
    $('panel').hidden=which==='play';$('pause').disabled=which==='title'||which==='end';
    $('pause').textContent=which==='pause'?'继续':'暂停 Esc';
    const copy={
      title:['深海遗迹　/　裂隙测绘','另一种现实','前方的路在海图上断了。\n试着用另一种方式看它。','进入遗迹　→'],
      pause:['裂隙测绘　/　信号保持','暂停潜行','A / D 或方向键移动，空格跳跃。\nQ 切换认知，R 从入潜点重新开始。','继续探索　→'],
      end:['信标已接入　/　航路测绘完成','抵达返航舱',`你在两种现实之间，找到了一条回去的路。\n认知切换 ${switches} 次　·　失足 ${falls} 次　·　用时 ${Math.floor(elapsed/60)} 分 ${Math.floor(elapsed)%60} 秒`,'再次入潜　↺']
    };
    if(copy[which]) {
      const [tag,heading,intro,label]=copy[which];
      $('tag').textContent=tag;$('heading').textContent=heading;$('intro').textContent=intro;$('action').textContent=label;
      notice('');
    }
  }
  function start() {reset();display('play');notice('A / D 移动　·　空格跳跃　·　Q 切换认知',4);}
  function toggle() {
    const next=phase==='stone'?'echo':'stone';
    if(terrain.some(o=>o.type===next && overlap(player,o))) {
      notice('此处与实体重叠，再向前一步。',1.4);return;
    }
    setPhase(next);switches++;wave=.5;
  }
  function press(code) {
    if(keys.has(code))return;
    if(code==='Escape'){if(mode==='play')display('pause');else if(mode==='pause')display('play');return;}
    if(code==='KeyR' && mode!=='title'){start();return;}
    if(mode!=='play')return;
    keys.add(code);
    if(code==='KeyQ')toggle();
    if(code==='Space'||code==='ArrowUp'||code==='KeyW')jumpBuffer=.14;
  }
  const gameKeys=new Set(['KeyA','KeyD','ArrowLeft','ArrowRight','KeyW','ArrowUp','Space','KeyQ','KeyR','Escape']);
  window.addEventListener('keydown',event=>{
    if(!gameKeys.has(event.code)||event.ctrlKey||event.metaKey||event.altKey)return;
    if(event.code==='Space' && mode!=='play' && event.target.tagName==='BUTTON')return;
    event.preventDefault();if(!event.repeat)press(event.code);
  });
  window.addEventListener('keyup',event=>keys.delete(event.code));
  window.addEventListener('blur',()=>{if(mode==='play')display('pause');});
  document.addEventListener('visibilitychange',()=>{if(document.hidden && mode==='play')display('pause');});
  for(const btn of document.querySelectorAll('[data-key]')){
    btn.addEventListener('pointerdown',event=>{event.preventDefault();btn.setPointerCapture(event.pointerId);press(btn.dataset.key);});
    btn.addEventListener('lostpointercapture',()=>keys.delete(btn.dataset.key));
  }
  $('action').onclick=()=>{if(mode==='pause')display('play');else start();$('action').blur();};
  $('pause').onclick=()=>{press('Escape');$('pause').blur();};
  function updateProgress(){ $('distance').style.width=Math.max(0,Math.min(100,(player.x-130)/2940*100))+'%'; }
  function respawn() {
    falls++;setPhase('stone');place();respawnGlow=.55;wave=0;notice('信标已回收潜水员　·　'+anchors[checkpoint].name,2.2);
  }
  function step(dt) {
    time+=dt;if(mode!=='play')return;
    elapsed+=dt;wave=Math.max(0,wave-dt);landing=Math.max(0,landing-dt);respawnGlow=Math.max(0,respawnGlow-dt);
    if(noticeLeft>0 && (noticeLeft-=dt)<=0)$('notice').classList.remove('visible');
    jumpBuffer=Math.max(0,jumpBuffer-dt);
    player.grace=player.ground?.105:Math.max(0,player.grace-dt);
    if(jumpBuffer>0 && player.grace>0){player.vy=-487;player.ground=false;player.grace=0;jumpBuffer=0;}
    const axis=Number(keys.has('KeyD')||keys.has('ArrowRight'))-Number(keys.has('KeyA')||keys.has('ArrowLeft'));
    player.vx=axis*228;if(axis)player.facing=axis;
    player.x=Math.max(0,Math.min(3198,player.x+player.vx*dt));
    for(const s of terrain){if(active(s)&&overlap(player,s) && player.vx)player.x=player.vx>0?s.left-player.w:s.right;}
    const lastY=player.y,wasGround=player.ground;
    player.vy=Math.min(670,player.vy+1320*dt);player.y+=player.vy*dt;player.ground=false;
    for(const s of terrain){
      if(!active(s)||!overlap(player,s))continue;
      if(player.vy>=0 && lastY+player.h<=s.top+.1){
        player.y=s.top-player.h;if(!wasGround && player.vy>180)landing=.18;player.vy=0;player.ground=true;
      }else if(player.vy<0 && lastY>=s.bottom-.1){player.y=s.bottom;player.vy=0;}
    }
    if(player.y>H+48 || (phase==='echo' && player.x+player.w>2385 && player.x<2590 && player.y+player.h>299 && player.y<323)){
      respawn();return;
    }
    const next=anchors[checkpoint+1];
    if(next && player.ground && player.x>=next.x-48 && player.x<next.x+108){
      checkpoint++;$('zone').textContent=next.name;notice('信标已记录　·　'+next.name,2);
    }
    camera+= (Math.max(0,Math.min(3220-W,player.x-310))-camera)*(1-Math.exp(-8*dt));
    updateProgress();
    if(player.x>=3064 && player.ground)display('end');
  }
  // Static geometry is deterministic. Only the suspended silt and water drift with time.
  function hash(n){const value=Math.sin(n*127.1+311.7)*43758.545;return value-Math.floor(value);}
  function path(points,fill,stroke,width=1){
    ctx.beginPath();points.forEach(([x,y],i)=>i?ctx.lineTo(x,y):ctx.moveTo(x,y));
    if(fill){ctx.closePath();ctx.fillStyle=fill;ctx.fill();}if(stroke){ctx.strokeStyle=stroke;ctx.lineWidth=width;ctx.stroke();}
  }
  function line(x,y,X,Y,color,width=1){path([[x,y],[X,Y]],null,color,width);}
  function circle(x,y,r,fill,stroke,width=1){
    ctx.beginPath();ctx.arc(x,y,r,0,Math.PI*2);if(fill){ctx.fillStyle=fill;ctx.fill();}if(stroke){ctx.strokeStyle=stroke;ctx.lineWidth=width;ctx.stroke();}
  }
  function glow(x,y,r,core){
    const g=ctx.createRadialGradient(x,y,0,x,y,r);g.addColorStop(0,core);g.addColorStop(1,'transparent');ctx.fillStyle=g;ctx.fillRect(x-r,y-r,2*r,2*r);
  }
  function ring(x,y,r,color,start,end,width){
    ctx.strokeStyle=color;ctx.lineWidth=width;ctx.beginPath();ctx.arc(x,y,r,start,end);ctx.stroke();
  }
  function ruin(x,y,scale,echo) {
    ctx.save();ctx.translate(x,y);ctx.scale(scale,scale);
    const wall=echo?'#37303f':'#20434a',edge=echo?'#694258':'#447278',shade=echo?'#272638':'#15333e';
    // Alternate voussoirs are separated by narrow windows of water.
    for(let i=0;i<13;i++){
      if(i===3||i===10)continue;
      const a=Math.PI+i*Math.PI/13,b=a+Math.PI/13-.018;
      const poly=[];
      for(let j=0;j<=5;j++){const t=a+(b-a)*j/5;poly.push([Math.cos(t)*127,Math.sin(t)*127]);}
      for(let j=5;j>=0;j--){const t=a+(b-a)*j/5;poly.push([Math.cos(t)*96,Math.sin(t)*96]);}
      path(poly,wall,shade,2);
      line(poly[0][0],poly[0][1],poly[2][0],poly[2][1],edge,1.8);
    }
    for(const dir of [-1,1]){
      ctx.save();ctx.scale(dir,1);
      for(let k=0;k<6;k++){
        const off=(k%2)*3;path([[99,k*32],[128+off,k*32],[130+off,k*32+29],[96,k*32+29]],wall,shade);
        line(102,k*32+4,102,k*32+26,edge,1);
      }
      ctx.restore();
    }
    // A suspended tidal dial gives the silhouette a recognizable focal point.
    line(0,-116,0,-74,edge,2);ring(0,-33,42,edge,.15,5.95,2);
    ring(0,-33,33,wall,0,Math.PI*2,5);
    for(let i=0;i<12;i++){const a=i*Math.PI/6;line(36*Math.cos(a),-33+36*Math.sin(a),40*Math.cos(a),-33+40*Math.sin(a),edge);}
    path([[0,-70],[8,-34],[0,4],[-7,-32]],wall,edge);circle(0,-33,4,edge);
    ctx.restore();
  }
  function background(cam,echo) {
    const g=ctx.createLinearGradient(0,0,0,H);
    g.addColorStop(0,echo?'#262539':'#0b333e');g.addColorStop(.60,echo?'#4e3a50':'#38646a');g.addColorStop(1,echo?'#17192d':'#102831');
    ctx.fillStyle=g;ctx.fillRect(0,0,W,H);
    for(let i=-1;i<7;i++){
      const x=i*227-(cam*.1)%227;
      path([[x,0],[x+52,0],[x-93,345],[x-187,385]],echo?'#c398c308':'#c9eed70a');
      line(x+8,0,x-167,352,echo?'#c297b00d':'#b1e7d60e',2);
    }
    for(let i=-1;i<15;i++){
      const id=i+Math.floor(cam*.17/94),x=i*94-(cam*.17)%94,y=230+hash(id)*90,h=25+hash(id+4)*84;
      path([[x-8,H],[x,y],[x+12,y-5],[x+18,y-h],[x+29,y-h-6],[x+33,y-h-2],[x+37,y],[x+54,y+6],[x+58,H]],echo?'#2f2c40':'#274b55');
      line(x+23,y-h+6,x+19,y-4,echo?'#65506a':'#53747a');
    }
    for(let i=-1;i<4;i++){
      const id=i+Math.floor(cam*.34/510);
      ruin(i*510+328-(cam*.34)%510,268+hash(id)*22,.88+hash(id+1)*.27,echo);
    }
    for(let i=0;i<47;i++){
      const x=((hash(i+9)*W-cam*.22+time*(2+hash(i+20)*4))%W+W)%W;
      const y=((hash(i+60)*H-time*(1+hash(i)*3))%H+H)%H;
      circle(x,y,hash(i)*1.3+.45,echo?'#d4b9c24b':'#d5edce56');
    }
    // Deep ravines are readable even where there is no active stepping stone.
    const pts=[[0,H],[0,435]];
    for(let i=0;i<=26;i++)pts.push([i*40,438+Math.sin((i*40+cam*.6)*.013)*14+Math.sin((i*40+cam*.6)*.039)*9]);pts.push([W,H]);
    path(pts,echo?'#191c2b':'#142e36');
  }
  function drawSlab(o,echo,movingWall=false){
    const {left:x,right,top:y,bottom}=o,w=right-x,h=bottom-y;
    if(o.type==='echo'){
      glow(x+w/2,y+9,w*.63,'#df8ad124');
      path([[x-3,y+2],[x+13,y],[right-10,y],[right+2,y+4],[right-10,y+14],[x+w*.69,y+21],[x+w*.51,y+37],[x+w*.45,y+21],[x+8,y+16]],'#4b3656','#cb98bf',1.6);
      line(x+8,y+2,right-9,y+2,'#f6cdeb',2);
      for(let i=12;i<w-9;i+=22)path([[x+i,y+7],[x+i+5,y+12],[x+i+10,y+7]],null,'#cb9abb');
      return;
    }
    const cap=o.type==='stone'?'#b2cbae':echo?'#a1a39d':'#91aaa0';
    if(movingWall){
      ctx.fillStyle=echo?'#464354':'#3a5659';ctx.fillRect(x,y,w,h);ctx.strokeStyle=cap;ctx.lineWidth=2;ctx.strokeRect(x+1,y+1,w-2,h-2);
      for(let n=y+10;n<bottom-8;n+=24){line(x+4,n,x+w-4,n,'#789491');path([[x+w/2,n+4],[x+w/2+5,n+10],[x+w/2,n+16],[x+w/2-5,n+10]],null,'#9fac97');}
      return;
    }
    const body=ctx.createLinearGradient(0,y,0,Math.min(y+h,H+80));
    body.addColorStop(0,echo?'#474653':'#354d4e');body.addColorStop(1,echo?'#202332':'#172e34');
    ctx.fillStyle=body;ctx.fillRect(x,y,w,h);
    ctx.save();ctx.beginPath();ctx.rect(x,y,w,h);ctx.clip();
    const rows=Math.ceil(Math.min(h,210)/19);
    for(let row=0;row<rows;row++){
      const ry=y+row*19+5;line(x,ry,right,ry,'#101e295e');
      for(let j=-1;j<w/44+1;j++){
        const sx=x+j*44+(row%2)*20,offset=hash(j+row*91+x);
        line(sx,ry,sx-2+offset*4,ry+18,'#14252c88');
        if(offset>.43)line(sx+7,ry+3,sx+19+offset*10,ry+3,'#b0c1a71c',1.4);
      }
    }ctx.restore();
    ctx.fillStyle=cap;ctx.fillRect(x,y,w,3);ctx.fillStyle=echo?'#827d84':'#637e77';ctx.fillRect(x+2,y+4,w-4,3);
    if(o.type==='stone')for(let n=x+15;n<right-7;n+=27)path([[n,y+9],[n+4,y+13],[n,y+17],[n-4,y+13]],null,'#a4b898');
  }
  function coral(x,y,seed,echo) {
    const h=13+hash(seed)*19, bend=Math.sin(time*.8+seed)*2;
    for(let j=0;j<4;j++){
      const u=(j-1.5)*4,X=x+u*1.6+bend,Y=y-h*(.55+hash(seed+j)*.5);
      path([[x+u*.3,y],[x+u,y-8],[X,Y]],null,echo?'#836482':'#456c65',2);
      line(X,Y,X+3,Y-5,echo?'#a7869c':'#7f9d81',1);
    }
  }
  function sign(x,y,txt,echo){
    const color=echo?'#ddbbcf':'#d3debb';
    line(x,y,x,y-49,'#6d827b',3);line(x-4,y-1,x+6,y-1,'#7a8d82',2);
    ctx.font='12px "PingFang SC", sans-serif';ctx.textAlign='center';const w=ctx.measureText(txt).width+17;
    ctx.fillStyle=echo?'#292334':'#1a363b';ctx.fillRect(x-w/2,y-53,w,23);
    ctx.strokeStyle=echo?'#967489':'#798d83';ctx.lineWidth=1;ctx.strokeRect(x-w/2,y-53,w,23);
    ctx.fillStyle=color;ctx.fillText(txt,x,y-37);
  }
  function beacon(a,lit){
    const x=a.x-23,y=a.y;
    path([[x-5,y],[x-3,y-35],[x+3,y-35],[x+7,y]],'#2c4547','#839990',1.4);
    path([[x,y-51],[x+7,y-42],[x,y-32],[x-7,y-42]],'#324f51',lit?'#d0dba9':'#8aa7a5',2);
    circle(x,y-42,2.8,lit?'#e2f0af':'#829e9b');if(lit)glow(x,y-42,20,'#e0ea9d38');
  }
  function hatch(y){
    const x=3100;
    path([[x-46,y],[x-46,y-62],[x-34,y-85],[x+25,y-85],[x+43,y-65],[x+43,y]],'#283e44','#879f94',3);
    path([[x-32,y],[x-32,y-59],[x-24,y-71],[x+18,y-71],[x+29,y-56],[x+29,y]],'#142d34','#576f6c',2);
    circle(x-2,y-44,20,'#1e4448','#889e8c',3);circle(x-2,y-44,12,null,'#678b7b',1.5);
    for(let i=0;i<6;i++){const a=i*Math.PI/3;line(x-2+6*Math.cos(a),y-44+6*Math.sin(a),x-2+17*Math.cos(a),y-44+17*Math.sin(a),'#b0bf9d',2);}
    ctx.fillStyle='#d8e6a5';ctx.fillRect(x-12,y-81,21,3);glow(x,y-80,30,'#d4ea8930');
  }
  function diver(){
    const p=player,x=p.x+p.w/2,y=p.y+p.h;
    ctx.save();ctx.translate(x,y);ctx.scale(p.facing,1);
    const stride=mode==='play'&&p.vx&&p.ground?Math.sin(time*17)*3:0;
    path([[-4,-11],[-6+stride,-3],[-8+stride,-1]],null,'#9da68b',4);
    path([[3,-10],[5-stride,-3],[8-stride,-1]],null,'#bcb898',4);
    path([[-6,-19],[-4,-10],[3,-7],[6,-18]],'#c2965f','#3b4140',1.4);
    ctx.fillStyle='#586968';ctx.fillRect(-9,-21,4,12);line(-8,-19,-8,-12,'#c5b990');
    circle(0,-23,7.3,'#bf9462','#39484a',2);circle(2,-23,4.8,'#284c54','#edc78a',1.5);
    ctx.fillStyle='#b4e3cf';ctx.fillRect(2,-25,3,2);
    path([[4,-15],[9,-12],[13,-15]],null,'#dab57d',2.6);circle(14,-15,2,'#d6e4b7');glow(15,-15,19,'#d4eab82c');
    path([[14,-15],[75,-35],[75,4]],'#d9edbc09');
    if(landing>0)ring(0,0,5+(.18-landing)*67,'#aed2ac80',0,Math.PI,1);
    ctx.restore();
  }
  function paint(){
    const echo=phase==='echo',cam=mode==='title'?Math.max(0,camera+50):camera;
    background(cam,echo);ctx.save();ctx.translate(-Math.round(cam),0);
    for(const o of chunks){
      if(o.right<cam-12||o.left>cam+W+12||!active(o))continue;
      drawSlab(o,echo);
      if(o.type==='rock')for(let j=o.left+56;j<o.right-5;j+=84)coral(j,o.top,j,echo);
    }
    for(const o of bulkheads)if(active(o) && o.right>=cam && o.left<cam+W)drawSlab(o,echo,true);
    for(const [x,y,label] of signs)if(x>cam-65 && x<cam+W+65)sign(x,y,label,echo);
    for(const [i,a] of anchors.entries())if(a.x>cam-30 && a.x<cam+W+30)beacon(a,i<=checkpoint);
    if(cam+W>2360)for(let x=2387;x<2589;x+=10){
      if(echo){const h=8+hash(x)*13;path([[x-4,311],[x+2,311-h*.72],[x-2,311-h],[x+5,311-h*.8],[x+5,311]],'#a45b83','#e299be');}
      else line(x-2,309,x+3,309,'#738882',1);
    }
    if(cam+W>3000)hatch(307);diver();ctx.restore();
    if(mode==='play' && wave>0){
      ctx.save();ctx.globalAlpha=wave/.5*.65;
      const cx=player.x-cam+9,cy=player.y+14,r=12+(.5-wave)*1560;
      ring(cx,cy,r,echo?'#e3a3dc':'#c9e7cb',0,Math.PI*2,3);ring(cx,cy,r*.91,echo?'#e3a3dc':'#c9e7cb',0,Math.PI*2,1);ctx.restore();
    }
    if(respawnGlow>0){ctx.fillStyle='rgba(10,26,30,'+respawnGlow+')';ctx.fillRect(0,0,W,H);}
    const fog=ctx.createLinearGradient(0,H-42,0,H);fog.addColorStop(0,'transparent');fog.addColorStop(1,'#0617205c');ctx.fillStyle=fog;ctx.fillRect(0,H-42,W,42);
  }
  reset();display('title');
  let last=0,accumulator=0;
  function frame(stamp){
    accumulator+=Math.min(.05,(stamp-last)/1000);last=stamp;
    while(accumulator>=1/120){step(1/120);accumulator-=1/120;}
    paint();requestAnimationFrame(frame);
  }
  requestAnimationFrame(frame);
})();
