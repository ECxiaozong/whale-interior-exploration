'use strict';
(() => {
  const world = document.querySelector('#world');
  const ctx = world.getContext('2d');
  const layer = document.querySelector('#layer');
  const status = document.querySelector('#status');
  const soundButton = document.querySelector('#sound');
  const names = ['钩月', '双潮', '尖塔', '空环'];
  const hue = { ink:'#d8e4d8', gold:'#e6bf81', teal:'#8bd4c5', stone:'#294244' };
  const keys = new Set();
  const plates = [
    { source:[4,3], paths:[
      {id:1, via:[[4,1]]}, {id:2, via:[[7,3],[7,2]]}, {id:0, via:[[2,3],[2,5],[0,5]]}
    ]},
    { source:[4,3], paths:[
      {id:2, via:[[3,3],[3,4]]}, {id:0, via:[[4,5],[7,5]]}, {id:3, via:[[7,3],[7,1],[4,1]]}
    ], broken:{id:1,from:[1,2],via:[[1,1]]}},
    { source:[5,3], paths:[
      {id:1, via:[[7,3],[7,4]]}, {id:3, via:[[5,5],[2,5]]}, {id:2, via:[[2,3],[2,1],[5,1]]}
    ], broken:{id:0,from:[8,2],via:[[8,1]]}}
  ];
  function trace(start, via) {
    const points = [start];
    let [x,y] = start;
    for (const [tx,ty] of via) {
      while (x !== tx || y !== ty) { x += Math.sign(tx-x); y += Math.sign(ty-y); points.push([x,y]); }
    }
    return points;
  }
  const arrivals = plate => [...plate.paths].sort((a,b) => trace(plate.source,a.via).length - trace(plate.source,b.via).length).map(p=>p.id);
  const answer = plates.slice(1).flatMap(arrivals);
  const terminals = names.map((name,id)=>({x:284+id*132,y:256,kind:'bell',name,id,solid:true}));
  const murals = [{x:481,y:143,kind:'mural',name:'回声壁画'},{x:481,y:143,kind:'plate',name:'双联刻盘'}];
  let room=0, mode='intro', opened=false, sequence=[], now=0, overlayTime=0, sound=false, audio;
  let player={x:442,y:294,face:-Math.PI/2,steps:0};
  let note='', noteUntil=0, failedUntil=0, destination=null;
  function circle(g,x,y,r,fill,stroke,width=1) {
    g.beginPath(); g.arc(x,y,r,0,Math.PI*2);
    if(fill){g.fillStyle=fill;g.fill()} if(stroke){g.strokeStyle=stroke;g.lineWidth=width;g.stroke()}
  }
  function line(g,points,color,width=1){
    g.beginPath();points.forEach(([x,y],i)=>i?g.lineTo(x,y):g.moveTo(x,y));
    g.lineWidth=width;g.strokeStyle=color;g.stroke();
  }
  function rect(g,x,y,w,h,fill,stroke){if(fill){g.fillStyle=fill;g.fillRect(x,y,w,h)}if(stroke){g.strokeStyle=stroke;g.lineWidth=1;g.strokeRect(x,y,w,h)}}
  function label(g,text,x,y,size,color,align='center',mono=false) {
    g.fillStyle=color; g.font=size+'px '+(mono?'ui-monospace,monospace':'"PingFang SC","Microsoft YaHei",sans-serif');
    g.textAlign=align;g.textBaseline='middle';g.fillText(text,x,y);
  }
  function glyph(g,id,x,y,r,color){
    g.save();g.translate(x,y);g.scale(r/12,r/12);g.lineCap='round';g.lineJoin='round';g.strokeStyle=color;g.lineWidth=2.1;
    g.beginPath();
    if(id===0){g.moveTo(4,-10);g.bezierCurveTo(-13,-6,-10,14,8,8);g.bezierCurveTo(-1,7,-2,-2,4,-10)}
    if(id===1){for(const yy of [-4,4]){g.moveTo(-10,yy);g.bezierCurveTo(-4,yy-7,3,yy+7,10,yy)}}
    if(id===2){g.moveTo(-9,8);g.lineTo(0,-10);g.lineTo(9,8);g.lineTo(-9,8);g.moveTo(0,-2);g.lineTo(0,5)}
    if(id===3){g.arc(0,0,9,0,2*Math.PI);g.moveTo(3,0);g.arc(0,0,3,0,2*Math.PI)}
    g.stroke();g.restore();
  }
  function etching(g,cx,cy,s,color) {
    // Engraved nautilus. Ribs join consecutive turns of the same spiral.
    const pt=a=>[cx+Math.cos(a)*s*Math.exp(.143*a),cy+Math.sin(a)*s*.82*Math.exp(.143*a)];
    const points=[];for(let a=-11;a<12;a+=.1) points.push(pt(a));line(g,points,color,1.35);
    for(let a=-.5;a<12;a+=.35){const [x,y]=pt(a),[u,v]=pt(a-2*Math.PI);line(g,[[u,v],[(u+x)/2-2,(v+y)/2+1],[x,y]],color,.8)}
  }
  function diagram(g,plate,ox,oy,step,progress=-1){
    const pos=([x,y])=>[ox+x*step,oy+y*step];
    const route=(start,path,detached)=>{
      const pts=trace(start,path.via), xy=pts.map(pos);
      line(g,xy,'#826f52',4);line(g,xy,'#d1b98a',1.25);
      for(const [x,y] of xy.slice(1,-1))circle(g,x,y,2.4,'#0f2c2d','#c2ac84');
      if(!detached && progress>=0){
        const i=Math.min(Math.floor(progress),xy.length-1), next=Math.min(i+1,xy.length-1);
        const f=progress-i, end=[xy[i][0]+(xy[next][0]-xy[i][0])*f,xy[i][1]+(xy[next][1]-xy[i][1])*f];
        line(g,[...xy.slice(0,i+1),end],hue.teal,3);circle(g,...end,4,hue.teal);
      }
      const end=xy.at(-1), lit=!detached && progress>=pts.length-1;
      circle(g,...end,step*.46,lit?'#305d55':'#153433',lit?hue.teal:'#9c906d',1.5);
      glyph(g,path.id,...end,step*.31,lit?'#d1fff0':hue.gold);
    };
    plate.paths.forEach(path=>route(plate.source,path,false));if(plate.broken)route(plate.broken.from,plate.broken,true);
    const [sx,sy]=pos(plate.source);circle(g,sx,sy,step*.31,'#173737',hue.teal,1.5);
    circle(g,sx,sy,step*.12,hue.teal);
    if(progress>=0)circle(g,sx,sy,step*(.32+(progress%1)*.18),null,'#548c7b');
  }
  function panel(code,title,body,actions,wide=false){
    keys.clear();destination=null;
    layer.innerHTML='<div class="sheet'+(wide?' wide':'')+'"><div class="mono">'+code+'</div><h2 id="dialogTitle">'+title+'</h2>'+body+'<div class="sheet-actions"></div></div>';
    const buttons=layer.querySelector('.sheet-actions');
    actions.forEach(([text,fn],i)=>{const b=document.createElement('button');b.textContent=text;if(!i)b.className='primary';b.onclick=fn;buttons.append(b)});
    layer.hidden=false; buttons.firstChild?.focus({preventScroll:true});
  }
  function closePanel(){mode='play';layer.hidden=true;keys.clear();destination=null;document.activeElement?.blur()}
  function intro(){
    mode='intro';panel('ECHO ARCHIVE  /  II','听潮廊','<p>潜水钟停在了一座沉没的声学遗址。廊内的壁画还在振动，隔壁的石门却沉默了很久。</p><p>方向键移动，靠近刻物按 E 调查。也可以点地面行走，点刻物调查。</p>',[['进入遗址',closePanel]]);
  }
  function clue(){
    mode=room===0?'mural':'plate';overlayTime=0;
    const first=room===0;
    panel(first?'ACOUSTIC FRESCO':'DUPLEX SCORE',first?'回声壁画':'双联刻盘',
      '<p>'+(first?'壁心敲下一记轻响。沿刻槽观察，各枚纹章何时亮起。':'两段刻谱由左至右排列。门上的六个凹痕分为两组。')+'</p><canvas id="diagram" width="720" height="195" aria-label="'+(first?'刻槽中传播的光点和依次亮起的纹章':'两枚刻盘上从声源出发的刻槽和四种纹章')+'"></canvas>',
      first?[['收起壁画',closePanel],['重新播放',()=>{overlayTime=0}]]:[['收起刻盘',closePanel]],true);
  }
  function drawClue(){
    const g=layer.querySelector('canvas').getContext('2d');rect(g,0,0,720,195,'#0c2326','#48605b');
    if(mode==='mural'){
      const progress=Math.max(0,(overlayTime%6.4-.65)*1.65);
      diagram(g,plates[0],126,6,32,progress);
      label(g,'余振',522,43,13,hue.teal);
      arrivals(plates[0]).forEach((id,i)=>{const x=475+i*46;circle(g,x,94,18,'#122c2e','#53665b');if(progress>=[2,4,6][i])glyph(g,id,x,94,11,hue.gold)});
      label(g,'循环演示',522,148,11,'#91a8a0');
    }else{
      line(g,[[360,10],[360,185]],'#36504c');
      plates.slice(1).forEach((plate,i)=>{const x=i*360;label(g,i===0?'Ⅰ  前刻':'Ⅱ  后刻',x+30,19,13,hue.teal,'left');diagram(g,plate,x+78,12,30)});
    }
  }
  function pause(){
    if(mode==='pause'){closePanel();return}if(mode!=='play')return;
    mode='pause';panel('DIVE SUSPENDED','潜水暂停','<p>方向键或 WASD 移动，E 查看或敲击。R 清除正在输入的回声，Esc 返回。</p>',[['继续探索',closePanel]]);
  }
  function reset(){room=0;opened=false;sequence=[];failedUntil=0;note='';player={x:442,y:294,face:-Math.PI/2,steps:0};roomInfo();closePanel()}
  function finish(){mode='end';panel('ARCHIVE  /  RESONANCE RECORDED','石门另一侧','<p>门后空无一物。你停下脚步，岩壁深处却把刚才的六声又敲了一遍。</p>',[['重新潜入',reset],['返回实验台',()=>{location.href='../index.html'}]])}
  function say(str,seconds=2.5){note=str;noteUntil=now+seconds}
  function beep(freq,duration=.18){
    if(!sound||!audio)return;
    const osc=audio.createOscillator(), gain=audio.createGain();osc.type='sine';osc.frequency.value=freq;
    gain.gain.setValueAtTime(.001,audio.currentTime);gain.gain.exponentialRampToValueAtTime(.085,audio.currentTime+.025);gain.gain.exponentialRampToValueAtTime(.001,audio.currentTime+duration);
    osc.connect(gain);gain.connect(audio.destination);osc.start();osc.stop(audio.currentTime+duration);
  }
  function interact(obj){
    if(!obj)return;
    if(obj.kind==='mural'||obj.kind==='plate'){clue();return}
    if(opened){say('门闩已松开，东侧通道正在进水。');return}
    if(failedUntil>now)return;
    sequence.push(obj.id);beep([164.8,220,277.2,329.6][obj.id]);
    if(sequence.length<6){say('敲击「'+obj.name+'」。',.7);return}
    if(sequence.every((id,i)=>id===answer[i])){opened=true;say('六声合鸣，东侧石门已经开启。',6);beep(415,.9)}
    else{failedUntil=now+1.4;say('余振彼此抵消。六个凹痕随之熄灭，可以重新敲击。',3.8);beep(95,.6)}
  }
  function objects(){return room===0?[murals[0]]:[murals[1],...terminals]}
  function near(){return objects().map(o=>[o,Math.hypot(o.x-player.x,o.y-player.y)]).filter(a=>a[1]<67).sort((a,b)=>a[1]-b[1])[0]?.[0]}
  function roomInfo(){document.querySelector('#roomName').textContent=room===0?'听潮廊':'共鸣室'}
  function changeRoom(next){room=next;player.x=room===1?142:810;player.y=230;destination=null;note='';roomInfo()}
  function clearInput(){if(mode!=='play'||opened)return;sequence=[];failedUntil=0;say('六个凹痕已清空。')}
  function canStand(x,y){
    if(y<121||y>361||x<94||x>866)return false;
    if((x<141||x>819)&&(y<198||y>262))return false;
    if(room===1&&terminals.some(t=>Math.hypot(x-t.x,y-t.y)<23))return false;
    return true;
  }
  function tick(dt){
    let dx=Number(keys.has('KeyD')||keys.has('ArrowRight'))-Number(keys.has('KeyA')||keys.has('ArrowLeft'));
    let dy=Number(keys.has('KeyS')||keys.has('ArrowDown'))-Number(keys.has('KeyW')||keys.has('ArrowUp'));
    if(dx||dy)destination=null;
    else if(destination){
      dx=destination.x-player.x;dy=destination.y-player.y;
      if(destination.object && Math.hypot(destination.object.x-player.x,destination.object.y-player.y)<57){const o=destination.object;destination=null;interact(o);return}
      if(Math.hypot(dx,dy)<4){destination=null;dx=dy=0}
      // Route around a plinth when tapping through its center.
      if(room===1 && destination && Math.abs(dx)>35 && terminals.some(t=>Math.abs(t.x-player.x)<48 && (t.x-player.x)*dx>0 && Math.abs(t.y-player.y)<30)){dy=player.y<256?-80:80;dx=0}
    }
    const mag=Math.hypot(dx,dy);
    if(mag){const delta=dt*190;dx=dx/mag*delta;dy=dy/mag*delta;
      player.face=Math.atan2(dy,dx);const {x,y}=player;
      if(canStand(x+dx,y))player.x+=dx;if(canStand(player.x,y+dy))player.y+=dy;
      player.steps+=Math.hypot(player.x-x,player.y-y);
    }
    if(room===0&&player.x>848)changeRoom(1);
    else if(room===1&&player.x<111)changeRoom(0);
    else if(room===1&&player.x>848){if(opened)finish();else{player.x=842;destination=null;say('石门紧闭。门楣上有六个凹痕。')}}
    if(failedUntil&&now>failedUntil){failedUntil=0;sequence=[]}
  }
  const backgrounds = [0,1].map(r=>{
    const buf=document.createElement('canvas');buf.width=960;buf.height=460;const g=buf.getContext('2d');
    let seed=3197+r;function random(){seed=seed*16807%2147483647;return seed/2147483647}
    rect(g,0,0,960,460,'#0a2026');
    for(let j=0;j<34;j++){
      const path=[];for(let x=-30;x<1000;x+=8)path.push([x,j*15+11*Math.sin(x*.016+j*.29)+14*Math.cos(x*.007-j*.29)]);
      line(g,path,j%4===0?'#254548':'#173439',.7);
    }
    for(let i=0;i<390;i++){const x=random()*960,y=random()*460;rect(g,x,y,random()*2+.5,1,'#43615d77')}
    const outline=[[119,110],[154,75],[806,75],[841,110],[841,187],[884,187],[884,273],[841,273],[841,355],[806,390],[154,390],[119,355],[119,273],[76,273],[76,187],[119,187]];
    const poly=(coords,fill,stroke,width=1)=>{
      g.beginPath();coords.forEach(([x,y],i)=>i?g.lineTo(x,y):g.moveTo(x,y));g.closePath();g.fillStyle=fill;g.fill();g.lineWidth=width;g.strokeStyle=stroke;g.stroke();
    };
    poly(outline.map(([x,y])=>[x,y+9]),'#07171b','#0d262a',8);poly(outline,'#284345','#5c7165',2.5);
    g.save();g.clip();
    const floor=g.createLinearGradient(0,72,0,391);floor.addColorStop(0,'#345052');floor.addColorStop(.65,'#2a4447');floor.addColorStop(1,'#223e43');rect(g,0,0,960,460,floor);
    for(let j=0;j<9;j++){const yy=87+j*40;line(g,[[70,yy],[890,yy]],'#20383c',1.8);line(g,[[70,yy+2],[890,yy+2]],'#3b5453',.8);
      for(let x=80+(j%2)*32;x<905;x+=68)line(g,[[x,yy],[x,yy+40]],'#223c3f',1.25)}
    for(let i=0;i<6000;i++){const x=random()*960,y=random()*460;rect(g,x,y,random()*2.5+.4,.9,random()>.5?'#71857a22':'#081c2450')}
    for(let i=0;i<44;i++){
      const x=140+random()*680,y=86+random()*300;line(g,[[x,y],[x+5,y+2],[x+7,y-1],[x+13,y+2]],'#162f34',1);
    }
    // The continuous brass bus and radial grooves distinguish the two rooms.
    for(const off of [0,5]){rect(g,162+off,109+off,636-off*2,245-off*2,null,off?'#455e5a':'#718074')}
    if(r===0){
      for(const xx of [242,718]){
        circle(g,xx,256,57,'#294548','#536b65',2);circle(g,xx,256,51,null,'#536b65');
        etching(g,xx-3,257,8,'#71827a');for(let a=0;a<4;a++)circle(g,xx+Math.cos(a*Math.PI*.5+.78)*53,256+Math.sin(a*Math.PI*.5+.78)*53,2,'#9e9d7a');
      }
    }else{
      for(const t of terminals){line(g,[[t.x,256],[t.x,329],[801,329]],'#648075',3);line(g,[[t.x,256],[t.x,329],[801,329]],'#294745',1)}
    }
    for(const xx of [136,818])for(const yy of [113,350]){
      rect(g,xx-9,yy-13,18,26,'#1c3337','#7b8170');
      for(let i=0;i<3;i++)line(g,[[xx-7,yy-8+i*7],[xx+8,yy-8+i*7]],'#405850',2);
    }
    for(let x=154;x<=805;x+=52){rect(g,x,75,48,17,'#405650','#667364');rect(g,x+2,90,46,4,'#182e32');circle(g,x+7,80,1.3,'#9c9f84')}
    for(let x=157;x<805;x+=72){rect(g,x,367,65,23,'#334c49','#5d6c5e');for(let z=8;z<61;z+=7)line(g,[[x+z,371],[x+z-3,384]],'#223b3c',2)}
    g.restore();
    for(const x of [82,842]){
      rect(g,x,188,35,84,'#172e33','#687e70');for(let i=0;i<10;i++)line(g,[[x+3,193+i*8],[x+31,193+i*8]],'#415958',1.1);
    }
    if(r===0){rect(g,80,188,11,84,'#435857','#7e8571');for(let i=0;i<7;i++)rect(g,83,196+i*11,5,3,'#233d40')}
    const mx=481,my=135;
    rect(g,mx-82,my-33,164,60,'#21383b','#7b8673');rect(g,mx-78,my-29,156,50,'#172e31','#516d63');
    for(const px of [-72,72])for(const py of [-23,14])circle(g,mx+px,my+py,2,'#b0a584');
    if(r===0){for(let i=0;i<3;i++)glyph(g,[1,2,0][i],mx-37+i*37,my-2,10,'#c1b68e');line(g,[[mx-52,my+11],[mx+52,my+11]],'#6c806f')}
    else{for(const [i,offset] of [[0,-38],[1,38]]){diagram(g,plates[i+1],mx+offset-22,my-19,6);}}
    label(g,r===0?'回声壁画':'双联刻盘',mx,178,13,hue.ink);
    line(g,[[26,28],[47,28]],hue.teal,1);line(g,[[26,28],[26,45]],hue.teal,1);
    label(g,r===0?'A  /  LISTENING GALLERY':'B  /  RESONANCE CHAMBER',54,29,11,'#a8c3b7','left',true);
    label(g,'N',915,40,10,'#b2c5b6','center',true);line(g,[[915,49],[915,72]],'#748e81');line(g,[[910,56],[915,49],[920,56]],'#a3b7a7');
    label(g,r===0?'共鸣室 →':'石门 →',824,297,12,hue.ink);if(r===1)label(g,'← 听潮廊',135,297,12,hue.ink);
    return buf;
  });
  function drawTerminal(t){
    const active=near()===t;circle(ctx,t.x,t.y+4,25,'#172d31');
    circle(ctx,t.x,t.y,23,'#3b504a',active?hue.gold:'#7d8774',2);
    circle(ctx,t.x,t.y,17,'#213c3c','#9f9b7c',1);glyph(ctx,t.id,t.x,t.y,11,active?'#fff0b8':hue.gold);
    label(ctx,t.name,t.x,t.y+40,12,hue.ink);
  }
  function drawPlayer(){
    const {x,y,face,steps}=player;
    ctx.save();ctx.translate(x,y);ctx.rotate(face);
    const glow=ctx.createRadialGradient(2,0,0,2,0,66);glow.addColorStop(0,'#e8e2a347');glow.addColorStop(1,'#e8e2a300');
    ctx.beginPath();ctx.moveTo(0,0);ctx.arc(0,0,65,-.38,.38);ctx.closePath();ctx.fillStyle=glow;ctx.fill();
    const stride=Math.sin(steps*.12)*2;
    for(const d of [-1,1]){line(ctx,[[-3,5*d],[-11+d*stride,6*d]],'#0f2025',5);circle(ctx,-2,7*d,3,'#a29671')}
    circle(ctx,0,0,8,'#aa956b','#192a2c',2);circle(ctx,2,0,6,'#ddd5ae','#887857',1.2);
    line(ctx,[[4,-4],[7,-3],[7,3],[4,4]],'#486468',2.5);circle(ctx,8,0,1.6,'#fff8d7');ctx.restore();
    if(steps<2){label(ctx,'你',x,y+21,11,'#f3e8ca')}
  }
  function drawSequence(){
    const top=413,start=387;label(ctx,'门楣',start-46,top+8,12,hue.teal);
    for(let i=0;i<6;i++){
      const x=start+i*32+(i>=3?18:0);rect(ctx,x,top-3,25,24,'#153033',failedUntil>now?'#b17065':opened?hue.teal:'#6b7870');
      if(sequence[i]!==undefined)glyph(ctx,sequence[i],x+12.5,top+9,8,hue.gold);
    }
    label(ctx,'Ⅰ',start+44,top-11,10,'#9aab9b','center',true);label(ctx,'Ⅱ',start+157,top-11,10,'#9aab9b','center',true);
  }
  function render(){
    ctx.drawImage(backgrounds[room],0,0);
    if(room===1){
      terminals.forEach(drawTerminal);drawSequence();
      if(!opened){
        for(let i=0;i<4;i++){rect(ctx,849+i*5,188,4,84,'#706f60','#2c403c');}
      }else{
        rect(ctx,848,188,16,84,'#0e2e2d');for(let j=0;j<4;j++)line(ctx,[[846+j*5,214],[846+j*5,245]],'#51887b',1);
      }
    }else{
      const f=(now*.6)%3;
      for(let i=0;i<3;i++)circle(ctx,444+i*37,134,15,null,'rgba(142,218,186,'+ Math.max(0,.4-Math.abs(i-f)*.48)+')');
      label(ctx,'A — B',480,425,11,'#9aafa3','center',true);
    }
    for(let i=0;i<27;i++){const x=(i*71.3+now*(1+i%2))%960,y=(i*97.7-now*(1+i%3)+6900)%460;circle(ctx,x,y,i%3===0?1.5:.75,'#b0cfb63b')}
    drawPlayer();
    const obj=near();
    if(obj&&mode==='play'){const txt=obj.kind==='bell'?'E  敲击':'E  调查';const y=obj.kind==='bell'?obj.y-41:obj.y-49;
      rect(ctx,obj.x-30,y-10,60,20,'#0e2629','#8da294');label(ctx,txt,obj.x,y,11,hue.ink)}
    const message=mode==='end'?'勘察结束。':note&&now<noteUntil?note:room===0?'北壁有一幅仍在振动的壁画。东侧通往共鸣室。':opened?'东侧石门已开。':'北壁悬着两枚刻盘。敲击石座可以让门楣共鸣。';
    if(status.textContent!==message)status.textContent=message;
    document.querySelector('.lamp').classList.toggle('warn',failedUntil>now);
  }
  soundButton.onclick=()=>{
    sound=!sound;
    if(sound){try{audio??=new (window.AudioContext||window.webkitAudioContext)();audio.resume().catch(()=>{});beep(220)}catch{sound=false}}
    soundButton.textContent=sound?'声音开':'声音关';soundButton.setAttribute('aria-pressed',String(sound));
  };
  document.querySelector('#pause').onclick=pause;
  window.addEventListener('keydown',e=>{
    const key=e.code;
    if(key.startsWith('Arrow')||key==='Space')e.preventDefault();
    if(e.repeat)return;
    if(key==='Escape'){if(mode==='mural'||mode==='plate')closePanel();else pause();return}
    if(key==='KeyE'&&(mode==='mural'||mode==='plate')){closePanel();return}
    if(mode!=='play')return;
    if(key==='KeyE'){interact(near());return}if(key==='KeyR'){clearInput();return}
    keys.add(key);
  });
  window.addEventListener('keyup',e=>keys.delete(e.code));
  window.addEventListener('blur',()=>{keys.clear();destination=null});
  world.addEventListener('pointerdown',e=>{
    if(mode!=='play')return;
    const r=world.getBoundingClientRect(),x=(e.clientX-r.left)*960/r.width,y=(e.clientY-r.top)*460/r.height;
    const obj=objects().find(o=>Math.hypot(o.x-x,o.y-y)<(o.kind==='bell'?30:67));
    if(obj&&Math.hypot(obj.x-player.x,obj.y-player.y)<67){interact(obj);return}
    if(obj)destination={x:obj.x,y:obj.y,object:obj};else if(canStand(x,y))destination={x,y};
  });
  let last=performance.now();function frame(timestamp){
    const dt=Math.min(.05,(timestamp-last)/1000);last=timestamp;
    if(mode==='play'){now+=dt;tick(dt)}
    render();
    if(mode==='mural'||mode==='plate'){overlayTime+=dt;drawClue()}
    requestAnimationFrame(frame);
  }
  intro();requestAnimationFrame(frame);
})();
