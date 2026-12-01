(() => {
  "use strict";
  const base = window.config?.appSubUrl || "";
  const el = (tag, cls, value) => { const n=document.createElement(tag); if(cls)n.className=cls;if(value)n.textContent=value;return n; };
  const link = (label, route, cls) => {const a=el("a",cls,label);a.href=base+route;return a;};
  const nav=document.getElementById("navbar");
  const dashboard=document.querySelector(".fg-dashboard");
  if(nav && dashboard && !nav.classList.contains("fg-native-navbar")) {
    const logo=nav.querySelector("#navbar-logo");
    if(logo) {
      const menu=el("details","fg-menu");
      const summary=el("summary",null,"☰");summary.setAttribute("aria-label","Open navigation");menu.append(summary);
      const items=el("nav");items.setAttribute("aria-label","Workspace menu");
      for(const [title,route] of [["Home","/"],["Repositories","/explore/repos"],["New repository","/repo/create"],["Import repository","/repo/migrate"],["Issues","/issues"],["Pull requests","/pulls"],["Notifications","/notifications"],["Settings","/user/settings"]])items.append(link(title,route));
      menu.append(items);logo.parentElement.insertBefore(menu,logo);
      logo.after(link("Dashboard","/","fg-brand"));
      const search=el("form","fg-global-search");search.action=base+"/explore/repos";search.method="get";
      const input=el("input");input.name="q";input.placeholder="Type / to search";input.setAttribute("aria-label","Search repositories");
      search.append(el("span",null,"⌕"),input,el("kbd",null,"/"));
      const right=nav.querySelector(".navbar-right");nav.insertBefore(search,right||null);
      for(const [symbol,route,title] of [["+","/repo/create","New repository"],["◉","/issues","Issues"],["⑂","/pulls","Pull requests"],["▣","/notifications","Notifications"]]){const a=link(symbol,route,"fg-icon-link");a.title=title;a.setAttribute("aria-label",title);nav.insertBefore(a,right||null);}
      nav.classList.add("fg-enhanced");
      document.addEventListener("keydown",e=>{if(e.key==="/"&&!e.ctrlKey&&!e.metaKey&&!/INPUT|TEXTAREA|SELECT/.test(document.activeElement?.tagName||"")&&!document.activeElement?.isContentEditable){e.preventDefault();input.focus();}if(e.key==="Escape")menu.open=false;});
      document.addEventListener("click",e=>{if(!menu.contains(e.target))menu.open=false;});
    }
  }
  const query=document.getElementById("fg-global-query");const menu=nav?.querySelector(".fg-menu");
  if(query)document.addEventListener("keydown",e=>{if(e.key==="/"&&!e.ctrlKey&&!e.metaKey&&!/INPUT|TEXTAREA|SELECT/.test(document.activeElement?.tagName||"")&&!document.activeElement?.isContentEditable){e.preventDefault();query.focus();}if(e.key==="Escape"&&menu)menu.open=false;});
  if(menu)document.addEventListener("click",e=>{if(!menu.contains(e.target))menu.open=false;});
  const pr=document.getElementById("fg-pr-list");
  if(!pr)return;
  fetch(base+"/api/v1/repos/issues/search?type=pulls&state=open&limit=6",{credentials:"same-origin",headers:{"Accept":"application/json"}}).then(res=>{if(!res.ok)throw Error("Unavailable");return res.json();}).then(list=>{
    if(!Array.isArray(list))return;
    pr.replaceChildren();
    if(!list.length){const msg=el("p","fg-empty fg-muted","No open pull requests yet. ");msg.append(link("View all pull requests","/pulls"));pr.append(msg);return;}
    for(const item of list){
      const owner=item.repository?.full_name;
      const num=item.number;
      if(typeof owner!=="string"||!Number.isSafeInteger(num))continue;
      const path="/"+owner.split("/").map(encodeURIComponent).join("/")+"/pulls/"+num;
      const a=link("",path,"fg-pr-row");a.append(el("span","fg-pr-icon","⑂"));
      const detail=el("div");detail.append(el("strong",null,item.title||"Pull request"),el("small",null,owner+" #"+num+(item.user?.login?" · Opened by "+item.user.login:"")));
      a.append(detail);pr.append(a);
    }
    if(!pr.childElementCount){const msg=el("p","fg-empty","View your pull requests. ");msg.append(link("Open pull requests","/pulls"));pr.append(msg);}
  }).catch(()=>{/* Keep the real native pull request link if API session access is unavailable. */});
})();
