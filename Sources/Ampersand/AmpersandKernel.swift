internal import AemiDigest
internal import AemiKernel

/// Composable, tree-shakeable, zero-`innerHTML`, Trusted-Types-clean Ampersand browser kernel.
///
/// Instead of shipping every runtime capability to every page, call ``source(for:)`` (or pass
/// `bundleKernel: true` to ``AmpersandCompiler/compile(_:classMap:kernelImportPath:bundleKernel:extraFeatures:)``)
/// to emit **only** the slices actually used by that specific route's ``LiveIR``:
/// - **Core only (signals + `LiveText` / `LiveToggle`):** `~1.0 KB` gzipped.
/// - **Core + Keyed LIS lists (`LiveList`):** `~2.0 KB` gzipped.
/// - **Core + Virtual list (`LiveVirtualList`):** `~2.1 KB` gzipped.
/// - **Core + Full `LiveTable`:** `~3.4 KB` gzipped.
// swiftlint:disable:next type_body_length
public enum AmpersandKernel {
    /// Fine-grained runtime slices tree-shaken per page based on actual ``LiveIR`` usage.
    public struct Features: OptionSet, Sendable, Hashable {
        public let rawValue: UInt16
        public init(rawValue: UInt16) { self.rawValue = rawValue }

        /// Keyed Longest Increasing Subsequence (LIS) reconciler + `bindListFast` / `bindList`.
        public static let lists = Self(rawValue: 1 << 0)
        /// Recycled-DOM $O(\text{viewport})$ `mountVirtualList` + `bindVirtualList`.
        public static let virtualList = Self(rawValue: 1 << 1)
        /// Zero-custom-JS `LiveTable` search/facet/sort/pagination controller (`bindTable`).
        public static let table = Self(rawValue: 1 << 2)
        /// O(1) document-level event delegation (`rt.on(...)`).
        public static let delegation = Self(rawValue: 1 << 3)
        /// Native `<dialog>` open/close/backdrop click delegation (`LiveDialog`).
        public static let dialogs = Self(rawValue: 1 << 4)
        /// Out-of-order streaming SSR `<template data-es-slot>` adopter (`swapStreamingSlots`).
        public static let streaming = Self(rawValue: 1 << 5)
        /// Trusted Types Dedicated Worker & Retina Canvas `ResizeObserver` helpers.
        public static let workers = Self(rawValue: 1 << 6)
        /// `<script type="application/json" id="__es_state">` JSON reader (`readInitialState`).
        public static let stateReader = Self(rawValue: 1 << 7)
        /// Soft SPA router + audited Trusted Types HTML fragment swapper (`createRouter`, `parseServerFragment`).
        public static let router = Self(rawValue: 1 << 8)
        /// Bidirectional Signal ↔ `URLSearchParams` + `popstate` sync (`rt.syncURL`).
        public static let urlSync = Self(rawValue: 1 << 9)
        /// Declarative single/multi-step HTML5 JSON forms with `422`/`403` error banner binding (`mountForms`).
        public static let forms = Self(rawValue: 1 << 10)
        /// Document-delegated HTML5 Drag-and-Drop (`bindDragDrop`).
        public static let dragDrop = Self(rawValue: 1 << 11)
        /// Keyboard-driven `⌘K` / `Ctrl+K` command palette (`mountCommandPalette`).
        public static let commandPalette = Self(rawValue: 1 << 12)
        /// Auto-reconnecting WebSocket client + optimistic update with rollback (`connectWS`, `optimisticUpdate`).
        public static let wsSync = Self(rawValue: 1 << 13)

        /// Standard single-page reactive kernel (signals, lists, virtual list, tables, dialogs, streaming, workers).
        public static let standard: Self = [
            .lists, .virtualList, .table, .delegation, .dialogs, .streaming, .workers, .stateReader
        ]

        /// Complete kernel containing every slice including multi-page router, URL sync, forms,
        /// drag-and-drop, command palette, and WebSocket optimistic sync (used by `/assets/js/es-kernel.js`).
        public static let all: Self = [
            .lists, .virtualList, .table, .delegation, .dialogs, .streaming, .workers, .stateReader,
            .router, .urlSync, .forms, .dragDrop, .commandPalette, .wsSync
        ]
    }

    /// Assembles a tree-shaken ES module containing **only** the slices requested in `features`.
    public static func source(for features: Features) -> String {
        var f = features
        if f.contains(.table) { f.insert(.lists) }
        let needsPaths = f.contains(.lists) || f.contains(.virtualList) || f.contains(.table)
        let needsTTPolicy = f.contains(.router) || f.contains(.workers)

        var chunks: [String] = [coreDAGSource]
        if needsTTPolicy { chunks.append(trustedTypesPolicySource) }
        if f.contains(.lists) { chunks.append(keyedReconcilerSource) }
        if f.contains(.virtualList) { chunks.append(virtualListSource) }
        if f.contains(.streaming) { chunks.append(streamingSwapSource) }
        if needsPaths { chunks.append(slotPathResolverSource) }
        chunks.append(runtimeSource(for: f))
        if f.contains(.workers) { chunks.append(workersAndCanvasSource) }
        if f.contains(.stateReader) { chunks.append(stateReaderSource) }
        if f.contains(.router) { chunks.append(routerSource) }
        if f.contains(.forms) { chunks.append(formsSource) }
        if f.contains(.dragDrop) { chunks.append(dragDropSource) }
        if f.contains(.commandPalette) { chunks.append(commandPaletteSource) }
        if f.contains(.wsSync) { chunks.append(wsSyncSource) }
        return chunks.joined(separator: "\n")
    }

    /// Full kernel source (all features enabled) for apps serving a shared `/assets/js/es-kernel.js`.
    public static let source: String = source(for: .all)

    /// Pre-encoded UTF-8 bytes of ``source`` for zero-copy `AmpersandHTTP.asset` serving.
    public static let bytes: [UInt8] = Array(source.utf8)

    public static let sha256Base64: String = {
        let digest = ContentDigest.sha256(bytes)
        return String(decoding: Base64.encode(digest), as: UTF8.self)
    }()

    public static let sriIntegrity: String = "sha256-\(sha256Base64)"
    public static let cspHash: String = "'sha256-\(sha256Base64)'"

    // MARK: - Tree-Shakeable Kernel Slices

    private static let coreDAGSource = #"""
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
              const prevVer=dep.version;
              updateComputed(dep);
              if(dep.version!==prevVer)return true;
            }
          }
          node.state=CLEAN;
          return false;
        }
        function updateComputed(node){
          if(!shouldUpdate(node))return;
          const prevObs=activeObserver;
          clearDeps(node);
          activeObserver=node;
          let next;
          try{next=node.fn();}finally{activeObserver=prevObs;}
          node.state=CLEAN;
          if(!Object.is(next,node.value)){
            node.value=next;
            node.version++;
            for(const sub of node.subs)markSub(sub,DIRTY);
          }
        }
        function runEffect(eff){
          if(eff.disposed)return;
          const prevObs=activeObserver;
          clearDeps(eff);
          activeObserver=eff;
          try{eff.fn();}finally{activeObserver=prevObs;eff.state=CLEAN;}
        }
        export function signal(initial){
          const node={value:initial,subs:new Set(),version:0,isComputed:false};
          const read=()=>{trackDep(node);return node.value;};
          read.set=(next)=>{
            const val=typeof next==="function"?next(node.value):next;
            if(Object.is(val,node.value))return;
            node.value=val;node.version++;
            for(const sub of node.subs)markSub(sub,DIRTY);
            flushEffects();
          };
          read.peek=()=>node.value;
          return read;
        }
        export function computed(fn){
          const node={fn,value:undefined,deps:new Set(),subs:new Set(),state:DIRTY,version:0,isComputed:true};
          const read=()=>{updateComputed(node);trackDep(node);return node.value;};
          read.peek=()=>{updateComputed(node);return node.value;};
          return read;
        }
        export function effect(fn){
          const eff={fn,deps:new Set(),state:DIRTY,isEffect:true,disposed:false};
          runEffect(eff);
          return()=>{eff.disposed=true;clearDeps(eff);pendingEffects.delete(eff);};
        }
        export function batch(fn){
          batchDepth++;
          try{fn();}finally{batchDepth--;if(batchDepth===0)flushEffects();}
        }
        """#

    private static let keyedReconcilerSource = #"""
        function longestIncreasingSubsequence(arr){
          const n=arr.length,p=new Int32Array(n),tails=[],tailIdx=[];
          for(let i=0;i<n;i++){
            const x=arr[i];if(x<0)continue;
            let lo=0,hi=tails.length;
            while(lo<hi){const mid=(lo+hi)>>1;if(tails[mid]<x)lo=mid+1;else hi=mid;}
            tails[lo]=x;tailIdx[lo]=i;p[i]=lo>0?tailIdx[lo-1]:-1;
          }
          const res=new Uint8Array(n);
          let k=tailIdx.length?tailIdx[tailIdx.length-1]:-1;
          for(let i=tails.length-1;i>=0;i--){res[k]=1;k=p[k];}
          return res;
        }
        const HAS_MOVE_BEFORE=typeof Element!=="undefined"&&typeof Element.prototype.moveBefore==="function";
        function moveNode(parent,node,ref){
          if(node===ref||node.nextSibling===ref)return;
          if(HAS_MOVE_BEFORE&&node.parentNode===parent){
            try{parent.moveBefore(node,ref);return;}catch{}
          }
          parent.insertBefore(node,ref);
        }
        export function reconcileKeyed(parent,items,keyOf,createNode,updateNode){
          const n=items.length;
          if(!parent.firstElementChild){
            if(!n)return;
            const frag=document.createDocumentFragment();
            for(let i=0;i<n;i++){
              const item=items[i],node=createNode(item,i);
              node.__esKey=String(keyOf(item));
              frag.appendChild(node);
            }
            parent.appendChild(frag);
            return;
          }
          const existing=new Map();
          let child=parent.firstElementChild,oldIdx=0;
          while(child){
            const k=child.__esKey!==undefined?child.__esKey:child.dataset.esKey;
            if(k!==undefined){child.__esKey=k;existing.set(k,{node:child,idx:oldIdx++});}
            child=child.nextElementSibling;
          }
          const nextNodes=new Array(n),oldIndices=new Int32Array(n),keepKeys=new Set();
          for(let i=0;i<n;i++){
            const item=items[i],key=String(keyOf(item));keepKeys.add(key);
            const prev=existing.get(key);
            if(prev){nextNodes[i]=prev.node;oldIndices[i]=prev.idx;if(updateNode)updateNode(prev.node,item,i);}
            else{const node=createNode(item,i);node.__esKey=key;nextNodes[i]=node;oldIndices[i]=-1;}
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
        """#

    private static let virtualListSource = #"""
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
        """#

    private static let streamingSwapSource = #"""
        export function swapStreamingSlots(root=document){
          for(const tpl of root.querySelectorAll("template[data-es-slot]")){
            const t=root.querySelector(`[data-es-placeholder="${CSS.escape(tpl.dataset.esSlot)}"]`);
            if(t){t.replaceWith(document.adoptNode(tpl.content));tpl.remove();}
          }
        }
        """#

    private static let slotPathResolverSource = #"""
        function buildPathFn(tplRoot,selectors){
          const paths=selectors.map((sel)=>{
            const target=tplRoot.querySelector(sel);
            if(!target)return null;
            const path=[];
            let cur=target;
            while(cur&&cur!==tplRoot){
              let idx=0,sib=cur.previousSibling;
              while(sib){idx++;sib=sib.previousSibling;}
              path.push(idx);cur=cur.parentNode;
            }
            return path.reverse();
          });
          return (row)=>{
            let els=row.__esSlots;
            if(els)return els;
            const len=paths.length;
            els=new Array(len);
            for(let i=0;i<len;i++){
              const p=paths[i];
              if(!p){els[i]=null;continue;}
              let cur=row;
              for(let j=0;j<p.length&&cur;j++)cur=cur.childNodes[p[j]];
              els[i]=cur;
            }
            row.__esSlots=els;
            return els;
          };
        }
        """#

    private static let tableMountSource = #"""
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
        """#

    private static func runtimeSource(for f: Features) -> String {
        var defs: [String] = [
            "export function createRuntime(ctx={}){",
            "  const signals=new Map(),bindings=[],disposers=[],delegated=[];",
            "  function defSignal(id,init){if(!signals.has(id))signals.set(id,signal(init));return signals.get(id);}",
            "  function defDerived(id,fn){const c=computed(fn);signals.set(id,c);return c;}",
            "  function get(id){const s=signals.get(id);return s?s():undefined;}",
            "  function set(id,v){const s=signals.get(id);if(s&&s.set)s.set(v);else defSignal(id,v);}",
            "  function bindText(id,fn){bindings.push({kind:\"text\",id,fn});}",
            "  function bindAttr(id,name,fn){bindings.push({kind:\"attr\",id,name,fn});}",
            "  function bindClass(id,cls,fn){bindings.push({kind:\"class\",id,cls,fn});}"
        ]
        var apiKeys = [
            "defSignal", "defDerived", "get", "set", "batch", "bindText", "bindAttr", "bindClass", "start", "destroy"
        ]
        if f.contains(.lists) {
            defs.append("  const lists=[];")
            defs.append(
                "  function bindListFast(hostID,tplID,sigID,keyField,selectors,applyFn){lists.push({hostID,tplID,sigID,keyField,selectors,applyFn});}"
            )
            defs.append(
                #"  function bindList(hostID,tplID,sigID,keyField,slots){lists.push({hostID,tplID,sigID,keyField,selectors:slots.map(s=>s.s),applyFn:(els,item)=>{for(let i=0;i<slots.length;i++){const el=els[i];if(!el)continue;const sl=slots[i];let v=item?.[sl.f];if(sl.ds){const sv=v==null?"":String(v);if(el.dataset[sl.ds]!==sv)el.dataset[sl.ds]=sv;continue;}if(sl.cls)el.classList.toggle(sl.cls,String(v)===sl.eq);if(sl.sc!=null&&typeof v==="number")v=v*sl.sc;if(sl.d!=null&&typeof v==="number")v=v.toFixed(sl.d);const txt=(sl.pre||"")+(v==null?"":String(v))+(sl.suf||"");if(el.textContent!==txt)el.textContent=txt;}}});}"#
            )
            apiKeys.append(contentsOf: ["bindList", "bindListFast"])
        }
        if f.contains(.virtualList) {
            defs.append("  const vlists=[];")
            defs.append(
                "  function bindVirtualList(vpID,spID,listID,tplID,sigID,rowHeight,selectors,applyFn){vlists.push({vpID,spID,listID,tplID,sigID,rowHeight,selectors,applyFn});}"
            )
            apiKeys.append("bindVirtualList")
        }
        if f.contains(.table) {
            defs.append("  const tables=[];")
            defs.append("  function bindTable(cfg){tables.push(cfg);}")
            defs.append(tableMountSource)
            apiKeys.append("bindTable")
        }
        if f.contains(.delegation) {
            defs.append("  const handlersByEvent=new Map();")
            defs.append(
                "  function on(ev,hid,fn){if(!handlersByEvent.has(ev))handlersByEvent.set(ev,new Map());handlersByEvent.get(ev).set(hid,fn);}"
            )
            apiKeys.append("on")
        }
        if f.contains(.urlSync) {
            defs.append("  const urlBindings=[];")
            defs.append(
                #"  function syncURL(map,defaults={}){urlBindings.push({map,defaults});const hydrate=()=>{const sp=new URLSearchParams(location.search);batch(()=>{for(const[sigID,param]of Object.entries(map)){const v=sp.get(param);set(sigID,v!==null?v:(defaults[sigID]??""));}});};hydrate();const onPop=()=>hydrate();window.addEventListener("popstate",onPop);delegated.push([window,"popstate",onPop]);disposers.push(effect(()=>{const sp=new URLSearchParams(location.search);for(const[sigID,param]of Object.entries(map)){const val=get(sigID);const def=defaults[sigID]??"";if(val&&val!==def)sp.set(param,String(val));else sp.delete(param);}const qs=sp.toString();const next=qs?`${location.pathname}?${qs}`:location.pathname;if(next!==location.pathname+location.search)history.replaceState(null,"",next);}));}"#
            )
            apiKeys.append("syncURL")
        }
        appendRuntimeStart(for: f, to: &defs)
        defs.append(
            "  function destroy(){for(const d of disposers)d();disposers.length=0;for(const[r,e,f]of delegated)r.removeEventListener(e,f);delegated.length=0;}"
        )
        defs.append(
            "  return{\(apiKeys.joined(separator: ",")),dispatchMutation:(k,p)=>ctx.dispatchMutation?.(k,p),postWorker:(t,p)=>ctx.postWorker?.(t,p)};"
        )
        defs.append("}")
        return defs.joined(separator: "\n")
    }

    private static let workersAndCanvasSource = #"""
        export function createTrustedWorker(url){
          if(!url||!url.startsWith("/assets/js/"))throw new Error("Disallowed worker URL");
          const pol=getTTPolicy();
          return new Worker(pol?pol.createScriptURL(url):url);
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
        """#

    private static let stateReaderSource = #"""
        export function readInitialState(id="__es_state"){
          const el=document.getElementById(id);if(!el)return{entities:{},roots:{}};
          try{return JSON.parse(el.textContent||"{}");}catch{return{entities:{},roots:{}};}
        }
        """#
}
