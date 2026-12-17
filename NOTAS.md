# Bitácora de análisis (borrador de trabajo, no es el README)

## 01_recon (2026-12-16)
- 8 747 ciclos, 6 camiones, 15-ago → 15-sep-2026. 2,26 M puntos de telemetría.
- **IDs distintos entre tablas**: `ciclos.camion` = `CA01`, `telemetria.camion` = `CA-01`. Hay que normalizar para cruzar.
- Muestreo de telemetría heterogéneo: CA-01/13/23 ≈ 2 s; CA-03/04/24 ≈ 10 s. CA-03 tiene 297 huecos > 10 min.
- `combustible` parece **contador acumulado** (209 620 creciendo), no nivel de tanque. Rango 0 … 11,3 M → reinicios / basura.
- `caudal` con valores negativos (mín −103,6) y 5 980 nulos. `cota` con outliers (−1926, 2385) sobre una mina ~780 m.
- **toneladas vs toneladas_reales**: reportado 211,8 t (σ 2,3, casi constante, parece valor nominal/factor), real 234,0 t (σ 19,9). Diferencia +22,6 t/ciclo (+10,7 %), igual en los 6 camiones.
  - Si es así: ~198 kt/mes no contabilizadas por el despacho, o camiones operando sobrecargados (10/10/20).
- Fases medias: carguío 6,6 min (incluye cola), viaje cargado 7,3, descarga 2,0, retorno 8,4.
- 159 operadores, turnos A/B, 9 palas, ~80 destinos.

## 02_recon
- Dos "familias" de telemetría: CA01/03/04/24 (timestamps enteros, cota rara, nulos) vs CA13/23 (ms, sin nulos, contador de combustible corrupto con reinicios). Probablemente dos sistemas/proveedores a bordo.
- `combustible` = **contador acumulado de litros**; `caudal` = L/h. Validado: Σ Δcontador ≈ ∫caudal·dt (CA01 20 454 vs 19 476 L; CA04 8 994 vs 8 822; CA24 22 132 vs 21 274). En CA13/23 el contador no sirve → usar ∫caudal.
- Saltos de +~1 200 L en un solo instante (CA-01 02-sep, CA-03 30-ago a 0 km/h): consumo fantasma o recarga mal mapeada. Pequeños retrocesos diarios a la misma hora (CA-03 ~13:45, CA-04 ~10:30) → correcciones del contador.
- Carga real: mediana 236 t, P95 252, P99 258, máx 270,6. 32 ciclos < 100 t (balanza sin dato / 0).
- Reportado ≈ 211,5 t en **todas** las palas y materiales (valor fijo). Real varía por pala: CF02 238,7 … **FR01 198,5** (cargador frontal en BOTADERO_RIPIOS, carguío 12 min vs ~6). FR01 es la única donde el reporte **sobreestima** (215,5 rep vs 198,5 real).
- Ciclos contiguos (fin = siguiente llega_carguio); huecos entre ciclos: CA23 263 h, CA24 199 h, CA01 132 h en el mes.
- Turno A 07–19, B 19–07. 159 operadores, rotan entre camiones.

## Hipótesis abiertas
1. Subreporte de producción / sobrecarga (toneladas vs reales) → ¿qué pala/operador sobrecarga?
2. Cola oculta dentro de "carguío" (separar espera vs carga con velocidad = 0).
3. Calidad de datos de combustible/caudal.
