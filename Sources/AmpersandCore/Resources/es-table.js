function mountTable(root,t){
  const tbody=root.getElementById?.(t.tbodyID);
  const tpl=root.getElementById?.(t.tplID);
  if(!tbody||!tpl)return;
  const tplRoot=tpl.content.firstElementChild;
  const resolve=buildPathFn(tplRoot,t.selectors);
  defSignal(t.sigID,[]);
  let q="",sortCol=null,sortDir=1,pageSize=t.pageSize||10,pageIdx=0,lastSlice=[];
  const facets=new Map(),selected=new Set(),hidden=new Set();
  const searchEl=root.getElementById?.(t.id+"-search");
  const sizeEl=root.getElementById?.(t.id+"-size");
  const summaryEl=root.getElementById?.(t.id+"-summary");
  const pageEl=root.getElementById?.(t.id+"-page");
  const resetEl=root.getElementById?.(t.id+"-reset");
  const chkAll=root.getElementById?.(t.id+"-chk-all");
  const pFirst=root.getElementById?.(t.id+"-pg-first");
  const pPrev=root.getElementById?.(t.id+"-pg-prev");
  const pNext=root.getElementById?.(t.id+"-pg-next");
  const pLast=root.getElementById?.(t.id+"-pg-last");
  const render=()=>{
    const all=get(t.sigID)||[];
    const ql=q.trim().toLowerCase();
    let rows=all.filter((it)=>{
      if(ql&&!t.searchFields.some((f)=>String(it[f]??"").toLowerCase().includes(ql)))return false;
      for(const[f,set]of facets){if(set.size&&!set.has(String(it[f]??"")))return false;}
      return true;
    });
    if(sortCol){rows=[...rows].sort((a,b)=>String(a[sortCol]??"").localeCompare(String(b[sortCol]??""))*sortDir);}
    const pages=Math.max(1,Math.ceil(rows.length/pageSize));
    if(pageIdx>=pages)pageIdx=pages-1;
    const slice=rows.slice(pageIdx*pageSize,(pageIdx+1)*pageSize);
    lastSlice=slice;
    reconcileKeyed(tbody,slice,(it)=>it[t.keyField],(it)=>{
      const tr=tplRoot.cloneNode(true);
      t.applyFn(resolve(tr),it,selected.has(String(it[t.keyField])));
      return tr;
    },(tr,it)=>t.applyFn(resolve(tr),it,selected.has(String(it[t.keyField]))));
    const selCount=rows.filter((it)=>selected.has(String(it[t.keyField]))).length;
    if(summaryEl)summaryEl.textContent=`${selCount} of ${rows.length} row(s) selected.`;
    if(pageEl)pageEl.textContent=`Page ${pageIdx+1} of ${pages}`;
    if(resetEl)resetEl.hidden=!(ql||Array.from(facets.values()).some((s)=>s.size>0));
    if(chkAll)chkAll.checked=slice.length>0&&slice.every((it)=>selected.has(String(it[t.keyField])));
    if(pFirst)pFirst.disabled=pageIdx<=0;
    if(pPrev)pPrev.disabled=pageIdx<=0;
    if(pNext)pNext.disabled=pageIdx>=pages-1;
    if(pLast)pLast.disabled=pageIdx>=pages-1;
    for(const col of t.hideableCols||[]){
      const hide=hidden.has(col);
      for(const cell of root.querySelectorAll(`[data-es-tcol="${t.id}:${col}"]`))cell.hidden=hide;
    }
  };
  const listen=(el,ev,fn)=>{if(el){el.addEventListener(ev,fn);delegated.push([el,ev,fn]);}};
  listen(searchEl,"input",(e)=>{q=e.target.value;pageIdx=0;render();});
  listen(sizeEl,"change",(e)=>{pageSize=Number(e.target.value)||10;pageIdx=0;render();});
  listen(resetEl,"click",()=>{q="";if(searchEl)searchEl.value="";facets.clear();pageIdx=0;render();});
  listen(pFirst,"click",()=>{pageIdx=0;render();});
  listen(pPrev,"click",()=>{pageIdx=Math.max(0,pageIdx-1);render();});
  listen(pNext,"click",()=>{pageIdx++;render();});
  listen(pLast,"click",()=>{pageIdx=99999;render();});
  listen(chkAll,"change",()=>{
    for(const it of lastSlice){const k=String(it[t.keyField]);if(chkAll.checked)selected.add(k);else selected.delete(k);}
    render();
  });
  listen(tbody,"change",(e)=>{
    const c=e.target?.closest?.("[data-es-tchk]");if(!c)return;
    const k=c.dataset.esTchk;if(c.checked)selected.add(k);else selected.delete(k);render();
  });
  listen(root,"click",(e)=>{
    const sb=e.target?.closest?.(`[data-es-tsort^="${t.id}:"]`);
    if(sb){const c=sb.dataset.esTsort.slice(t.id.length+1);if(sortCol===c)sortDir=-sortDir;else{sortCol=c;sortDir=1;}render();return;}
    const fb=e.target?.closest?.(`[data-es-tfacet^="${t.id}:"]`);
    if(fb){const[,f,v]=fb.dataset.esTfacet.split(":");let s=facets.get(f);if(!s){s=new Set();facets.set(f,s);}if(s.has(v))s.delete(v);else s.add(v);pageIdx=0;render();return;}
    const cb=e.target?.closest?.(`[data-es-tvis^="${t.id}:"]`);
    if(cb){const c=cb.dataset.esTvis.slice(t.id.length+1);if(hidden.has(c))hidden.delete(c);else hidden.add(c);render();}
  });
  disposers.push(effect(()=>{get(t.sigID);render();}));
}
