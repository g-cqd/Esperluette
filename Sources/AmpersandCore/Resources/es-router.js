export function parseServerFragment(html){
  const pol=getTTPolicy();
  const safe=pol?pol.createHTML(html):html;
  const doc=new DOMParser().parseFromString(safe,"text/html");
  const frag=document.createDocumentFragment();
  while(doc.body.firstChild)frag.appendChild(document.adoptNode(doc.body.firstChild));
  return frag;
}
export function createRouter({outlet,fragmentEndpoint="/__fragment",activeClass="",titles={},crumbEl=null,onRoute=null,beforeSwap=null}){
  async function navigate(path,push=true){
    const clean=(path||"/").split("?")[0]||"/";
    if(beforeSwap)beforeSwap(clean);
    const res=await fetch(`${fragmentEndpoint}?path=${encodeURIComponent(clean)}`);
    if(!res.ok)return false;
    const html=await res.text();
    outlet.replaceChildren(parseServerFragment(html));
    if(activeClass){
      for(const a of document.querySelectorAll("a[data-es-nav]")){
        a.classList.toggle(activeClass,a.getAttribute("href")===clean);
      }
    }
    if(crumbEl&&titles[clean])crumbEl.textContent=titles[clean];
    if(push&&location.pathname!==clean)history.pushState({path:clean},"",clean);
    if(onRoute)await onRoute(clean);
    return true;
  }
  const onClick=(e)=>{
    if(e.metaKey||e.ctrlKey||e.shiftKey||e.altKey)return;
    const a=e.target?.closest?.("a[data-es-nav]");
    if(!a)return;
    const href=a.getAttribute("href");
    if(!href||!href.startsWith("/"))return;
    e.preventDefault();
    navigate(href,true);
  };
  const onPop=()=>navigate(location.pathname,false);
  document.addEventListener("click",onClick);
  window.addEventListener("popstate",onPop);
  return{navigate,destroy:()=>{document.removeEventListener("click",onClick);window.removeEventListener("popstate",onPop);}};
}
