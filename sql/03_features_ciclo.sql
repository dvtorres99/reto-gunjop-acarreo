-- 03_features_ciclo.sql - features de telemetria por ciclo y fase (solo lectura). Salida CSV.
-- fase: 1 = en carguio (llega_carguio -> sale_cargado), 2 = viaje cargado, 3 = en descarga, 4 = retorno vacio
-- dt > 30 s se considera hueco y no se integra.
WITH c AS (
  SELECT ciclo_id, 'CA-' || substr(camion, 3) AS cam,
         llega_carguio t0, sale_cargado t1, llega_descarga t2, sale_vacio t3, fin t4
  FROM ciclos),
p AS (
  SELECT c.ciclo_id, t.fecha_hora, t.x, t.y, t.cota, t.velocidad, t.caudal,
         CASE WHEN t.fecha_hora < c.t1 THEN 1 WHEN t.fecha_hora < c.t2 THEN 2
              WHEN t.fecha_hora < c.t3 THEN 3 ELSE 4 END AS fase
  FROM c JOIN telemetria t
    ON t.camion = c.cam AND t.fecha_hora >= c.t0 AND t.fecha_hora < c.t4),
q AS (
  SELECT *,
         EXTRACT(EPOCH FROM fecha_hora - lag(fecha_hora) OVER w)::float8 AS dt,
         cota - lag(cota) OVER w AS dz,
         sqrt((x - lag(x) OVER w)^2 + (y - lag(y) OVER w)^2) AS dxy,
         last_value(x) OVER wf AS x_fin, last_value(y) OVER wf AS y_fin
  FROM p
  WINDOW w AS (PARTITION BY ciclo_id, fase ORDER BY fecha_hora),
         wf AS (PARTITION BY ciclo_id, fase ORDER BY fecha_hora
                ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING))
SELECT ciclo_id, fase,
       count(*) AS n_pts,
       round(sum(dt) FILTER (WHERE dt <= 30)::numeric, 1) AS t_cubierto_s,
       round((sum(caudal * dt) FILTER (WHERE dt <= 30 AND caudal >= 0) / 3600)::numeric, 2) AS litros,
       round(sum(dxy) FILTER (WHERE dt <= 30 AND dxy < 30 * dt)::numeric, 0) AS dist_m,
       round(sum(greatest(dz, 0)) FILTER (WHERE dt <= 30 AND abs(dz) < 5 * dt)::numeric, 1) AS sube_m,
       round(sum(least(dz, 0)) FILTER (WHERE dt <= 30 AND abs(dz) < 5 * dt)::numeric, 1) AS baja_m,
       round(avg(velocidad) FILTER (WHERE velocidad > 3)::numeric, 1) AS v_mov,
       round(sum(dt) FILTER (WHERE dt <= 30 AND velocidad < 1)::numeric, 0) AS t_parado_s,
       -- parado lejos (>40 m) del punto donde termina la fase: en fase 1 = espera antes de cuadrarse a la pala
       round(sum(dt) FILTER (WHERE dt <= 30 AND velocidad < 1
                 AND sqrt((x - x_fin)^2 + (y - y_fin)^2) > 40)::numeric, 0) AS t_parado_lejos_s,
       round(max(x_fin)::numeric, 1) AS x_fin, round(max(y_fin)::numeric, 1) AS y_fin,
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY cota)::numeric, 1) AS cota_med
FROM q
GROUP BY ciclo_id, fase
ORDER BY ciclo_id, fase;
