import {createClient} from 'npm:@supabase/supabase-js@2';
// #2 staff profile photos and #3 class covers. Only this function writes images: it checks who is
// asking, that the bytes really are a JPEG, PNG or WebP image of sensible size, then stores the file and
// records it in the database. Viewing goes through Storage read policies (see migration 20261110000400).
const cors={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization,apikey,content-type,x-client-info','Access-Control-Allow-Methods':'POST,OPTIONS'};
const reply=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers:{...cors,'Content-Type':'application/json'}});
const MAX_BYTES=2*1024*1024,MAX_SIDE=4096,MIN_SIDE=32;
const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
type Kind={type:'image/jpeg'|'image/png'|'image/webp';ext:'jpg'|'png'|'webp'};
const u32be=(b:Uint8Array,i:number)=>((b[i]<<24)>>>0)+(b[i+1]<<16)+(b[i+2]<<8)+b[i+3];
const u16be=(b:Uint8Array,i:number)=>(b[i]<<8)+b[i+1];
const u16le=(b:Uint8Array,i:number)=>b[i]+(b[i+1]<<8);
const u24le=(b:Uint8Array,i:number)=>b[i]+(b[i+1]<<8)+(b[i+2]<<16);
/** The real image type and size from the file's bytes, or a reason it is not acceptable. */
function inspectImage(bytes:Uint8Array):{kind:Kind;width:number;height:number}|{reason:string}{
  if(bytes.length<24)return {reason:'type'};
  if(bytes[0]===0x89&&bytes[1]===0x50&&bytes[2]===0x4e&&bytes[3]===0x47&&bytes[4]===0x0d&&bytes[5]===0x0a&&bytes[6]===0x1a&&bytes[7]===0x0a){
    if(String.fromCharCode(...bytes.subarray(12,16))!=='IHDR')return {reason:'type'};
    return {kind:{type:'image/png',ext:'png'},width:u32be(bytes,16),height:u32be(bytes,20)};
  }
  if(bytes[0]===0xff&&bytes[1]===0xd8&&bytes[2]===0xff){
    let i=2;
    while(i+9<bytes.length){
      if(bytes[i]!==0xff){i++;continue;}
      const marker=bytes[i+1];
      if(marker===0xd8||marker===0x01||(marker>=0xd0&&marker<=0xd7)){i+=2;continue;}
      const length=u16be(bytes,i+2);
      // Start-of-frame markers carry the image size (C4, C8 and CC are not frames).
      if(marker>=0xc0&&marker<=0xcf&&![0xc4,0xc8,0xcc].includes(marker))
        return {kind:{type:'image/jpeg',ext:'jpg'},height:u16be(bytes,i+5),width:u16be(bytes,i+7)};
      if(length<2)break;
      i+=2+length;
    }
    return {reason:'type'};
  }
  if(String.fromCharCode(...bytes.subarray(0,4))==='RIFF'&&String.fromCharCode(...bytes.subarray(8,12))==='WEBP'){
    const chunk=String.fromCharCode(...bytes.subarray(12,16)),kind:Kind={type:'image/webp',ext:'webp'};
    if(chunk==='VP8X'&&bytes.length>=30)return {kind,width:u24le(bytes,24)+1,height:u24le(bytes,27)+1};
    if(chunk==='VP8 '&&bytes.length>=30)return {kind,width:u16le(bytes,26)&0x3fff,height:u16le(bytes,28)&0x3fff};
    if(chunk==='VP8L'&&bytes.length>=25&&bytes[20]===0x2f){
      const v=bytes[21]|(bytes[22]<<8)|(bytes[23]<<16)|(bytes[24]<<24);
      return {kind,width:(v&0x3fff)+1,height:((v>>>14)&0x3fff)+1};
    }
    return {reason:'type'};
  }
  return {reason:'type'};
}
function checkImage(base64:unknown,declared:unknown):{bytes:Uint8Array;kind:Kind}|{reason:string}{
  if(typeof base64!=='string'||!base64||base64.length>Math.ceil(MAX_BYTES/3)*4+8)return {reason:'size'};
  let bytes:Uint8Array;
  try{bytes=Uint8Array.from(atob(base64),c=>c.charCodeAt(0));}catch{return {reason:'type'};}
  if(bytes.length>MAX_BYTES)return {reason:'size'};
  const found=inspectImage(bytes);
  if('reason' in found)return found;
  if(declared!==found.kind.type)return {reason:'mismatch'};
  if(found.width<MIN_SIDE||found.height<MIN_SIDE||found.width>MAX_SIDE||found.height>MAX_SIDE)return {reason:'dimensions'};
  return {bytes,kind:found.kind};
}
Deno.serve(async request=>{
  if(request.method==='OPTIONS')return new Response(null,{status:204,headers:cors});
  if(request.method!=='POST')return reply({message:'Use POST.'},405);
  const bearer=request.headers.get('authorization');if(!bearer?.startsWith('Bearer '))return reply({message:'Sign in first.'},401);
  const server=createClient(Deno.env.get('SUPABASE_URL')!,Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,{auth:{persistSession:false,autoRefreshToken:false}});
  const {data:{user},error:authError}=await server.auth.getUser(bearer.slice(7));
  if(authError||!user)return reply({message:'Sign in first.'},401);
  let body:Record<string,unknown>;
  try{const parsed=await request.json();if(!parsed||typeof parsed!=='object'||Array.isArray(parsed))throw 0;body=parsed;}
  catch{return reply({message:'Invalid media request.'},400);}
  const action=body.action;
  const staffPhoto=action==='setStaffPhoto'||action==='removeStaffPhoto';
  const classCover=action==='setClassCover'||action==='removeClassCover';
  if(!staffPhoto&&!classCover)return reply({message:'Unknown action.'},400);
  if(classCover&&(typeof body.classId!=='string'||!UUID.test(body.classId)))return reply({message:'Choose a class.'},400);
  let image:{bytes:Uint8Array;kind:Kind}|null=null;
  if(action==='setStaffPhoto'||action==='setClassCover'){
    const checked=checkImage(body.base64,body.contentType);
    if('reason' in checked)return reply({error:'invalid_image',reason:checked.reason},400);
    image=checked;
  }
  const bucket=staffPhoto?'staff-media':'class-media';
  const folder=staffPhoto?user.id:body.classId as string;
  const path=image?`${folder}/${staffPhoto?'photo':'cover'}-${Date.now()}.${image.kind.ext}`:null;
  if(image&&path){
    const {error}=await server.storage.from(bucket).upload(path,image.bytes,{contentType:image.kind.type,upsert:false});
    if(error)return reply({message:'Could not save the image. Please try again.'},503);
  }
  const {data,error}=staffPhoto
    ?await server.rpc('server_set_staff_photo',{actor:user.id,path})
    :await server.rpc('server_set_class_cover',{actor:user.id,target_class:body.classId,path});
  if(error){
    if(path)await server.storage.from(bucket).remove([path]);
    return error.code==='42501'?reply({error:'permission_denied'},403):reply({message:'Could not save the change. Please try again.'},503);
  }
  const previous=(data as {previous?:string|null})?.previous;
  if(previous&&previous!==path)await server.storage.from(bucket).remove([previous]);
  return reply(staffPhoto?{photoPath:path}:{coverPath:path});
});
