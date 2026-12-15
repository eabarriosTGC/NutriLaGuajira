import test from "node:test";
import assert from "node:assert/strict";
import { indicadores, agregado, lote, codigo } from "../app/instituciones.mjs";
test("los casos sin acuse entran al denominador, pero no al tiempo", () => {
  assert.equal(indicadores([]).porcentaje, null);
  const creado = "2026-12-01T01:00:00Z";
  const casos = [
    { creado, estado: "asignado" },
    ...["10", "20"].map((m, i) => ({
      creado,
      estado: i ? "cerrado" : "recibido",
      recibido: "2026-12-01T01:" + m + ":00Z",
    })),
  ];
  assert.deepEqual(indicadores(casos), {
    total: 3,
    abiertos: 2,
    cerrados: 1,
    acuses: 2,
    mediana: 15,
    porcentaje: 33,
  });
});
test("sin grupos pequeños ni identificadores en el corte", () => {
  const casos = [
    ...Array(19).fill({ id: "privado", estado: "asignado" }),
    ...Array(9).fill({ estado: "cerrado" }),
  ];
  assert.equal(agregado(casos), null);
  assert.deepEqual(agregado([...casos, { estado: "cerrado" }]), {
    abiertos: 10,
    cerrados: 10,
  });
});
test("la edición exige la versión leída y enlaza el cambio con su evento", () => {
  const { writes } = lote(
    "usr",
    codigo(),
    "brigadas",
    codigo(),
    { activa: false },
    "v1",
  );
  assert.equal(writes[0].currentDocument.updateTime, "v1");
  assert.ok(
    writes[1].update.name.endsWith(
      "/" + writes[0].update.fields.evento.stringValue,
    ),
  );
  assert.throws(() => lote("usr", "../", "casos", "a"));
});
