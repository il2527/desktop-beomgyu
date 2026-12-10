from pathlib import Path
import re,json
root=Path(__file__).resolve().parents[1];web=root/'interface-source';out=root/'build/Beomgyu Desktop.app/Contents/Resources/interface';out.mkdir(parents=True,exist_ok=True)
html=(web/'index.html').read_text();js=(web/'script.js').read_text();css=(web/'styles.css').read_text()
# The downloadable app includes the exact public interface and approved photo assets.
control=html.replace('</body>','<script src="native-bridge.js"></script></body>')
a=control.index('<section class="download-bar"');b=control.index('</section>',a)+len('</section>')
control=control[:a]+'''<section class="download-bar"><div><h2>Desktop Beomgyu · 1.1.0</h2><p>Your desktop companion is running. Drop files onto him, or choose Trash here.</p><small>Local preset replies · No AI service or API key</small></div><button class="download-button" id="native-undo" type="button">Undo Mac Trash</button></section>'''+control[b:]
control=control.replace('This website moves a sample note only, with Undo. For real files, download the Mac app and explicitly select or drag in the file. A chat message alone never selects or deletes a real file.','This is the Mac app. Choose Trash to open a file picker, or drop files onto the desktop character. Review the confirmation before moving anything. Undo Mac Trash restores delivered files. The little note in this preview is only a demonstration.')
control=control.replace('Website preview','Mac app 1.1.0')
(out/'index.html').write_text(control);(out/'script.js').write_text(js);(out/'styles.css').write_text(css)
(out/'native-bridge.js').write_text('''(() => {
const post=(kind,value)=>window.webkit.messageHandlers.companion.postMessage({kind,value});
document.querySelectorAll('input[name="movement"]').forEach(r=>r.addEventListener('change',()=>post('action',r.id)));
document.querySelector('#pace').addEventListener('input',e=>post('pace',Number(e.target.value)));
document.querySelectorAll('input[name="size"]').forEach(r=>r.addEventListener('change',()=>post('size',r.id)));
document.querySelector('#native-undo').addEventListener('click',()=>post('undo',true));
})();''')
# Render the floating character with the same articulated SVG rigs, not the old atlas.
a=html.index('<div class="sprite">');b=html.index('<span class="carried-note"',a);sprite=html[a:b]
prefix=js[:js.index('// The controls and the preview')]
frames=json.loads(re.search(r'const hugFrames=(\[.*?\]),hug=',js,re.S).group(1))
render=prefix+'''
PhotoGaits.init('walk',document.querySelector('.walk-rig'));PhotoGaits.init('run',document.querySelector('.run-rig'));
for(const gait of ['walk','run']){const q=s=>document.querySelector('.'+gait+s),body=q('-body'),head=q('-head'),parent=body.parentNode;parent.insertBefore(q('-front-arm'),parent.firstElementChild);parent.appendChild(q(gait==='walk'?'-rear-arm':'-back-arm'));parent.appendChild(head);}
const frames=FRAMES;
window.renderCompanion = state => {
 const q=s=>document.querySelector(s),moving=state.moving;
 document.body.className='motion-ready'+(moving?' is-moving':'')+(state.running?' running':'');
 q('#hug').checked=state.hug;q('#celebrate').checked=state.celebrate;
 q('.sprite').style.transform='scaleX('+(moving?(state.running?-state.face:state.face):1)+')';
 if(state.hug)q('#hug-animation').src=frames[state.hugFrame%frames.length].src;
 const gait=state.running?'run':'walk',phase=state.distance/(state.running?46:38)*Math.PI*2,exchange=(1-Math.cos(phase))/2;
 if(moving){PhotoGaits.update(gait,phase+Math.PI);const parts=state.running?['front-leg','back-leg']:['front-leg','rear-leg'],poses=state.running?[[-65*exchange,590,700],[90*exchange,650,740]]:[[48*exchange,245,280],[-48*exchange,230,280]];parts.forEach((name,i)=>q('.'+gait+'-'+name).setAttribute('transform','rotate('+poses[i].join(' ')+')'));}
};
'''.replace('FRAMES',json.dumps(frames))
extra='''html,body{margin:0;width:100%;height:100%;overflow:hidden!important;background:transparent!important}.sprite{width:100%;height:100%;transform:scale(1);transform-origin:50% 50%}body:has(#tiny:checked) .sprite,body:has(#large:checked) .sprite{transform:none}.still,.hug-preview{width:100%;height:100%;object-fit:contain}input{display:none}'''
(out/'sprite.html').write_text('<!doctype html><html><head><meta charset="utf-8"><style>'+css+extra+'</style></head><body><input id="hug" type="checkbox"><input id="celebrate" type="checkbox">'+sprite+'<script>'+render+'</script></body></html>')
(root/'build/current-interface-manifest.json').write_text(json.dumps({'version':'1.1.0','hugFrames':len(frames),'source':str(web),'files':['index.html','styles.css','script.js','native-bridge.js','sprite.html']},indent=2))
print('Bundled current interface, articulated rigs, and',len(frames),'original Hug frames.')
