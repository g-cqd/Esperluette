export function swapStreamingSlots(root=document){
  for(const tpl of root.querySelectorAll("template[data-es-slot]")){
    const t=root.querySelector(`[data-es-placeholder="${CSS.escape(tpl.dataset.esSlot)}"]`);
    if(t){t.replaceWith(document.adoptNode(tpl.content));tpl.remove();}
  }
}
