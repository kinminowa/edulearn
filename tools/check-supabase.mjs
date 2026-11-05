// Read-only connection checks. Logs statuses only, never keys or tokens.
import {readFile} from 'node:fs/promises';
const config=JSON.parse(await readFile(new URL('../supabase/client.local.json',import.meta.url),'utf8'));
const headers={apikey:config.SUPABASE_PUBLISHABLE_KEY};
const response=await fetch(`${config.SUPABASE_URL}/auth/v1/settings`,{headers,signal:AbortSignal.timeout(15000)});
if(!response.ok)throw Error(`Supabase Auth settings returned HTTP ${response.status}`);
const settings=await response.json();
const denied=await fetch(`${config.SUPABASE_URL}/rest/v1/rpc/create_class`,{
  method:'POST',headers:{...headers,'Content-Type':'application/json'},body:JSON.stringify({
    teacher_id:'00000000-0000-0000-0000-000000000000',grade_level:4,section:'Unauthenticated probe',subject:'AP',
  }),signal:AbortSignal.timeout(15000)});
if(![401,403].includes(denied.status))throw Error(`Unauthenticated class creation was not denied: HTTP ${denied.status}`);
console.log(JSON.stringify({authReachable:true,anonymousStudentSignIn:settings.external?.anonymous_users??false,
  unauthenticatedClassCreationDenied:true},null,2));
