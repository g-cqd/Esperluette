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
