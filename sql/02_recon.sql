-- 02_recon.sql - segundo reconocimiento (solo lectura)
\pset pager off

\echo '== A. Telemetria por camion (ids normalizados) =='
SELECT replace(camion,'-','') AS camion, count(*) n, min(fecha_hora) desde, max(fecha_hora) hasta,
       round(avg(velocidad)::numeric,1) v_prom,
       sum(CASE WHEN cota < 500 OR cota > 1200 THEN 1 ELSE 0 END) cota_rara,
       sum(CASE WHEN caudal < 0 THEN 1 ELSE 0 END) caudal_neg,
       count(*) - count(caudal) caudal_nul, count(*) - count(combustible) comb_nul
FROM telemetria GROUP BY 1 ORDER BY 1;

\echo '== B. combustible: es acumulado? saltos por camion =='
WITH d AS (
  SELECT replace(camion,'-','') camion, fecha_hora, combustible, caudal,
         combustible - lag(combustible) OVER w AS dcomb,
         EXTRACT(EPOCH FROM fecha_hora - lag(fecha_hora) OVER w) AS dt
  FROM telemetria WHERE combustible IS NOT NULL
  WINDOW w AS (PARTITION BY camion ORDER BY fecha_hora))
SELECT camion,
       min(combustible) cmin, percentile_cont(0.5) WITHIN GROUP (ORDER BY combustible) cmed, max(combustible) cmax,
       sum(CASE WHEN dcomb < 0 THEN 1 ELSE 0 END) bajadas,
       sum(CASE WHEN dcomb > 1000 THEN 1 ELSE 0 END) saltos_mayor_1000,
       round(sum(CASE WHEN dcomb BETWEEN 0 AND 1000 THEN dcomb ELSE 0 END)::numeric,0) suma_dcomb_limpia,
       round((sum(CASE WHEN dt BETWEEN 0 AND 60 THEN caudal*dt ELSE 0 END)/3600)::numeric,0) integral_caudal_h
FROM d GROUP BY camion ORDER BY camion;

\echo '== C. Muestra de saltos raros de combustible (5 por camion) =='
WITH d AS (
  SELECT camion, fecha_hora, combustible, lag(combustible) OVER w prev, caudal, velocidad
  FROM telemetria WINDOW w AS (PARTITION BY camion ORDER BY fecha_hora)),
r AS (SELECT *, row_number() OVER (PARTITION BY camion ORDER BY abs(combustible-prev) DESC) rn
      FROM d WHERE prev IS NOT NULL AND (combustible < prev OR combustible - prev > 1000))
SELECT camion, fecha_hora, prev, combustible, caudal, velocidad FROM r WHERE rn <= 5 ORDER BY camion, fecha_hora;

\echo '== D. Distribucion de toneladas_reales y ratio real/reportado =='
SELECT percentile_cont(ARRAY[0.01,0.05,0.25,0.5,0.75,0.95,0.99]) WITHIN GROUP (ORDER BY toneladas_reales) p_real,
       percentile_cont(ARRAY[0.01,0.5,0.99]) WITHIN GROUP (ORDER BY toneladas) p_rep,
       min(toneladas_reales) rmin, max(toneladas_reales) rmax
FROM ciclos;
SELECT width_bucket(toneladas_reales, 100, 340, 24)*10+90 AS desde_t, count(*)
FROM ciclos WHERE toneladas_reales IS NOT NULL GROUP BY 1 ORDER BY 1;

\echo '== E. toneladas por pala y por material (carguio) =='
SELECT pala, count(*) n, round(avg(toneladas)::numeric,1) rep, round(avg(toneladas_reales)::numeric,1) real,
       round(stddev(toneladas_reales)::numeric,1) sd_real,
       round((avg(EXTRACT(EPOCH FROM sale_cargado-llega_carguio))/60)::numeric,1) carguio_min
FROM ciclos GROUP BY pala ORDER BY real DESC;
SELECT carguio, count(*) n, round(avg(toneladas)::numeric,1) rep, round(avg(toneladas_reales)::numeric,1) real
FROM ciclos GROUP BY carguio ORDER BY n DESC;

\echo '== F. Continuidad de ciclos: fin vs siguiente llega_carguio =='
WITH c AS (
  SELECT camion, fin, lead(llega_carguio) OVER (PARTITION BY camion ORDER BY llega_carguio) nxt FROM ciclos)
SELECT camion, sum(CASE WHEN nxt = fin THEN 1 ELSE 0 END) contiguos,
       sum(CASE WHEN nxt > fin THEN 1 ELSE 0 END) con_hueco,
       sum(CASE WHEN nxt < fin THEN 1 ELSE 0 END) solapados,
       round((sum(EXTRACT(EPOCH FROM nxt-fin)) FILTER (WHERE nxt > fin)/3600)::numeric,1) horas_hueco
FROM c GROUP BY camion ORDER BY camion;

\echo '== G. Turnos: hora de inicio de ciclos por turno =='
SELECT turno, EXTRACT(HOUR FROM llega_carguio) h, count(*) FROM ciclos GROUP BY 1,2 ORDER BY 1,2;

\echo '== H. Ciclos por operador (top/bottom) =='
SELECT operador, count(*) n, count(DISTINCT camion) camiones FROM ciclos GROUP BY operador ORDER BY n DESC LIMIT 10;
