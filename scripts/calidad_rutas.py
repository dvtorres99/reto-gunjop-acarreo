"""Calidad de datos, adherencia a la ruta normal y consumo, por ciclo.

Uso: python scripts/calidad_rutas.py      (requiere data/ciclos.pkl y data/telemetria.pkl)
Salidas:
  out/ciclos_calidad.csv     una fila por ciclo
  out/corredores.csv         celdas de la ruta normal de cada pala -> destino (para graficar)

1) CALIDAD DE DATOS (todo el ciclo)
   cobertura   = % del tiempo del ciclo con puntos separados <= 30 s
   hueco_max_s = mayor tiempo sin puntos dentro del ciclo
   fallas      = % de puntos con: salto GPS imposible (>100 km/h), velocidad>5 sin moverse,
                 caudal 0 a >20 km/h, cota fuera de 400-1000 m

2) RUTA NORMAL (viaje cargado: sale_cargado -> llega_descarga)
   Para cada ruta (zona de carguío / pala -> destino) con >= 20 ciclos de buena cobertura
   (>= 95 %), el recorrido de cada ciclo se interpola cada 5 m y se marca en una grilla de 20 m.
   Corredor normal = celdas que recorre al menos el 15 % de esos ciclos (+-2 celdas = 40 m de
   tolerancia GPS). Parámetros elegidos probando en las rutas principales: con ellos el 97-99 %
   de los ciclos de PH01/PH02 -> BOT-700 quedan dentro.
   fuera_ruta = % del recorrido cargado que cae fuera del corredor, sin contar el 10 % inicial
   y final (la posición de la pala y del punto de descarga cambia durante el mes).

3) CONSUMO
   litros (∫caudal dt), L/t, y exceso_% = L/t respecto a la mediana del mismo camión en la
   misma ruta pala -> destino (solo ciclos con cobertura >= 95 %).
"""
import sys
import numpy as np
import pandas as pd
from pathlib import Path

sys.stdout.reconfigure(encoding="utf-8")
R = Path(__file__).resolve().parents[1]
c = pd.read_pickle(R / "data/ciclos.pkl")
t = pd.read_pickle(R / "data/telemetria.pkl")
CELDA, MIN_CICLOS, FRAC, TOL, RECORTE = 20.0, 20, 0.15, 2, 0.10

c["od"] = c.carguio + " / " + c.pala + " → " + c.descarga
filas, caminos = [], {}
for cam, cc in c.groupby("camion"):
    tt = t[t.camion == "CA-" + cam[2:]].sort_values("fecha_hora").reset_index(drop=True)
    ts = tt.fecha_hora.values
    x, y, v, q, z = (tt[k].values for k in ["x", "y", "velocidad", "caudal", "cota"])
    dtf = np.append(np.diff(ts).astype("timedelta64[ms]").astype(float) / 1000, np.nan)
    dxy = np.append(np.hypot(np.diff(x), np.diff(y)), np.nan)
    vgps = dxy / np.where(dtf > 0, dtf, np.nan) * 3.6
    f_salto = (vgps > 100) & (dtf <= 10)
    f_congelado = (v > 5) & (dxy < 0.5) & (dtf <= 10)
    f_caudal = (q == 0) & (v > 20)
    f_cota = (z < 400) | (z > 1000)
    q0 = np.where(np.isnan(q) | (q < 0), 0, q)
    for r in cc.itertuples():
        i0, i1 = np.searchsorted(ts, [np.datetime64(r.llega_carguio), np.datetime64(r.fin)])
        dur = (r.fin - r.llega_carguio).total_seconds()
        d = dict(ciclo_id=r.ciclo_id, n_pts=i1 - i0)
        if i1 - i0 >= 2:
            tin = ts[i0:i1]
            bordes = np.concatenate([[np.datetime64(r.llega_carguio)], tin, [np.datetime64(r.fin)]])
            gaps = np.diff(bordes).astype("timedelta64[ms]").astype(float) / 1000
            d["hueco_max_s"] = gaps.max()
            d["cobertura"] = 100 * (dur - gaps[gaps > 30].sum()) / dur
            sl = slice(i0, i1)
            d["fallas_pct"] = 100 * np.mean(f_salto[sl] | f_congelado[sl] | f_caudal[sl] | f_cota[sl])
            dts = np.where(dtf[sl] <= 30, dtf[sl], 0)
            d["litros"] = np.nansum(q0[sl] * dts) / 3600
            j0, j1 = np.searchsorted(ts, [np.datetime64(r.sale_cargado), np.datetime64(r.llega_descarga)])
            if j1 - j0 >= 2:
                ok = ~f_salto[j0:j1]
                caminos[r.ciclo_id] = (x[j0:j1][ok], y[j0:j1][ok], dtf[j0:j1][ok])
        else:
            d.update(hueco_max_s=dur, cobertura=0.0, fallas_pct=np.nan, litros=np.nan)
        filas.append(d)

m = c.merge(pd.DataFrame(filas), on="ciclo_id")
m["min_total"] = (m.fin - m.llega_carguio).dt.total_seconds() / 60


def celdas(cid):
    """Celdas de 20 m que toca el recorrido cargado, interpolado cada 5 m en tramos <= 30 s."""
    x, y, dt = caminos[cid]
    px, py = [x[:1]], [y[:1]]
    for k in range(len(x) - 1):
        if dt[k] > 30:
            continue
        n = max(int(np.hypot(x[k + 1] - x[k], y[k + 1] - y[k]) / 5), 1)
        s = np.linspace(0, 1, n + 1)[1:]
        px.append(x[k] + s * (x[k + 1] - x[k])); py.append(y[k] + s * (y[k + 1] - y[k]))
    px, py = np.concatenate(px), np.concatenate(py)
    return np.floor(px / CELDA).astype(int), np.floor(py / CELDA).astype(int)


m["fuera_ruta"] = np.nan
m["ruta_normal"] = False
corr_rows = []
for od, g in m.groupby("od"):
    buenos = [cid for cid in g.ciclo_id[g.cobertura >= 95] if cid in caminos]
    if len(buenos) < MIN_CICLOS:
        continue
    cont = {}
    for cid in buenos:
        for cel in set(zip(*celdas(cid))):
            cont[cel] = cont.get(cel, 0) + 1
    nucleo = {k for k, n in cont.items() if n >= FRAC * len(buenos)}
    rng = range(-TOL, TOL + 1)
    corredor = {(i + a, j + b) for i, j in nucleo for a in rng for b in rng}
    corr_rows += [dict(od=od, ix=i, iy=j, frec=cont.get((i, j), 0) / len(buenos)) for i, j in nucleo]
    for idx, cid in zip(g.index, g.ciclo_id):
        if cid in caminos:
            ix, iy = celdas(cid)
            k = int(RECORTE * len(ix))           # ignora 10 % inicial y final (frente y botadero se mueven)
            ix, iy = ix[k:len(ix) - k], iy[k:len(iy) - k]
            if len(ix) > 1:
                m.loc[idx, "fuera_ruta"] = 100 * np.mean([(a, b) not in corredor for a, b in zip(ix, iy)])
    m.loc[g.index, "ruta_normal"] = True

m["l_por_t"] = m.litros / m.toneladas_reales.where(m.toneladas_reales > 50)
base = m[m.cobertura >= 95].groupby(["camion", "od"]).l_por_t.median().rename("l_por_t_med")
m = m.merge(base, on=["camion", "od"], how="left")
m["exceso_pct"] = 100 * (m.l_por_t / m.l_por_t_med.where(m.l_por_t_med > 0) - 1)

m.round(3).to_csv(R / "out/ciclos_calidad.csv", index=False, encoding="utf-8")
pd.DataFrame(corr_rows).assign(x=lambda d: (d.ix + .5) * CELDA, y=lambda d: (d.iy + .5) * CELDA) \
    .to_csv(R / "out/corredores.csv", index=False, encoding="utf-8")

print("Rutas pala→destino con corredor normal:", m[m.ruta_normal].od.nunique(),
      "| ciclos que cubren:", int(m.ruta_normal.sum()), "de", len(m))
print("\nCalidad de datos por camión (cobertura % del tiempo del ciclo):")
print(m.groupby("camion").cobertura.describe(percentiles=[.1, .5]).round(1).to_string())
print("\nCiclos sin ningún punto de telemetría:", m[m.n_pts < 2].groupby("camion").size().to_dict())
print("\nFuera de ruta (% del recorrido cargado), ciclos con cobertura >= 95 %:")
print(m[m.cobertura >= 95].groupby("camion").fuera_ruta.describe(percentiles=[.5, .9, .99]).round(1).to_string())
print("\nExceso de consumo vs mediana de su ruta (%), cobertura >= 95 %:")
print(m[m.cobertura >= 95].groupby("camion").exceso_pct.describe(percentiles=[.5, .9, .99]).round(1).to_string())
