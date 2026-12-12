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
