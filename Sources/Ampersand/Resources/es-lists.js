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
