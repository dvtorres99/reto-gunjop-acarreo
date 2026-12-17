# Diccionario de datos — base `<base_del_reto>`

Fuente: PostgreSQL 15 en el servidor del reto, exportado el 16-dic-2026 a `data/export/`.
Período: **15-ago-2026 00:00 → 15-sep-2026 00:26** (31 días). 6 camiones. Sin claves primarias ni foráneas declaradas.

| Archivo | Contenido | Filas |
|---|---|---|
| `ciclos.csv.gz` | Un registro por ciclo de acarreo (lo que registra el sistema de despacho) | 8 747 |
| `telemetria.csv.gz` | Puntos GPS + motor de cada camión, cada pocos segundos | 2 261 686 |
| `esquema.sql` | Definición de las dos tablas e índices | — |

Los CSV están en UTF-8 (los acentos se ven mal en la consola de Windows, pero el archivo está bien). Las marcas de tiempo mezclan formato con y sin milisegundos: leer con `pd.to_datetime(..., format='ISO8601')`.

---

## 1. `ciclos` — un viaje completo carga → descarga → vuelta

| Columna | Tipo | Qué es | Observado |
|---|---|---|---|
| `ciclo_id` | entero | Identificador del ciclo | Único. 2 290 923 … 2 340 357 |
| `camion` | texto | Camión | `CA01, CA03, CA04, CA13, CA23, CA24` (sin guion) |
| `operador` | texto | Nombre del operador | 159 distintos, 3 nulos. Rotan entre camiones; normalmente 2 operadores por camión y turno |
| `turno` | texto | Turno | `A` = 07:00–19:00 (4 496), `B` = 19:00–07:00 (4 251) |
| `pala` | texto | Equipo de carguío | 9: palas `PH01-03`, `CF01/02/03/06`, excavadora `EX04`, cargador frontal `FR01` |
| `carguio` | texto | Zona de carguío | 9 zonas; 74 % `TAJO JUSTA`, luego stocks y `BOTADERO_RIPIOS` |
| `frente` | texto | Frente o polígono de minado | 30 códigos (`MJ-764_C1`, …), 33 nulos. Códigos con formato inconsistente (`MJ-764_C1` / `MJ-764-C1`) |
| `descarga` | texto | Destino | 75 destinos. Prefijos: `BOT` botadero (desmonte), `STK` stock, `CHANCADORA_OXI/SUL` chancadoras, `DIQ`, `IPT` |
| `toneladas` | real | Toneladas **reportadas** por despacho | 206–235 t, mediana 211,5, σ 2,3: **prácticamente constante** (factor de tabla). 50 nulos |
| `toneladas_reales` | real | Toneladas **medidas** (sistema de pesaje del camión) | 0–270,6 t, mediana 236,4, σ 20. Un decimal. 38 nulos, 20 ceros |
| `llega_carguio` | fecha-hora | Llega a la zona de carguío (incluye cola) | — |
| `sale_cargado` | fecha-hora | Sale cargado | Carguío: mediana 5,6 min (p95 13) |
| `llega_descarga` | fecha-hora | Llega al destino | Viaje cargado: mediana 5,8 min (p95 20) |
| `sale_vacio` | fecha-hora | Sale vacío | Descarga: mediana 1,3 min (p95 6,4) |
| `fin` | fecha-hora | Fin del ciclo = `llega_carguio` del siguiente | Retorno: mediana 5,6 min. Ciclo total: mediana 20 min (p95 47, máx 120) |

Ciclos por camión: CA01 1 466 · CA03 1 567 · CA04 1 641 · CA13 1 501 · CA23 1 227 · CA24 1 345.
Los ciclos son contiguos; entre ellos hay de 9 a 18 huecos por camión (73–263 h al mes sin ciclos: paradas, mantenimiento, etc.).

## 2. `telemetria` — señal continua del camión

| Columna | Tipo | Qué es | Observado |
|---|---|---|---|
| `camion` | texto | Camión | `CA-01 … CA-24` (**con guion**: normalizar para cruzar con `ciclos`) |
| `fecha_hora` | fecha-hora | Marca de tiempo | Sin duplicados por camión |
| `x`, `y` | real | Posición en coordenadas locales de mina (m) | x −2 500 … 5 100, y −4 300 … 2 700 |
| `cota` | real | Altitud (m) | p1–p99: 456–849 m. **Vacía al 100 % en CA-13 y CA-23**. Valores imposibles (−1 926, 2 385) en los otros |
| `velocidad` | real | km/h | 0–71. 32 % de los puntos en 0 |
| `rumbo` | real | Dirección (°) | 0–359. **Vacía en CA-23**, 6 % vacía en CA-13 |
| `caudal` | real | Consumo instantáneo de combustible (L/h) | Mediana 5 L/h detenido, 37 L/h en movimiento. Negativos en CA-13. 5 980 nulos |
| `combustible` | real | **Contador acumulado de litros consumidos** (no nivel de tanque) | Validado: su incremento ≈ ∫caudal·dt (±5 %) en CA01/04/24. **Corrupto en CA-13 y CA-23** (reinicios, saltos a 2–11 M) |

### Dos sistemas de telemetría distintos

| | CA-01, CA-03, CA-04, CA-24 | CA-13, CA-23 |
|---|---|---|
| Marca de tiempo | segundos enteros | milisegundos |
| Muestreo típico | 2 s (CA-01) o ~10 s (CA-03/04/24) | 2 s |
| Puntos en el mes | 57 k (CA-03) … 392 k (CA-01) | 640 k – 811 k |
| `cota` | sí (con outliers) | **no** |
| `combustible` | usable | corrupto → usar ∫caudal |
| Huecos > 10 min | CA-03: 297 | 76–87 |

## 3. Cómo se relacionan

```
ciclos.camion 'CA01'  ⇄  telemetria.camion 'CA-01'
telemetria.fecha_hora ∈ [llega_carguio, fin)  →  el punto pertenece a ese ciclo
  fase 1 carguío   [llega_carguio, sale_cargado)
  fase 2 cargado   [sale_cargado, llega_descarga)
  fase 3 descarga  [llega_descarga, sale_vacio)
  fase 4 retorno   [sale_vacio, fin)
```

## 4. Lo que NO hay
- Sin posiciones de palas ni destinos (se pueden inferir del GPS al final de cada fase).
- Sin estados de despacho (demora, mantenimiento, standby): solo huecos entre ciclos.
- Sin modelo ni capacidad nominal del camión, sin datos de llantas, sin costos.
- Sin hora de inicio/fin de turno por operador (solo el operador asignado a cada ciclo).
