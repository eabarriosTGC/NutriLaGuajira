# nutrilaguajira

Proyecto Flutter de **NutriLaGuajira**: tamizaje nutricional infantil con
semáforo, seguimiento del caso, remisiones entre cuentas y trabajo de campo sin
conexión. SQLite es la fuente de verdad; la nube (Firebase) es opcional.

El alcance completo del producto, cómo correrlo y cómo probarlo está en el
README de la raíz:

    ../../README.md

Este archivo describe el proyecto Flutter: arranque, estructura y documentos de
diseño. El estado por rama y las decisiones vigentes están en `../../ESTADO.md`.

## Arranque rápido

```bash
flutter pub get
flutter test        # motor, validadores, UI, SQLite real, sync, remisiones y jornada
flutter run         # requiere dispositivo/emulador Android
```

Credenciales demo: `promotor` / `demo123` (cuenta local: no sincroniza ni
recibe remisiones). Para la parte de nube usa un correo creado en Firebase
Console; la configuración está en `README_FIREBASE.md` y el diseño de
colecciones y campos en `DISENO_FIRESTORE.md`.

## Estructura

```
lib/
  main.dart                 arranque, tema, localización es y pantalla de carga
  app_services.dart         localizador de dependencias + sesión en memoria
  data/
    db_nutrilaguajira.dart  esquema SQLite, migraciones, semilla y tablas OMS
    repositorio.dart        consultas (login, infantes, evaluaciones, remisiones,
                            reportes, alertas, zonas, jornada)
    models/                 Nino, Usuario, Evaluacion, ReferenciaWho,
                            AlertaPendiente, Remision, ...
  services/
    nutricion_service.dart  MOTOR de cálculo P/T, T/E y P/E (puro)
    validadores.dart        reglas de validación de formularios
    edad.dart               edad en meses
    fechas.dart             formato de fechas (intl)
    referencias_csv.dart / referencias_edad_csv.dart        parser de los CSV
    referencias_loader.dart / referencias_edad_loader.dart  carga de assets
    localizacion_service.dart       GPS opcional (geolocator)
    reporte_csv_service.dart        filtros + CSV (BOM UTF-8, RFC 4180)
    reporte_pdf_service.dart        PDF con TTF local
    alerta_service.dart             cola de alertas SMS y reintento
    sms_intent_strategy.dart        envío por intent `sms:?body=`
    firebase_auth_service.dart      Firebase Auth + respaldo offline
    firestore_strategy.dart         subida SQLite -> Firestore por lotes
    firestore_almacen.dart          escritura por lotes y reglas del canal
    sync_manager.dart               conectividad + estado de sincronización
    recuperacion_historial_service.dart  Firestore -> SQLite (historial propio)
    remision_service.dart           remitir, bandeja, acuse (con cola offline)
  screens/                  login, home, seleccion, nino_form, nino_detalle,
                            evaluacion_form, resultado, detalle_evaluacion,
                            historial, evolucion_nino, mapa_riesgo,
                            zonas_riesgo, zona_detalle, remisiones, jornada,
                            recuperar_historial, reportes, reporte_pdf_preview,
                            alertas, configuracion, acerca_de
  theme/                    Material 3 + colores del semáforo
  widgets/                  componentes reutilizables (semáforo, progreso,
                            línea de tiempo, mapa de respaldo, remisiones)
test/                       suite automatizada por módulo
integration_test/           integración real con Firebase Emulator
tool/
  calcular_demo.dart        recalcula los casos semilla (dart run)
  generar_referencias_who.py        regenera los CSV OMS desde los .xlsx
  fuentes_who/              los 10 .xlsx oficiales, con URL y SHA-256
  ejecutar_integracion_firebase.sh  arranca emuladores y corre la integración
assets/
  who_referencia_pt.csv     tabla oficial P/T (OMS 2006, LMS)
  who_referencia_edad.csv   tablas oficiales T/E y P/E (OMS 2006, LMS)
  fonts/                    Roboto para el PDF (Apache 2.0)
```

El esquema SQLite se versiona con `DbNutriLaGuajira.versionEsquema` y migraciones
incrementales: cada cambio de esquema sube el número, agrega su bloque
`if (oldVersion < N)` y su prueba. El número varía entre ramas de trabajo.

## Documentos de diseño

- [`CONTEXTO_OPENCODE.md`](CONTEXTO_OPENCODE.md) — resumen operativo y reglas
  del proyecto para retomar el trabajo.
- [`README_FIREBASE.md`](README_FIREBASE.md) — configurar y operar Firebase
  (Auth + Firestore).
- [`DISENO_FIRESTORE.md`](DISENO_FIRESTORE.md) — colecciones, campos y flujo de
  sincronización.
- [`README_UI.md`](README_UI.md) — módulos de interfaz offline, curvas OMS y
  modo de alto contraste.
- [`DISENO_MOTOTRACK_RTDB.md`](DISENO_MOTOTRACK_RTDB.md) — adaptación del mismo
  enfoque al caso MotoTrack / LiveControl con Firebase Realtime Database
  (despacho en tiempo real, presencia y offline).

## Aviso

Prototipo académico. **No sustituye diagnóstico médico.** El cálculo usa los
estándares OMS 2006 en formato LMS (Peso/Talla, Talla/Edad y Peso/Edad). La
aplicación normativa de la Resolución 2465 de 2016 / Resolución 115 de 2026
(puntos de corte y anexos) debe validarse antes de uso clínico. La validación en
campo con promotores está pautada para 2027-1.
