export function readInitialState(id="__es_state"){
  const el=document.getElementById(id);if(!el)return{entities:{},roots:{}};
  try{return JSON.parse(el.textContent||"{}");}catch{return{entities:{},roots:{}};}
}
