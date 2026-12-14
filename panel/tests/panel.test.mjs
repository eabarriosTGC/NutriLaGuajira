import { test } from "node:test";
import assert from "node:assert/strict";
import {
  datos,
  resumen,
  seleccionar,
  cambiar,
  estado,
  fecha,
} from "../app/model.mjs";
const fin = "2026-12-14",
  rows = datos(fin);
test("el filtro usa los días exactos y conserva totales por color", () => {
  for (const n of [7, 30, 90]) {
    const lista = seleccionar(rows, fin, n, "Maicao");
    assert.ok(
      lista.length > 0 &&
        lista.every(
          (r) => r.fecha >= fecha(fin, 1 - n) && r.municipio === "Maicao",
        ),
    );
    assert.equal(
      resumen(lista, fin).porColor.reduce((a, b) => a + b),
      lista.length,
    );
  }
});
test("reasignar, intervenir y confirmar recepción no completan la visita", () => {
  const a = rows.find(
    (r) => r.remision === "Pendiente" && estado(r, fin) === "Vencida",
  );
  let b = cambiar(a, "Responsable", 2, fin);
  b = cambiar(b, "Intervención", "Orientación familiar", fin);
  b = cambiar(b, "Acuse registrado", null, fin);
  assert.equal(estado(b, fin), "Vencida");
  assert.equal(b.historial.length, 3);
  assert.equal(a.historial.length, 0);
  assert.equal(resumen([b], fin).remisiones.length, 0);
  assert.throws(() => cambiar(b, "Acuse registrado", null, fin));
  assert.equal(
    estado(cambiar(b, "Visita realizada", null, fin), fin),
    "Realizada",
  );
});
test("una visita futura no puede cerrarse y se rechazan fechas pasadas", () => {
  const a = rows[0];
  assert.throws(() => cambiar(a, "Visita", "2020-01-01", fin));
  const b = cambiar(a, "Visita", "2026-12-31", fin);
  assert.throws(() => cambiar(b, "Visita realizada", null, fin));
  assert.equal(estado(b, fin), "Programada");
});
