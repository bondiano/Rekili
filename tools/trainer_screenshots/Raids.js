const $ = selector => document.querySelector(selector);
const canvas = $("canvas"), menu=$("#menu");
const gl = canvas.getContext("webgl2",{alpha:false, antialias:true});
const raids=source.raids;
const titles={"barrow-deeps":"Обитель","hyjal-summit":"Вершина Хиджала","onyxias-lair":"Логово Ониксии"};
const params=new URLSearchParams(location.search);
const pad=n=>String(n).padStart(2,"0");
const format=t=>Math.floor(t/60)+":"+pad(Math.floor(t%60));
const state={mode:"fight",time:0,orbit:0,elevation:0,zoom:1,playing:false,answers:[]};
let index=0,scene,token=0,hoverTime=0;
const boss=()=>raids[index];
const parts=()=>state.mode==="fight"?boss().stages:boss().questions;
const duration=()=>parts().length*9;
const step=()=>Math.min(parts().length-1,Math.floor(state.time/9));
const reduceMotion=matchMedia("(prefers-reduced-motion: reduce)").matches;

function render(){
    if(!scene)return;
    const stage=step();
    scene.draw({...state,stage,clock:state.time-9*stage,training:state.mode!=="fight"});
    document.documentElement.dataset.frame=boss().id+"-"+stage;
}
function clock(){
    $("#clock").textContent=format(state.time)+"  /  "+format(duration());
    $("#seek").value=state.time;
    document.querySelectorAll(".playbar i").forEach((el,i)=>{
        el.style.width=clamp(state.time/9-i,0,1)*100+"%";
    });
}
function play(on){
    state.playing=!!on&&state.mode!=="test";
    $("#play").setAttribute("aria-label",state.playing?"Пауза":"Смотреть");
    $("#playIcon").setAttribute("d",state.playing?"M5 3h5v18H5zM14 3h5v18h-5z":"M6 3l15 9-15 9Z");
}
function describe(){
    const i=step(), quiz=state.mode==="test", fight=state.mode==="fight";
    const q=boss().questions[i], chosen=state.answers.length>i;
    $("#name").textContent=boss().name;
    $("#name").classList.toggle("long",boss().name.length>14);
    $("#raid").textContent=titles[boss().raid];
    $("#number").textContent=pad(index+1)+" / "+pad(raids.length);
    for(const id of ["fight","mechanics","test"])$("#"+id).setAttribute("aria-pressed",String(state.mode===id));
    $("#test").textContent=quiz?"К разбору":"Проверить себя";
    $("#answer").hidden=!quiz;
    $(".playbar").hidden=quiz;
    $("footer").hidden=quiz;
    $("#answer").replaceChildren();
    $("#step").textContent=(quiz?"Вопрос":fight?"Этап":"Механика")+"  "+pad(i+1)+" / "+pad(parts().length);
    $("#trigger").textContent=fight?parts()[i][1]:quiz?"Верно "+state.answers.filter(Boolean).length+" из 3":"";
    $("#goal").textContent=fight?parts()[i][0]:quiz&&chosen?(state.answers[i]?"Верно":"Разберём ошибку"):q[1];
    $("#detail").textContent=fight?parts()[i][2]:quiz&&!chosen?"":q[2].replace(/[.]?$/, ". ")+q[4];
    $("#prev").disabled=i===0;
    $("#next span").textContent=i===parts().length-1?"Сначала":"Дальше";
    if(quiz){
        const correct=(boss().id+i)%2;
        const buttons=chosen?[i===2?"Пройти заново":"Следующий вопрос"]:correct?[q[3],q[2]]:[q[2],q[3]];
        buttons.forEach((text,n)=>{
            const button=document.createElement("button");
            if(!chosen){
                const k=document.createElement("b");k.textContent=n+1;button.append(k);
            }
            button.append(text);
            button.onclick=()=>{
                if(chosen){
                    if(i===2)state.answers=[];
                    jump((i+1)%3*9+3.1,false);
                }else{
                    state.answers.push(n===correct);
                    describe();
                }
            };
            $("#answer").append(button);
        });
    }
}
function jump(time,playing){
    state.time=clamp(time,0,duration());
    play(playing&&state.time<duration());
    describe();clock();render();
}
function mode(name,time=0,playing=false){
    state.mode=name;
    state.answers=[];
    const bar=$(".playbar"), seek=$("#seek");
    bar.replaceChildren();
    parts().forEach(()=>{
        const track=document.createElement("button");
        track.tabIndex=-1;track.setAttribute("aria-hidden","true");
        track.append(document.createElement("i"));bar.append(track);
    });
    seek.max=duration();
    bar.append(seek);
    jump(name==="test"?3.1:time,playing);
}

function reset(){
    state.orbit=0;state.elevation=0;state.zoom=1;
}
function problem(message){
    $("#issue").textContent=message;
    $("#issue").hidden=false;
    play(false);
}
async function selectBoss(next, time=0, playing=!reduceMotion, tab="fight"){
    const generation=++token;
    if(menu.open)menu.close();
    if(scene)scene.dispose();
    scene=null;
    index=(next+raids.length)%raids.length;
    const raid=boss();
    reset();
    document.title=raid.name+" · Rekili";
    document.querySelectorAll(".raid button").forEach(b=>b.toggleAttribute("aria-current",Number(b.dataset.id)===raid.id));
    problem("Загружаю арену…");
    mode(tab,time,false);
    if(!gl){problem("Для просмотра нужен браузер с WebGL 2.");return;}
    try{
        const ready=await makeScene(gl,raid,source);
        if(generation!==token){ready.dispose();return;}
        scene=ready;
        render();
        $("#issue").hidden=true;
        play(playing&&state.time<duration());
        document.documentElement.dataset.ready=raid.id;
    }catch(error){
        if(generation===token)problem("Не удалось открыть арену. "+error.message);
        console.error(error);
    }
}
function navigate(n){
    const target=(n+raids.length)%raids.length;
    location.hash=raids[target].id;
    return selectBoss(target);
}
function catalogue(){
    const columns=[document.createElement("div"),document.createElement("div")];
    $("#lists").append(...columns);
    for(const [key,name] of Object.entries(titles)){
        const block=document.createElement("section");block.className="raid";
        const title=document.createElement("div");title.className="kicker";title.textContent=name;block.append(title);
        columns[key==="hyjal-summit"?1:0].append(block);
        raids.forEach((raid,i)=>{
            if(raid.raid!==key)return;
            const button=document.createElement("button"), number=document.createElement("b");
            number.textContent=pad(i+1);
            button.dataset.id=raid.id;
            button.append(number,raid.name);
            button.onclick=()=>navigate(i);
            block.append(button);
        });
    }
    $("#choose").onclick=()=>{play(false);menu.showModal();};
    $("#close").onclick=()=>menu.close();
    menu.onclick=e=>{if(e.target===menu)menu.close();};
}
$("#fight").onclick=()=>mode("fight",0,!reduceMotion);
$("#mechanics").onclick=()=>mode("mechanics",0,!reduceMotion);
$("#test").onclick=()=>mode(state.mode==="test"?"fight":"test");
$("#before").onclick=()=>navigate(index-1);
$("#after").onclick=()=>navigate(index+1);
$("#play").onclick=()=>jump(state.time>=duration()?0:state.time,!state.playing);
$("#again").onclick=()=>jump(step()*9,true);
$("#next").onclick=()=>jump((step()+1)%parts().length*9,!reduceMotion);
$("#prev").onclick=()=>jump(Math.max(0,step()-1)*9,!reduceMotion);
$("#seek").oninput=e=>jump(Number(e.target.value),false);
$("#reset").onclick=()=>{reset();render();};
window.addEventListener("hashchange",()=>{
    const i=raids.findIndex(r=>r.id===Number(location.hash.slice(1)));
    if(i!==-1&&index!==i)selectBoss(i);
});
window.addEventListener("keydown",event=>{
    if(event.altKey||event.ctrlKey||event.metaKey||menu.open||event.target.matches("input"))return;
    if(state.mode==="test"){
        if(event.key==="Escape")mode("fight");
        if(["1","2"].includes(event.key))$("#answer").children[Number(event.key)-1]?.click();
    }else if(event.key===" "&&!event.target.matches("button")){
        event.preventDefault();$("#play").click();
    }else if(event.key==="ArrowRight"||event.key==="ArrowLeft"){
        event.preventDefault();jump(state.time+(event.key==="ArrowLeft"?-1:1),false);
    }
});
let cursor;
canvas.onpointerdown=e=>{cursor=[e.clientX,e.clientY];canvas.setPointerCapture(e.pointerId);};
canvas.onpointermove=e=>{
    if(!cursor)return;
    state.orbit+=(e.clientX-cursor[0])*.008;
    state.elevation=clamp(state.elevation+(e.clientY-cursor[1])*.004,-.21,.85);
    cursor=[e.clientX,e.clientY];render();
};
canvas.onlostpointercapture=()=>cursor=null;
canvas.onwheel=e=>{
    if(e.ctrlKey||e.metaKey)return;
    e.preventDefault();state.zoom=clamp(state.zoom*Math.exp(e.deltaY*.001),.68,1.5);render();
};
canvas.ondblclick=()=>{reset();render();};
function resize(){
    if(!gl)return;
    const scale=Math.min(devicePixelRatio,2,2200/canvas.clientWidth);
    canvas.width=Math.round(canvas.clientWidth*scale);canvas.height=Math.round(canvas.clientHeight*scale);
    render();
}
function frame(now){
    const dt=clamp((now-hoverTime)/1000,0,.12);
    hoverTime=now;
    if(state.playing&&scene&&!document.hidden&&!menu.open){
        const i=step();
        state.time=Math.min(duration(),state.time+dt);
        if(state.time===duration())play(false);
        if(step()!==i)describe();
        clock();render();
    }
    requestAnimationFrame(frame);
}
window.addEventListener("resize",resize);
window.addEventListener("pagehide",e=>{if(!e.persisted){token++;scene?.dispose();scene=null;}});
canvas.addEventListener("webglcontextlost",e=>{e.preventDefault();problem("Восстановление 3D-сцены…");});
canvas.addEventListener("webglcontextrestored",()=>selectBoss(index,state.time,false,state.mode));
function startViewer(){
    catalogue();resize();
    const id=Number(location.hash.slice(1)||params.get("boss"));
    const tab=["test","mechanics"].includes(params.get("tab"))?params.get("tab"):"fight";
    selectBoss(Math.max(0,raids.findIndex(r=>r.id===id)),Number(params.get("t"))||0,!params.has("t")&&!reduceMotion,tab);
    requestAnimationFrame(frame);
}
startViewer();
