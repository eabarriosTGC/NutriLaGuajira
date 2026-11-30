# Normativa colombiana de referencia

PDFs oficiales descargados para el contraste técnico de la app. No los edita el
proyecto; se guardan para trazabilidad y para poder reproducir la revisión.

| Archivo | Páginas | Origen |
|---|---:|---|
| `resolucion_2465_2016.pdf` | 47 | <https://www.icbf.gov.co/sites/default/files/resolucion_no._2465_del_14_de_junio_de_2016.pdf> |
| `anexo_tecnico_3_y_4_resolucion_2465_2016.pdf` | 23 | <https://www.icbf.gov.co/sites/default/files/anexo_tecnico_3_y_4_resolucion_no._2465_de_2016.pdf> |

## SHA-256

```text
5bd5c18fa2fde8d305da3d0b74cfd0ca07cf2f838e1cb7ff5155af998d62b8f5  resolucion_2465_2016.pdf
7587e6ba1db0f1ddba043022d8718a1b059031b06cb08b61f91066db6998383b  anexo_tecnico_3_y_4_resolucion_2465_2016.pdf
```

Verificar:

```bash
sha256sum tool/normativa_co/*.pdf
```

## Qué contiene cada uno

- **Resolución:** texto normativo y **Cuadro No. 2** (p. 11) con los puntos de
  corte para menores de 5 años; párrafo del perímetro del brazo (p. 11); reglas
  para 5–17 años, adultos y gestantes.
- **Anexo Técnico 3 y 4:** gráficas oficiales (P/T, T/E, PC/E, IMC/E y P/E).
  Es un documento de **gráficas**, no de tablas LMS numéricas.

El contraste con la implementación está en
[`../../CONTRASTE_RESOLUCION_2465.md`](../../CONTRASTE_RESOLUCION_2465.md).
