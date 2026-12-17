// Exercise the actual Swift JSON worker. No app settings or user index.
const {spawnSync} = require("node:child_process");
const path = require("node:path");
const assert = require("node:assert/strict");
const texts = ["task: search result | query: красная машина", "title: none | text: a blue bicycle by the lake", "title: none | text: " + "violet mountains in the evening ".repeat(17)];
const requests = [{op:"text", inputs:texts}, {op:"text",inputs:[texts[0]]}];
if(process.argv[2]) requests.push({op:"image",inputs:[path.resolve(process.argv[2])]});
if(process.argv[3]) requests.push({op:"audio",inputs:[path.resolve(process.argv[3])]});
function run(device) {
  const proc=spawnSync("shell/src-tauri/helper/digup.exe",["worker"],{
    env:{...process.env,DIGUP_DEVICE:device}, encoding:"utf8",timeout:480000,
    input:[...requests,{op:"quit"}].map((r,id)=>JSON.stringify({...r,id})).join("\n")+"\n"
  });
  assert.equal(proc.status,0,proc.stderr+proc.stdout.slice(0,500));
  const rows=proc.stdout.trim().split(/\r?\n/).map(JSON.parse);
  assert(rows.shift().ready);assert(rows.pop().ok);
  assert.equal(rows.length,requests.length);
  return rows.flatMap((r,i)=>{
    assert(r.ok,r.error);assert(r.errors.every(e=>!e),JSON.stringify(r.errors));
    assert.equal(r.dim,768);assert.equal(r.count,requests[i].inputs.length);
    const bytes=Buffer.from(r.vectors,"base64");
    return requests[i].inputs.map((_,j)=>new Float32Array(bytes.buffer,bytes.byteOffset+j*3072,768));
  });
}
const npu=run("NPU"),cpu=run("cpu");
const dot=(a,b)=>a.reduce((s,v,j)=>s+v*b[j],0);
assert(dot(npu[0],npu[3])>.999);
npu.forEach((v,i)=>{
  const cosine=dot(v,cpu[i]);
  console.log(i,cosine);
  assert(Math.abs(dot(v,v)-1)<.0001 && cosine>.99);
});
