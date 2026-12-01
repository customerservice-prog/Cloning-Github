(function(root,factory){const core=factory();if(typeof module==="object"&&module.exports)module.exports=core;else root.MazeCore=core})(typeof globalThis!=="undefined"?globalThis:this,function(){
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
function wall(x,y){return x<0||x>=W||y<0||y>=H||MAP[y][x]==="#"}
function move(p,d){const v=DIRS[d];if(!v||wall(p.x+v[0],p.y+v[1]))return {...p};return {x:p.x+v[0],y:p.y+v[1]}}
function neighbors(p){return Object.keys(DIRS).map(d=>move(p,d)).filter(q=>!eq(p,q))}
function distanceField(target){const distances=new Map([[key(target.x,target.y),0]]),q=[target];for(let i=0;i<q.length;i++){const a=q[i],n=distances.get(key(a.x,a.y))+1;for(const b of neighbors(a)){const k=key(b.x,b.y);if(!distances.has(k)){distances.set(k,n);q.push(b)}}}return distances}
function stage(level=1,score=0,lives=3){const pellets=new Map();MAP.forEach((row,y)=>[...row].forEach((c,x)=>{if(c==="."||c==="o")pellets.set(key(x,y),c)}));return {level,score,lives,pellets,player:{...SPAWN},dir:"left",wish:"left",ghosts:SPAWNS.map((p,i)=>({...p,kind:i,wait:0})),tick:0,power:0,combo:0,status:"playing",event:""}}
function restartLife(s){s.player={...SPAWN};s.ghosts=SPAWNS.map((p,i)=>({...p,kind:i,wait:6}));s.dir="left";s.wish="left";s.power=0;s.combo=0;s.event="life";s.status=s.lives<=0?"gameover":"ready"}
function turn(s,d){if(Object.hasOwn(DIRS,d))s.wish=d}
function chooseGhost(s,g){if(g.wait>0){g.wait--;return {x:g.x,y:g.y}}const targets=neighbors(g);if(!targets.length)return g;const field=distanceField(s.player);const cost=p=>field.get(key(p.x,p.y))??10000;const prefer=s.power>0?-1:1;targets.sort((a,b)=>prefer*(cost(a)-cost(b))||((key(a.x,a.y)+s.tick+g.kind*13)%7)-((key(b.x,b.y)+s.tick+g.kind*13)%7));if(s.power===0&&g.kind===2&&s.tick%12===0)return targets[(s.tick/12|0)%targets.length];return targets[0]}
function collide(s,g){if(s.power>0){s.combo++;s.score+=Math.min(1600,200*2**(s.combo-1));Object.assign(g,SPAWNS[g.kind],{wait:18});s.event="capture";return true}s.lives--;restartLife(s);return false}
function step(s){if(s.status!=="playing")return s;s.tick++;s.event="";if(s.power>0){s.power--;if(!s.power)s.combo=0}const desired=move(s.player,s.wish);if(!eq(desired,s.player))s.dir=s.wish;s.player=move(s.player,s.dir);const k=key(s.player.x,s.player.y),pellet=s.pellets.get(k);if(pellet){s.pellets.delete(k);s.score+=pellet==="o"?50:10;s.event=pellet==="o"?"power":"pellet";if(pellet==="o"){s.power=55;s.combo=0}}for(const g of s.ghosts){if(eq(s.player,g)&&g.wait===0){if(!collide(s,g))return s}}if(s.tick%(s.level>=4?1:2)===0){for(const g of s.ghosts){Object.assign(g,chooseGhost(s,g));if(eq(s.player,g)&&g.wait===0){if(!collide(s,g))return s}}}if(s.pellets.size===0){s.status="cleared";s.event="clear"}return s}
function next(s){if(s.status==="cleared")return stage(s.level+1,s.score,s.lives);if(s.status==="ready"){s.status="playing";s.event=""}return s}
return {MAP,W,H,DIRS,SPAWN,SPAWNS,key,wall,move,neighbors,distanceField,stage,turn,step,next};
});
