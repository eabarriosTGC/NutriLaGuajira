// Ejecutar con los dos emuladores de demo-nutrilaguajira abiertos.
const project = 'demo-nutrilaguajira';
const auth = 'http://127.0.0.1:9099';
const db = 'http://127.0.0.1:8081/v1/projects/' + project + '/databases/(default)/documents';
async function cuenta(email, password) {
  for (const action of ['signUp', 'signInWithPassword']) {
    const r = await fetch(auth + '/identitytoolkit.googleapis.com/v1/accounts:' + action + '?key=demo', {
      method: 'POST', headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    });
    const data = await r.json();
    if (r.ok && data.localId && data.idToken) {
      const claims = JSON.parse(Buffer.from(data.idToken.split('.')[1], 'base64url'));
      if (claims.aud !== project) throw new Error('Inicia Auth con --project ' + project);
      return data;
    }
    if (action !== 'signUp' || data.error?.message !== 'EMAIL_EXISTS') {
      throw new Error('Auth: ' + (data.error?.message || r.status));
    }
  }
}

const ana = await cuenta('ana@nutri.example.invalid', 'Ana-Demo-2027!');
const luis = await cuenta('luis@nutri.example.invalid', 'Luis-Demo-2027!');
const r = await fetch(db + '/receptores/' + encodeURIComponent(luis.localId), {
  method: 'PATCH', headers: { authorization: 'Bearer ' + luis.idToken, 'content-type': 'application/json' },
  body: JSON.stringify({ fields: { nombre: { stringValue: 'Luis Demo' }, activo: { booleanValue: true },
    actualizadoEn: { stringValue: new Date().toISOString() } } }),
});
if (!r.ok) throw new Error('No se pudo habilitar a Luis: HTTP ' + r.status);
console.log('Ana:', ana.localId, '\nLuis:', luis.localId);
console.log('IPS_RECEPTORES_JSON=' + JSON.stringify({ [luis.localId]: 'IPS Demo' }));
