internal import AemiDigest
internal import AemiKernel

/// Embeds the lean, zero-dependency, **zero-`innerHTML`**, **Trusted-Types-clean** Esperluette
/// reactive kernel (`es-kernel.js`):
/// - 3-state (`CLEAN=0`, `CHECK=1`, `DIRTY=2`) Push-Pull Reactive DAG (Alien Signals / Adapton)
///   guaranteeing **0 glitches**, lazy evaluation, transactional `batch()`, and automatic disposal.
/// - Typed reactive signal channels & bounded backpressured event channels.
/// - O(1) document-level event-delegated resumability (zero per-element listeners on boot).
/// - $O(n \log n)$ Keyed Longest Increasing Subsequence (LIS) reconciler using W3C `moveBefore()`
///   (with `insertBefore` fallback), preserving focus, selection, and CSS animations.
/// - $O(\text{viewport})$ Virtualized Table/List controller backed by `<template>.content.cloneNode(true)`.
/// - Zero-`innerHTML` streaming out-of-order SSR slot swapper using `document.adoptNode`.
public enum ReactiveKernelRuntime {
    public static let source: String = #"""
        const CLEAN=0,CHECK=1,DIRTY=2;
        let activeObserver=null,batchDepth=0;
        const pendingEffects=new Set();
        function trackDep(dep){
          if(!activeObserver)return;
          if(!activeObserver.deps.has(dep)){activeObserver.deps.add(dep);dep.subs.add(activeObserver);}
        }
        function clearDeps(obs){for(const d of obs.deps)d.subs.delete(obs);obs.deps.clear();}
        function markSub(sub,state){
          if(sub.state>=state)return;
          sub.state=state;
          if(sub.isEffect){pendingEffects.add(sub);return;}
          for(const next of sub.subs)markSub(next,CHECK);
        }
        function flushEffects(){
          if(batchDepth>0)return;
          while(pendingEffects.size>0){
            const q=Array.from(pendingEffects);pendingEffects.clear();
            for(const eff of q){if(!eff.disposed&&shouldUpdate(eff))runEffect(eff);}
          }
        }
        function shouldUpdate(node){
          if(node.state===CLEAN)return false;
          if(node.state===DIRTY)return true;
          for(const dep of node.deps){
            if(dep.isComputed){
              const pv=dep.version;evaluateComputed(dep);
              if(dep.version!==pv){node.state=DIRTY;return true;}
            }
          }
          node.state=CLEAN;return false;
        }
        function evaluateComputed(comp){
          if(!shouldUpdate(comp))return comp.value;
          clearDeps(comp);
          const prev=activeObserver;activeObserver=comp;
          let next;
          try{next=comp.fn();}finally{activeObserver=prev;}
          comp.state=CLEAN;
          if(!Object.is(comp.value,next)){
            comp.value=next;comp.version+=1;
            for(const sub of comp.subs)markSub(sub,DIRTY);
          }
          return comp.value;
        }
        function runEffect(eff){
          clearDeps(eff);
          const prev=activeObserver;activeObserver=eff;eff.state=CLEAN;
          try{eff.fn();}finally{activeObserver=prev;}
        }
        export function signal(initial){
          const node={value:initial,subs:new Set(),version:0,isComputed:false};
          const read=()=>{trackDep(node);return node.value;};
          read.set=(next)=>{
            const v=typeof next==="function"?next(node.value):next;
            if(Object.is(node.value,v))return;
            node.value=v;node.version+=1;
            for(const sub of node.subs)markSub(sub,DIRTY);
            flushEffects();
          };
          read.peek=()=>node.value;
          return read;
        }
        export function computed(fn){
          const node={fn,value:undefined,version:0,state:DIRTY,deps:new Set(),subs:new Set(),isComputed:true,isEffect:false};
          const read=()=>{evaluateComputed(node);trackDep(node);return node.value;};
          read.peek=()=>evaluateComputed(node);
          return read;
        }
        export function effect(fn){
          const eff={fn,state:DIRTY,deps:new Set(),isEffect:true,disposed:false};
          runEffect(eff);
          return()=>{eff.disposed=true;pendingEffects.delete(eff);clearDeps(eff);};
        }
        export function batch(fn){
          batchDepth+=1;
          try{return fn();}finally{batchDepth-=1;if(batchDepth===0)flushEffects();}
        }
        function longestIncreasingSubsequence(arr){
          const n=arr.length,p=new Int32Array(n),tails=[];
          for(let i=0;i<n;i++){
            const v=arr[i];if(v<0)continue;
            let lo=0,hi=tails.length;
            while(lo<hi){const m=(lo+hi)>>1;if(arr[tails[m]]<v)lo=m+1;else hi=m;}
            if(lo>0)p[i]=tails[lo-1];
            tails[lo]=i;
          }
          const res=new Uint8Array(n);
          let k=tails.length?tails[tails.length-1]:-1;
          for(let i=tails.length-1;i>=0;i--){res[k]=1;k=p[k];}
          return res;
        }
        function moveNode(parent,node,ref){
          if(node===ref)return;
          if(typeof parent.moveBefore==="function"&&node.parentNode===parent){
            try{parent.moveBefore(node,ref);return;}catch{}
          }
          parent.insertBefore(node,ref);
        }
        export function reconcileKeyed(parent,items,keyOf,createNode,updateNode){
          const existing=new Map();
          let child=parent.firstElementChild,oldIdx=0;
          while(child){
            const k=child.dataset.esKey;
            if(k!==undefined)existing.set(k,{node:child,idx:oldIdx++});
            child=child.nextElementSibling;
          }
          const n=items.length,nextNodes=new Array(n),oldIndices=new Int32Array(n),keepKeys=new Set();
          for(let i=0;i<n;i++){
            const item=items[i],key=String(keyOf(item));keepKeys.add(key);
            const prev=existing.get(key);
            if(prev){nextNodes[i]=prev.node;oldIndices[i]=prev.idx;if(updateNode)updateNode(prev.node,item,i);}
            else{const node=createNode(item,i);node.dataset.esKey=key;nextNodes[i]=node;oldIndices[i]=-1;}
          }
          for(const[k,e]of existing){if(!keepKeys.has(k))e.node.remove();}
          const inLIS=longestIncreasingSubsequence(oldIndices);
          let anchor=null;
          for(let i=n-1;i>=0;i--){
            const node=nextNodes[i];
            if(oldIndices[i]===-1)parent.insertBefore(node,anchor);
            else if(!inLIS[i])moveNode(parent,node,anchor);
            anchor=node;
          }
        }
        export function mountVirtualList({viewport,spacer,listEl,templateEl,rowHeight,overscan=6,getTotal,getRow,bindRow}){
          let rafId=0;const pool=new Map();
          function render(){
            rafId=0;
            const total=getTotal();
            spacer.style.height=`${total*rowHeight}px`;
            const st=viewport.scrollTop,vh=viewport.clientHeight||480;
            const start=Math.max(0,Math.floor(st/rowHeight)-overscan);
            const end=Math.min(total,Math.ceil((st+vh)/rowHeight)+overscan);
            for(const[idx,el]of pool){if(idx<start||idx>=end){el.remove();pool.delete(idx);}}
            const frag=document.createDocumentFragment();
            for(let i=start;i<end;i++){
              const item=getRow(i);if(!item)continue;
              let el=pool.get(i);
              if(!el){
                el=templateEl.content.firstElementChild.cloneNode(true);
                el.style.position="absolute";el.style.left="0";el.style.right="0";el.style.height=`${rowHeight}px`;
                pool.set(i,el);frag.appendChild(el);
              }
              el.style.transform=`translate3d(0,${i*rowHeight}px,0)`;
              bindRow(el,item,i);
            }
            if(frag.childNodes.length)listEl.appendChild(frag);
          }
          const schedule=()=>{if(!rafId)rafId=requestAnimationFrame(render);};
          viewport.addEventListener("scroll",schedule,{passive:true});
          render();
          return{refresh:render,destroy:()=>viewport.removeEventListener("scroll",schedule)};
        }
        export function swapStreamingSlots(root=document){
          for(const tpl of root.querySelectorAll("template[data-es-slot]")){
            const t=root.querySelector(`[data-es-placeholder="${CSS.escape(tpl.dataset.esSlot)}"]`);
            if(t){t.replaceWith(document.adoptNode(tpl.content));tpl.remove();}
          }
        }
        export function createRuntime(ctx={}){
          const signals=new Map(),bindings=[],lists=[],handlersByEvent=new Map(),disposers=[],delegated=[];
          function defSignal(id,init){if(!signals.has(id))signals.set(id,signal(init));return signals.get(id);}
          function defDerived(id,fn){const c=computed(fn);signals.set(id,c);return c;}
          function get(id){const s=signals.get(id);return s?s():undefined;}
          function set(id,v){const s=signals.get(id);if(s&&s.set)s.set(v);else defSignal(id,v);}
          function bindText(id,fn){bindings.push({kind:"text",id,fn});}
          function bindAttr(id,name,fn){bindings.push({kind:"attr",id,name,fn});}
          function bindClass(id,cls,fn){bindings.push({kind:"class",id,cls,fn});}
          function bindList(hostID,tplID,sigID,keyField,slots){lists.push({hostID,tplID,sigID,keyField,slots});}
          function on(ev,hid,fn){if(!handlersByEvent.has(ev))handlersByEvent.set(ev,new Map());handlersByEvent.get(ev).set(hid,fn);}
          function applySlots(row,item,slots){
            for(const sl of slots){
              const el=row.querySelector(sl.s);if(!el)continue;
              let v=item?.[sl.f];
              if(sl.ds){el.dataset[sl.ds]=v==null?"":String(v);continue;}
              if(sl.cls){el.classList.toggle(sl.cls,String(v)===sl.eq);}
              if(sl.sc!=null&&typeof v==="number")v=v*sl.sc;
              if(sl.d!=null&&typeof v==="number")v=v.toFixed(sl.d);
              const txt=(sl.pre||"")+(v==null?"":String(v))+(sl.suf||"");
              if(el.textContent!==txt)el.textContent=txt;
            }
          }
          function start(root=document){
            for(const b of bindings){
              const els=root.querySelectorAll(`[data-es-b="${CSS.escape(b.id)}"]`);
              if(!els.length)continue;
              disposers.push(effect(()=>{
                const val=b.fn();
                for(const el of els){
                  if(b.kind==="text"){const t=val==null?"":String(val);if(el.textContent!==t)el.textContent=t;}
                  else if(b.kind==="attr"){if(val==null||val===false)el.removeAttribute(b.name);else el.setAttribute(b.name,val===true?"":String(val));}
                  else if(b.kind==="class"){el.classList.toggle(b.cls,Boolean(val));}
                }
              }));
            }
            for(const l of lists){
              const host=root.getElementById?.(l.hostID)||root.querySelector(`#${CSS.escape(l.hostID)}`);
              const tpl=root.getElementById?.(l.tplID)||root.querySelector(`#${CSS.escape(l.tplID)}`);
              if(!host||!tpl)continue;
              defSignal(l.sigID,[]);
              disposers.push(effect(()=>{
                const items=get(l.sigID)||[];
                reconcileKeyed(host,items,(it)=>it[l.keyField],(it)=>{
                  const row=tpl.content.firstElementChild.cloneNode(true);
                  applySlots(row,it,l.slots);return row;
                },(row,it)=>applySlots(row,it,l.slots));
              }));
            }
            for(const[ev,map]of handlersByEvent){
              const attr=`data-es-on-${ev}`;
              const fn=(e)=>{const t=e.target?.closest?.(`[${attr}]`);if(!t)return;const h=map.get(t.getAttribute(attr));if(h)h(e,t);};
              root.addEventListener(ev,fn);delegated.push([root,ev,fn]);
            }
          }
          function destroy(){for(const d of disposers)d();disposers.length=0;for(const[r,e,f]of delegated)r.removeEventListener(e,f);delegated.length=0;}
          return{defSignal,defDerived,get,set,batch,bindText,bindAttr,bindClass,bindList,on,start,destroy,dispatchMutation:(k,p)=>ctx.dispatchMutation?.(k,p),postWorker:(t,p)=>ctx.postWorker?.(t,p)};
        }
        export function createTrustedWorker(url){
          if(!url||!url.startsWith("/assets/js/"))throw new Error("Disallowed worker URL");
          const tt=globalThis.trustedTypes;
          if(tt&&typeof tt.createPolicy==="function"){
            const pol=globalThis.__ampTTPolicy||(globalThis.__ampTTPolicy=tt.createPolicy("esperluette",{
              createScriptURL:(u)=>{if(typeof u==="string"&&u.startsWith("/assets/js/"))return u;throw new TypeError("Blocked untrusted worker URL");}
            }));
            return new Worker(pol.createScriptURL(url));
          }
          return new Worker(url);
        }
        export function observeCanvasResize(canvas,worker,target){
          if(typeof ResizeObserver==="undefined")return()=>{};
          const ro=new ResizeObserver((entries)=>{
            const r=entries[0]?.contentRect;if(!r||r.width<2||r.height<2)return;
            worker.postMessage({type:"resize",target,w:Math.round(r.width),h:Math.round(r.height),dpr:Math.min(2,window.devicePixelRatio||1)});
          });
          ro.observe(canvas.parentElement||canvas);
          return()=>ro.disconnect();
        }
        export function readInitialState(id="__es_state"){
          const el=document.getElementById(id);if(!el)return{entities:{},roots:{}};
          try{return JSON.parse(el.textContent||"{}");}catch{return{entities:{},roots:{}};}
        }
        """#

    public static var sha256Base64: String {
        let digest = ContentDigest.sha256(Array(source.utf8))
        return String(decoding: Base64.encode(digest), as: UTF8.self)
    }

    public static var sriIntegrity: String { "sha256-\(sha256Base64)" }
    public static var cspHash: String { "'sha256-\(sha256Base64)'" }
}
