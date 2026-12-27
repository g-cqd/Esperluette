extension AmpersandKernel {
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
        if f.contains(.codeEditor) {
            defs.append(
                "    for(const ed of editors)disposers.push(mountCodeEditor(root,ed,get,set,effect,delegated));"
            )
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
