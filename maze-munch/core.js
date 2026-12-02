(function(root,factory){const c=factory();if(typeof module==="object"&&module.exports)module.exports=c;else root.MazeCore=c})(typeof globalThis!=="undefined"?globalThis:this,function(){
"use strict";
const MAP=[
"###################",
"#o.......#.......o#",
"#.###.##.#.##.###.#",
"#.................#",
"#.##.#.#####.#.##.#",
"#....#...#...#....#",
"####.###.#.###.####",
"#....#.......#....#",
"#.##.#.##.##.#.##.#",
"#........G........#",
"#.##.#.##.##.#.##.#",
"#....#.......#....#",
"####.###.#.###.####",
"#....#...#...#....#",
"#.##.#.#####.#.##.#",
"#.................#",
"#.###.##.#.##.###.#",
"#o.......P.......o#",
"###################"
];

const W=MAP[0].length,H=MAP.length,DIRS={left:[-1,0],right:[1,0],up:[0,-1],down:[0,1]},SPAWN={x:9,y:17},SPAWNS=[{x:9,y:9},{x:7,y:9},{x:11,y:9}],key=(x,y)=>y*W+x,eq=(a,b)=>a.x===b.x&&a.y===b.y;
function variant(open){const a=MAP.map(r=>r.split(""));for(const [x,y] of open)a[y][x]=".";return a.map(r=>r.join(""))}
const MAZES=[{name:"The Midway",map:MAP},{name:"Garden Party",map:variant([[9,1],[5,4],[13,4],[9,6],[9,12],[5,14],[13,14]])},{name:"Moonlight Festival",map:variant([[3,2],[15,2],[3,16],[15,16],[9,5],[9,13],[5,7],[13,7],[5,11],[13,11]])}];
function wall(x,y,map=MAP){return x<0||x>=W||y<0||y>=H||map[y][x]==="#"}
function move(p,d,map=MAP){const v=DIRS[d];if(!v||wall(p.x+v[0],p.y+v[1],map))return {...p};return {x:p.x+v[0],y:p.y+v[1]}}
function neighbors(p,map=MAP){return Object.keys(DIRS).map(d=>move(p,d,map)).filter(q=>!eq(p,q))}
function distanceField(target,map=MAP){const distances=new Map([[key(target.x,target.y),0]]),q=[target];for(let i=0;i<q.length;i++){const a=q[i],n=distances.get(key(a.x,a.y))+1;for(const b of neighbors(a,map)){const k=key(b.x,b.y);if(!distances.has(k)){distances.set(k,n);q.push(b)}}}return distances}
function hammers(wait=0){return SPAWNS.map((p,i)=>({...p,kind:i,wait,prev:null}))}
function stage(level=1,score=0,lives=3){const zone=MAZES[(level-1)%MAZES.length],pellets=new Map();zone.map.forEach((row,y)=>[...row].forEach((c,x)=>{if(c==="."||c==="o")pellets.set(key(x,y),c)}));return {level,score,lives,map:zone.map,zone:zone.name,pellets,total:pellets.size,player:{...SPAWN},dir:"left",wish:"left",ghosts:hammers(),tick:0,power:0,combo:0,shield:0,invuln:0,dash:0,cooldown:0,bonus:null,bonusSpawned:false,status:"playing",event:""}}
function restartLife(s){s.player={...SPAWN};s.ghosts=hammers(6);s.dir="left";s.wish="left";s.power=s.combo=s.shield=s.invuln=s.dash=0;s.cooldown=0;s.event="life";s.status=s.lives<=0?"gameover":"ready"}
function turn(s,d){if(Object.hasOwn(DIRS,d))s.wish=d}
function activateDash(s){if(s.status!=="playing"||s.cooldown>0)return false;s.dash=10;s.cooldown=72;return true}
function ahead(s,n){let p=s.player;for(let i=0;i<n;i++)p=move(p,s.dir,s.map);return p}
function chooseHammer(s,g){if(g.wait>0){g.wait--;return {x:g.x,y:g.y}}let options=neighbors(g,s.map);if(!options.length)return g;const dist=Math.abs(s.player.x-g.x)+Math.abs(s.player.y-g.y),patrol=[{x:1,y:1},{x:17,y:1},{x:17,y:17},{x:1,y:17}];const target=s.power>0?s.player:g.kind===1?ahead(s,3):g.kind===2&&dist>6?patrol[Math.floor(s.tick/24)%4]:s.player;const field=distanceField(target,s.map),cost=p=>field.get(key(p.x,p.y))??10000,prefer=s.power>0?-1:1;const onward=options.filter(p=>!g.prev||!eq(p,g.prev));if(onward.length&&!s.power)options=onward;options.sort((a,b)=>prefer*(cost(a)-cost(b))||((key(a.x,a.y)+s.tick+g.kind*13)%7)-((key(b.x,b.y)+s.tick+g.kind*13)%7));return options[0]}
function collide(s,g){if(s.power>0){s.combo++;s.score+=Math.min(1600,200*2**(s.combo-1));Object.assign(g,SPAWNS[g.kind],{wait:18,prev:null});s.event="capture";return true}if(s.invuln>0)return true;if(s.shield){s.shield=0;s.invuln=18;Object.assign(g,SPAWNS[g.kind],{wait:12,prev:null});s.event="shield";return true}s.lives--;restartLife(s);return false}
function step(s){if(s.status!=="playing")return s;s.tick++;s.event="";for(const n of ["power","invuln","dash","cooldown"])if(s[n]>0)s[n]--;if(!s.power)s.combo=0;if(s.bonus&&--s.bonus.ttl<=0)s.bonus=null;const desired=move(s.player,s.wish,s.map);if(!eq(desired,s.player))s.dir=s.wish;s.player=move(s.player,s.dir,s.map);const k=key(s.player.x,s.player.y),p=s.pellets.get(k);if(p){s.pellets.delete(k);s.score+=p==="o"?50:10;s.event=p==="o"?"power":"pellet";if(p==="o"){s.power=55;s.combo=0}}if(s.bonus&&eq(s.player,s.bonus)){s.score+=150;s.shield=1;s.bonus=null;s.event="bonus"}if(!s.bonusSpawned&&s.pellets.size<=Math.floor(s.total*.55)&&s.pellets.size>0){s.bonusSpawned=true;s.bonus={x:9,y:9,ttl:110};if(!p)s.event="crate_spawn"}for(const g of s.ghosts){if(eq(s.player,g)&&g.wait===0&&!collide(s,g))return s}const period=s.dash>0?3:s.level>=4?1:2;if(s.tick%period===0){for(const g of s.ghosts){const old={x:g.x,y:g.y},p=chooseHammer(s,g);if(!eq(old,p))g.prev=old;Object.assign(g,p);if(eq(s.player,g)&&g.wait===0&&!collide(s,g))return s}}if(!s.pellets.size){s.status="cleared";s.event="clear"}return s}
function next(s){if(s.status==="cleared")return stage(s.level+1,s.score,s.lives);if(s.status==="ready"){s.status="playing";s.event=""}return s}
return {MAP,MAZES,W,H,DIRS,SPAWN,SPAWNS,key,wall,move,neighbors,distanceField,stage,turn,step,next,activateDash};
});
