-- 01_recon.sql — reconocimiento de la base <base_del_reto> (solo lectura)
\pset pager off
\timing off

\echo '== 1. Volumen y rango temporal =='
SELECT 'ciclos' AS tabla, count(*) AS filas, min(llega_carguio) AS desde, max(fin) AS hasta FROM ciclos
UNION ALL
SELECT 'telemetria', count(*), min(fecha_hora), max(fecha_hora) FROM telemetria;

\echo '== 2. Por camion: ciclos, telemetria y rango =='
SELECT c.camion, c.n_ciclos, t.n_tel, t.desde, t.hasta
FROM (SELECT camion, count(*) n_ciclos FROM ciclos GROUP BY camion) c
FULL JOIN (SELECT camion, count(*) n_tel, min(fecha_hora) desde, max(fecha_hora) hasta
           FROM telemetria GROUP BY camion) t USING (camion)
ORDER BY 1;

\echo '== 3. Muestras =='
SELECT * FROM ciclos ORDER BY camion, llega_carguio LIMIT 5;
SELECT * FROM telemetria ORDER BY camion, fecha_hora LIMIT 10;

\echo '== 4. Periodo de muestreo de telemetria (segundos entre puntos) por camion =='
WITH d AS (
  SELECT camion, EXTRACT(EPOCH FROM fecha_hora - lag(fecha_hora) OVER (PARTITION BY camion ORDER BY fecha_hora)) AS dt
  FROM telemetria)
SELECT camion,
       percentile_cont(0.5) WITHIN GROUP (ORDER BY dt) AS dt_mediana,
       min(dt) AS dt_min, max(dt) AS dt_max,
       sum(CASE WHEN dt > 600 THEN 1 ELSE 0 END) AS huecos_mayor_10min,
       sum(CASE WHEN dt = 0 THEN 1 ELSE 0 END) AS duplicados
FROM d WHERE dt IS NOT NULL GROUP BY camion ORDER BY camion;

\echo '== 5. Nulos en ciclos =='
SELECT count(*) - count(camion) camion, count(*) - count(operador) operador, count(*) - count(turno) turno,
       count(*) - count(pala) pala, count(*) - count(carguio) carguio, count(*) - count(frente) frente,
       count(*) - count(descarga) descarga, count(*) - count(toneladas) ton, count(*) - count(toneladas_reales) ton_reales,
       count(*) - count(llega_carguio) t1, count(*) - count(sale_cargado) t2, count(*) - count(llega_descarga) t3,
       count(*) - count(sale_vacio) t4, count(*) - count(fin) t5
FROM ciclos;

\echo '== 6. Nulos y rangos en telemetria =='
SELECT count(*) - count(x) x_nul, count(*) - count(velocidad) vel_nul, count(*) - count(caudal) caudal_nul,
       count(*) - count(combustible) comb_nul,
       min(velocidad) vmin, max(velocidad) vmax, min(cota) cmin, max(cota) cmax,
       min(caudal) qmin, max(caudal) qmax, min(combustible) fmin, max(combustible) fmax
FROM telemetria;

\echo '== 7. Catalogos =='
SELECT 'turno' AS campo, turno AS valor, count(*) FROM ciclos GROUP BY turno
UNION ALL SELECT 'pala', pala, count(*) FROM ciclos GROUP BY pala
UNION ALL SELECT 'carguio', carguio, count(*) FROM ciclos GROUP BY carguio
UNION ALL SELECT 'frente', frente, count(*) FROM ciclos GROUP BY frente
UNION ALL SELECT 'descarga', descarga, count(*) FROM ciclos GROUP BY descarga
ORDER BY 1, 3 DESC;
SELECT count(DISTINCT operador) AS n_operadores FROM ciclos;

\echo '== 8. toneladas (reportadas) vs toneladas_reales =='
SELECT camion, count(*) n,
       round(avg(toneladas)::numeric, 1) ton_prom, round(avg(toneladas_reales)::numeric, 1) real_prom,
       round(avg(toneladas_reales - toneladas)::numeric, 2) dif_prom,
       round(stddev(toneladas)::numeric, 2) sd_ton, round(stddev(toneladas_reales)::numeric, 2) sd_real,
       count(DISTINCT toneladas) n_valores_ton
FROM ciclos GROUP BY ROLLUP(camion) ORDER BY camion NULLS LAST;

\echo '== 9. Duraciones de fase (min) =='
SELECT round(avg(EXTRACT(EPOCH FROM sale_cargado - llega_carguio))/60, 1) carguio_min,
       round(avg(EXTRACT(EPOCH FROM llega_descarga - sale_cargado))/60, 1) viaje_cargado_min,
       round(avg(EXTRACT(EPOCH FROM sale_vacio - llega_descarga))/60, 1) descarga_min,
       round(avg(EXTRACT(EPOCH FROM fin - sale_vacio))/60, 1) retorno_min,
       sum(CASE WHEN sale_cargado < llega_carguio OR llega_descarga < sale_cargado
                  OR sale_vacio < llega_descarga OR fin < sale_vacio THEN 1 ELSE 0 END) AS orden_invertido
FROM ciclos;
