# Consultas SQL

Todas corren directo en la base PostgreSQL del reto:

```
psql -h localhost -d <base_del_reto> -f sql/<archivo>.sql
```

| Archivo | Qué hace |
|---|---|
| `01_recon.sql`, `02_recon.sql` | Reconocimiento de la base: tablas, columnas, volumen, rango de fechas y telemetría por camión |
| `03_ciclos.sql` | Exporta la tabla `ciclos` completa (8 747 filas) en CSV |
| `03_features_ciclo.sql` | Métricas de telemetría por ciclo y fase (carguío, viaje cargado, descarga, retorno), sin integrar los huecos de más de 30 s |
| `10_reporte_peso.sql` | **Reporte diario para la operación:** toneladas no registradas por día, equipo de carguío y camión, y ciclos sin peso real |
