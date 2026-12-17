# Análisis de la operación de acarreo a partir de los datos de despacho y telemetría

**Hallazgo.** El sistema de despacho anota casi el mismo peso en todos los viajes: **212 t**, con una dispersión de ±2 t. Los camiones miden lo que de verdad cargan en cada viaje, y en promedio son **235 t**. Ese valor está en la misma base de datos (`toneladas_reales`), pero el despacho no lo usa.

En los 31 días de datos (15-ago al 15-sep-2026, 6 camiones, 8 747 ciclos):

| Qué | Cuánto |
|---|---|
| Mineral movido que el despacho **no registró** | **198 kt**: un **+10,8 %** sobre lo reportado |
| Ciclos en los que el camión llevó más de lo anotado | **95,5 %** |
| Indicador de combustible por tonelada | se **infla un 11 %**: 6,33 L cada 100 t con el peso anotado frente a 5,71 L con el real |
| Única fuente donde ocurre al revés | el cargador frontal **FR01**: se anotan 215 t y carga 199 t |

Además, el **13 % de los ciclos (1 155) no tiene ningún dato de telemetría**. En el camión CA03 son el **42 %**: en esos viajes no se puede saber por dónde fue, cuánto se detuvo ni cuánto gastó.

**Hallazgo adicional:** de los 6,5 min que el despacho registra como "carguío", solo **2,2 min son carga**. El camión pasa **3,3 min detenido en cola**, lo que suma unas **480 horas-camión de espera en el mes**.

**Presentación (PDF):** [`presentacion/presentacion.pdf`](presentacion/presentacion.pdf) · **Reporte para actuar:** [abrir el reporte en el navegador](https://htmlpreview.github.io/?https://github.com/dvtorres99/reto-gunjop-acarreo/blob/main/reporte/reporte.html)

---

## 1. Qué se encontró

Las tablas `ciclos` y `telemetria` del servidor traen dos pesos por viaje:

- `toneladas`: lo que registra el despacho. Media **211,8 t**, σ **2,2 t**. Es el mismo valor con cualquier pala, material, destino o camión, así que **no es una medición sino un factor fijo**.
- `toneladas_reales`: lo que mide el camión. Media **234,7 t**, σ **16,2 t**. Cambia de un viaje a otro y depende de la pala.

| Pala | Ciclos | t anotadas | t reales | Diferencia |
|---|---:|---:|---:|---:|
| PH02 | 1 667 | 211,3 | 238,0 | +12,6 % |
| PH01 | 1 694 | 211,6 | 235,6 | +11,3 % |
| PH03 | 1 469 | 211,4 | 236,6 | +11,9 % |
| CF02 | 815 | 211,8 | 239,1 | +12,9 % |
| CF01 | 767 | 211,5 | 237,0 | +12,1 % |
| CF03 | 717 | 211,5 | 237,8 | +12,4 % |
| EX04 | 673 | 211,6 | 235,5 | +11,3 % |
| CF06 | 343 | 212,7 | 233,7 | +9,9 % |
| **FR01** | 510 | 215,5 | **199,3** | **−7,5 %** |

La diferencia es la misma en los 6 camiones: entre 24 y 39 kt no registradas por camión en el mes.

![Peso anotado por el despacho frente al peso medido por el camión](figuras/peso_anotado_vs_real.png)

*A la izquierda, el despacho anota casi siempre 212 t (barra azul angosta), mientras el camión mide pesos repartidos alrededor de 235 t. A la derecha, la diferencia por equipo de carguío: en 8 de 9 el camión lleva entre 10 y 13 % más; FR01 va al revés.*

## 2. Por qué importa

1. **La producción reportada está un 11 % por debajo de la real.** Todo lo que se calcula con el peso del despacho hereda el error: producción por turno, por pala y por operador, cumplimiento del plan y conciliación con planta o stocks.
2. **El costo por tonelada sale inflado.** El combustible por tonelada aparece un 11 % peor de lo que es. Además, como el peso anotado es igual para todos, **no permite comparar** una ruta, una pala o un operador con otro.
3. **El error va en distinta dirección según la pala.** Con FR01 se anota más de lo que se carga (−8 kt en el mes), así que su rendimiento aparece mejor de lo que es.
4. **No se controla la carga.** 58 ciclos superan las 260 t y 154 están bajo las 180 t. Si el despacho no ve el peso real, no puede corregir a la pala que sobrecarga ni a la que carga de menos. Habría que contrastar esos valores con la capacidad nominal de los camiones, que no está en los datos.
5. **Sin telemetría no hay control.** En 1 155 ciclos no llegó ningún dato. Cualquier análisis de combustible, demoras o rutas deja fuera esos viajes: en CA03, casi la mitad.

![CA03, ruta a BOT-862: el viaje con más datos cubre solo el 29 % del ciclo](presentacion/figuras/ruta_sin_datos_CA03.png)

*Punto ciego de telemetría. En la ruta de CA03 a BOT-862, 15 de 19 viajes no tienen ningún dato, y el viaje con más datos cubre solo el 29 % del ciclo. Los tramos en blanco son datos que no llegaron.*

## 3. Cómo se verificó

Que dos columnas no coincidan no prueba nada: podría ser que `toneladas_reales` sea la que está mal. La pregunta es **si `toneladas_reales` mide algo físico**. Si mide de verdad, un camión más pesado tiene que gastar más combustible y subir más lento, **pero solo cuando va cargado**.

**Prueba** ([`scripts/prueba_peso.py`](scripts/prueba_peso.py), figura [`figuras/prueba_peso.png`](figuras/prueba_peso.png)):

- Se usaron 2 716 ciclos con telemetría completa de CA01, CA03, CA13 y CA24, de **60 rutas** (mismo camión, misma pala y mismo destino).
  - CA04 quedó fuera porque su sensor de caudal falla.
  - CA23 se analizó aparte porque su caudal parece bajo.
- Cada ciclo se compara **solo con ciclos de su misma ruta**: el camino es el mismo y lo único que cambia es la carga.
  - La regresión controla la distancia recorrida y los metros subidos.
  - Los intervalos de confianza del 95 % salen de un bootstrap.
- El combustible se calcula integrando el caudal solo con el camión en movimiento (más de 5 km/h) y sin huecos de transmisión.

| Por cada tonelada extra… | Resultado | IC 95 % |
|---|---|---|
| Combustible del **viaje cargado** | **+0,20 %** | +0,04 a +0,35 |
| Combustible del **retorno vacío** (control) | +0,04 % | −0,09 a +0,18 → sin efecto |
| Velocidad **subiendo cargado** | **−0,22 %** | −0,34 a −0,10 |
| Velocidad **subiendo vacío** (control) | −0,02 % | −0,09 a +0,06 → sin efecto |
| Con el peso **del despacho** en lugar del real | sin relación | −1,46 a +0,46 |

El 20 % de ciclos más livianos de cada ruta (−13 t) gasta un 4,6 % menos en el viaje cargado. El 20 % más pesado (+13 t) gasta un 3,7 % más. En el retorno vacío no hay diferencia.

**El efecto aparece solo cuando el camión va cargado.** Si viniera de otra cosa (el operador, la hora, el estado del motor), también se vería en el retorno vacío. El peso del despacho no explica nada porque no varía.

![Prueba física del peso: combustible y velocidad por quintil de peso dentro de cada ruta](figuras/prueba_peso.png)

*Prueba física. Dentro de una misma ruta, los viajes con más peso real gastan más combustible y suben más lento en el tramo cargado (línea roja); en el retorno vacío (línea azul, control) no hay efecto.*

Para cada una de las 281 rutas se generó la figura de un ciclo típico. Este es el de la ruta más usada de CA01 (245 viajes en el mes), con 239 t reales frente a 212 t anotadas:

![Ciclo típico de la ruta más usada de CA01](presentacion/figuras/ruta_tipica_CA01.png)

*Izquierda: recorrido coloreado por fase (carguío, viaje cargado, descarga y retorno vacío). Derecha: peso real y anotado, velocidad, cota, caudal y combustible acumulado a lo largo del ciclo.*

**Explicaciones alternativas revisadas:**

- **"Es una conversión de toneladas húmedas a secas."** Si fuera así, el peso anotado variaría en proporción al real, y no varía: dentro de una ruta, el real se mueve ±9 t y el anotado ±1,8 t. Además, una conversión no podría dar un resultado al revés en FR01.
- **"Es un problema de un camión o de una pala."** La diferencia aparece en los 6 camiones y en 8 de las 9 palas, con magnitudes parecidas.

**Límites:**

- **El efecto es pequeño frente al ruido de cada ciclo.** Se ve con claridad en el conjunto y en CA01. En CA24, CA13 y CA23 apunta en la misma dirección sin ser significativo. CA03 tiene muy pocos ciclos completos.
- **La masa vacía que se deduce del modelo (unas 260 t) es imprecisa.** Sale alta porque parte del combustible no depende de la carga, así que solo sirve como orden de magnitud.
- **Es un solo mes de datos.** No se conoce cuál de los dos pesos usa la empresa para pagar o para conciliar con planta; es la primera pregunta que habría que hacerle a la operación.

## 4. Hallazgo adicional: demoras dentro del ciclo

El despacho registra el carguío como una sola fase. La telemetría permite separarla en tres partes, en 6 467 ciclos con datos completos en esa fase ([`scripts/demoras.py`](scripts/demoras.py)). Se toma como **carga** el último tramo en que el camión queda inmóvil antes de salir cargado; lo anterior es **cola** (detenido) o **maniobra** (en movimiento).

| Fase de carguío (media) | Minutos |
|---|---:|
| **Cola: camión detenido esperando** | **3,3** |
| Acercarse y cuadrarse junto a la pala | 0,9 |
| Carga | 2,2 |
| **Total registrado por el despacho** | **6,5** |

- **Unas 480 horas-camión de cola en el mes**, extrapolado a todos los ciclos: más tiempo que el que los camiones pasan cargando. El 23 % de los viajes espera más de 5 minutos detenido.
- **Por equipo de carguío:** FR01 es el peor (6,7 min de cola y 4,5 min de carga), seguido de CF01 (4,1 min) y EX04 (3,8 min). Las palas PH01, PH02 y PH03 están en unos 3 min.
- **La cola no depende de la hora:** entre 4 y 5 min de espera las 24 horas. Una cola constante sugiere que **hay más camiones de los que las palas pueden cargar**; confirmarlo requiere conocer la flota completa.
- **Con los 6 camiones de la base, la cola estimada es casi nula** (0,4 min), porque rara vez coinciden en la misma pala. La cola que muestra la telemetría la generan camiones que no están en los datos.

![Composición de la fase de carguío por equipo: cola, maniobra y carga](figuras/cola_carguio.png)

*En todos los equipos, el camión pasa más tiempo detenido en cola (rojo) que cargando (verde). FR01 es el caso extremo: 6,7 min de cola y 12,1 min en total.*

**Combustible con el camión detenido** (CA01, CA03, CA13, CA23 y CA24; CA04 excluido por su sensor de caudal):

- El **10,3 %** del combustible de los ciclos (7 680 L de 74 795 L) se quema con el camión detenido, a unos 8,9 L/h.
- La mayor parte se gasta en el carguío (3 300 L) y en la descarga (2 400 L). CA13 es el que más gasta detenido: el 15,8 % de su combustible.

**Paradas largas en el retorno:** 968 paradas de más de 3 minutos, que suman **147 horas**. Casi no gastan combustible (motor apagado) y se concentran alrededor de los cambios de turno (06 h y 18 h). El despacho las cuenta como "retorno", por lo que inflan la duración de esos ciclos.

## 5. Qué se descartó

| Parecía | Por qué se descartó |
|---|---|
| **Consumo fantasma**: saltos de 700 a 4 600 L en el contador de combustible | Todos ocurren después de un hueco de transmisión de 1,4 a 34 h: el contador siguió sumando mientras no transmitía |
| **CA04 es el camión más eficiente** (gasta un tercio que los demás) | Su caudal marca 0 en el 70 % de los puntos, incluso andando a más de 20 km/h: el sensor falla, no hay ahorro |
| **Las rutas con la excavadora EX04 desperdician combustible** (4 veces más por tonelada) | Sus ciclos duran el doble (37 frente a 19 min) y van a destinos más lejanos. Sin normalizar por distancia, no se puede llamar desperdicio |
| **El "mejor" y el "peor" recorrido de cada camión, por tiempo** | Suponía una ruta "normal" que los datos no justifican. Las diferencias de tiempo se explicaban por paradas largas dentro del ciclo (cambios de turno, refrigerio), no por la ruta |
| **Ciclos duplicados o solapados** | No hay ciclos repetidos ni timestamps repetidos por camión, y los ciclos nunca se solapan |
| **El contador de combustible como fuente de consumo** | En CA13 y CA23 está corrupto: retrocesos y saltos de hasta 1 M. Se usó la integral del caudal, que coincide con el contador dentro de ±5 % donde el contador está sano (CA01, CA04, CA24) |

Las 29 irregularidades de los datos, con su gravedad, están en [`IRREGULARIDADES.md`](IRREGULARIDADES.md). El significado de cada columna está en [`DICCIONARIO_DATOS.md`](DICCIONARIO_DATOS.md).

## 6. Qué se construyó para que alguien actúe

1. **[`sql/10_reporte_peso.sql`](sql/10_reporte_peso.sql): consulta diaria que corre directo en la base.** Da las toneladas no registradas por día y pala, el total por camión y los ciclos sin peso real. Con ella, el despacho puede empezar a usar el peso medido desde mañana sin exportar nada.
2. **[`scripts/reporte_operacion.py`](scripts/reporte_operacion.py) → [`reporte/reporte.html`](reporte/reporte.html): reporte en una sola página.** Responde cuatro preguntas:
   - ¿Cuánto se movió sin registrar, por pala y por camión?
   - ¿Qué rutas gastan más combustible, medido con el peso real?
   - ¿Qué camiones no envían telemetría?
   - ¿Qué ciclos hay que revisar a mano?

   [**Abrir el reporte completo en el navegador**](https://htmlpreview.github.io/?https://github.com/dvtorres99/reto-gunjop-acarreo/blob/main/reporte/reporte.html) (GitHub muestra el archivo `.html` como código; este enlace lo muestra como página). También se puede descargar `reporte/reporte.html` y abrirlo con doble clic.

   [![Vista del reporte: cifras principales y peso no registrado por pala](figuras/reporte_vista.png)](https://htmlpreview.github.io/?https://github.com/dvtorres99/reto-gunjop-acarreo/blob/main/reporte/reporte.html)
3. **Figuras por camión y por ruta** (`matlab/graficar_por_ruta.m`), para revisar el detalle de una ruta que sale mal en el reporte: recorrido, peso, velocidad, cota, caudal y combustible del ciclo típico de cada una de las 281 rutas. Donde no llegó telemetría, la línea queda en blanco.

**Acciones propuestas, de la más barata a la más cara:**

1. Que el despacho tome `toneladas_reales` en lugar del factor fijo, y recalcular los indicadores del mes con el peso real.
2. Revisar el carguío con FR01: se anota más de lo que carga.
3. Revisar la transmisión de telemetría de CA03 y CA13, y los sensores de caudal de CA04 y CA23.
4. Con el peso real ya en uso, comparar palas y operadores por llenado (tonelaje por viaje) y fijar un rango objetivo.
5. Con la flota completa, revisar cuántos camiones se asignan a cada pala para reducir la cola en carguío, empezando por FR01, CF01 y EX04.
6. Registrar en el despacho las paradas por cambio de turno como demora y no como parte del retorno.

**Datos que mejorarían el análisis:**

| Dato | Para qué serviría |
|---|---|
| Flota completa (todos los camiones que cargan en cada pala) | Saber si sobran camiones por pala y reasignarlos |
| Estados de demora del despacho (cola, cambio de turno, refrigerio, mantenimiento) | Separar las paradas justificadas de las que no lo son |
| Capacidad nominal de los camiones | Saber si los viajes de más de 260 t son sobrecarga |
| Peso de la balanza de planta o de stocks | Confirmar cuál de los dos pesos es el correcto |
| Horas de motor y de ralentí del computador del camión | Medir el ralentí sin depender del caudal |
| Precio del diésel | Expresar los litros en soles |
| Pases por carga de cada pala | Explicar por qué la carga dura 2,2 min con una pala y 4,5 min con otra |

## Cómo reproducir

Los datos no están en el repositorio: son del reto y las credenciales son personales.

```bash
# 1. Exportar las tablas desde el servidor (requiere acceso propio)
psql -h localhost -d <base_del_reto> -c "\copy ciclos to 'ciclos.csv' csv header"
psql -h localhost -d <base_del_reto> -c "\copy telemetria to 'telemetria.csv' csv header"
#    comprimir con gzip y dejar en data/export/

# 2. Python 3 (pandas, numpy)
python scripts/auditoria.py            # limpia, audita y guarda data/*.pkl
python scripts/calidad_rutas.py        # rutas, cobertura de telemetría y litros por ciclo
python scripts/resumen_hallazgo.py     # cifras de este README
python scripts/prueba_peso.py          # verificación física del peso
python scripts/demoras.py              # colas en carguío, combustible detenido y paradas
python scripts/figuras_readme.py       # figuras del peso y de la cola usadas en este README
python scripts/reporte_operacion.py    # reporte/reporte.html

# 3. MATLAB (R2025b), para las figuras
matlab -batch "graficar_prueba_peso"
matlab -batch "graficar_por_ruta"      # requiere scripts/ciclo_representativo.py antes
```

| Carpeta | Qué hay |
|---|---|
| `sql/` | Reconocimiento de la base (`01`, `02`) y la consulta diaria (`10_reporte_peso.sql`) |
| `scripts/` | Auditoría, métricas por ciclo y ruta, la prueba del peso, las demoras y el reporte |
| `matlab/` | Figuras: un ciclo, una ruta, la prueba del peso, el consumo por ruta |
| `figuras/` | Figuras seleccionadas para este README |
| `resultados/` | Salidas de texto de la prueba y del resumen |
| `reporte/` | El reporte HTML generado |
| `presentacion/` | La presentación del hallazgo (LaTeX y PDF) |
