const Paint = (() => {
  const C = document.getElementById("scene").getContext("2d");
  let ctx=C;
  const TAU=Math.PI*2;
  function poly(points,color,stroke){
    ctx.beginPath();points.forEach(([x,y],i)=>i?ctx.lineTo(x,y):ctx.moveTo(x,y));ctx.closePath();
    if(color){ctx.fillStyle=color;ctx.fill()}if(stroke){ctx.strokeStyle=stroke;ctx.lineWidth=1;ctx.stroke()}
  }
  function line(x,y,u,v,color,w=1){ctx.strokeStyle=color;ctx.lineWidth=w;ctx.beginPath();ctx.moveTo(x,y);ctx.lineTo(u,v);ctx.stroke()}
  function rect(x,y,w,h,color){ctx.fillStyle=color;ctx.fillRect(x,y,w,h)}
  function ell(x,y,rx,ry,color,stroke,w=1){
    ctx.beginPath();ctx.ellipse(x,y,rx,ry,0,0,TAU);if(color){ctx.fillStyle=color;ctx.fill()}if(stroke){ctx.strokeStyle=stroke;ctx.lineWidth=w;ctx.stroke()}
  }
  function txt(s,x,y,color,size=12,align="center"){
    ctx.font='bold '+size+'px "PingFang SC",sans-serif';ctx.textAlign=align;ctx.fillStyle=color;ctx.fillText(s,x,y)
  }
  function glow(x,y,r,color){
    const g=ctx.createRadialGradient(x,y,0,x,y,r);g.addColorStop(0,color);g.addColorStop(1,"transparent");ctx.fillStyle=g;ctx.fillRect(x-r,y-r,r*2,r*2);
  }
  function seed(i){return ((Math.sin(i*91.033+24.293)*43758.215)%1+1)%1}
  function arrow(x,y,angle,length,color,w=2){
    const u=Math.cos(angle),v=Math.sin(angle),ex=x+u*length,ey=y+v*length;
    line(x,y,ex,ey,color,w);poly([[ex,ey],[ex-u*7-v*3.6,ey-v*7+u*3.6],[ex-u*7+v*3.6,ey-v*7-u*3.6]],color)
  }
  function base(room){
    const layer=document.createElement("canvas");layer.width=960;layer.height=520;ctx=layer.getContext("2d");
    rect(0,0,960,520,"#111e24");
    // Plated deck with narrow radial light and deck rivets.
    poly([[52,106],[908,106],[936,469],[23,469]],"#354945","#4a5950");
    ctx.save();ctx.clip();
    for(let j=0;j<9;j++)for(let i=-1;i<13;i++){
      const x=i*89+(j%2)*44, y=105+j*45;
      rect(x+1,y+1,87,43,`rgba(177,173,145,${seed(i+j*20)*.073})`);
      line(x,y,x+89,y,"#263c3a");line(x,y,x,y+45,"#2a403c");
      for(const [dx,dy] of [[4,4],[84,40]]){ell(x+dx,y+dy,1.3,1,"#223734");rect(x+dx,y+dy-1,1,1,"#7d897766")}
    }
    for(let i=0;i<550;i++){const x=seed(i+1000)*960,y=seed(i+3000)*520;line(x,y,x+seed(i+2000)*20,y-2,"#a4ab9420")}
    for(let x=74;x<900;x+=18){line(x,134,x+8,126,"#9a947350",2);line(x,440,x+8,432,"#9a947350",2)}
    for(const x of [78,866]){rect(x,145,15,272,"#243532");for(let i=0;i<44;i++)line(x+2,147+i*6,x+12,147+i*6,"#59665a",2)}
    glow(433,235,440,"#97a99323");ctx.restore();
    // Deep window wells and the pressure hull.
    rect(38,16,884,95,"#374945");
    for(let i=0;i<13;i++){const x=44+i*74;line(x,19,x,106,"#677063",2);line(x+3,20,x+3,106,"#243a39",2);ell(x+7,30,2,2,"#172a2c")}
    for(const [x,w] of [[94,130],[368,200],[734,118]]){
      rect(x-6,31,w+12,57,"#222c2d");rect(x-4,28,w+8,56,"#718072");rect(x,32,w,48,"#15343a");
      const grad=ctx.createLinearGradient(x,32,x,80);grad.addColorStop(0,"#48817e");grad.addColorStop(1,"#142f38");ctx.fillStyle=grad;ctx.fillRect(x,32,w,48);
      for(let i=0;i<24;i++){let fx=x+5+seed(i+81)*w*.86,fy=35+seed(i+36)*36;line(fx,fy,fx+5,fy+1,"#9ebfb44c")}
      for(let i=0;i<5;i++){let bx=x+7+seed(i+12)*w*.86;line(bx,80,bx+3,64-seed(i)*8,"#213e40",2)}
      line(x+w*.5,32,x+w*.5,80,"#344a47",5);line(x,78,x+w,78,"#1e302f",4);
    }
    for(const y of [6,13]){line(34,y,928,y,"#667266",4);line(35,y+3,927,y+3,"#263635",2)}
    for(const y of [99,108,115])line(38,y,921,y,y===108?"#19292b":"#748071",y===108?5:2);
    for(const side of [0,1]){
      ctx.save();if(side){ctx.translate(960,0);ctx.scale(-1,1)}
      poly([[14,22],[41,18],[58,114],[44,467],[14,485]],"#2a3a38","#607064");
      for(let y=45;y<480;y+=55){line(18,y,44,y-4,"#788371",2);ell(23,y+9,2,2,"#152b2c")}
      ctx.restore()
    }
    poly([[20,469],[938,469],[955,494],[4,494]],"#243532","#657063");
    for(let i=0;i<20;i++){rect(24+i*48,476,30,6,"#101e21");line(24+i*48,483,55+i*48,483,"#526053")}
    rect(0,495,960,25,"#0c181d");line(21,508,940,508,"#3c4d47",3);
    const portalX=room==="watch"?886:42;
    rect(portalX-3,182,36,104,"#152629");rect(portalX,186,29,95,"#6c7260");rect(portalX+3,191,23,85,"#28433f");
    for(let i=0;i<6;i++)line(portalX+4,195+i*15,portalX+24,195+i*15,"#192e2e",2);
    rect(portalX+9,180,12,4,"#d0b777");
    if(room==="watch"){
      rect(112,86,60,16,"#34413c");line(142,87,142,101,"#1e3332");for(const x of [116,167])ell(x,94,1.5,1.5,"#928b70");
      // Recessed scupper visible over the chair's original right arm.
      ell(352,341,19,8,"#213834","#6d7a6b",2);
      for(let k=-2;k<=2;k++)line(340+k*4,345,347+k*4,337,"#748174",1.5);
      txt("↓",480,417,"#a8b09c",17);txt("S",480,430,"#b0b59e",11);txt("N",480,146,"#b0b59e",13);
      for(let i=0;i<4;i++){const x=110+i*31;rect(x,380,23,27,"#465550");rect(x+3,378,19,4,"#839082");line(x+3,397,x+20,397,"#273b38",2)}
      // A cable runs from the chart table into the observation wall.
      ctx.beginPath();ctx.moveTo(490,234);ctx.bezierCurveTo(560,173,641,217,675,123);ctx.strokeStyle="#213934";ctx.lineWidth=4;ctx.stroke();
    }else{
      for(const x of [198,688])for(let i=0;i<3;i++){
        const y=184+i*79;rect(x,y,72,37,"#192d30");rect(x+2,y-3,68,34,"#52615a");
        line(x+3,y+5,x+68,y+5,"#8c9484",2);for(let k=0;k<5;k++)line(x+11+k*10,y+12,x+11+k*10,y+24,"#243c3b",3)
      }
      for(const r of [67,76,90])ell(480,255,r,r*.50,null,"#99a28d60",1.5);
      txt("样 本 隔 离 区",480,369,"#b2baa4",14)
    }
    ctx=C;return layer;
  }
  const layers={watch:base("watch"),vault:base("vault")};
  function shadow(x,y,w,h){ell(x+4,y+4,w,h,"#101e2188")}
  function watchFurniture(id,bad,t,open){
    const d=bad?-3*Math.PI/4:Math.PI/4,col=bad?"#d39e91":"#e4c78a";
    if(id==="chart"){
      shadow(301,100,54,9);rect(245,26,113,65,"#202e2c");rect(247,24,110,64,"#aaa17e");rect(251,28,102,56,"#716e56");rect(255,31,95,50,"#b6b195");
      ctx.save();ctx.beginPath();ctx.rect(255,31,95,50);ctx.clip();
      for(let j=0;j<5;j++){ctx.beginPath();for(let i=0;i<=104;i++){const x=i+250,y=36+j*9+Math.sin(i/20+j*.5)*5;if(!i)ctx.moveTo(x,y);else ctx.lineTo(x,y)}ctx.strokeStyle="#788476";ctx.stroke()}
      for(const [x,y] of [[273,45],[305,56],[329,67]]){ctx.save();ctx.translate(x,y);ctx.rotate(d);poly([[-6,0],[0,-3],[8,0],[0,3]],bad?"#403f3b":"#4c6157");poly([[-5,0],[-10,-4],[-10,4]],"#526154");ell(4,-.6,1.15,.85,bad?"#cd968a":"#c3c4a8");ctx.restore()}
      ctx.restore();
    }else if(id==="dial"){
      ell(636,63,32,32,"#182e30");ell(636,59,32,32,"#899080");ell(636,59,28,28,"#cccaad","#404d45",2);
      for(let j=0;j<16;j++){const a=j*TAU/16;line(636+Math.cos(a)*23,59+Math.sin(a)*23,636+Math.cos(a)*26,59+Math.sin(a)*26,"#5c6456",1.5)}
      arrow(636,59,d,22,bad?"#812f3e":"#445850",3);if(bad){ell(636,59,8,4,"#a79884","#5f4b47",1.5);ell(636,59,2,3,"#342f34")}else ell(636,59,3,3,"#384c46");
    }else if(id==="desk"){
      shadow(473,263,86,26);
      for(const x of [424,514]){rect(x,249,10,26,"#263935");rect(x,264,10,3,"#828571")}
      ell(473,249,78,29,"#263837","#101f23",2);ell(473,240,78,29,"#8b8970","#a3a38d",2);ell(473,240,65,22,"#56655a","#b4b398");
      for(let j=0;j<8;j++){const a=j*Math.PI/4;line(473+Math.cos(a)*37,240+Math.sin(a)*13,473+Math.cos(a)*60,240+Math.sin(a)*20,"#d6d0aa80")}
      ell(473,239,26,12,"#354c48","#b1b599",2);ell(473,239,11,5,col);txt("方位复写台",473,277,"#d6dbc5",10);
    }else if(id==="chair"){
      shadow(274,286,28,10);line(274,271,274,286,"#8c9384",4);
      for(const a of [0,2.1,4.2])line(274,284,274+Math.cos(a)*22,284+Math.sin(a)*8,"#7e8b7e",3);
      ctx.save();ctx.translate(274,261);ctx.scale(1,.62);ctx.rotate(d);rect(-19,-21,35,42,"#213533");rect(-16,-19,32,38,bad?"#847f68":"#9a9275");rect(-22,-24,8,48,"#b1a385");
      for(const y of [-25,22]){rect(-12,y,32,5,"#bcb796");rect(14,y+1,6,3,"#172b2a")}ctx.restore();
    }else if(id==="lamp"){
      const x=695,y=248;shadow(x,y+22,27,10);
      const len=110,spread=.28;
      poly([[x,y],[x+Math.cos(d-spread)*len,y+Math.sin(d-spread)*len],[x+Math.cos(d+spread)*len,y+Math.sin(d+spread)*len]],bad?"#e1a19328":"#efe2a831");
      ell(x,y+19,18,8,"#243937","#87927d",2);line(x,y+18,x,y-9,"#a4ac95",5);ctx.save();ctx.translate(x,y-7);ctx.rotate(d);poly([[-11,-8],[12,-13],[12,13],[-11,8]],"#748477","#263a35");line(12,-12,12,12,col,4);ctx.restore();glow(x+Math.cos(d)*36,y+Math.sin(d)*36,44,bad?"#f0a49a1a":"#f9e5a521");
    }else if(id==="seam"&&open){
      poly([[108,103],[113,42],[144,30],[174,43],[178,103]],"#0c1b24","#a39982");poly([[113,104],[119,48],[145,38],[169,49],[172,104]],"#0a141c","#6c807b");
      for(let j=0;j<5;j++){line(126+j*5,95-j*3,149+j*3,58-j*2,"#89a69c45")}
      glow(143,93,58,"#9bcaba32");
    }
  }
  function relic(bad,t){
    const x=480,y=244;shadow(x,y+22,48,19);ell(x,y+9,47,19,"#273c3b","#8a9888",2);rect(x-32,y+5,64,17,"#40544b");ell(x,y+19,33,10,"#334843","#738775");ell(x,y+3,41,14,"#7d8977");
    glow(x,y-17,68,bad?"#d78f9041":"#b3d6bf3f");ctx.save();ctx.translate(x,y-15+Math.sin(t*.9)*2);
    for(let i=0;i<8;i++){const r=23-i*1.6;ctx.save();ctx.rotate(.1*i+.25*Math.sin(t*.5));ell(0,-i*2,r,r*.35,null,i%2?"#acaa90":"#3e625f",3);ctx.restore()}ctx.restore();
    ctx.beginPath();ctx.moveTo(x-36,y);ctx.lineTo(x-36,y-39);ctx.bezierCurveTo(x-36,y-76,x+36,y-76,x+36,y-38);ctx.lineTo(x+36,y);ctx.strokeStyle="#bcd9ca99";ctx.lineWidth=2;ctx.stroke();line(x-31,y-35,x-31,y-4,"#bfe4d266",2);ell(x,y,36,10,null,"#9aafa0")
  }
  function actor(p,t){
    const bob=p.moving?Math.sin(t*13)*1.6:0;shadow(p.x,p.y,11,4);ctx.save();ctx.translate(p.x,p.y+bob);
    line(-4,-5,-5,bob*.6,"#222d2a",4);line(4,-5,6,-bob*.6,"#222d2a",4);
    poly([[-6,-18],[6,-18],[9,-7],[5,-4],[-6,-4],[-9,-7]],"#d7a96c","#453f32");rect(-5,-15,10,6,"#546f68");rect(-7,-19,4,9,"#a8ae92");ell(0,-23,7.4,7,"#c6b88e","#283937",1.5);
    const dx=p.face.x,dy=p.face.y;ell(dx*3,-23+dy*2,4.9,3.3,"#294744","#93b6a5");ell(dx*4-1,-24+dy*2,1.9,1,"#c6e3ca");ctx.restore()
  }
  function draw(s,sites,near,t){
    const bad=s.exposed&&!s.negative;ctx.drawImage(layers[s.room],0,0);
    if(s.room==="watch") {
      for(const id of ["chart","dial","seam"])watchFurniture(id,bad,t,s.unlocked&&!s.negative);
    }
    const objects=s.room==="watch"?[["chair",283],["desk",270],["lamp",273]]:[["relic",264]];
    objects.push(["player",s.p.y]);objects.sort((a,b)=>a[1]-b[1]);
    for(const [id] of objects){if(id==="player")actor(s.p,t);else if(id==="relic")relic(bad,t);else watchFurniture(id,bad,t)}
    if(s.room==="watch"&&bad){
      const alpha=.09+.025*Math.sin(t*1.2);glow(142,65,115,`rgba(218,149,144,${alpha})`);
    }
    for(let i=0;i<41;i++){
      const x=50+(seed(i)*850+Math.sin(t*.11+i)*9), y=122+((seed(i+48)*320+t*(1+i%3)*.9)%320);ell(x,y,.7+i%2*.4,.7,"#e5e5be51")
    }
    // Subtle vignette and small, consistently placed interaction markers.
    const v=ctx.createRadialGradient(480,253,195,480,250,532);v.addColorStop(0,"transparent");v.addColorStop(1,"#06141acd");ctx.fillStyle=v;ctx.fillRect(0,0,960,520);
    if(s.playing&&!s.modal&&!s.negative){
      for(const item of sites){
        const [x,y]=item.marker;const active=near===item, color=active?"#ffe2a2":"#e8d9ad";
        poly([[x,y-4],[x+4,y],[x,y+4],[x-4,y]],active?color:"#213b39",color);
        if(active){const w=ctx.measureText(item.name).width;rect(x-w/2-12,y+7,w+24,19,"#101e23ef");txt(item.name,x,y+21,"#fff1ce",12)}
      }
    }
    if(s.negative){rect(0,0,960,520,"#c4c69116");for(let i=1;i<=4;i++){const x=i%2?72:886,y=i>2?424:96;line(x-5,y,x+5,y,"#edd598");line(x,y-5,x,y+5,"#edd598")}txt("曝 光 前  /  值 班 室 底 片",480,463,"#e6d6ab",13)}
    if(s.disturb>0){const k=s.disturb;ctx.save();ctx.globalAlpha=k*.17;ctx.drawImage(C.canvas,7,1,946,513);ctx.restore();for(let i=0;i<8;i++)rect(0,(i*113+t*16)%520,960,1,`rgba(173,195,168,${k*.23})`)}
  }
  return {draw};
})();
