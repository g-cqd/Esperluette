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
