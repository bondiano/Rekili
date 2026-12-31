// Offline only. Render the supplied WMO, terrain and props to a colour map
// and sample their true inverse depth. The WoW client needs no web runtime.
const canvas = document.querySelector("canvas");
const gl = canvas.getContext("webgl2", {alpha:true, premultipliedAlpha:false, antialias:true});
function clear(w,h,r,g,b){
    canvas.width=w; canvas.height=h;
    gl.viewport(0,0,w,h);
    gl.clearColor(r,g,b,0);
    gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT);
}
function texture(mesh) {
    return Object.fromEntries(Object.entries(mesh.maps).map(([name,key])=>[name,source.textures[key]]));
}
function load(mesh) { return loadLairMesh(gl,mesh,texture(mesh)); }
function read(){
    const pixels=new Uint8Array(canvas.width*canvas.height*4);
    gl.readPixels(0,0,canvas.width,canvas.height,gl.RGBA,gl.UNSIGNED_BYTE,pixels);
    const error=gl.getError();if(error!==gl.NO_ERROR)throw Error("GL readback "+error);
    return pixels;
}
function tga(p,w,h,stride){
    // True-colour TGA. The GL origin is already bottom left.
    const out=new Uint8Array(18+w*h*stride);
    out.set([2],2);
    out.set([w&255,w>>8,h&255,h>>8,stride*8,stride===4?8:0],12);
    for(let i=0,j=18;i<p.length;i+=4,j+=stride){
        out[j]=p[i+2];out[j+1]=p[i+1];out[j+2]=p[i];
        if(stride===4)out[j+3]=p[i+3];
    }
    let raw="";
    for(let i=0;i<out.length;i+=16384)raw+=String.fromCharCode(...out.subarray(i,i+16384));
    return btoa(raw);
}
async function landscape(raid, output){
    const {arena,slug}=raid;
    const [size,angle,,hue,haze,floor=0]=directions[slug];
    const fog=rgb(haze), origin=slug==="bandalar"?10:slug==="nythus"?13:0;
    const d=size*(slug==="onyxia"?2.15:2.55), at=floor+d*.108, pitch=.193;
    const eye=[origin+d*Math.cos(pitch)*Math.sin(angle),at+d*Math.sin(pitch),d*Math.cos(pitch)*Math.cos(angle)];
    const vp=camera(eye,[origin,at,0],912/400,2*Math.atan(200/510),0);
    const fx={bakeDepth:true,env:true,color:rgb(hue),fog,distance:d,floor,mode:0,spots:[],direction:[1,0]};
    const items=new Map();
    for(const key of ["terrain","wmo","platform"])if(arena[key])items.set(key,await load(arena[key]));
    for(const {k} of arena.props)if(!items.has(k))items.set(k,await load(source.props[k]));
    clear(1024,512,...fog);
    const shade=slug==="chillhowl"?[.52,.62,.75]:[.86,.87,.94];
    const draw=(name,matrix)=>items.get(name).draw(0,matrix,vp,shade,eye,0,fx);
    for(const k of ["terrain","platform","wmo"])if(arena[k])draw(k,world());
    for(const {k,p,r,s} of arena.props)draw(k,world(...p,r[1]*Math.PI/180,s,r[0]*Math.PI/180,r[2]*Math.PI/180));
    const pixels=read(), depth=[];
    for(let y=0;y<=8;y++)for(let x=0;x<=16;x++){
        const samples=[];
        for(let i=-6;i<=6;i+=3)for(let j=-6;j<=6;j+=3){
            const u=clamp(x*64+i,0,1023),v=clamp(511-y*64+j,0,511);
            samples.push(pixels[4*(u+1024*v)+3]);
        }
        depth.push(samples.sort((a,b)=>a-b)[12]);
    }
    if(!depth.some(z=>z>0))throw Error("No arena depth: "+slug);
    output.depth=depth;
    output.files[raid.id]=tga(pixels,1024,512,3);
    if(raid.slug==="onyxia"){
        // Soft contact shadow for the live actors. Same falloff as terrainColor.
        const alpha=new Uint8Array(64*64*4);
        for(let i=0;i<4096;i++){
            const x=(i%64-31.5)/32, y=((i>>6)-31.5)/32;
            alpha[4*i+3]=Math.round(204*Math.max(0,Math.exp(-4.3*(x*x+y*y))-.014));
        }
        output.files.shadow=tga(alpha,64,64,4);
    }
    for(const mesh of items.values())mesh.dispose();
}

// An unavailable model can still be identified from its actual exported
// geometry. This view is never substituted for a ready native actor.
async function portrait(raid,name,mesh,output) {
    const data=new Int16Array(Uint8Array.from(atob(mesh.p),v=>v.charCodeAt(0)).buffer);
    const bounds=[Infinity,Infinity,Infinity,-Infinity,-Infinity,-Infinity];
    const angle=Math.PI/2-.49, c=Math.cos(angle),s=Math.sin(angle);
    for(let i=0;i<data.length;i+=3){
        const x=data[i]*mesh.q[0]+mesh.q[3], y=data[i+1]*mesh.q[1]+mesh.q[4],z=data[i+2]*mesh.q[2]+mesh.q[5];
        const xyz=[x*c-z*s,y,x*s+z*c];
        for(let k=0;k<3;k++){
            bounds[k]=Math.min(bounds[k],xyz[k]);
            bounds[k+3]=Math.max(bounds[k+3],xyz[k]);
        }
    }
    const [l,b,n,r,t,f]=bounds;
    const side=1.22*Math.max(t-b,r-l,(f-n)*.48);
    const mid=[(l+r)/2,(b+t)/2,(n+f)/2];
    const target=[c*mid[0]+s*mid[2],mid[1],-s*mid[0]+c*mid[2]];
    const eye=[target[0]+3*side*s,target[1]+.64*side,target[2]+3*side*c];
    const vp=camera(eye,target,1,2*Math.atan(1/6),0);
    const item=await load(mesh);
    clear(256,256,0,0,0);
    item.draw(0,world(),vp,[1.12,1.08,1.1],eye,0);
    const pixels=read();
    let low=256,high=-1,left=256,right=-1;
    for(let i=0;i<65536;i++)if(pixels[i*4+3]>64){
        const x=i%256,y=i>>8;
        low=Math.min(low,y);high=Math.max(high,y);left=Math.min(left,x);right=Math.max(right,x);
    }
    if(high<=low)throw Error("No geometry for "+name);
    output.bounds[name]=[left,255-high,right+1,256-low];
    output.files[raid.id+"-"+name]=tga(pixels,256,256,4);
    item.dispose();
}
async function bake(){
    const results=[];
    for(const raid of source.raids){
        const result={id:raid.id,slug:raid.slug,files:{},bounds:{}};
        try { await landscape(raid,result); } catch(e) {throw Error(raid.slug+" "+e);}
        for(const [name,mesh] of Object.entries(raid.models))await portrait(raid,name,mesh,result);
        results.push(result);
    }
    return results;
}
// Keep virtual-time headless browsers alive through asynchronous texture decode.
const keepAlive=setInterval(()=>{},4);
bake().then(data=>document.body.textContent=JSON.stringify(data))
      .catch(error=>document.body.textContent=error.stack).finally(()=>clearInterval(keepAlive));
