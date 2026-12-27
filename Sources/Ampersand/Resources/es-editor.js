function compileCodeTokenizer(rules){
  const re=rules.map(r=>({cls:r.cls,rx:new RegExp(r.pattern,"y")}));
  return(src)=>{
    const frag=document.createDocumentFragment();
    let i=0,n=src.length,plain="";
    const flush=()=>{if(plain){frag.appendChild(document.createTextNode(plain));plain="";}};
    while(i<n){
      let matched=false;
      for(let k=0;k<re.length;k++){
        const rule=re[k];rule.rx.lastIndex=i;
        const m=rule.rx.exec(src);
        if(m&&m[0].length>0){
          flush();
          const sp=document.createElement("span");
          sp.className=rule.cls;
          sp.textContent=m[0];
          frag.appendChild(sp);
          i+=m[0].length;matched=true;break;
        }
      }
      if(!matched){plain+=src[i];i++;}
    }
    flush();
    if(src.endsWith("\n"))frag.appendChild(document.createTextNode(" "));
    return frag;
  };
}
export function mountCodeEditor(root,cfg,getSignal,setSignal,effectFn,delegated){
  const ta=root.getElementById?.(cfg.textareaID)||root.querySelector(`#${CSS.escape(cfg.textareaID)}`);
  const ov=root.getElementById?.(cfg.overlayID)||root.querySelector(`#${CSS.escape(cfg.overlayID)}`);
  if(!ta||!ov)return()=>{};
  const tokenize=compileCodeTokenizer(cfg.rules||[]);
  const tabStr=" ".repeat(cfg.tabWidth||4);
  const paint=(code)=>{ov.replaceChildren(tokenize(code));};
  const syncScroll=()=>{ov.scrollTop=ta.scrollTop;ov.scrollLeft=ta.scrollLeft;};
  const onInput=()=>{setSignal(cfg.signalID,ta.value);paint(ta.value);syncScroll();};
  const onKey=(e)=>{
    if(e.key==="Tab"){
      e.preventDefault();
      const s=ta.selectionStart,en=ta.selectionEnd,v=ta.value;
      ta.value=v.slice(0,s)+tabStr+v.slice(en);
      ta.selectionStart=ta.selectionEnd=s+tabStr.length;
      onInput();
    }
  };
  ta.addEventListener("input",onInput);
  ta.addEventListener("scroll",syncScroll);
  ta.addEventListener("keydown",onKey);
  delegated.push([ta,"input",onInput],[ta,"scroll",syncScroll],[ta,"keydown",onKey]);
  return effectFn(()=>{
    const v=getSignal(cfg.signalID);
    const s=v==null?"":String(v);
    if(ta.value!==s)ta.value=s;
    paint(s);
    syncScroll();
  });
}
