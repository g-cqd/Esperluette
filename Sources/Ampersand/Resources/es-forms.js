export function mountForms(root=document,handlers={}){
  const listeners=[];
  for(const form of root.querySelectorAll("form[data-es-form]")){
    if(form.__esFormBound)continue;
    form.__esFormBound=true;
    const steps=Array.from(form.querySelectorAll("[data-es-step]"));
    const errEl=form.dataset.esErrBanner?document.getElementById(form.dataset.esErrBanner):null;
    const okEl=form.dataset.esOkBanner?document.getElementById(form.dataset.esOkBanner):null;
    const showStep=(idx)=>{steps.forEach((s,i)=>{s.hidden=i!==idx;});if(errEl)errEl.hidden=true;};
    const onClick=(e)=>{
      const nxt=e.target?.closest?.("[data-es-step-next]");
      if(nxt){
        const cur=steps.findIndex((s)=>!s.hidden);
        const inputs=cur>=0?steps[cur].querySelectorAll("input,select,textarea"):[];
        for(const inp of inputs){if(inp.reportValidity&&!inp.reportValidity())return;}
        showStep(Math.min(steps.length-1,cur+1));
        return;
      }
      const prv=e.target?.closest?.("[data-es-step-prev]");
      if(prv){
        const cur=steps.findIndex((s)=>!s.hidden);
        showStep(Math.max(0,cur-1));
      }
    };
    const onSubmit=async(e)=>{
      e.preventDefault();
      if(errEl)errEl.hidden=true;
      if(okEl)okEl.textContent="";
      const payload={};
      for(const el of form.elements){
        if(!el.name||el.disabled)continue;
        if(el.type==="checkbox")payload[el.name]=Boolean(el.checked);
        else if(el.type==="number")payload[el.name]=Number(el.value);
        else payload[el.name]=el.value;
      }
      const action=form.dataset.esAction||form.getAttribute("action");
      const res=await fetch(action,{
        method:(form.getAttribute("method")||"POST").toUpperCase(),
        headers:{"Content-Type":"application/json"},
        body:JSON.stringify(payload)
      });
      const data=await res.json().catch(()=>({}));
      if(!res.ok){
        if(errEl){errEl.textContent=data.error||`Request failed (${res.status})`;errEl.hidden=false;}
        return;
      }
      if(okEl)okEl.textContent=data.message||"Saved";
      if(form.dataset.esReset==="1")form.reset();
      if(form.dataset.esCloseDialog){const d=document.getElementById(form.dataset.esCloseDialog);if(d&&d.close)d.close();}
      const fn=handlers[form.dataset.esForm]||handlers["*"];
      if(fn)await fn(data,form,payload);
    };
    form.addEventListener("click",onClick);
    form.addEventListener("submit",onSubmit);
    listeners.push([form,"click",onClick],[form,"submit",onSubmit]);
  }
  return()=>listeners.forEach(([el,ev,fn])=>el.removeEventListener(ev,fn));
}
