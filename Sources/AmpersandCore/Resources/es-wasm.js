const wasmCache=new Map(),wasmEnc=new TextEncoder(),wasmDec=new TextDecoder();
function resolveWasmURL(mod){
  if(mod.startsWith("/")||mod.startsWith("./"))return mod;
  const m=document.querySelector(`meta[name="es-wasm:${CSS.escape(mod)}"]`);
  return m?.getAttribute("content")||mod;
}
export async function loadWasmModule(mod,imports={}){
  const url=resolveWasmURL(mod);
  if(wasmCache.has(url))return wasmCache.get(url);
  const p=(async()=>{
    const res=await fetch(url);
    if(!res.ok)throw new Error(`WASM fetch failed: ${res.status}`);
    if(WebAssembly.instantiateStreaming){
      try{return(await WebAssembly.instantiateStreaming(res.clone(),imports)).instance;}catch{}
    }
    const buf=await res.arrayBuffer();
    return(await WebAssembly.instantiate(buf,imports)).instance;
  })();
  wasmCache.set(url,p);
  return p;
}
export async function invokeWasmExport(cfg,input,setSignal){
  const inst=await loadWasmModule(cfg.module);
  const ex=inst.exports,fn=ex[cfg.fn];
  if(typeof fn!=="function")throw new Error(`Missing WASM export: ${cfg.fn}`);
  const mem=ex[cfg.memory||"memory"];
  const srcBytes=wasmEnc.encode(input==null?"":String(input));
  const alloc=ex[cfg.allocFn||"alloc"],dealloc=ex[cfg.freeFn||"dealloc"];
  const inPtr=typeof alloc==="function"?alloc(srcBytes.length):cfg.inOffset||0;
  const outCap=cfg.outCapacity||65536;
  const outPtr=typeof alloc==="function"?alloc(outCap):(inPtr+srcBytes.length+16);
  try{
    if(mem){new Uint8Array(mem.buffer,inPtr,srcBytes.length).set(srcBytes);}
    const rc=fn(inPtr,srcBytes.length,outPtr,outCap);
    let outText="";
    if(mem&&rc>0){outText=wasmDec.decode(new Uint8Array(mem.buffer,outPtr,Math.min(rc,outCap)));}
    else if(rc!=null){outText=String(rc);}
    if(cfg.resultSignal)setSignal(cfg.resultSignal,outText);
    if(cfg.statusSignal)setSignal(cfg.statusSignal,rc>=0?"ok":"error");
  }catch(err){
    if(cfg.errorSignal)setSignal(cfg.errorSignal,String(err?.message||err));
    if(cfg.statusSignal)setSignal(cfg.statusSignal,"error");
  }finally{
    if(typeof dealloc==="function"){dealloc(inPtr,srcBytes.length);dealloc(outPtr,outCap);}
  }
}
