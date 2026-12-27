export function mountVirtualList({
  viewport,spacer,listEl,templateEl,rowHeight,overscan=6,
  getTotal,getRow,bindRow,fetchRange,pageSize=200,maxPages=8
}){
  let rafId=0,lastTotal=-1,lastStart=-1,lastEnd=-1,gen=0;
  const pool=new Map(),free=[],pages=new Map(),inflight=new Set();
  function ensurePage(pageIdx){
    if(!fetchRange||pages.has(pageIdx)||inflight.has(pageIdx))return;
    inflight.add(pageIdx);
    const myGen=gen,offset=pageIdx*pageSize;
    Promise.resolve(fetchRange(offset,pageSize)).then((rows)=>{
      inflight.delete(pageIdx);
      if(myGen!==gen||!Array.isArray(rows))return;
      pages.set(pageIdx,rows);
      if(pages.size>maxPages){const oldest=pages.keys().next().value;pages.delete(oldest);}
      render(true);
    }).catch(()=>inflight.delete(pageIdx));
  }
  function readRow(i){
    if(!fetchRange)return getRow(i);
    const p=Math.floor(i/pageSize),arr=pages.get(p);
    if(arr){pages.delete(p);pages.set(p,arr);return arr[i-p*pageSize];}
    ensurePage(p);
    return null;
  }
  function render(force=false){
    rafId=0;
    const total=getTotal();
    if(total!==lastTotal){spacer.style.height=`${total*rowHeight}px`;lastTotal=total;}
    const st=viewport.scrollTop,vh=viewport.clientHeight||480;
    const start=Math.max(0,Math.floor(st/rowHeight)-overscan);
    const end=Math.min(total,Math.ceil((st+vh)/rowHeight)+overscan);
    if(!force&&start===lastStart&&end===lastEnd)return;
    lastStart=start;lastEnd=end;
    if(fetchRange&&end>start){
      const p0=Math.floor(start/pageSize),p1=Math.floor((end-1)/pageSize);
      for(let p=p0;p<=p1;p++)ensurePage(p);
    }
    for(const[idx,el]of pool){if(idx<start||idx>=end){pool.delete(idx);free.push(el);}}
    let frag=null;
    for(let i=start;i<end;i++){
      let el=pool.get(i);
      const item=readRow(i);
      if(el){if(force&&item)bindRow(el,item,i);continue;}
      if(!item)continue;
      if(free.length){el=free.pop();if(el.hidden)el.hidden=false;}
      else{
        el=templateEl.content.firstElementChild.cloneNode(true);
        el.style.position="absolute";el.style.top="0";el.style.left="0";el.style.right="0";el.style.height=`${rowHeight}px`;
        if(!frag)frag=document.createDocumentFragment();
        frag.appendChild(el);
      }
      pool.set(i,el);
      el.style.transform=`translate3d(0,${i*rowHeight}px,0)`;
      bindRow(el,item,i);
    }
    for(let i=0;i<free.length;i++){if(!free[i].hidden)free[i].hidden=true;}
    if(frag)listEl.appendChild(frag);
  }
  const schedule=()=>{if(!rafId)rafId=requestAnimationFrame(()=>render(false));};
  viewport.addEventListener("scroll",schedule,{passive:true});
  render(true);
  return{
    refresh:()=>render(true),
    resetCache:()=>{gen++;pages.clear();inflight.clear();for(const el of pool.values())free.push(el);pool.clear();lastStart=-1;lastEnd=-1;render(true);},
    destroy:()=>{gen++;viewport.removeEventListener("scroll",schedule);}
  };
}
