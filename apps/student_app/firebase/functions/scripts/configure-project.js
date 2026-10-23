// Uses the Firebase CLI's already-authorized account; never prints credentials.
const {requireAuth}=require('firebase-tools/lib/requireAuth');
const {Client}=require('firebase-tools/lib/apiv2');
const {selectAccount,setActiveAccount}=require('firebase-tools/lib/auth');
async function main(){
 const projectId=process.argv[2];if(!projectId)throw new Error('Project ID required.');
 const options={project:projectId,projectId,nonInteractive:true};
 const account=selectAccount(undefined,process.cwd());
 if(account)setActiveAccount(options,account);
 await requireAuth(options);
 const service=new Client({urlPrefix:'https://serviceusage.googleapis.com',apiVersion:'v1'});
 for(const name of ['firestore.googleapis.com','identitytoolkit.googleapis.com']){
   await service.post(`/projects/${projectId}/services/${name}:enable`,{});
   console.log('Enabled service:',name);
 }
 const auth=new Client({urlPrefix:'https://identitytoolkit.googleapis.com',apiVersion:'v2'});
 try { await auth.get(`/projects/${projectId}/config`); }
 catch(e) {
   if(e.status!==404 && !e.message.includes('CONFIGURATION_NOT_FOUND'))throw e;
   await auth.post(`/projects/${projectId}/identityPlatform:initializeAuth`,{});
 }
 await auth.patch(`/projects/${projectId}/config`,{signIn:{anonymous:{enabled:true},email:{enabled:true,passwordRequired:true}}},{queryParams:{updateMask:'signIn.anonymous.enabled,signIn.email.enabled,signIn.email.passwordRequired'}});
 console.log('Anonymous student authentication and teacher email/password authentication enabled.');
}
main().catch(e=>{console.error(e.message);process.exitCode=1;});
