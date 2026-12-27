function getTTPolicy(){
  const tt=globalThis.trustedTypes;
  if(!tt||typeof tt.createPolicy!=="function")return null;
  return globalThis.__ampTTPolicy||(globalThis.__ampTTPolicy=tt.createPolicy("esperluette",{
    createHTML:(s)=>s,
    createScriptURL:(u)=>{if(typeof u==="string"&&u.startsWith("/assets/js/"))return u;throw new TypeError("Blocked untrusted worker URL");}
  }));
}
