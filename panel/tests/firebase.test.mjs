import { test } from "node:test";
import assert from "node:assert/strict";
import { consultar, entrar, resumir } from "../app/firebase.mjs";
const ahora = new Date("2026-12-14T16:00:00Z");
const cita = {
  id: "v1",
  ninoUuid: "n",
  orden: 1,
  anteriorUuid: null,
  accion: "programar",
  proxima: "2026-12-14T09:00:00.000",
};
const nota = {
  ...cita,
  id: "v2",
  orden: 2,
  anteriorUuid: "v1",
  accion: "intervenir",
};
const sesion = { uid: "ana", token: "demo" };
const doc = {
  name: "projects/nutrilaguajira/databases/(default)/documents/promotores/ana/evaluaciones/e",
  fields: {
    promotorUid: { stringValue: "ana" },
    fecha: { timestampValue: "2026-12-14T02:00:00Z" },
    color: { stringValue: "rojo" },
    nota: { stringValue: "privada" },
  },
};
test("los resultados filtran campos, paginan y usan hora de Colombia", async (t) => {
  const rutas = [];
  t.mock.method(globalThis, "fetch", async (url, init) => {
    rutas.push(url);
    assert.equal(init.headers.Authorization, "Bearer demo");
    assert.equal(init.cache, "no-store");
    assert.equal(init.method, undefined);
    const campos = url.searchParams.getAll("mask.fieldPaths");
    assert.ok(campos.includes("promotorUid"));
    assert.ok(
      !campos.some((c) =>
        [
          "nota",
          "ninoNombre",
          "lat",
          "lng",
          "documento",
          "observacion",
          "responsable",
        ].includes(c),
      ),
    );
    if (
      url.pathname.endsWith("evaluaciones") &&
      !url.searchParams.has("pageToken")
    )
      return Response.json({ documents: [doc], nextPageToken: "cursor" });
    return Response.json({});
  });
  const resultado = await consultar(sesion);
  assert.equal(rutas.length, 3);
  assert.deepEqual(resultado.registros, [{ fecha: "2026-12-13", color: 2 }]);
  assert.ok(!JSON.stringify(resultado).includes("privada"));
});
test("no muestra totales parciales al denegarse una colección", async (t) => {
  t.mock.method(globalThis, "fetch", async (url) =>
    url.pathname.endsWith("evaluaciones")
      ? Response.json({ documents: [doc] })
      : new Response(null, { status: 403 }),
  );
  await assert.rejects(consultar(sesion), /permisos/);
});
test("rechaza documentos de otra cuenta", async (t) => {
  t.mock.method(globalThis, "fetch", async () =>
    Response.json({
      documents: [{ ...doc, fields: { promotorUid: { stringValue: "luis" } } }],
    }),
  );
  await assert.rejects(consultar(sesion), /autoría/);
});
test("el token de renovación queda fuera de la sesión", async (t) => {
  t.mock.method(globalThis, "fetch", async () =>
    Response.json({
      localId: "ana",
      idToken: "demo",
      refreshToken: "descartar",
    }),
  );
  assert.deepEqual(
    await entrar("config", "ana@example.invalid", "ficticia"),
    sesion,
  );
});
test("no duplica visitas por nota ni cuenta una cancelación como realizada", () => {
  assert.equal(resumir([], [nota, cita], ahora).agenda.vencidas, 1);
  const cierre = {
    ...nota,
    orden: 3,
    anteriorUuid: "v2",
    id: "v3",
    proxima: null,
    accion: "cancelar",
  };
  const { agenda } = resumir([], [nota, cita, cierre], ahora);
  assert.equal(agenda.vencidas, 0);
  assert.equal(agenda.intervenciones, 1);
  assert.equal(agenda.realizadas, 0);
  assert.equal(
    resumir([], [nota, cita, { ...cierre, accion: "completar" }], ahora).agenda
      .realizadas,
    1,
  );
});
test("si hay ramas paralelas la ficha queda fuera de los totales", () => {
  const { agenda } = resumir([], [cita, nota, { ...nota, id: "v3" }], ahora);
  assert.equal(agenda.conflictos, 1);
  assert.equal(agenda.vencidas, 0);
});
