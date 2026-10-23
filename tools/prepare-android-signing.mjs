// Creates an ignored local release key once. Never prints signing credentials.
import {randomBytes} from 'node:crypto';
import {existsSync,mkdirSync,writeFileSync,copyFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {spawnSync} from 'node:child_process';
const android=fileURLToPath(new URL('../apps/student_app/android/',import.meta.url));
const key=android+'edulearn-upload.jks',properties=android+'key.properties';
if(existsSync(key)||existsSync(properties)){
  if(!existsSync(key)||!existsSync(properties))throw Error('Incomplete signing setup. Preserve the existing key and repair its configuration.');
  console.log('Existing release signing configuration preserved.');
}else{
  const password=randomBytes(32).toString('base64url');
  const result=spawnSync('C:/Program Files/Android/Android Studio/jbr/bin/keytool.exe',[
    '-genkeypair','-v','-keystore',key,'-storetype','PKCS12','-alias','edulearn-upload',
    '-keyalg','RSA','-keysize','2048','-sigalg','SHA256withRSA','-validity','10000',
    '-dname','CN=EduLearn, O=EduLearn, C=PH','-storepass:env','EDULEARN_SIGNING_PASSWORD','-keypass:env','EDULEARN_SIGNING_PASSWORD'],
    {env:{...process.env,EDULEARN_SIGNING_PASSWORD:password},encoding:'utf8',windowsHide:true});
  if(result.status!==0)throw Error('Release key generation failed.');
  writeFileSync(properties,`storePassword=${password}\nkeyPassword=${password}\nkeyAlias=edulearn-upload\nstoreFile=../edulearn-upload.jks\n`,{flag:'wx'});
  const backup=fileURLToPath(new URL('../work/android-signing-backup/',import.meta.url));
  mkdirSync(backup,{recursive:true});copyFileSync(key,backup+'edulearn-upload.jks');copyFileSync(properties,backup+'key.properties');
  console.log('Release key and private backup created. Keep the backup for future app updates.');
}
