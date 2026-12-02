(() => {
  "use strict";
  const base=window.config?.appSubUrl||"";
  const get=id=>document.getElementById(id);
  const el=(tag,cls,value)=>{const n=document.createElement(tag);if(cls)n.className=cls;if(value!==undefined)n.textContent=value;return n};
  const local={get(k){try{return localStorage.getItem("friendly-git:"+k)}catch{return null}},set(k,v){try{localStorage.setItem("friendly-git:"+k,v)}catch{}}};
  const href=(path)=>{const u=new URL(path,location.origin);return u.origin===location.origin?u.pathname+u.search+u.hash:null};
  const link=(title,path,cls)=>{const a=el("a",cls,title);a.href=path;return a};
  const icon=(id)=>{const template=get(id);return template?.content?.cloneNode(true)||document.createTextNode("")};
  const nav=get("navbar"), query=get("fg-global-query"), palette=get("fg-command-palette"), commandQuery=get("fg-command-query");
  function openDialog(d){if(d?.showModal&&!d.open)d.showModal()}
  function openPalette(){if(!palette)return;openDialog(palette);if(commandQuery){commandQuery.value="";filterCommands();commandQuery.focus()}}
  function filterCommands(){const q=(commandQuery?.value||"").trim().toLowerCase();get("fg-command-items")?.querySelectorAll("a").forEach(a=>{a.hidden=!a.textContent.toLowerCase().includes(q)})}
  get("fg-command-open")?.addEventListener("click",openPalette);commandQuery?.addEventListener("input",filterCommands);
  commandQuery?.addEventListener("keydown",e=>{if(e.key==="Enter"){const a=get("fg-command-items")?.querySelector("a:not([hidden])");if(a){e.preventDefault();a.click()}}});
  document.querySelectorAll("[data-fg-close]").forEach(b=>b.addEventListener("click",()=>get(b.dataset.fgClose)?.close()));
  document.querySelectorAll("[data-fg-agent]").forEach(b=>b.addEventListener("click",()=>openDialog(get("fg-agent-dialog"))));
  document.addEventListener("keydown",e=>{const typing=/INPUT|TEXTAREA|SELECT/.test(document.activeElement?.tagName||"")||document.activeElement?.isContentEditable;if((e.ctrlKey||e.metaKey)&&e.key.toLowerCase()==="k"&&palette){e.preventDefault();openPalette()}else if(e.key==="/"&&!typing&&!e.ctrlKey&&!e.metaKey&&query){e.preventDefault();query.focus()}else if(e.key==="Escape"){document.querySelectorAll("details.fg-menu[open],details.fg-filter[open],details.fg-quick-menu[open],details.fg-preview-menu[open],details.fg-guest-create[open]").forEach(d=>d.open=false)}});
  document.addEventListener("click",e=>{document.querySelectorAll("details.fg-menu[open],details.fg-filter[open],details.fg-quick-menu[open],details.fg-preview-menu[open],details.fg-guest-create[open]").forEach(d=>{if(!d.contains(e.target))d.open=false})});
  const dashboard=document.querySelector(".fg-dashboard");if(!dashboard)return;
  const signed=dashboard.dataset.fgSigned==="true";

  // Preserve Vue's native repository links, filtering, paging and commit status icons.
  // Add presentation-only labels so the project name is prominent and the owner is secondary.
  const nativeRepoList=get("dashboard-repo-list");
  if(signed&&nativeRepoList){
    function labelProjectNames(){
      nativeRepoList.querySelectorAll(".dashboard-repos .repo-list-link").forEach(a=>{
        const name=a.querySelector(":scope > .tw-truncate");if(!name)return;
        const full=name.textContent.trim(),slash=full.indexOf("/");
        if(slash<1||slash===full.length-1)return;
        name.classList.add("fg-project-label");
        name.dataset.projectName=full.slice(slash+1);
        name.dataset.projectOwner=full.slice(0,slash);
        a.setAttribute("aria-label",full);
        a.title=full;
      });
    }
    labelProjectNames();
    new MutationObserver(labelProjectNames).observe(nativeRepoList,{childList:true,subtree:true,characterData:true});
  }

  const greeting=get("fg-greeting");if(greeting){const h=new Date().getHours();greeting.textContent=h<12?"Good morning":h<18?"Good afternoon":"Good evening"}
  const pinTip=get("fg-pin-tip");if(pinTip&&local.get("pin-tip-dismissed")==="yes")pinTip.hidden=true;
  get("fg-dismiss-pin")?.addEventListener("click",()=>{if(pinTip)pinTip.hidden=true;local.set("pin-tip-dismissed","yes")});
  const banner=get("fg-launch-banner");if(banner&&local.get("import-banner-dismissed")==="yes")banner.hidden=true;
  document.querySelector("[data-fg-dismiss-banner]")?.addEventListener("click",()=>{if(banner)banner.hidden=true;local.set("import-banner-dismissed","yes")});
  const pref=()=>local.get("homepage")==="feed"?"feed":"home";
  function showView(which,scroll){which=which==="feed"?"feed":"home";dashboard.querySelectorAll("[data-fg-pane]").forEach(n=>n.hidden=n.dataset.fgPane!==which);dashboard.querySelectorAll("[data-fg-view-row]").forEach(n=>n.classList.toggle("fg-active",n.dataset.fgViewRow===which));dashboard.querySelectorAll("[data-fg-view]").forEach(a=>{if(a.dataset.fgView===which)a.setAttribute("aria-current","page");else a.removeAttribute("aria-current")});dashboard.querySelectorAll("[data-fg-pin]").forEach(b=>b.setAttribute("aria-pressed",String(b.dataset.fgPin===pref())));if(scroll)window.scrollTo({top:0,behavior:"auto"})}
  dashboard.querySelectorAll("[data-fg-view]").forEach(a=>a.addEventListener("click",e=>{e.preventDefault();history.replaceState(null,"",a.dataset.fgView==="feed"?"#fg-feed":"#fg-home");showView(a.dataset.fgView,true)}));
  dashboard.querySelectorAll("[data-fg-pin]").forEach(b=>b.addEventListener("click",()=>{local.set("homepage",b.dataset.fgPin);history.replaceState(null,"",b.dataset.fgPin==="feed"?"#fg-feed":"#fg-home");showView(b.dataset.fgPin,true)}));
  const hashView=()=>location.hash==="#fg-feed"?"feed":location.hash==="#fg-home"?"home":pref();
  showView(hashView(),false);window.addEventListener("hashchange",()=>showView(hashView(),false));
  const form=get("fg-workspace-form"),mode=get("fg-search-mode"),scope=get("fg-repo-scope"),search=get("fg-workspace-search"),hint=get("fg-search-hint");
  function selectedRepo(){const v=scope?.value||"";return v&&href(v)===v&&v.startsWith(base+"/")?v:""}
  function syncSearch(){const m=mode?.value||"repos",repo=selectedRepo();const target=m==="issues"?(repo?repo+"/issues":base+"/issues"):m==="pulls"?(repo?repo+"/pulls":base+"/pulls"):m==="code"?(repo?repo+"/search":base+"/explore/code"):base+"/explore/repos";if(form)form.action=target;if(hint)hint.textContent=m==="code"?"Code search":m==="issues"?"Issue search":m==="pulls"?"Pull request search":"Repository search";document.querySelectorAll("[data-fg-repo-action]").forEach(a=>{const kind=a.dataset.fgRepoAction;a.href=repo?(kind==="issue"?repo+"/issues/new":repo):base+"/explore/repos"})}
  mode?.addEventListener("change",syncSearch);scope?.addEventListener("change",syncSearch);syncSearch();
  search?.addEventListener("keydown",e=>{if(e.key==="Enter"&&!e.shiftKey&&!e.isComposing){e.preventDefault();form?.requestSubmit()}});
  // The owner's real directory is available in server-rendered HTML, even if Vue fails.
  // Never load a public inventory or grant access; all links are checked by Gitea itself.
  const directory=get("fg-directory"), directoryList=get("fg-directory-list"), dirSearch=get("fg-directory-search");
  function safeRepoPath(path){try{const p=href(path);if(!p)return null;const clean=p.slice(base.length);return p.startsWith(base+"/")&&/^\/[^/?#]+\/[^/?#]+$/.test(clean)?p:null}catch{return null}}
  function syncDirectory(){
    if(!directoryList)return;
    const q=(dirSearch?.value||"").trim().toLowerCase();
    const rows=Array.from(directoryList.querySelectorAll(".fg-directory-row"));
    let matches=0;
    for(const row of rows){const show=!(q&&!((row.dataset.fgName||"")+" "+(row.dataset.fgOwner||"")).toLowerCase().includes(q));row.hidden=!show;if(show)matches++;}
    const count=get("fg-directory-count");if(count)count.textContent=String(rows.length);
    const empty=get("fg-directory-empty");if(empty)empty.hidden=matches!==0;
  }
  function populateScope(repos){
    if(!scope)return;
    const old=scope.value;
    scope.replaceChildren(new Option("All repositories",""));
    for(const repo of repos){if(repo.full_name&&repo.path)scope.append(new Option(repo.full_name,repo.path));}
    if(Array.from(scope.options).some(o=>o.value===old))scope.value=old;
    syncSearch();
  }
  function initialDirectory(){
    return Array.from(directoryList?.querySelectorAll(".fg-directory-row")||[]).map(row=>({full_name:row.dataset.fgOwner+"/"+row.dataset.fgName,path:safeRepoPath(row.getAttribute("href")||"")})).filter(r=>r.path);
  }
  async function fetchRepos(){
    if(!signed||!scope)return;
    const repos=[],seen=new Set();
    for(let page=1;page<=20;page++){
      const q=new URLSearchParams({private:"true",limit:"50",page:String(page),sort:"updated",order:"desc"});
      const res=await fetch(base+"/repo/search?"+q,{credentials:"same-origin",cache:"no-store",headers:{"Accept":"application/json"},signal:AbortSignal.timeout(12000)});
      if(!res.ok||!(res.headers.get("content-type")||"").includes("json"))throw Error("repository lookup unavailable");
      const data=await res.json();if(!data.ok||!Array.isArray(data.data))throw Error("invalid repository lookup");
      let added=0;
      for(const repo of data.data){const name=repo.full_name,path=safeRepoPath(repo.link||repo.html_url||"");if(typeof name!=="string"||!path||seen.has(name))continue;seen.add(name);added++;repos.push({full_name:name,path,private:repo.private!==false});}
      const total=Number(res.headers.get("X-Total-Count"));
      if(!data.data.length||(total>0&&repos.length>=total)||added===0)break;
    }
    if(directoryList&&repos.length){
      const frag=document.createDocumentFragment();
      for(const repo of repos){const i=repo.full_name.indexOf("/");if(i<1)continue;const row=link("",repo.path,"fg-directory-row");row.dataset.fgOwner=repo.full_name.slice(0,i);row.dataset.fgName=repo.full_name.slice(i+1);const lock=el("span","fg-directory-lock",repo.private?"🔒":"📁");lock.setAttribute("aria-hidden","true");const words=el("span");words.append(el("strong",null,row.dataset.fgName),el("small",null,row.dataset.fgOwner));row.append(lock,words);frag.append(row);}
      // Avoid replacing the verified directory with an incomplete response.
      if(repos.length>=initialDirectory().length){directoryList.replaceChildren(frag);syncDirectory();populateScope(repos);if(get("fg-directory-status"))get("fg-directory-status").textContent="Live repository directory";return;}
    }else if(!directoryList){populateScope(repos);return;}
    throw Error("live directory incomplete");
  }
  if(directory){dirSearch?.addEventListener("input",syncDirectory);syncDirectory();populateScope(initialDirectory());}
  if(signed&&scope)fetchRepos().catch(()=>{if(get("fg-directory-status"))get("fg-directory-status").textContent="Saved directory available. Open View all for the latest repositories.";});
  async function loadWorkList(id,kind){
    const panel=get(id);if(!signed||!panel)return;
    const route=base+"/"+kind;
    const fail=()=>{const msg=el("div","fg-empty fg-muted","Couldn't load this list. ");msg.append(link("Open "+(kind==="pulls"?"pull requests":"issues"),route));panel.replaceChildren(msg)};
    try{
      const res=await fetch(route+"?type=your_repositories&state=open&sort=recentupdate",{credentials:"same-origin",cache:"no-store",headers:{"Accept":"text/html"}});
      if(!res.ok||res.url.includes("/user/login"))throw Error("Authentication required");
      const doc=new DOMParser().parseFromString(await res.text(),"text/html");
      const list=doc.getElementById("issue-list");if(!list)throw Error("List unavailable");
      const fragment=document.createDocumentFragment();
      for(const item of Array.from(list.children).filter(n=>n.classList.contains("item")).slice(0,6)){
        const title=item.querySelector("a.list-item-large-title"),path=title&&href(title.getAttribute("href")||"");
        if(!title||!path||!path.match(/\/(issues|pulls)\/\d+$/))continue;
        const row=link("",path,"fg-work-row");const leading=el("span","fg-work-icon");leading.append(icon(kind==="pulls"?"fg-pr-icon":"fg-issue-icon"));
        const detail=el("span","fg-work-row-info");const meta=item.querySelector(".item-body");const index=meta?.querySelector(".index")?.textContent.trim()||"";const info=Array.from(meta?.children||[]).find(x=>x.classList.contains("flex-text-inline")&&!x.classList.contains("index"))?.textContent.replace(/\s+/g," ").trim()||"";
        detail.append(el("strong",null,title.textContent.trim()),el("small",null,[index,info].filter(Boolean).join(" · ")));
        row.append(leading,detail);
        const comment=Array.from(item.querySelectorAll(".item-trailing a")).find(a=>a.querySelector(".octicon-comment"));const count=comment?.textContent.trim();if(count&&/^\d+$/.test(count)){const n=el("span","fg-work-comments");n.append(icon("fg-comment-icon"),el("span",null,count));row.append(n)}
        fragment.append(row);
      }
      if(!fragment.childNodes.length){const msg=el("div","fg-empty fg-muted","No open "+(kind==="pulls"?"pull requests":"issues")+" in your repositories. ");msg.append(link("View all",route));fragment.append(msg)}
      panel.replaceChildren(fragment);
    }catch{fail()}
  }

  // Guest navigation leads to explicitly labeled public demonstrations.
  // Native private routes and all mutations continue to require sign-in.
  if(!signed){
    const dest={"/explore/repos":"repositories","/explore/code":"code","/issues":"issues","/pulls":"pulls","/user/settings":"settings","/user/settings/actions/runners":"actions"};
    document.querySelectorAll("a[href]").forEach(a=>{try{const u=new URL(a.href,location.origin);if(u.origin!==location.origin)return;const key=u.pathname.slice(base.length);if(dest[key])a.href=base+"/assets/preview/index.html?view="+dest[key];}catch{}});
    form?.addEventListener("submit",e=>{e.preventDefault();const m=mode?.value||"repos";const target=m==="repos"?"repositories":m;location.href=base+"/assets/preview/index.html?view="+target+"&q="+encodeURIComponent(search?.value||"")});
  }
  loadWorkList("fg-pr-list","pulls");loadWorkList("fg-issue-list","issues");
})();
