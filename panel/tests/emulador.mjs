// Solo usa la API REST local de Firestore Emulator.
import assert from "node:assert/strict";
import { conexion, codigo, lote, indicadores } from "../app/instituciones.mjs";
const base =
  "http://127.0.0.1:8787/v1/projects/demo-nutrilaguajira/databases/(default)/documents";
const real = globalThis.fetch;
globalThis.fetch = (url, init) =>
  real(base + url.split("/documents")[1], {
    ...init,
    body: init.body?.replaceAll(
      "projects/nutrilaguajira/",
      "projects/demo-nutrilaguajira/",
    ),
  });
const enc = (o) => Buffer.from(JSON.stringify(o)).toString("base64url");
function persona(uid) {
  const now = Math.floor(Date.now() / 1000),
    aud = "demo-nutrilaguajira";
  const token =
    enc({ alg: "none", typ: "JWT" }) +
    "." +
    enc({
      aud,
      sub: uid,
      iss: "https://securetoken.google.com/" + aud,
      user_id: uid,
      iat: now,
      exp: now + 3600,
      auth_time: now,
      firebase: { sign_in_provider: "anonymous", identities: {} },
    }) +
    ".";
  const post = async (path, body) =>
    fetch(base + path, {
      method: body ? "POST" : "GET",
      headers: {
        Authorization: "Bearer " + token,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(body),
    });
  return { ...conexion({ uid, token }), post };
}
const org = codigo(),
  b = codigo(),
  admin = persona("coord"),
  ana = persona("ana"),
  otro = persona("otro"),
  inv = persona("inv");
const grupo = { nombre: "Equipo Norte", municipio: "Maicao", activa: true };
const solicitud = {
  nombre: "Ana",
  rol: "campo",
  estado: "solicitud",
  brigada: "",
};
const caso = {
  brigada: b,
  receptor: "ana",
  municipio: "Maicao",
  estado: "asignado",
};
const denegado = (p) => assert.rejects(p, /Acceso denegado/);
await admin.guardar(org, "institucion", org, {
  nombre: "Proyecto Demo",
  clase: "Universidad",
});
const otroOrg = codigo();
await otro.guardar(otroOrg, "institucion", otroOrg, {
  nombre: "Segunda entidad",
  clase: "IPS",
});
await denegado(otro.abrir(org));
await denegado(otro.guardar(org, "brigadas", codigo(), grupo));
await denegado(admin.abrir(otroOrg));
await ana.guardar(org, "miembros", "ana", solicitud);
await denegado(ana.abrir(org));
await denegado(ana.guardar(org, "brigadas", b, grupo));
await admin.guardar(org, "brigadas", b, grupo);
const perfil = async (id, datos) => {
  const m = (await admin.abrir(org)).miembros.find((x) => x.id === id);
  await admin.guardar(org, "miembros", id, datos, m.version);
};
await perfil("ana", { estado: "activo", brigada: b });
await inv.guardar(org, "miembros", "inv", { ...solicitud, nombre: "Analista" });
await perfil("inv", { estado: "activo", rol: "investigacion" });
await denegado(
  admin.guardar(org, "informes", codigo(), { abiertos: 1, cerrados: 10 }),
);
await admin.guardar(org, "informes", codigo(), { abiertos: 20, cerrados: 10 });
assert.equal((await inv.abrir(org)).informes.length, 1);
const ruta = "/instituciones/" + org + "/casos/NG-1234";
const sinLog = lote("coord", org, "casos", "NG-1234", caso);
sinLog.writes.pop();
assert.equal((await admin.post(":commit", sinLog)).status, 403);
const coord = persona("coordinadora");
await coord.guardar(org, "miembros", "coordinadora", solicitud);
await perfil("coordinadora", { estado: "activo", rol: "coordinacion" });
assert.equal((await coord.abrir(org)).rol, "coordinacion");
await coord.guardar(org, "casos", "NG-1234", caso);
const filtro = (fieldPath, stringValue) => ({
  fieldFilter: { field: { fieldPath }, op: "EQUAL", value: { stringValue } },
});
const consulta = await ana.post("/instituciones/" + org + ":runQuery", {
  structuredQuery: {
    from: [{ collectionId: "casos" }],
    where: {
      compositeFilter: {
        op: "AND",
        filters: [filtro("receptor", "ana"), filtro("brigada", b)],
      },
    },
  },
});
assert.equal(consulta.status, 200);
assert.equal((await consulta.json())[0].document.name.endsWith(ruta), true);
assert.equal((await ana.post("/instituciones/" + org + "/casos")).status, 403);
assert.equal(
  (await coord.post("/instituciones/" + org + "/bitacora")).status,
  403,
);
for (const p of [otro, inv]) assert.equal((await p.post(ruta)).status, 403);
const leer = async () => {
  const r = await ana.post(ruta);
  assert.equal(r.status, 200);
  return (await r.json()).updateTime;
};
const v = await leer();
await denegado(ana.guardar(org, "casos", "NG-1234", { estado: "cerrado" }, v));
const acuse = lote("ana", org, "casos", "NG-1234", { estado: "recibido" }, v);
acuse.writes[0].updateTransforms.push({
  fieldPath: "recibido",
  setToServerValue: "REQUEST_TIME",
});
assert.equal((await ana.post(":commit", acuse)).status, 200);
assert.ok(!(await ana.post(":commit", acuse)).ok);
const recibido = await leer();
await denegado(
  ana.guardar(org, "casos", "NG-1234", { estado: "cerrado" }, recibido),
);
const seguir = (resultado) => {
  const body = lote(
    "ana",
    org,
    "casos",
    "NG-1234",
    { estado: "seguido", resultado },
    recibido,
  );
  body.writes[0].updateTransforms.push({
    fieldPath: "seguimientoEn",
    setToServerValue: "REQUEST_TIME",
  });
  return body;
};
assert.equal((await ana.post(":commit", seguir("Texto libre"))).status, 403);
assert.equal(
  (await ana.post(":commit", seguir("Visita realizada"))).status,
  200,
);
assert.ok(!(await ana.post(":commit", seguir("Sin contacto"))).ok);
const revisado = (await coord.abrir(org)).casos[0];
assert.equal(revisado.resultado, "Visita realizada");
assert.ok(Date.parse(revisado.seguimientoEn) >= Date.parse(revisado.recibido));
const nuevo = (version, resultado, totalControles = 2) => {
  const body = lote(
    "ana",
    org,
    "casos",
    "NG-1234",
    { ultimoResultado: resultado, totalControles },
    version,
  );
  const id = body.writes[0].update.fields.evento.stringValue;
  body.writes.push({
    update: {
      name: body.writes[1].update.name.replace("/bitacora/", "/controles/"),
      fields: {
        actor: { stringValue: "ana" },
        caso: { stringValue: "NG-1234" },
        resultado: { stringValue: resultado },
      },
    },
    updateTransforms: [
      { fieldPath: "actualizado", setToServerValue: "REQUEST_TIME" },
    ],
    currentDocument: { exists: false },
  });
  return body;
};
const version = await leer();
const sinDetalle = nuevo(version, "Contacto telefónico");
sinDetalle.writes.pop();
assert.equal((await ana.post(":commit", sinDetalle)).status, 403);
assert.equal((await ana.post(":commit", nuevo(version, "Libre"))).status, 403);
const adicional = nuevo(version, "Contacto telefónico");
assert.equal((await ana.post(":commit", adicional)).status, 200);
assert.ok(!(await ana.post(":commit", adicional)).ok);
const resumen = (await coord.abrir(org)).casos[0];
assert.equal(resumen.controles.length, 1);
assert.equal(resumen.controles[0].resultado, "Contacto telefónico");
assert.equal(resumen.seguimientoEn, revisado.seguimientoEn);
assert.equal(
  (await inv.post("/instituciones/" + org + "/controles")).status,
  403,
);
await ana.guardar(org, "casos", "NG-1234", { estado: "cerrado" }, await leer());
assert.equal(
  (await ana.post(":commit", nuevo(await leer(), "Sin contacto", 3))).status,
  403,
);
await perfil("ana", { estado: "suspendido", brigada: "" });
assert.equal((await ana.post(ruta)).status, 403);
const d = await admin.abrir(org);
assert.equal(indicadores(d.casos).cerrados, 1);
assert.equal(d.bitacora.filter((x) => x.tipo === "casos").length, 5);
console.log("OK permisos, suspensión, investigación, acuse, cierre y bitácora");
