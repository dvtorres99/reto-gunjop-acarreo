# Irregularidades de los datos

Generado con `python scripts/auditoria.py data/export` (salida completa en `out/auditoria.txt`).
Gravedad: **Alta** = cambia conclusiones si no se trata · **Media** = hay que filtrar/corregir · **Baja** = cosmética.

## Archivo 1 — `ciclos.csv.gz` (8 747 ciclos)

| # | Irregularidad | Cuántos | Gravedad | Qué hacer |
|---|---|---|---|---|
| C1 | **`toneladas` (reportada) es casi constante**: media 211,8 t, σ 2,3 t, sin importar pala, material o destino. `toneladas_reales` varía (σ 20 t) y es en promedio **+22,6 t mayor** | todos | **Alta** | No es una medición: es un factor fijo. Cualquier KPI de producción del despacho hereda el sesgo |
| C2 | **FR01 al revés**: es la única fuente donde lo reportado (215,5 t) supera lo real (198,5 t). De los 402 ciclos con reportado > real, 304 son de FR01 | 402 | **Alta** | Tratar FR01 aparte |
| C3 | `toneladas_reales` = 0 | 20 | Media | Sensor sin lectura; excluir. 8 en CA13, 7 en CA01 |
| C4 | `toneladas_reales` < 180 t (sin contar ceros) | 158 | Media | Cargas parciales o lectura mala; revisar con FR01 |
| C5 | `toneladas_reales` > 260 t | 58 | Media | Posible sobrecarga (máx 270,6 t) |
| C6 | Nulos: `toneladas` 50, `toneladas_reales` 38, `frente` 33, `operador` 3 | 124 | Baja | Excluir según análisis |
| C7 | **Huecos entre ciclos**: 86 huecos, **886 h en total** (CA23 263 h, CA24 199 h, máx 116 h seguidas) | 86 | Media | Tiempo fuera de ciclo sin explicar (no hay estados de demora/mantenimiento) |
| C8 | Fases extremas: descarga < 30 s (113), retorno > 60 min (32), ida > 60 min (2), ciclo > 90 min (23), ciclo < 8 min (11) | ~180 | Media | Probables paradas metidas dentro del ciclo o registros cortados |
| C9 | Turno asignado no coincide con la hora: ciclos que empiezan 06:50–06:59 marcados A, y 18:49–18:59 marcados B | 50 | Baja | Regla de corte del despacho ~10 min antes del cambio de turno |
| C10 | Marcas de tiempo sin milisegundos (el resto sí tiene) | 33 | Baja | Probables ciclos editados a mano |
| C11 | Mismo operador en dos ciclos que se solapan | 2 | Baja | Error de asignación |
| C12 | 3–5 operadores distintos en un mismo camión y turno | 45 turnos | Baja | Relevos frecuentes; ojo al atribuir rendimiento a operadores |
| C13 | Códigos escritos distinto para lo mismo: `MJ-764_C1` / `MJ-764-C1`, `MJ-776-C2` / `MJ-776_C2`; espacios raros en `MJ-750 C4`, `STK-809-SUL8_ BAJA LEY` | 6 códigos | Baja | Normalizar antes de agrupar por frente |
| C14 | Palas CF01/02/03/06 aparecen en 5–7 zonas de carguío distintas | 4 palas | Info | Se mueven entre zonas o la zona está mal asignada |

## Archivo 2 — `telemetria.csv.gz` (2 261 686 puntos)

| # | Irregularidad | Cuántos | Gravedad | Qué hacer |
|---|---|---|---|---|
| T1 | **Ciclos sin telemetría**: CA-03 **663 de 1 567 (42 %)**, CA-13 247, CA-01 154, CA-23 86, CA-24 5 | 1 155 ciclos | **Alta** | Cualquier análisis que cruce tablas pierde esos ciclos; CA-03 queda muy sesgado |
| T2 | **Dos sistemas de telemetría**: CA-13 y CA-23 **sin `cota` (100 % nula)**; CA-23 sin `rumbo` (100 %) | 2 camiones | **Alta** | Sin pendiente en esos camiones |
| T3 | **Contador `combustible` corrupto en CA-13** (492 retrocesos, 15 saltos > 1 000 L, valores a 2,2 M) y **CA-23** (saltos a 1 M); en ambos el contador da 2–4× lo que integra el caudal | 2 camiones | **Alta** | Usar ∫caudal·dt |
| T4 | **CA-04: `caudal` = 0 en el 70 % de los puntos y en el 27 % de los puntos a > 20 km/h** (un camión cargado no anda sin consumir) | 53 k puntos | **Alta** | Sensor de caudal de CA-04 subregistra; su consumo no es comparable |
| T5 | Huecos de transmisión > 10 min: CA-03 297 (421 h), CA-23 87 (262 h), CA-13 76 (198 h), CA-01 29 (146 h), CA-24 17 (125 h), CA-04 20 (26 h) | 526 | Media | Marcar como "sin dato", no como "parado" |
| T6 | Muestreo distinto: CA-01/13/23 cada 2 s; CA-03/04/24 cada ~10 s (p90 30 s) | — | Media | Integrar con dt, no contar puntos |
| T7 | `cota` imposible (< 400 m o > 1 000 m; −1 926 … 2 385) | 607 | Media | Filtrar |
| T8 | Saltos de `cota` > 20 m en ≤ 10 s | 174 | Media | Filtrar |
| T9 | Saltos de GPS imposibles (velocidad implícita > 100 km/h) | 784 | Media | Filtrar |
| T10 | Velocidad > 5 km/h con posición idéntica | 25 344 | Media | GPS congelado mientras el velocímetro marca; peor en CA-01 (13 k) |
| T11 | Se mueve > 15 km/h según GPS con `velocidad` = 0 | 5 425 (5 299 en CA-13) | Media | Velocímetro de CA-13 se queda en 0 |
| T12 | `caudal` negativo (mín −103,6 L/h) | 2 841 (todo CA-13) | Media | Poner en 0 o excluir |
| T13 | `caudal` > 300 L/h y velocidad > 60 km/h | 180 y 42 (casi todo CA-23) | Baja | Picos de CA-23; revisar |
| T14 | `rumbo` = 0 exacto mientras avanza | 1–3 % | Baja | Valor por defecto, no norte real |
| T15 | Nulos de `combustible` (CA-03 7 %, CA-24 4 %) y `caudal` (≤ 1,3 %) | 26 827 | Baja | Interpolar o excluir |

### Lo que parecía irregular y NO lo es
- **Saltos de 700–4 600 L en el contador de combustible**: todos ocurren después de un hueco de transmisión de 1,4 a 34 h (el contador siguió sumando mientras no transmitía). No son "consumo fantasma". Excepción a revisar: CA-23 el 29-ago (4 600 L en 8,9 h ≈ 518 L/h, imposible estando detenido).
- **Retrocesos diarios pequeños** del contador (CA-03 ~13:45, CA-04 ~10:30): ajustes de < 3 L, irrelevantes.
- **Sin duplicados**: ni ciclos repetidos ni timestamps repetidos por camión. Ciclos nunca se solapan.
