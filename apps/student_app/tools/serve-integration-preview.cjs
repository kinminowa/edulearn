const http=require('node:http'),fs=require('node:fs'),path=require('node:path');
const mode=process.argv[2];
if(!['teacher','student'].includes(mode))throw Error('Use: node tools/serve-integration-preview.cjs teacher|student');
const root=path.resolve(__dirname,mode==='teacher'?'../../../work/teacher-integration-review/apps/teacher_web/build/web':'../build/student-connected-preview');
const port=mode==='teacher'?5189:5190;
const mime={'.html':'text/html; charset=utf-8','.js':'application/javascript','.json':'application/json','.wasm':'application/wasm','.png':'image/png','.glb':'model/gltf-binary','.css':'text/css','.woff2':'font/woff2','.ttf':'font/ttf','.svg':'image/svg+xml'};
http.createServer((req,res)=>{
 let relative;try{relative=decodeURIComponent(new URL(req.url,'http://localhost').pathname);}catch{res.writeHead(400);return res.end();}
 const file=path.resolve(root,'.'+(relative==='/'?'/index.html':relative));
 if(!file.startsWith(root+path.sep)){res.writeHead(403);return res.end();}
 fs.readFile(file,(error,data)=>{
  if(error&&!path.extname(relative))return fs.readFile(path.join(root,'index.html'),(e,html)=>{res.writeHead(e?404:200,{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store'});res.end(e?'Not found':html);});
  if(error){res.writeHead(404);return res.end();}
  res.writeHead(200,{'Content-Type':mime[path.extname(file)]||'application/octet-stream','Cache-Control':'no-store'});res.end(data);
 });
}).listen(port,'127.0.0.1',()=>console.log(`${mode} connected preview: http://127.0.0.1:${port}`));
