// Prueba local. Intercepta las peticiones antes de que salgan del navegador.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {mkdirSync, writeFileSync} from 'node:fs';
import {chromium} from 'playwright';
import {conexion,lote} from '../app/instituciones.mjs';
const android = process.argv.includes('--android');
const carpeta = android ? 'evidencia/android' : 'evidencia/contrato';
mkdirSync(carpeta,{recursive:true});
const local='http://127.0.0.1:8081/v1/projects/demo-nutrilaguajira/databases/(default)/documents';
const auth='http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:';
const clave='solo-emulador-uribia';
const real=globalThis.fetch;
const destino = url => {
  assert.ok(url.startsWith('https://firestore.googleapis.com/v1/projects/nutrilaguajira/databases/(default)/documents'));
  return local + url.split('/documents')[1];
};
const cuerpo = body=>body?.replaceAll('projects/nutrilaguajira/','projects/demo-nutrilaguajira/');
globalThis.fetch=(url,init)=>real(destino(url),{...init,body:cuerpo(init.body)});
const browser=await chromium.launch({headless:true,executablePath:process.env.CHROME_BIN||undefined});
const click=(p,name)=>p.getByRole('button',{name,exact:true}).click();
const foto=(p,name)=>p.screenshot({path:carpeta+'/'+name+'.png',fullPage:true});
async function ingresar(nombre) {
  const email=nombre+'@uribia.invalid';
  const r=await real(auth+'signUp?key=demo-api-key',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email,password:clave,returnSecureToken:true})});
  const u=await r.json();
  assert.ok(u.localId,'Usa emuladores vacíos');
  const p=await browser.newPage({viewport:{width:1300,height:900},serviceWorkers:'block'});
  await p.route('**/*',async route=>{
    const req=route.request(),url=req.url();
    if(url.startsWith('http://127.0.0.1:8533/'))return route.continue();
    let target;
    if(url.startsWith('https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?'))target=auth+'signInWithPassword?key=demo-api-key';
    else if(url.startsWith('https://firestore.googleapis.com/'))target=destino(url);
    else return route.abort();
    const res=await real(target,{method:req.method(),headers:{'Content-Type':'application/json',...(req.headers().authorization?{authorization:req.headers().authorization}:{})},body:cuerpo(req.postData())});
    await route.fulfill({status:res.status,contentType:'application/json',body:(await res.text()).replaceAll('projects/demo-nutrilaguajira/','projects/nutrilaguajira/')});
  });
  await p.goto('http://127.0.0.1:8533/',{waitUntil:'networkidle'});
  await p.locator('[name=correo]').fill(email);
  await p.locator('[name=clave]').fill(clave);
  await click(p,'Consultar mi cuenta');
  await click(p,'Instituciones');
  return {p,uid:u.localId,token:u.idToken};
}
try {
 const admin=await ingresar('fundacion');
 const f=admin.p;
 await f.locator('[name=nombre]').last().fill('Fundación Horizonte · Simulación');
 await f.locator('[name=clase]').selectOption('Fundación');
 await click(f,'Crear institución');
 const org=await f.locator('code').innerText();
 await click(f,'Brigadas');
 await f.locator('[name=nombre]').fill('Brigada Norte');
 await f.locator('[name=municipio]').selectOption('Uribia');
 await click(f,'Crear brigada');
 await f.getByText('Brigada Norte · Uribia').waitFor();
 await foto(f,'01-brigada');
 console.log('URIBIA_WEB brigada creada');
 async function aprobar(cuenta,nombre,rol){
   const p=cuenta.p;
   await p.locator('input[maxlength="32"]').fill(org);
   await p.locator('[name=nombre]').first().fill(nombre);
   await click(p,'Enviar solicitud');
   await p.getByText(/Solicitud enviada/).waitFor();
   await click(f,'Actualizar');
   await f.getByText('Información actualizada.',{exact:true}).waitFor();
   await click(f,'Equipo');
   const form=f.locator('form').filter({hasText:nombre});
   await form.locator('[name=rol]').selectOption(rol);
   if(rol==='campo')await form.locator('[name=brigada]').selectOption({index:1});
   await form.getByText('Resolver solicitud').click();
   await form.getByText(nombre+' · activo').waitFor();
 }
 const coord=await ingresar('coordinacion'),campo=await ingresar('campo');
 await aprobar(coord,'Coordinación Norte','coordinacion');
 await aprobar(campo,'Enfermera Ana','campo');
 await foto(f,'02-equipo');
 const p=coord.p;
 await click(p,'Abrir institución');
 await click(p,'Asignaciones');
 await p.locator('[name=id]').fill('NG-2401');
 await p.locator('[name=receptor]').first().selectOption(campo.uid);
 await click(p,'Asignar caso');
 await p.getByText('NG-2401 · Uribia').waitFor();
 await foto(p,'03-asignado');
 console.log('URIBIA_WEB NG-2401 asignado a Enfermera Ana');
 if(android){
   const {spawn} = await import('node:child_process');
   const {createInterface} = await import('node:readline');
   execFileSync('adb',['logcat','-c']);
   const logs=spawn('adb',['logcat','-v','raw','flutter:I','*:S']);
   const lector=createInterface({input:logs.stdout});
   lector.on('line',line=>{
     const paso=line.match(/URIBIA_ANDROID (asignado|recibido|seguimiento)/);
     if(paso) {
       try {
         const bytes=execFileSync('adb',['exec-out','screencap','-p'],{maxBuffer:10000000});
         if(bytes[0]===137) writeFileSync(carpeta+'/movil-'+paso[1]+'.png',bytes);
       } catch { console.warn('Captura móvil no disponible'); }
     }
   });
   try {
   const prueba=spawn('flutter',['test','integration_test/uribia_test.dart','-d','emulator-5554','--dart-define=URIBIA_ORG='+org,'--dart-define=EMULATOR_HOST=127.0.0.1'],{cwd:'../entrega_avance1_nutrilaguajira/nutrilaguajira',stdio:'inherit'});
   const status=await new Promise((resolve,reject)=>{prueba.on('exit',resolve);prueba.on('error',reject)});
   assert.equal(status,0);
   } finally {lector.close(); logs.kill()}
 }else{
   const url=local+'/instituciones/'+org+'/casos/NG-2401';
   const headers={Authorization:'Bearer '+campo.token,'Content-Type':'application/json'};
   for(const [prev,estado,sello] of [['asignado','recibido','recibido'],['recibido','seguido','seguimientoEn']]){
     const d=await (await real(url,{headers})).json();
     assert.equal(d.fields.estado.stringValue,prev);
     assert.equal(d.fields.receptor.stringValue,campo.uid);
     const body=lote(campo.uid,org,'casos','NG-2401',{estado,...(estado==='seguido'?{resultado:'Visita realizada'}:{})},d.updateTime);
     body.writes[0].updateTransforms.push({fieldPath:sello,setToServerValue:'REQUEST_TIME'});
     const r=await real(local+':commit',{headers,method:'POST',body:cuerpo(JSON.stringify(body))});
     assert.equal(r.status,200);
     console.log('URIBIA_REST',estado);
   }
 }
 await click(p,'Actualizar');
 await p.getByText(/Visita realizada ·/).waitFor();
 await p.getByText(/Acuse en/).waitFor();
 await foto(p,'04-resultado');
 await click(p,'Territorio');
 await p.locator('select').first().selectOption('Uribia');
 await foto(p,'05-territorio');
 const datos=await conexion(coord).abrir(org);
 assert.equal(datos.casos.length,1);
 const {id,municipio,estado,resultado,creado,recibido,seguimientoEn}=datos.casos[0];
 const acuseMs=Date.parse(recibido)-Date.parse(creado);
 const seguimientoMs=Date.parse(seguimientoEn)-Date.parse(creado);
 assert.equal(estado,'seguido');
 assert.equal(resultado,'Visita realizada');
 assert.ok(acuseMs>=0&&seguimientoMs>=acuseMs);
 const eventos=(await conexion(admin).abrir(org)).bitacora.filter(e=>e.tipo==='casos'&&e.objetivo===id);
 assert.equal(eventos.length,android?4:3);
 if(android){
   assert.equal(datos.casos[0].controles.length,1);
   assert.equal(datos.casos[0].controles[0].resultado,'Contacto telefónico');
   await click(p,'Asignaciones');
   await p.getByText(/Control 2 · Contacto telefónico/).waitFor();
   await foto(p,'06-controles');
 }
 const resumen={android,id,municipio,estado,resultado,creado,recibido,seguimientoEn,acuseMs,seguimientoMs,eventos:eventos.length,controles:datos.casos[0].controles.map(v=>({resultado:v.resultado,fecha:v.actualizado}))};
 writeFileSync(carpeta+'/resultado.json',JSON.stringify(resumen,null,2));
 console.log('URIBIA_OK',JSON.stringify(resumen));
} finally {await browser.close()}
