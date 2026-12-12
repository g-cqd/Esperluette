export function mountCommandPalette({dialog,input,listEl,itemClass="",activeClass="",getItems}){
  let idx=0,filtered=[];
  function render(){
    const q=(input.value||"").trim().toLowerCase();
    filtered=(getItems()||[]).filter((it)=>!q||it.label.toLowerCase().includes(q));
    if(idx>=filtered.length)idx=0;
    const frag=document.createDocumentFragment();
    filtered.forEach((it,i)=>{
      const div=document.createElement("div");
      div.className=itemClass+(i===idx&&activeClass?` ${activeClass}`:"");
      const l=document.createElement("span");l.textContent=it.label;
      const k=document.createElement("span");k.textContent=it.hint||"";
      div.append(l,k);
      div.addEventListener("click",()=>{dialog.close();it.run();});
      frag.appendChild(div);
    });
    listEl.replaceChildren(frag);
  }
  function open(){if(!dialog.open)dialog.showModal();input.value="";idx=0;render();input.focus();}
  const onKey=(e)=>{
    if((e.metaKey||e.ctrlKey)&&e.key.toLowerCase()==="k"){e.preventDefault();if(dialog.open)dialog.close();else open();return;}
    if(!dialog.open)return;
    if(e.key==="ArrowDown"){e.preventDefault();idx=Math.min(filtered.length-1,idx+1);render();}
    else if(e.key==="ArrowUp"){e.preventDefault();idx=Math.max(0,idx-1);render();}
    else if(e.key==="Enter"&&filtered[idx]){e.preventDefault();dialog.close();filtered[idx].run();}
  };
  input.addEventListener("input",()=>{idx=0;render();});
  window.addEventListener("keydown",onKey);
  return{open,render,destroy:()=>window.removeEventListener("keydown",onKey)};
}
