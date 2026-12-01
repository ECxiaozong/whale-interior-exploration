(() => {
  const $=id=>document.getElementById(id);
  const canvas=$("scene"), pane=$("pane");
  const player={x:452,y:370,moving:false,face:{x:0,y:-1}};
  const state={p:player,room:"watch",playing:false,exposed:false,negative:false,unlocked:false,disturb:0,modal:""};
  const held=new Set();
  let route=[],pending=null,near=null,last=0,soundOn=true,audio,volume,drone,orientation=[0,0];
  const directions=["选择方位","北 ↑","东北 ↗","东 →","东南 ↘","南 ↓","西南 ↙","西 ←","西北 ↖"];
  const station={
    chart:{name:"洄游图",marker:[300,99],stand:[300,137],hit:[239,21,123,89],
      before:"三尾银鱼穿过等深线。褪色的尾鳍落在左上角，尖吻朝着右下方。",after:"三尾鱼还在原来的水纹里。眼睛移到了原本长着尾鳍的那一头。"},
    dial:{name:"流向表",marker:[636,107],stand:[636,136],hit:[596,20,80,95],
      before:"刻度零点朝上。黄铜指针在右下方停住，表壳里只有干燥的灰尘。",after:"表盘里多了一圈湿润的眼睑。它裹着指针，一同偏向另一端。"},
    chair:{name:"转椅",marker:[274,300],stand:[274,314],hit:[238,227,75,78],
      before:"椅背的铜皮被汗水磨亮。坐下时，右前方的地漏正好落进视线。",after:"皮革依旧凹陷，椅背却挪到了扶手的另一头。地上没有拖动的痕迹。"},
    lamp:{name:"检查灯",marker:[695,283],stand:[695,304],hit:[657,216,75,72],
      before:"灯罩倾向右下方。玻璃后面，灯丝发出一线温暖的光。",after:"光带折回左上方。把手伸到亮处，掌心感觉不到温度。"},
    desk:{name:"方位复写台",marker:[473,289],stand:[473,306],hit:[394,201,157,95]},
    vaultDoor:{name:"标本室舱门",marker:[873,237],stand:[851,237],hit:[853,175,75,120]},
    watchDoor:{name:"返回值班室",marker:[87,237],stand:[106,237],hit:[29,175,78,120]},
    relic:{name:"隔离罩",marker:[480,280],stand:[480,302],hit:[427,161,104,123]},
    seam:{name:"墙后的夹层",marker:[143,113],stand:[143,138],hit:[103,30,80,95]}
  };
  const solids={
    watch:[[250,250,48,40],[397,221,153,49],[679,237,33,41]],
    vault:[[191,167,89,211],[679,167,88,211],[439,219,81,48]]
  };
  function sites(){
    return (state.room==="watch"?["chart","dial","chair","lamp","desk","vaultDoor",...(state.unlocked?["seam"]:[])]:["relic","watchDoor"]).map(k=>station[k]);
  }
  function inside(x,y){
    return x>=72&&x<=886&&y>=123&&y<=447&&!solids[state.room].some(([sx,sy,w,h])=>x>sx-5&&x<sx+w+5&&y>sy-3&&y<sy+h+3);
  }
  function nearest(){
    let best=null,distance=47;
    for(const item of sites()){
      const d=Math.hypot(player.x-item.stand[0],player.y-item.stand[1]);
      if(d<distance){best=item;distance=d}
    }
    return best;
  }
  function cancelPath(){route=[];pending=null}
  function resetMovement(){held.clear();cancelPath();player.moving=false}
  // Build a small walkable grid on demand so a click behind furniture routes around it.
  function navigate(x,y,item){
    cancelPath();if(!inside(x,y))return;
    const step=12,id=(i,j)=>i+68*j;
    const nodes=new Map();
    for(let j=0;j<28;j++)for(let i=0;i<68;i++){const px=74+i*step,py=124+j*step;if(inside(px,py))nodes.set(id(i,j),[px,py])}
    function closest(px,py){let best,dist=Infinity;for(const [k,[gx,gy]] of nodes){const d=(gx-px)**2+(gy-py)**2;if(d<dist){dist=d;best=k}}return best}
    const start=closest(player.x,player.y),end=closest(x,y),q=[start],prev=new Map([[start,null]]);
    for(let n=0;n<q.length&&!prev.has(end);n++)for(const move of [-68,68,-1,1]){
      const a=q[n],b=a+move;if(!nodes.has(b)||prev.has(b))continue;
      const [ax,ay]=nodes.get(a),[bx,by]=nodes.get(b);if(Math.hypot(ax-bx,ay-by)>step+1)continue;
      prev.set(b,a);q.push(b);
    }
    if(!prev.has(end))return;
    const reverse=[];
    for(let k=end;k!==null;k=prev.get(k))reverse.push(nodes.get(k));
    route=reverse.reverse();route.push([x,y]);pending=item;
  }
  function stopAudio(){if(volume&&audio)volume.gain.setTargetAtTime(0,audio.currentTime,.15)}
  function sound(){
    if(!soundOn||!state.playing||document.hidden){stopAudio();return}
    const Audio=window.AudioContext||window.webkitAudioContext;if(!Audio)return;
    try{
      if(!audio){
        audio=new Audio();volume=audio.createGain();volume.gain.value=0;volume.connect(audio.destination);
        drone=audio.createOscillator();drone.type="sine";drone.frequency.value=51;drone.connect(volume);drone.start();
        const filter=audio.createBiquadFilter();filter.type="lowpass";filter.frequency.value=220;
        const gain=audio.createGain();gain.gain.value=.42;
        const src=audio.createBufferSource(),buf=audio.createBuffer(1,audio.sampleRate*2,audio.sampleRate),data=buf.getChannelData(0);
        for(let i=0;i<data.length;i++)data[i]=Math.random()*.4-.2;
        src.buffer=buf;src.loop=true;src.connect(filter);filter.connect(gain);gain.connect(volume);src.start();
      }
      if(audio.state==="suspended")audio.resume().catch(()=>{});
      drone.frequency.setTargetAtTime(state.exposed?43:51,audio.currentTime,.7);
      volume.gain.setTargetAtTime(state.modal==="pause"||state.modal==="end"?0:.045,audio.currentTime,.5);
    }catch{/* Audio is optional on devices without a playable output. */}
  }
  function ping(f=180,delay=0){
    if(!soundOn||!audio||audio.state!=="running")return;
    const t=audio.currentTime+delay,a=audio.createOscillator(),g=audio.createGain();a.frequency.setValueAtTime(f,t);a.frequency.exponentialRampToValueAtTime(f*.77,t+.65);g.gain.setValueAtTime(.00001,t);g.gain.exponentialRampToValueAtTime(.031,t+.045);g.gain.exponentialRampToValueAtTime(.00001,t+.9);a.connect(g);g.connect(audio.destination);a.start(t);a.stop(t+1)
  }
  function controls(){
    near=nearest();$("room").textContent=state.room==="watch"?"值班室":"标本室";
    $("compare").hidden=!(state.playing&&state.exposed&&state.room==="watch");$("compare").disabled=Boolean(state.modal);
    $("compare").setAttribute("aria-pressed",String(state.negative));$("compare").textContent=state.negative?"收起底片 F":"对照底片 F";
    $("use").disabled=!near||!!state.modal||state.negative;$("use").textContent=near?near.name+" E":"调查 E";
    $("pause").disabled=!state.playing||!!state.modal;
    let msg="等待入舱";
    if(state.playing){
      if(state.modal==="end")msg="记录封存";
      else if(state.negative)msg="正在查看接班时的曝光底片";
      else if(state.unlocked)msg="值班室西北角传来进水声。";
      else if(state.room==="vault")msg=state.exposed?"手套里还留着振动。回值班室。":"隔离罩的铅封已经断了。";
      else msg=state.exposed?"复写台响了。可以调出接班时的底片对照。":"记住值班室的样子，再去右侧标本室检查隔离罩。";
    }
    if($("status").textContent!==msg)$("status").textContent=msg;
  }
  function dialog(type,tag,title,body,buttons){
    resetMovement();state.modal=type;pane.hidden=false;$("pane-tag").textContent=tag;$("pane-title").textContent=title;$("pane-text").textContent=body;
    $("content").replaceChildren();$("actions").replaceChildren();
    for(const [label,act] of buttons){const b=document.createElement("button");b.textContent=label;b.addEventListener("click",act);$("actions").appendChild(b)}
    $("actions").firstElementChild?.focus({preventScroll:true});controls();sound();
  }
  function close(){state.modal="";pane.hidden=true;resetMovement();controls();sound();canvas.focus({preventScroll:true})}
  function note(tag,title,body){dialog("note",tag,title,body,[["合上记录",close]])}
  function start(){
    Object.assign(state,{room:"watch",playing:true,exposed:false,negative:false,unlocked:false,disturb:0});Object.assign(player,{x:452,y:370,face:{x:0,y:-1}});orientation=[0,0];close();
  }
  function title(){dialog("title","潜水值班记录  /  夜班","第三班，接班。","前班留下了一张值班室的曝光底片。交接簿上只有一句话：去标本室，检查隔离罩。",[["进入值班室",start]])}
  function restart(){dialog("reset","值班记录","重新接班？","本次观测会从接班时重新开始。",[["重新开始",start],["继续观测",close]])}
  function pause(){dialog("pause","值班记录","暂停观测","方向键或 WASD 移动，靠近标记后按 E。也可以点击物件，潜水员会走过去调查。F 对照底片，R 重新开始。",[["继续观测",close],["重新接班",restart]])}
  function turnPage(room){
    resetMovement();state.room=room;state.negative=false;Object.assign(player,room==="vault"?{x:115,y:240,face:{x:1,y:0}}:{x:841,y:240,face:{x:-1,y:0}});
    if(state.exposed&&room==="watch")state.disturb=.62;ping(115);controls();
  }
  function register(){
    dialog("register","方位复写台","套准两次曝光","将室内器物共同指向的旧方位，与此刻的方位分别复写到罗盘上。北在画面上方。",[["套准",attempt],["离开复写台",close]]);
    const row=document.createElement("div");row.className="dials";$("content").append(row);
    for(const [j,label] of ["旧方位 · 底片","现方位 · 目视"].entries()){
      const l=document.createElement("label");l.append(label);const sel=document.createElement("select");
      directions.forEach((v,i)=>sel.add(new Option(v,String(i))));sel.value=String(orientation[j]);sel.onchange=()=>{orientation[j]=Number(sel.value)};l.append(sel);row.append(l)
    }
    const r=document.createElement("p");r.className="result";r.setAttribute("aria-live","polite");$("content").append(r);
    function attempt(){
      if(orientation.includes(0)){r.textContent="两个方位都需要记录。";return}
      if(orientation[0]!==4||orientation[1]!==8){r.textContent="铜盘错位了。重看灯罩投光的方向，或调出底片。";ping(116);return}
      state.unlocked=true;state.disturb=.75;ping(195);ping(148,.37);
      note("套准完成","墙上的接缝张开了。","西北角的舷窗下方，漏出了一线海水。那里原先只有铆钉。")
    }
  }
  function inspect(item){
    if(!item||state.modal||state.negative)return;
    resetMovement();ping(210);
    if(item===station.vaultDoor){turnPage("vault");return}
    if(item===station.watchDoor){turnPage("watch");return}
    if(item===station.relic){
      if(state.exposed){note("标本室","空罩","玻璃上只映出你的手。罩里的东西已经不再需要容器。");return}
      state.exposed=true;state.disturb=1;ping(133,.15);ping(115,.52);
      note("标本室","它记住了你的视线。","你摸到玻璃上的一道细纹。低沉的回声顺着手臂传来，慢了整整一次心跳。身后，值班室的铜盘轻轻响了一声。");return
    }
    if(item===station.desk){
      if(!state.exposed)note("值班室","方位复写台","显影槽里压着刚接班时的底片。两只空白铜环一内一外，边缘都刻着八个方位。");
      else if(state.unlocked)note("值班室","两只铜环已锁住。","西北角的舷窗下方，墙板错开了一线。");
      else register();return
    }
    if(item===station.seam){
      dialog("end","记录封存  /  夜班","另一边也有人接班。","你穿过夹层，看见一间一模一样的值班室。桌上的底片刚刚显影。\n照片里，你还站在墙的另一边。",[["重新接班",start],["返回实验室",()=>{location.href="../index.html"}]]);return
    }
    note(state.exposed?"第二次曝光":"接班记录",item.name,state.exposed?item.after:item.before)
  }
  function compare(){
    if(!state.exposed||state.room!=="watch"||state.modal)return;
    resetMovement();state.negative=!state.negative;controls();ping(state.negative?300:180);
  }
  function tick(dt){
    if(state.playing&&!state.modal&&!state.negative){
      let dx=Number(held.has("KeyD")||held.has("ArrowRight"))-Number(held.has("KeyA")||held.has("ArrowLeft"));
      let dy=Number(held.has("KeyS")||held.has("ArrowDown"))-Number(held.has("KeyW")||held.has("ArrowUp"));
      let length=Infinity;
      if(dx||dy){cancelPath()}
      else if(route.length){
        const [x,y]=route[0];dx=x-player.x;dy=y-player.y;length=Math.hypot(dx,dy);
        if(length<1){route.shift();if(!route.length&&pending){const item=pending;cancelPath();if(nearest()===item)inspect(item)}return}
      }
      const m=Math.hypot(dx,dy),dist=Math.min(182*dt,length);player.moving=m>0;
      if(m){
        dx/=m;dy/=m;player.face={x:dx,y:dy};
        if(inside(player.x+dx*dist,player.y))player.x+=dx*dist;
        if(inside(player.x,player.y+dy*dist))player.y+=dy*dist;
        if(near!==nearest())controls();
      }
    }
    state.disturb=Math.max(0,state.disturb-dt*.68);
  }
  canvas.tabIndex=0;
  canvas.addEventListener("pointerdown",ev=>{
    if(state.modal)return;if(state.negative){compare();return}
    const r=canvas.getBoundingClientRect(),x=(ev.clientX-r.left)*960/r.width,y=(ev.clientY-r.top)*520/r.height;
    const item=sites().find(i=>{const [hx,hy,w,h]=i.hit;return x>=hx&&x<=hx+w&&y>=hy&&y<=hy+h});
    if(item&&item===nearest()){inspect(item);return}
    const [tx,ty]=item?item.stand:[x,y];navigate(tx,ty,item);canvas.focus({preventScroll:true});
  });
  $("use").onclick=()=>inspect(nearest());$("pause").onclick=pause;$("compare").onclick=compare;
  $("sound").onclick=()=>{soundOn=!soundOn;$("sound").setAttribute("aria-pressed",String(soundOn));$("sound").textContent=soundOn?"声音 开":"声音 关";sound()};
  window.addEventListener("keydown",e=>{
    if(e.altKey||e.ctrlKey||e.metaKey)return;
    if(state.modal){
      if(e.repeat)return;
      if((e.code==="Escape"&&["note","pause","reset","register"].includes(state.modal))||(e.code==="KeyE"&&state.modal==="note")){e.preventDefault();close()}
      return;
    }
    if(e.code.startsWith("Arrow")||["KeyA","KeyW","KeyS","KeyD","Space"].includes(e.code))e.preventDefault();
    if(e.repeat)return;
    if(e.code==="Escape")pause();else if(e.code==="KeyR")restart();else if(e.code==="KeyF")compare();else if(e.code==="KeyE")inspect(nearest());else held.add(e.code)
  });
  window.addEventListener("keyup",e=>held.delete(e.code));window.addEventListener("blur",()=>{resetMovement()});
  document.addEventListener("visibilitychange",()=>{if(document.hidden){resetMovement();stopAudio()}else sound()});
  function frame(now){tick(Math.min(.045,(now-last)/1000));last=now;Paint.draw(state,sites(),near,now/1000);requestAnimationFrame(frame)}
  title();requestAnimationFrame(frame);
})();
