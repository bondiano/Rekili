// Local world coordinates are Y-up. X points along the actor's forward axis.
const clamp = (x, a, b) => Math.min(b, Math.max(a, x));
const ease = x => { x = clamp(x, 0, 1); return x*x*(3-2*x); };
const unit = a => a.map(x => x / Math.hypot(...a));
const dot = (a,b) => a[0]*b[0]+a[1]*b[1]+a[2]*b[2];
const cross = (a,b) => [a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]];
function product(a, b) {
    const m = new Float32Array(16);
    for(let i=0;i<16;i++)for(let k=0;k<4;k++)m[i]+=a[4*k+i%4]*b[i-i%4+k];
    return m;
}
function camera(eye, at, aspect, fov, offset) {
    const z=unit(eye.map((x,i)=>x-at[i])), x=unit(cross([0,1,0],z)), y=cross(z,x);
    const view=[x[0],y[0],z[0],0,x[1],y[1],z[1],0,x[2],y[2],z[2],0,-dot(x,eye),-dot(y,eye),-dot(z,eye),1];
    const f=1/Math.tan(fov/2), n=.08, d=210;
    return product([f/aspect,0,0,0,0,f,0,0,-offset,0,(d+n)/(n-d),-1,0,0,2*d*n/(n-d),0],view);
}
function world(x=0,y=0,z=0, angle=0, scale=1, pitch=0, roll=0) {
    const c=Math.cos(angle)*scale, s=Math.sin(angle)*scale;
    let matrix=[c,0,-s,0,0,scale,0,0,s,0,c,0,x,y,z,1];
    if(pitch) {
        const a=Math.sin(pitch),b=Math.cos(pitch);
        matrix=product(matrix,[1,0,0,0,0,b,a,0,0,-a,b,0,0,0,0,1]);
    }
    if(roll) {
        const a=Math.sin(roll),b=Math.cos(roll);
        matrix=product(matrix,[b,a,0,0,-a,b,0,0,0,0,1,0,0,0,0,1]);
    }
    return matrix;
}
const rgb = hex => hex.match(/../g).map(s=>parseInt(s,16)/255);

// Height in local units, camera bearing, floor effect by stage, light, horizon.
const directions = {
    chillhowl: [5.1,.94,[1],"65dcff","344761",-1.56],
    tangleclaw:[4,1.25,[6,6],"ffbd48","304238"],
    khalith:[3,1.24,[3,1],"a0fa66","203035"],
    well:[5,1.09,[1],"54b6ff","19335e",.3],
    amethrax:[9,.94,[2],"de86ff","442b55",.57],
    dellynar:[4.1,1.23,[4],"d5a5ff","343155"],
    ravus:[4.6,1.39,[3],"ff6f94","3a2a3e"],
    sonya:[4,1.1,[3,7,4,7,4,7,6],"cd7bff","352249"],
    umbrinoth:[7,1.12,[2,6,6,6,8],"86ff58","303927"],
    bandalar:[5,-1.23,[3],"d5ff81","43665d"],
    ancientofdecay:[8.7,1.04,[3],"c1fc51","484731"],
    battalion:[5,1.32,[4,1,7,4,1,7],"ffcc6d","645348"],
    hippogryph:[4.3,1.19,[3,6,3],"90daff","364d66",-.45],
    gloomlurker:[6.5,1.12,[1],"8feedc","33495b"],
    gharalis:[5.6,.89,[3,7],"66f8cd","244255"],
    haunted:[5.2,1.14,[3,6,6,6],"a087ff","24365d"],
    anara:[4.3,1.23,[3,1,3,5],"9bcaff","37497a"],
    minderel:[4.4,1.31,[6,5],"80ffaf","274955"],
    stillwind:[4.3,1.15,[4,5],"ff9554","40536c"],
    council:[4.4,1.3,[5],"9ff97d","364933",-.8],
    nythus:[8,-1.13,[8,5,7],"8fffa4","194846",-.3],
    wildking:[6.4,1.12,[2,1,6,8],"b0ff86","37485c"],
    onyxia:[14,.82,[2,4,8],"ff7633","351618",-.12]
};
// Each entry follows the three practice cues in RaidDrills. The same
// answer ("avoid", for example) may mean a cone, a pool or a shock wave.
const ring=1, cone=2, pools=3, beam=4, vortex=5, summons=6, gather=7, cracks=8, dual=9, crossing=10;
const practiceEffects={
    chillhowl:[pools,ring,ring], tangleclaw:[pools,summons,summons], khalith:[beam,summons,pools],
    well:[pools,summons,pools], amethrax:[cone,summons,ring], dellynar:[gather,ring,beam],
    ravus:[beam,gather,dual], sonya:[beam,gather,summons], umbrinoth:[cone,pools,summons],
    bandalar:[gather,pools,summons], ancientofdecay:[pools,summons,gather], battalion:[pools,beam,gather],
    hippogryph:[pools,summons,pools], gloomlurker:[ring,pools,gather], gharalis:[pools,ring,gather],
    haunted:[ring,pools,summons], anara:[pools,pools,vortex], minderel:[summons,gather,vortex],
    stillwind:[pools,beam,cone], council:[gather,vortex,summons], nythus:[pools,summons,gather],
    wildking:[beam,gather,summons], onyxia:[cone,beam,cracks],
};

// Actors are placed relative to the main subject in arena space, never replaced
// with unrelated models. Only the supplied pair of Onyxia poses can be blended.
function formation(slug, stage, clock, training) {
    const cast=[];
    const put=(name,side=0,depth=0,height=1,y=0,turn=0)=>cast.push({name,side,depth,height,y,turn});
    const pair=(name,s,h=.62,y=0)=>{put(name,-s,-.28,h,y);put(name,s,-.28,h,y);};
    const t=clock/9;
    switch(slug){
        case 'tangleclaw':
            put(slug);
            ["firetotem","earthtotem","watertotem","windtotem"].forEach((m,k)=>put(m,(k%2?1:-1)*(k<2?.83:1.26),k<2?.18:-.53,.39));
            if(stage>0)put("rumbler",-.96,-1,.76);
            break;
        case 'khalith':
            if(stage===0||training){
                const arc=(t-.4)*2;
                put(slug,.65-1.29*Math.cos(arc),-.48+.45*Math.cos(arc)+Math.sin(arc),.82,0,-arc);
                put('arrax',.65,-.48,.76,0,-.8);
            }
            else put(slug);
            if(training&&stage===1)put('gallows',.2,.53,.42);
            break;
        case 'well':
            put('well');pair('tear',.94-.22*t,.5);put('tear',.51,.68-.15*t,.35);break;
        case 'amethrax':
            put(slug);put("crystal",.9,.26,.54);put("crystal",-.83,-.5,.4);break;
        case 'dellynar':
            put(slug);
            if(training?stage===2:t>.42){
                const advance=(training?t:ease((t-.42)/.55)) * 1.24 - .89;
                for(const side of [-1.6,-.8,.8,1.6])put(slug,side,advance,.8);
            }
            break;
        case 'ravus':
            put("ravus",-.46,-.1);put("darlissa",.58,.08,.82,0,-.4);break;
        case 'sonya':
            put(slug);
            if(stage%2===1&&!training){pair("spirit",.63,.88);}
            if(stage===6||training&&stage===2)put("effigy",.73,-.24,.96);
            break;
        case 'umbrinoth':
            put(slug);
            if(stage===1||training&&stage===2)pair('felimp',1,.4);
            else if(stage===2)put("felguard",.91,0,.77);
            else if(stage===3)pair("felhunter",1.14,.42);
            else if(stage===4){put('infernal',-.94,-.65,1.2);put('felguard',.98,0,.63);put('felimp',.64,.25,.36);}
            break;
        case 'bandalar': put(slug);pair('treant',1-.3*t,.72);break;
        case 'ancientofdecay':put('aod');pair('fungus',.79,.31);break;
        case 'battalion':
            put(['vaelorian','basaltus','astraea'][stage%3]);
            pair(['archer','sapling','dryad'][stage%3],.93,.62);
            break;
        case 'hippogryph':
            if(stage===0)put('syl');
            else if(stage===1){put('stormwraith',.35,-.3,1.02,.16);put('syl',-.71,.1,.79);}
            else{
                const up=.11+.06*Math.sin(clock*2);
                put('stormwraith',0,0,.96,up);
                put('syl',-.13,-.04,.61,up+.34);
            }
            break;
        case 'gharalis':put(stage===1&&!training||training&&stage===2?'kathris':'gharalis');break;
        case 'haunted':
            put('kathris');
            if(stage>0){const count=[0,5,8,10][stage];for(let i=0;i<count;i++){
                const angle=i*2*Math.PI/count;put('soul',Math.cos(angle)*(1.7-t),Math.sin(angle)*(1.5-t),.35,.04);
            }}
            break;
        case 'minderel':
            put(slug);
            if(stage===0){put('sylandris',-.72,-.3,.81);put('aelandra',.72,-.25,.84);}
            else{put('claw',-.86,.12,.43);put('sentinel',1,-.38,.69);put('owl',.78,-.42,.34,.82);}
            break;
        case 'stillwind':put(slug);put('wind',.54,-.54,.35,.59);break;
        case 'council':
            put('mave',-.32,.1,.95);put('baelin',.38,0,1);put('sendariel',-1,-.49,.95);put('starsong',1.06,-.57,.96);
            if(t>.55)put('treant2',.1,-.98,1.29);
            break;
        case 'nythus':
            put('nythus');if(stage!==2)pair('thorn03',.9,.45);break;
        case 'wildking':{
            const forms=['tlizard','spider','raven','wildform'];
            const form=training?['tlizard','spider','wildform'][stage]:forms[stage];
            if(!training&&stage===0&&clock<2.1)put("valdrus");
            else put(form,0,0,form==='spider'?.58:1);
            if(stage===1&&training)put('tomb',.96,.28,.4);
            if(stage>=2)pair('orb',1.15-.53*t,.21,.24);
            break;
        }
        case 'onyxia':
            put('onyxia');
            if(stage===1)pair('whelp',1.25-.36*t,.22,.11);
            break;
        default: put(slug);
    }
    return cast;
}

async function makeScene(gl, raid, source) {
    const {arena,models,slug}=raid;
    const [size,angle,modes,hue,haze,floor=0] = directions[slug];
    const fog=rgb(haze), loaded=new Map(), metrics={};
    const props = new Set(arena.props.map(p=>p.k));
    const meshes={...models};
    for(const k of ['wmo','platform','terrain'])if(arena[k])meshes[k]=arena[k];
    for(const key of props)meshes[key]=source.props[key];
    const dispose=()=>{ for(const mesh of loaded.values())mesh.dispose(); loaded.clear(); };
    const textures=m=>Object.fromEntries(Object.entries(m.maps).map(([name,key])=>[name,source.textures[key]]));
    const entries = Object.entries(meshes).filter(([key])=>key!=='onyfly');
    const results=await Promise.allSettled(entries.map(async ([key,m])=>{
        if(models[key]){
            const p=new Int16Array(Uint8Array.from(atob(m.p),v=>v.charCodeAt(0)).buffer);
            let low=Infinity,high=-Infinity;
            for(let i=1;i<p.length;i+=3){low=Math.min(low,p[i]);high=Math.max(high,p[i]);}
            metrics[key]={low:low*m.q[1]+m.q[4],height:(high-low)*m.q[1]};
        }
        const mesh=await loadLairMesh(gl,m,textures(m),key==='onyxia'?models.onyfly:undefined);
        loaded.set(key,mesh);
    }));
    const failed=results.find(r=>r.status==='rejected');
    if(failed){dispose();throw failed.reason;}
    const decor = arena.props.map(p=>[p.k,world(...p.p,p.r[1]*Math.PI/180,p.s,p.r[0]*Math.PI/180,p.r[2]*Math.PI/180)]);
    for(const k of ['terrain','platform','wmo'])if(arena[k])decor.unshift([k,world()]);

    function draw(view) {
        const {stage,clock,training,orbit,elevation,zoom}=view;
        const ratio=gl.canvas.width/gl.canvas.height;
        const wide=ease((ratio-.82)/.62), az=angle+orbit+.045*Math.sin(clock*.57);
        const cast=formation(slug,stage,clock,training);
        const group=['council','minderel','ravus','khalith','well','amethrax','battalion','tangleclaw','hippogryph','umbrinoth','bandalar','ancientofdecay'].includes(slug);
        const lair=slug==='onyxia', giant=slug==='wildking'&&stage===1;
        const time=lair?9*stage+clock:clock;
        const lift=lair?ease((time-9)/1.25)*(1-ease((time-18)/1.25)):0;
        const reach=(slug==='khalith'?3.15:group?2.6:slug==='gharalis'||giant?2.82:2.08)+lift*1.13;
        const rad=size*reach*zoom*(1.56-.56*wide);
        const targetY=floor+size*(.40+lift*.61+(slug==='hippogryph'&&stage===2?.18:0));
        // These two rooms have an opening at the mesh origin. Centre the
        // demonstration on the walkable side of the actual platform.
        const origin=slug==='bandalar'?10:slug==='nythus'?13:0;
        const forward=[Math.sin(az),Math.cos(az)];
        const eye=[origin+forward[0]*rad, targetY+rad*(.265+elevation), forward[1]*rad];
        const vp=camera(eye,[origin,targetY,0],ratio,.74+.38*(1-wide),.285*wide);
        const color=rgb(slug==='stillwind'&&stage===1?'74d9ff':slug==='anara'&&stage>=2?'b472ff':hue);
        const fx={env:true, color, fog, distance:rad, floor, mode:training?practiceEffects[slug][stage]:modes[stage],
                  spots:[],direction:[1,0]};
        if(!training){
            if(slug==='chillhowl'&&clock<2.8)fx.mode=pools;
            if(slug==='amethrax'&&clock<2.5)fx.mode=summons;
            if(slug==='ravus')fx.mode=dual;
            if(slug==='sonya'&&stage===4)fx.mode=crossing;
            if(slug==='dellynar'&&clock<3.78)fx.mode=gather;
            if(slug==='gloomlurker')fx.distance*=1-.56*ease((clock-3.5)/4);
        }
        const positions=cast.map((actor,i)=>{
            const {side,depth,name,height,y,turn}=actor;
            const x=origin+size*(Math.cos(angle)*side+Math.sin(angle)*depth);
            const z=size*(-Math.sin(angle)*side+Math.cos(angle)*depth);
            const h=size*height, scale=h/metrics[name].height;
            const r=turn+angle-Math.PI/2+.41+.028*Math.sin(clock*1.35+i);
            const float=['wind','owl','orb','spirit','whelp','stormwraith'].includes(name);
            const base=floor+y*size;
            if(i<6)fx.spots.push(x,base,z,Math.max(h*.58,.35));
            if(!i)fx.direction=[Math.cos(r),-Math.sin(r)];
            const hover=float?.04*h*Math.sin(clock*3+i):0;
            const lunge=i===0?.025*Math.sin(Math.PI*ease((clock-2.85)/.55)):0;
            // The supplied dragon and both poses are already in lair coordinates.
            const matrix=name==='onyxia'?world(0,.06+.32*lift*Math.sin(time*3),0,-.05*Math.sin(time*1.1))
                :world(x,base-metrics[name].low*scale+hover,z,r,scale,0,lunge);
            return [name,matrix];
        });
        gl.viewport(0,0,gl.canvas.width,gl.canvas.height);
        gl.clearColor(...fog,1);gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT);
        const shade=slug==="chillhowl"?[.56,.67,.78]:[.79,.81,.87];
        for(const [name,matrix] of decor)loaded.get(name).draw(0,matrix,vp,shade,eye,time,lair?undefined:fx);
        fx.env=false;
        for(const [name,matrix] of positions){
            const blend=name==='onyxia'?lift*(.95+.05*Math.cos(3*time)):0;
            loaded.get(name).draw(blend,matrix,vp,[1.05,1.03,1.03],eye,time,lair?undefined:fx);
        }
    }
    return {draw,dispose};
}
