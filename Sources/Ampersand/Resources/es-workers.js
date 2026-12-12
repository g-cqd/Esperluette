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
