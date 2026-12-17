-- Reporte diario: peso que el despacho NO registra, por pala y camión.
-- Corre directo en la base (PostgreSQL), sin exportar nada:
--   psql -h localhost -d <base_del_reto> -f sql/10_reporte_peso.sql
--
-- toneladas        = lo que registra el despacho (valor casi fijo, ~212 t)
-- toneladas_reales = lo que mide el camión (varía ciclo a ciclo; ver README, "Cómo se verificó")
-- Se excluyen ciclos sin peso real o con peso real = 0 (sensor sin lectura).

\echo '== Por día y pala =='
SELECT
    llega_carguio::date                                           AS dia,
    pala,
    count(*)                                                      AS ciclos,
    round(avg(toneladas)::numeric, 1)                             AS t_reportada_media,
    round(avg(toneladas_reales)::numeric, 1)                      AS t_real_media,
    round(sum(toneladas_reales - toneladas)::numeric, 0)          AS t_no_registradas,
    round((100 * (sum(toneladas_reales) / sum(toneladas) - 1))::numeric, 1) AS dif_pct,
    count(*) FILTER (WHERE toneladas_reales > 260)                AS ciclos_sobre_260t,
    count(*) FILTER (WHERE toneladas_reales < 180)                AS ciclos_bajo_180t
FROM ciclos
WHERE toneladas IS NOT NULL AND toneladas_reales > 0
GROUP BY 1, 2
ORDER BY 1, 2;

\echo '== Total del periodo por camión =='
SELECT
    camion,
    count(*)                                                      AS ciclos,
    round(sum(toneladas)::numeric / 1000, 1)                      AS kt_reportadas,
    round(sum(toneladas_reales)::numeric / 1000, 1)               AS kt_reales,
    round(sum(toneladas_reales - toneladas)::numeric / 1000, 1)   AS kt_no_registradas,
    round((100 * (sum(toneladas_reales) / sum(toneladas) - 1))::numeric, 1) AS dif_pct
FROM ciclos
WHERE toneladas IS NOT NULL AND toneladas_reales > 0
GROUP BY camion
ORDER BY camion;

\echo '== Ciclos sin peso real (sensor de carga a revisar) =='
SELECT camion, count(*) AS ciclos_sin_peso_real
FROM ciclos
WHERE toneladas_reales IS NULL OR toneladas_reales = 0
GROUP BY camion
ORDER BY 2 DESC;
