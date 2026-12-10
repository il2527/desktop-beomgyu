// Photo-textured arm strips share vertices at each joint. The shoulder root stays
// attached to the torso; there are no independently rotating sleeve cutouts.
(() => {
 const NS='http://www.w3.org/2000/svg';
 const el=(name,attrs={})=>{const e=document.createElementNS(NS,name);for(const [k,v]of Object.entries(attrs))e.setAttribute(k,v);return e;};
 function rings(points,widths){
  return points.map((p,i)=>{
   const a=points[Math.max(0,i-1)],b=points[Math.min(points.length-1,i+1)];
   const dx=b[0]-a[0],dy=b[1]-a[1],len=Math.hypot(dx,dy);
   return [[p[0]-dy/len*widths[i],p[1]+dx/len*widths[i]],[p[0]+dy/len*widths[i],p[1]-dx/len*widths[i]]];
  });
 }
 function affine(s,d){
  const [a,b,c]=s,[u,v,w]=d;
  const det=(b[0]-a[0])*(c[1]-a[1])-(c[0]-a[0])*(b[1]-a[1]);
  const A=((v[0]-u[0])*(c[1]-a[1])-(w[0]-u[0])*(b[1]-a[1]))/det;
  const C=((w[0]-u[0])*(b[0]-a[0])-(v[0]-u[0])*(c[0]-a[0]))/det;
  const B=((v[1]-u[1])*(c[1]-a[1])-(w[1]-u[1])*(b[1]-a[1]))/det;
  const D=((w[1]-u[1])*(b[0]-a[0])-(v[1]-u[1])*(c[0]-a[0]))/det;
  return `matrix(${A} ${B} ${C} ${D} ${u[0]-A*a[0]-C*a[1]} ${u[1]-B*a[0]-D*a[1]})`;
 }
 const rotate=(p,o,r)=>[o[0]+(p[0]-o[0])*Math.cos(r)-(p[1]-o[1])*Math.sin(r),o[1]+(p[0]-o[0])*Math.sin(r)+(p[1]-o[1])*Math.cos(r)];
 const specs={
  hug:[
   {name:'left-arm',points:[[340,410],[250,490],[150,535],[80,550],[5,567]],widths:[100,76,52,80,35],swing:-45,lower:-190,elbow:1},
   {name:'right-arm',points:[[680,410],[775,490],[875,540],[955,550],[1020,575]],widths:[100,76,52,80,35],swing:45,lower:190,elbow:1}
  ],
  walk:[
   {name:'front-arm',points:[[270,155],[305,235],[355,285],[371,301]],widths:[23,20,15,23],swing:46,lower:40,elbow:1},
   {name:'rear-arm',points:[[215,155],[180,250],[155,330],[155,351]],widths:[25,22,15,21],swing:-46,lower:-40,elbow:1}
  ],
  run:[
   {name:'front-arm',points:[[460,330],[330,460],[210,335],[195,305]],widths:[65,38,28,43],swing:-88,lower:-154,elbow:1},
   {name:'back-arm',points:[[690,330],[815,360],[910,445],[960,530],[985,555]],widths:[70,58,36,29,36],swing:97,lower:169,elbow:2}
  ]
 };
 const rigs={};
 function init(gait,svg){
  const defs=svg.querySelector('defs');
  svg.querySelectorAll(`.${gait}-socket`).forEach(e=>e.remove());
  rigs[gait]=specs[gait].map((spec,arm)=>{
   const group=svg.querySelector('.'+gait+'-'+spec.name);group.replaceChildren();group.removeAttribute('transform');
   const src=rings(spec.points,spec.widths),triangles=[];
   for(let row=0;row<src.length-1;row++)for(const indices of [[[row,0],[row,1],[row+1,0]],[[row,1],[row+1,1],[row+1,0]]]){
    const pts=indices.map(([r,c])=>src[r][c]);
    const id=`${gait}-arm-mesh-${arm}-${triangles.length}`;
    const clip=el('clipPath',{id,clipPathUnits:'userSpaceOnUse'});
    // A tiny texture overlap avoids antialias cracks between shared triangles.
    const center=[pts.reduce((a,p)=>a+p[0],0)/3,pts.reduce((a,p)=>a+p[1],0)/3];
    clip.append(el('polygon',{points:pts.map(p=>p.map((n,i)=>center[i]+(n-center[i])*1.006).join(',')).join(' ')}));defs.append(clip);
    const patch=el('g');patch.append(el('use',{href:'#'+gait+'-photo','clip-path':`url(#${id})`}));group.append(patch);
    triangles.push({indices,pts,patch});
   }
   return {spec,src,triangles,group};
  });
 }
 function update(gait,phase){
  const exchange=(1-Math.cos(phase))/2;
  for(const {spec,src,triangles}of rigs[gait]){
   const amount=1-exchange,root=spec.points[0],joint=spec.points[spec.elbow];
   const upper=spec.swing*amount*Math.PI/180,lower=spec.lower*amount*Math.PI/180;
   const movedJoint=rotate(joint,root,upper);
   const destPoints=spec.points.map((p,i)=>{
    if(i<=spec.elbow)return rotate(p,root,upper);
    const q=rotate(p,joint,lower);
    return [q[0]+movedJoint[0]-joint[0],q[1]+movedJoint[1]-joint[1]];
   });
   const dest=rings(destPoints,spec.widths);
   // The torso attachment edge is invariant at every phase.
   dest[0]=src[0];
   for(const {indices,pts,patch}of triangles)patch.setAttribute('transform',affine(pts,indices.map(([r,c])=>dest[r][c])));
  }
 }
 window.PhotoGaits={init,update};
})();


// Motion and step frames share one clock: no walking in place at path endpoints.
(() => {
 const $ = s => document.querySelector(s);
 const scene=$('.desktop-scene'), orbit=$('.orbit'), sprite=$('.sprite'), feet=$('.walking'), caption=$('.scene-caption');
 const hug=$('#hug-animation');
 const runParts=['front-leg','back-leg'].map(name=>$('.run-'+name));
 const walkParts=['front-leg','rear-leg'].map(name=>$('.walk-'+name));
 PhotoGaits.init('walk',$('.walk-rig'));
 PhotoGaits.init('run',$('.run-rig'));
 PhotoGaits.init('hug',$('.hug-rig'));
 // Both hugging arms move over the chest; the original head stays above them.
 const hugBody=$('.hug-body');hugBody.parentNode.insertBefore(hugBody,hugBody.parentNode.firstElementChild);
 const reduced=matchMedia('(prefers-reduced-motion: reduce)');
 let x=80,y=110,target=null,last=0,distance=0,speed=0,face=1,heading=.4,turn=0,turnAt=0,turnVelocity=0,previousMode=null,celebrationAt=0;
 document.body.classList.add('motion-ready');
 function reset(){target=null;speed=0;turnAt=0;}
 document.querySelectorAll('input[name="size"]').forEach(el=>el.addEventListener('change',reset));
 function updatePace(){
  const value=Number($('#pace').value);
  $('#pace-value').textContent=value+'%';
  $('#pace').setAttribute('aria-valuetext',value+' percent of usual walking or running speed');
 }
 $('#pace').addEventListener('input',updatePace);
 function modeChanged(){
  updatePace();
  
  
  const mode=document.querySelector('input[name="movement"]:checked').id;
  if(mode!==previousMode){reset();previousMode=mode;}
  celebrationAt=performance.now();
  const descriptions={
   stand:'He stays nearby. Choose Walk or Run to see him move.',
   walk:'He keeps wandering with gentle, unpredictable turns.',
   run:'He runs around the preview with quicker steps.',
   celebrate:'A happy bounce to celebrate your little wins!',
   hug:'Open arms, a held embrace, then a gentle release.'
  };
  $('#response-title').textContent=({stand:'Stay',walk:'Walk',run:'Run',celebrate:'Celebrate',hug:'Hug'})[mode];
  $('#response-description').textContent=descriptions[mode];
  $('#feeling-label').textContent=mode==='hug'?'Hug · Open, embrace, release':'Your little companion';
  $('.hug-message').textContent="Feel upset? Feel tired? Do not worry I will always be on your side";
  caption.textContent=descriptions[mode];
 }
 document.querySelectorAll('input[name="movement"]').forEach(el=>el.addEventListener('change',modeChanged));
 
 $('#compare-run').addEventListener('click',()=>{
  $('#run').checked=true;$('#pace').value=150;modeChanged();
 });
 document.querySelector('form').addEventListener('reset',()=>setTimeout(modeChanged,0));
 reduced.addEventListener('change',modeChanged);
 modeChanged();
 // Anatomical depth is fixed: swinging a limb does not change which side
 // of the body it belongs to. Mirroring the whole character preserves this.
 for(const gait of ['walk','run']){
  const body=$('.'+gait+'-body'),head=$('.'+gait+'-head'),parent=body.parentNode;
  // Running depth is reversed as requested; walking keeps its existing order.
  const near=$('.'+gait+(gait==='walk'?'-rear-arm':'-back-arm'));
  const far=$('.'+gait+(gait==='walk'?'-front-arm':'-front-arm'));
  parent.insertBefore(far,parent.firstElementChild);
  parent.appendChild(near);
  parent.appendChild(head);
 }
 function tick(now){
  const dt=Math.min((now-(last||now))/1000,.04);last=now;
  const minX=32,minY=12;
  const maxX=Math.max(minX,scene.clientWidth-orbit.clientWidth-32),maxY=Math.max(minY,scene.clientHeight-orbit.clientHeight-88);
  x=Math.min(Math.max(x,minX),maxX);y=Math.min(Math.max(y,minY),maxY);
  const run=$('#run').checked,celebrate=$('#celebrate').checked,hugging=$('#hug').checked;
  const active=!$('#stand').checked&&!celebrate&&!hugging&&!reduced.matches;
  let moved=0;
  if(active){
   // Continuous correlated wandering: random gentle turns, no target stops or loops.
   
   if(now>turnAt){turn=(Math.random()-.5)*1.5;turnAt=now+700+Math.random()*1600;}
   turnVelocity+=(turn-turnVelocity)*(1-Math.exp(-dt*5));
   heading+=turnVelocity*dt;
   let vx=Math.cos(heading),vy=Math.sin(heading);
   const edge=55;
   vx+=Math.max(0,1-(x-minX)/edge)*2-Math.max(0,1-(maxX-x)/edge)*2;
   vy+=Math.max(0,1-(y-minY)/edge)*2-Math.max(0,1-(maxY-y)/edge)*2;
   const desired=Math.atan2(vy,vx);
   const delta=Math.atan2(Math.sin(desired-heading),Math.cos(desired-heading));
   heading+=delta*(1-Math.exp(-dt*4));
   const targetSpeed=(run?110:48)*(Number($('#pace').value)/100)*1;
   speed+=(targetSpeed-speed)*(1-Math.exp(-dt*5)); 
   const nx=Math.min(maxX,Math.max(minX,x+Math.cos(heading)*speed*dt));
   const ny=Math.min(maxY,Math.max(minY,y+Math.sin(heading)*speed*dt));
   moved=Math.hypot(nx-x,ny-y);
   if(Math.abs(nx-x)>.02)face=nx>x?1:-1;
   x=nx;y=ny;distance+=moved;
  }else speed=0;
  const moving=moved>.01;document.body.classList.toggle('is-moving',moving);document.body.classList.toggle('running',run);
  if(moving&&!run){
   const exchange=(1-Math.cos(distance/38*Math.PI*2))/2;
   const poses=[[48*exchange,245,280],[-48*exchange,230,280]];
   // Opposite arm and leg advance together: arms are half a stride ahead.
   PhotoGaits.update('walk',distance/38*Math.PI*2+Math.PI);
   walkParts.forEach((part,i)=>part.setAttribute('transform',`rotate(${poses[i].join(' ')})`));
  }
  // One full stride per 46 pixels. Opposite arms follow opposite legs.
  // These transforms move clipped original photo pixels, including an untouched head.
  if(run&&moving){
   const exchange=(1-Math.cos(distance/46*Math.PI*2))/2;
   const poses=[[-65*exchange,590,700],[90*exchange,650,740]];
   PhotoGaits.update('run',distance/46*Math.PI*2+Math.PI);
   runParts.forEach((part,i)=>part.setAttribute('transform',`rotate(${poses[i].join(' ')})`));
  }
  // The run photo faces left; the walk atlas faces right.
  const facing=moving&&run?-face:face;
  const celebrationProgress=Math.min(1,(now-celebrationAt)/1800);
  const quietNod=-2*Math.sin(celebrationProgress*Math.PI)**2;
  const bob=reduced.matches?0:moving?Math.sin(distance*.19)*(run?2:1):celebrate?Math.sin(now*.006)*4:0;
  if(hugging){
   
   // Open, close, hold the embrace, then release. Do not freeze at the open pose.
   const t=((now-celebrationAt)%6400)/6400;
   const ease=v=>(1-Math.cos(Math.PI*Math.max(0,Math.min(1,v))))/2;
   const closure=t<.15?0:t<.4?ease((t-.15)/.25):t<.65?1:t<.9?1-ease((t-.65)/.25):0;
   const phase=reduced.matches?0:Math.acos(2*closure-1);
   PhotoGaits.update('hug',phase);
  }
  const drawX=hugging?maxX/2:x, drawY=hugging?Math.max(minY,maxY-26):y+bob;
  orbit.style.transform=`translate(${drawX}px,${drawY}px) scaleX(${moving?facing:1})`;
  requestAnimationFrame(tick);
 }
 requestAnimationFrame(tick);
})();
