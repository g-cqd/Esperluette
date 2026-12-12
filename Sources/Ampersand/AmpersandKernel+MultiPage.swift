extension AmpersandKernel {
    static let trustedTypesPolicySource = #"""
        function getTTPolicy(){
          const tt=globalThis.trustedTypes;
          if(!tt||typeof tt.createPolicy!=="function")return null;
          return globalThis.__ampTTPolicy||(globalThis.__ampTTPolicy=tt.createPolicy("esperluette",{
            createHTML:(s)=>s,
            createScriptURL:(u)=>{if(typeof u==="string"&&u.startsWith("/assets/js/"))return u;throw new TypeError("Blocked untrusted worker URL");}
          }));
        }
        """#

    static let routerSource = #"""
        export function parseServerFragment(html){
          const pol=getTTPolicy();
          const safe=pol?pol.createHTML(html):html;
          const doc=new DOMParser().parseFromString(safe,"text/html");
          const frag=document.createDocumentFragment();
          while(doc.body.firstChild)frag.appendChild(document.adoptNode(doc.body.firstChild));
          return frag;
        }
        export function createRouter({outlet,fragmentEndpoint="/__fragment",activeClass="",titles={},crumbEl=null,onRoute=null,beforeSwap=null}){
          async function navigate(path,push=true){
            const clean=(path||"/").split("?")[0]||"/";
            if(beforeSwap)beforeSwap(clean);
            const res=await fetch(`${fragmentEndpoint}?path=${encodeURIComponent(clean)}`);
            if(!res.ok)return false;
            const html=await res.text();
            outlet.replaceChildren(parseServerFragment(html));
            if(activeClass){
              for(const a of document.querySelectorAll("a[data-es-nav]")){
                a.classList.toggle(activeClass,a.getAttribute("href")===clean);
              }
            }
            if(crumbEl&&titles[clean])crumbEl.textContent=titles[clean];
            if(push&&location.pathname!==clean)history.pushState({path:clean},"",clean);
            if(onRoute)await onRoute(clean);
            return true;
          }
          const onClick=(e)=>{
            if(e.metaKey||e.ctrlKey||e.shiftKey||e.altKey)return;
            const a=e.target?.closest?.("a[data-es-nav]");
            if(!a)return;
            const href=a.getAttribute("href");
            if(!href||!href.startsWith("/"))return;
            e.preventDefault();
            navigate(href,true);
          };
          const onPop=()=>navigate(location.pathname,false);
          document.addEventListener("click",onClick);
          window.addEventListener("popstate",onPop);
          return{navigate,destroy:()=>{document.removeEventListener("click",onClick);window.removeEventListener("popstate",onPop);}};
        }
        """#

    static let formsSource = #"""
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
        """#

    static let dragDropSource = #"""
        export function bindDragDrop(root=document,{hoverClass="",onDrop}){
          let dragID=null;
          const onStart=(e)=>{
            const el=e.target?.closest?.("[data-es-drag-id]");
            if(!el)return;
            dragID=el.dataset.esDragId;
            e.dataTransfer?.setData("text/plain",dragID);
          };
          const onOver=(e)=>{
            const zone=e.target?.closest?.("[data-es-drop-zone]");
            if(!zone)return;
            e.preventDefault();
            if(hoverClass)zone.classList.add(hoverClass);
          };
          const onLeave=(e)=>{
            const zone=e.target?.closest?.("[data-es-drop-zone]");
            if(zone&&hoverClass)zone.classList.remove(hoverClass);
          };
          const onDropEv=(e)=>{
            const zone=e.target?.closest?.("[data-es-drop-zone]");
            if(!zone)return;
            e.preventDefault();
            if(hoverClass)zone.classList.remove(hoverClass);
            const id=e.dataTransfer?.getData("text/plain")||dragID;
            dragID=null;
            if(id&&onDrop)onDrop(id,zone.dataset.esDropZone,zone);
          };
          root.addEventListener("dragstart",onStart);
          root.addEventListener("dragover",onOver);
          root.addEventListener("dragleave",onLeave);
          root.addEventListener("drop",onDropEv);
          return()=>{
            root.removeEventListener("dragstart",onStart);
            root.removeEventListener("dragover",onOver);
            root.removeEventListener("dragleave",onLeave);
            root.removeEventListener("drop",onDropEv);
          };
        }
        """#

    static let commandPaletteSource = #"""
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
        """#

    static let wsSyncSource = #"""
        export function connectWS(path,{onOpen,onClose,onMessage,reconnectMs=1500}={}){
          let ws=null,closed=false,open=false;
          const proto=location.protocol==="https:"?"wss:":"ws:";
          function dial(){
            if(closed)return;
            ws=new WebSocket(`${proto}//${location.host}${path}`);
            ws.addEventListener("open",()=>{open=true;onOpen?.(ws);});
            ws.addEventListener("close",()=>{open=false;onClose?.();if(!closed)setTimeout(dial,reconnectMs);});
            ws.addEventListener("message",(ev)=>{
              let msg;try{msg=JSON.parse(ev.data);}catch{return;}
              onMessage?.(msg,ev.data);
            });
          }
          dial();
          return{
            isOpen:()=>open,
            send:(v)=>{if(ws&&ws.readyState===1)ws.send(typeof v==="string"?v:JSON.stringify(v));},
            close:()=>{closed=true;ws?.close();}
          };
        }
        export async function optimisticUpdate(getList,setList,matchFn,patchFn,requestFn,onError){
          const prev=getList();
          setList(prev.map((it)=>matchFn(it)?patchFn(it):it));
          try{
            const res=await requestFn();
            if(!res.ok){
              setList(prev);
              const err=await res.json().catch(()=>({error:`HTTP ${res.status}`}));
              onError?.(err,res.status);
              return null;
            }
            return await res.json().catch(()=>({}));
          }catch(e){
            setList(prev);
            onError?.({error:String(e)},0);
            return null;
          }
        }
        """#

    static func appendRuntimeStart(for f: Features, to defs: inout [String]) {
        defs.append("  function start(root=document){")
        defs.append(
            #"    for(const b of bindings){const els=root.querySelectorAll(`[data-es-b="${CSS.escape(b.id)}"]`);if(!els.length)continue;disposers.push(effect(()=>{const val=b.fn();for(const el of els){if(b.kind==="text"){const t=val==null?"":String(val);if(el.textContent!==t)el.textContent=t;}else if(b.kind==="attr"){if(val==null||val===false)el.removeAttribute(b.name);else el.setAttribute(b.name,val===true?"":String(val));}else if(b.kind==="class"){el.classList.toggle(b.cls,Boolean(val));}}}));}"#
        )
        if f.contains(.lists) {
            defs.append(
                #"    for(const l of lists){const host=root.getElementById?.(l.hostID)||root.querySelector(`#${CSS.escape(l.hostID)}`);const tpl=root.getElementById?.(l.tplID)||root.querySelector(`#${CSS.escape(l.tplID)}`);if(!host||!tpl)continue;const tplRoot=tpl.content.firstElementChild;const resolve=buildPathFn(tplRoot,l.selectors);defSignal(l.sigID,[]);disposers.push(effect(()=>{const items=get(l.sigID)||[];reconcileKeyed(host,items,(it)=>it[l.keyField],(it)=>{const row=tplRoot.cloneNode(true);l.applyFn(resolve(row),it);return row;},(row,it)=>l.applyFn(resolve(row),it));}));}"#
            )
        }
        if f.contains(.virtualList) {
            defs.append(
                #"    for(const v of vlists){const vp=root.getElementById?.(v.vpID),sp=root.getElementById?.(v.spID),le=root.getElementById?.(v.listID),tpl=root.getElementById?.(v.tplID);if(!vp||!sp||!le||!tpl)continue;const resolve=buildPathFn(tpl.content.firstElementChild,v.selectors);defSignal(v.sigID,[]);let curItems=[];const ctrl=mountVirtualList({viewport:vp,spacer:sp,listEl:le,templateEl:tpl,rowHeight:v.rowHeight,getTotal:()=>curItems.length,getRow:(i)=>curItems[i],bindRow:(row,it)=>v.applyFn(resolve(row),it)});disposers.push(ctrl.destroy);disposers.push(effect(()=>{curItems=get(v.sigID)||[];ctrl.refresh();}));}"#
            )
        }
        if f.contains(.table) {
            defs.append("    for(const t of tables)mountTable(root,t);")
        }
        if f.contains(.delegation) {
            defs.append(
                #"    for(const[ev,map]of handlersByEvent){const attr=`data-es-on-${ev}`;const fn=(e)=>{const t=e.target?.closest?.(`[${attr}]`);if(!t)return;const h=map.get(t.getAttribute(attr));if(h)h(e,t);};root.addEventListener(ev,fn);delegated.push([root,ev,fn]);}"#
            )
        }
        if f.contains(.dialogs) {
            defs.append(
                #"    const dlgClick=(e)=>{const ob=e.target?.closest?.("[data-es-open-dialog]");if(ob){const d=document.getElementById(ob.dataset.esOpenDialog);if(d&&d.showModal&&!d.open)d.showModal();return;}const cb=e.target?.closest?.("[data-es-close-dialog]");if(cb){const d=document.getElementById(cb.dataset.esCloseDialog)||cb.closest("dialog");if(d&&d.close)d.close();return;}if(e.target?.tagName==="DIALOG"&&e.target.hasAttribute("data-es-dialog")){const r=e.target.getBoundingClientRect();if(e.clientX<r.left||e.clientX>r.right||e.clientY<r.top||e.clientY>r.bottom)e.target.close();}};root.addEventListener("click",dlgClick);delegated.push([root,"click",dlgClick]);"#
            )
        }
        defs.append("  }")
    }
}
