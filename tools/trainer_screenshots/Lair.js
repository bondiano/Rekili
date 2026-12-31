// The same three 9-second chapters as the add-on. All geometry and textures
// come from the supplied local bundle. The browser does not talk to WoW.
const $ = selector => document.querySelector(selector);
const canvas = $("canvas");
const tabs = Array.from(document.querySelectorAll("nav button"));
const chapters = [
    ["Займи фланг", "Оставь передний сектор танку. Атакуй сбоку, чтобы не попасть под дыхание или удар хвостом.",
        "Танк держит Ониксию перед собой. Откуда будешь атаковать?",
        ["Сбоку", "За хвостом"], 0],
    ["Выйди из полосы огня", "При взлёте найди ближайший край полосы дыхания. Двигайся поперёк, затем продолжай ротацию.",
        "Глубокое дыхание направлено на тебя. Куда бежать?",
        ["Вдоль полосы", "За ближайший край"], 1],
    ["Освободи путь союзникам", "После приземления из трещин бьёт лава. Перейди на целую плиту и оставь соседям место для выхода.",
        "Под группой раскалились трещины. Что делать?",
        ["Разойтись по целым плитам", "Собраться на трещине"], 0]
];
const clamp = (x, a, b) => Math.min(b, Math.max(a, x));
const smooth = x => { x = clamp(x, 0, 1); return x*x*(3-2*x); };
const dot = (a,b) => a[0]*b[0]+a[1]*b[1]+a[2]*b[2];
const cross = (a,b) => [a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]];
const unit = a => a.map(x => x/Math.hypot(...a));
function product(a, b) {
    const m = new Float32Array(16);
    for (let c=0; c<4; c++) for (let r=0; r<4; r++)
        for (let k=0; k<4; k++) m[4*c+r] += a[4*k+r] * b[4*c+k];
    return m;
}
function camera(eye, at, aspect, fov, offset) {
    const z = unit(eye.map((x,i) => x-at[i]));
    const x = unit(cross([0,1,0], z)), y = cross(z, x);
    const view = [x[0],y[0],z[0],0, x[1],y[1],z[1],0, x[2],y[2],z[2],0, -dot(x,eye),-dot(y,eye),-dot(z,eye),1];
    const f = 1/Math.tan(fov/2), n=0.15, d=190;
    return product([f/aspect,0,0,0, 0,f,0,0, -offset,0,(d+n)/(n-d),-1, 0,0,2*d*n/(n-d),0], view);
}
function transform(x=0,y=0,z=0, angle=0, scale=1) {
    const c=Math.cos(angle)*scale, s=Math.sin(angle)*scale;
    return [c,0,-s,0, 0,scale,0,0, s,0,c,0, x,y,z,1];
}

const params = new URLSearchParams(location.search);
const state = {
    time:clamp(Number(params.get("t")) || 0,0,27), playing:!params.has("t") && !matchMedia("(prefers-reduced-motion: reduce)").matches,
    orbit:0, elevation:0, zoom:1, quiz:false, answers:[]
};
const phase = () => Math.min(2,Math.floor(state.time/9));
function updateText() {
    const i=phase(), t=state.time-9*i, [goal,detail,question,options,correct] = chapters[i];
    tabs.forEach((tab,k) => {
        if(i===k) tab.setAttribute("aria-current","step");
        else tab.removeAttribute("aria-current");
        tab.disabled=state.quiz;
    });
    $("#step").textContent="Фаза 0"+(i+1)+"   /   03";
    $("#goal").textContent=goal;
    $("#detail").textContent=detail;
    $("#quiz").textContent=state.quiz?"Вернуться к разбору":"Проверить себя";
    $("#next").textContent=i===2?"Сначала　↻":"Дальше　→";
    $(".choice").hidden=!state.quiz;
    $("footer").hidden=state.quiz;
    $(".hint").hidden=state.quiz;
    if(state.quiz){
        const answered = state.answers.length>i;
        $("#goal").textContent=answered ? (state.answers[i]?"Верно":"Попробуй иначе") : question;
        $("#step").textContent="Вопрос "+(i+1)+" / 3  ·  Верно "+state.answers.filter(Boolean).length;
        $("#detail").textContent=answered?detail:"";
        $(".choice").replaceChildren();
        (answered?[i===2?"Пройти ещё раз":"Следующий вопрос"]:options).forEach((label,index)=>{
            const button=document.createElement("button");
            button.textContent=label;
            button.onclick=()=>{
                if(answered){
                    if(i===2)state.answers=[];
                    jump((i+1)%3*9+3.1,false);
                } else {
                    state.answers.push(index===correct);
                    updateText();
                }
            };
            $(".choice").append(button);
        });
    }
    $("#play").setAttribute("aria-label",state.playing?"Пауза":"Смотреть");
    $("#icon").setAttribute("d",state.playing?"M5 3h5v18H5zM14 3h5v18h-5z":"M6 3l15 9-15 9Z");
    tickText(i,t);
}
function tickText(i,t) {
    $("#clock").textContent="0:"+String(Math.floor(state.time)).padStart(2,"0")+" / 0:27";
    $("#seek").value=state.time;
    $("#seek").style.setProperty("--progress",state.time/27*100+"%");
    $("#cue").textContent=!state.quiz && t>=2.2 && t<(i?5.3:4.2) ?
        (i? (i===1?"Глубокое дыхание":"Извержение лавы") : "Огненное дыхание · "+(Math.ceil(42-10*t)/10).toFixed(1).replace(".",",")+" с") : "";
}
let render = () => {};
function jump(time,playing){
    state.time=clamp(time,0,27);
    state.playing=playing&&state.time<27;
    updateText();
    render();
}
$("#play").onclick=()=>jump(state.time===27?0:state.time,!state.playing);
$("#again").onclick=()=>jump(phase()*9,true);
$("#next").onclick=()=>jump((phase()+1)%3*9,true);
$("#seek").oninput=e=>jump(Number(e.target.value),false);
$("#quiz").onclick=()=>{state.quiz=!state.quiz;state.answers=[];jump(state.quiz?3.1:0,false);};
tabs.forEach((tab,i)=>tab.onclick=()=>jump(i*9,true));
window.addEventListener("keydown",event=>{
    if(event.altKey || event.ctrlKey || event.metaKey || event.target.matches("input,button"))return;
    if(state.quiz){
        if(event.key==="Escape")$("#quiz").click();
        if(["1","2"].includes(event.key))$(".choice").children[Number(event.key)-1]?.click();
    } else if(event.key===" "){
        event.preventDefault();$("#play").click();
    } else if(event.key==="ArrowRight"||event.key==="ArrowLeft")jump(state.time+(event.key==="ArrowLeft"?-1:1),false);
});
let cursor;
canvas.onpointerdown=e=>{cursor=[e.clientX,e.clientY];canvas.setPointerCapture(e.pointerId);};
canvas.onpointermove=e=>{
    if(!cursor)return;
    state.orbit+=(e.clientX-cursor[0])*.008;
    state.elevation=clamp(state.elevation+(e.clientY-cursor[1])*.04,-5,9);
    cursor=[e.clientX,e.clientY];render();
};
canvas.onlostpointercapture=()=>cursor=null;
canvas.onwheel=e=>{
    if(e.ctrlKey||e.metaKey)return;
    e.preventDefault();state.zoom=clamp(state.zoom*Math.exp(e.deltaY*.001),.75,1.3);render();
};
canvas.ondblclick=()=>{state.orbit=0;state.elevation=0;state.zoom=1;render();};
async function start(){
    const gl=canvas.getContext("webgl2",{alpha:false,antialias:true});
    if(!gl)throw new Error("Для просмотра нужен WebGL 2. Проверь аппаратное ускорение браузера.");
    const {arena,onyxia,onyfly,whelp}=source.meshes;
    const load=(mesh,alt)=>loadLairMesh(gl,mesh,source.textures,alt);
    const [cave,dragon,young]=await Promise.all([load(arena),load(onyxia,onyfly),load(whelp)]);
    function resize(){
        const dpr=Math.min(devicePixelRatio,2);
        canvas.width=Math.round(canvas.clientWidth*dpr);
        canvas.height=Math.round(canvas.clientHeight*dpr);
        gl.viewport(0,0,canvas.width,canvas.height);render();
    }
    render=()=>{
        const t=state.time, a=canvas.width/canvas.height;
        const up=smooth((t-9)/1.25)*(1-smooth((t-18)/1.25));
        const bob=.32*Math.sin((t-10)*3)*up;
        const last=smooth((t-17.5)/2);
        const yaw=state.orbit+.77+up*.09+last*1.21+.052*Math.sin(t*.56);
        const radius=(31+14*up+1.5*last)*state.zoom;
        const eye=[Math.sin(yaw)*radius, 10.6+17*up+10*last+state.elevation, Math.cos(yaw)*radius];
        const vp=camera(eye,[-1.3,5.25+8.8*up-last*1.3,0],a,Math.min(1.67,(.69+up*.25+.06*last)*Math.max(1,1.5/a)), smooth((a-1)/.4)*(.085+.135*up));
        gl.clearColor(.09,.045,.052,1);gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT);
        cave.draw(0,transform(),vp,[.82,.74,.78],eye,t);
        const pose=up*(.96+.04*Math.cos(t*3));
        dragon.draw(pose,transform(0,.06+bob+.07*Math.sin(t*2.7),0,-.05*Math.sin(t*1.1)),vp,[1.15,1.09,1.11],eye,t);
        if(t>=10 && t<20){
            const move=clamp((t-10)*1.5,0,12);
            for(let k=0;k<4;k++){
                const z=(k%2?1:-1)*(18+2*Math.floor(k/2)-move);
                young.draw(0,transform(6+k*2,1.1+.5*Math.sin(t*4+k),z,z>0?1.8:-1.6,1.45),vp,[1,1,1],eye,t);
            }
        }
        document.documentElement.dataset.frame=String(t);
    };
    let last=performance.now(), request;
    function frame(stamp){
        const elapsed=Math.min(.1,Math.max(0,(stamp-last)/1000));
        last=stamp;
        if(state.playing&&!document.hidden) {
            const old=phase();state.time=Math.min(27,state.time+elapsed);
            if(state.time===27)state.playing=false;
            if(old!==phase()||!state.playing)updateText();else tickText(phase(),state.time%9);
            render();
        }
        request=requestAnimationFrame(frame);
    }
    window.addEventListener("resize",resize);
    window.addEventListener("pagehide",e=>{
        if(e.persisted)return;
        cancelAnimationFrame(request);
        window.removeEventListener("resize",resize);
        for(const mesh of [cave,dragon,young])mesh.dispose();
    });
    resize();updateText();$("#problem").hidden=true;
    document.documentElement.dataset.ready="true";
    request=requestAnimationFrame(frame);
}
start().catch(e=>{ $("#problem").textContent="Не удалось показать Логово. "+e.message;console.error(e); });
