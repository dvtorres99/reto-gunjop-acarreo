"""Métricas por ciclo combinando ciclos + telemetría.

Uso: python scripts/metricas_ciclo.py            (usa data/ciclos.pkl y data/telemetria.pkl de auditoria.py)
Salida: out/metricas_ciclo.csv  (una fila por ciclo)

Por cada ciclo y fase calcula, con la telemetría del camión:
  cobertura (fracción del tiempo con puntos separados <= 30 s), litros (∫caudal dt),
  distancia (m), subida (m), tiempo detenido (velocidad < 1 km/h).
Limpieza: caudal < 0 -> NaN, cota fuera de 400-1000 m -> NaN, saltos GPS > 100 km/h ignorados.
"""
import numpy as np
import pandas as pd
from pathlib import Path

R = Path(__file__).resolve().parents[1]
c = pd.read_pickle(R / "data/ciclos.pkl")
t = pd.read_pickle(R / "data/telemetria.pkl")
t.loc[t.caudal < 0, "caudal"] = np.nan
t.loc[(t.cota < 400) | (t.cota > 1000), "cota"] = np.nan

FASES = [("carga", "llega_carguio", "sale_cargado"), ("ida", "sale_cargado", "llega_descarga"),
         ("descarga", "llega_descarga", "sale_vacio"), ("retorno", "sale_vacio", "fin")]
filas = []
for cam, cc in c.groupby("camion"):
    tt = t[t.camion == "CA-" + cam[2:]].sort_values("fecha_hora")
    ts = tt.fecha_hora.values
    dt = np.diff(ts).astype("timedelta64[ms]").astype(float) / 1000
    dt = np.append(dt, np.nan)                       # duración "hacia adelante" de cada punto
    ok = dt <= 30
    q = np.nan_to_num(tt.caudal.values)
    dxy = np.hypot(np.diff(tt.x.values, append=np.nan), np.diff(tt.y.values, append=np.nan))
    dxy = np.where(ok & (dxy / np.where(dt > 0, dt, np.nan) * 3.6 < 100), dxy, 0)
    dz = np.diff(tt.cota.values, append=np.nan)
    dz = np.where(ok & (np.abs(dz) < 5 * np.nan_to_num(dt)), dz, 0)
    v = tt.velocidad.values
    # acumulados para restar por intervalos
    cs = lambda a: np.concatenate([[0], np.cumsum(np.nan_to_num(a))])
    A = {"cub": cs(np.where(ok, dt, 0)), "lit": cs(np.where(ok, q * dt / 3600, 0)),
         "dist": cs(dxy), "sube": cs(np.clip(dz, 0, None)), "par": cs(np.where(ok & (v < 1), dt, 0))}
    for nombre, a, b in FASES:
        i0 = np.searchsorted(ts, cc[a].values)
        i1 = np.searchsorted(ts, cc[b].values)
        dur = (cc[b] - cc[a]).dt.total_seconds().values
        for k, arr in A.items():
            cc[f"{k}_{nombre}"] = arr[i1] - arr[i0]
        cc[f"cub_{nombre}"] = np.clip(cc[f"cub_{nombre}"] / np.where(dur > 0, dur, np.nan), 0, 1)
        cc[f"min_{nombre}"] = dur / 60
    filas.append(cc)
m = pd.concat(filas)
m["min_total"] = (m.fin - m.llega_carguio).dt.total_seconds() / 60
m["cobertura"] = (sum(m[f"cub_{f}"] * m[f"min_{f}"] for f, _, _ in FASES) / m.min_total).round(3)
m["litros"] = sum(m[f"lit_{f}"] for f, _, _ in FASES)
m["dist_km"] = sum(m[f"dist_{f}"] for f, _, _ in FASES) / 1000
m["t_h"] = m.toneladas_reales / (m.min_total / 60)                 # productividad del ciclo
m["l_por_t"] = m.litros / m.toneladas_reales
m["ruta"] = m.carguio + " → " + m.descarga
out = R / "out/metricas_ciclo.csv"
m.round(4).to_csv(out, index=False, encoding="utf-8")
print("ok", len(m), "->", out)
print(m.groupby("camion").cobertura.describe().round(2).to_string())
