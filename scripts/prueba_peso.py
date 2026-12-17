"""¿toneladas_reales mide algo físico? Prueba con el combustible.

Idea: en la MISMA ruta (mismo camión, misma pala, mismo destino) el camino es el mismo,
así que si un ciclo lleva más carga debe gastar más combustible en el viaje cargado
(más masa que subir y que mover), y NO debe gastar más en el retorno vacío (ya descargó).
El retorno es la prueba de control: si el peso también "explicara" el retorno, la
relación vendría de otra cosa (operador, hora, motor) y no de la carga.

Por ciclo y fase se calcula, solo con el camión en movimiento (> 5 km/h) y sin huecos:
  litros = integral del caudal (L/h) en el tiempo
  distancia, metros subidos (cota suavizada) y velocidad media en subida.
Regresión dentro de cada ruta (efectos fijos camión x ruta):
  litros / media_de_la_ruta = 1 + s * (peso - peso_medio_ruta) + controles (distancia, subida)
Si el consumo es proporcional a la masa total (vacío + carga), s = 1 / (m_vacío + carga media)
y de ahí se despeja la masa del camión vacío: una cifra que se puede contrastar con la ficha.

Camiones: CA01, CA03, CA24 (tienen cota y caudal sano) y CA13 (caudal sano, sin cota).
CA04 queda fuera (su caudal falla) y CA23 se analiza aparte (su caudal parece bajo).
Salidas: out/prueba_peso_ciclos.csv, out/prueba_peso.txt
"""
import sys
import numpy as np
import pandas as pd

sys.stdout.reconfigure(encoding="utf-8")
GAP, VMIN = 30, 5
rng = np.random.default_rng(0)

t = pd.read_pickle("data/telemetria.pkl")
c = pd.read_pickle("data/ciclos.pkl")
q = pd.read_csv("out/ciclos_calidad.csv", usecols=["ciclo_id", "od", "cobertura"])
c = c.merge(q, on="ciclo_id")
c = c[(c.cobertura >= 95) & c.toneladas_reales.between(150, 300)]

filas = []
for cam, cc in c.groupby("camion"):
    if cam == "CA04":
        continue
    x = t[t.camion == "CA-" + cam[2:]].sort_values("fecha_hora").reset_index(drop=True)
    ts = x.fecha_hora.values
    z = x.cota.where(x.cota.between(400, 1000)).rolling(5, center=True, min_periods=1).median().values
    for r in cc.itertuples():
        fila = dict(ciclo_id=r.ciclo_id, camion=cam, od=r.od, peso=r.toneladas_reales, peso_rep=r.toneladas,
                    operador=r.operador, turno=r.turno, hora=r.sale_cargado.hour)
        for nom, a, b in (("ida", r.sale_cargado, r.llega_descarga), ("ret", r.sale_vacio, r.fin)):
            i0, i1 = np.searchsorted(ts, np.datetime64(a)), np.searchsorted(ts, np.datetime64(b))
            s = x.iloc[i0:i1]
            if len(s) < 10:
                break
            dt = np.diff(s.fecha_hora.values).astype("timedelta64[ms]").astype(float) / 1000
            ok = (dt <= GAP) & (s.velocidad.values[:-1] > VMIN)
            lit = np.nansum(s.caudal.clip(lower=0).values[:-1] * dt * ok) / 3600
            ds = np.hypot(np.diff(s.x.values), np.diff(s.y.values))
            dz = np.diff(z[i0:i1])
            sube = ok & (dz > 0)
            fila |= {f"L_{nom}": lit, f"km_{nom}": np.sum(ds * ok) / 1000,
                     f"sube_{nom}": np.nansum(dz * sube), f"min_mov_{nom}": np.sum(dt * ok) / 60,
                     f"v_sube_{nom}": np.nanmean(s.velocidad.values[:-1][sube]) if sube.sum() > 5 else np.nan}
        else:
            filas.append(fila)

d = pd.DataFrame(filas)
d = d[(d.L_ida > 0.5) & (d.L_ret > 0.5)]
d["grupo"] = d.camion + " | " + d.od
d = d[d.groupby("grupo").ciclo_id.transform("size") >= 15]
d.to_csv("out/prueba_peso_ciclos.csv", index=False, encoding="utf-8")


def dentro(v, g):
    return v - v.groupby(g).transform("mean")


def ajuste(df, y, xs, nboot=400):
    """OLS dentro de cada ruta; y relativo a la media de la ruta. IC 95 % por bootstrap de ciclos."""
    g = df.grupo
    Y = (df[y] / df[y].groupby(g).transform("mean") - 1).values
    X = np.column_stack([dentro(df[v], g).values for v in xs])
    m = np.isfinite(Y) & np.isfinite(X).all(1)
    Y, X = Y[m], X[m]
    b = np.linalg.lstsq(X, Y, rcond=None)[0]
    bs = []
    for _ in range(nboot):
        k = rng.integers(0, len(Y), len(Y))
        bs.append(np.linalg.lstsq(X[k], Y[k], rcond=None)[0][0])
    lo, hi = np.percentile(bs, [2.5, 97.5])
    return b[0], lo, hi, m.sum()


out = []
P = lambda *a: out.append(" ".join(str(v) for v in a))
P("PRUEBA: ¿el peso real explica el combustible?  (pendiente = % de combustible extra por cada tonelada extra, dentro de la misma ruta)")
P(f"ciclos usados: {len(d)}  ·  rutas (camión x ruta) con >= 15 ciclos: {d.grupo.nunique()}")
P(f"dispersión del peso dentro de la ruta: real ±{dentro(d.peso, d.grupo).std():.1f} t  ·  reportado ±{dentro(d.peso_rep, d.grupo).std():.1f} t\n")

pbar = d.peso.mean()
for nombre, sub in [("CA01+CA03+CA13+CA24", d[d.camion != "CA23"]), ("solo CA23", d[d.camion == "CA23"])] + \
        [(k, v) for k, v in d[d.camion != "CA23"].groupby("camion")]:
    if len(sub) < 50:
        continue
    P(f"--- {nombre}  ({len(sub)} ciclos)")
    con = ["peso", "km_ida"] + (["sube_ida"] if sub.sube_ida.notna().all() and sub.sube_ida.sum() > 0 else [])
    s, lo, hi, n = ajuste(sub, "L_ida", con)
    m0 = 1 / s - pbar if s > 0 else np.nan
    P(f"  VIAJE CARGADO  litros:  {100*s:+.3f} %/t   IC95 [{100*lo:+.3f}, {100*hi:+.3f}]   -> masa vacía implícita ≈ {m0:.0f} t")
    con_r = ["peso", "km_ret"] + (["sube_ret"] if "sube_ida" in con else [])
    s, lo, hi, n = ajuste(sub, "L_ret", con_r)
    P(f"  RETORNO VACÍO  litros:  {100*s:+.3f} %/t   IC95 [{100*lo:+.3f}, {100*hi:+.3f}]   (control: debería ser ~0)")
    if sub.v_sube_ida.notna().sum() > 50:
        s, lo, hi, n = ajuste(sub.dropna(subset=["v_sube_ida"]), "v_sube_ida", ["peso"])
        P(f"  velocidad subiendo cargado: {100*s:+.3f} %/t   IC95 [{100*lo:+.3f}, {100*hi:+.3f}]  (física: debería ser < 0)")
        s, lo, hi, n = ajuste(sub.dropna(subset=["v_sube_ret"]), "v_sube_ret", ["peso"])
        P(f"  velocidad subiendo vacío:   {100*s:+.3f} %/t   IC95 [{100*lo:+.3f}, {100*hi:+.3f}]  (control: ~0)")
    s, lo, hi, n = ajuste(sub, "L_ida", ["peso_rep", "km_ida"])
    P(f"  con el peso REPORTADO en vez del real: {100*s:+.3f} %/t   IC95 [{100*lo:+.3f}, {100*hi:+.3f}]")
    P("")

# por quintil de peso (para la figura)
dd = d[d.camion != "CA23"].copy()
dd["peso_rel"] = dentro(dd.peso, dd.grupo)
for v in ["L_ida", "L_ret"]:
    dd[v + "_rel"] = 100 * (dd[v] / dd[v].groupby(dd.grupo).transform("mean") - 1)
dd["quintil"] = pd.qcut(dd.peso_rel, 5, labels=False)
tab = dd.groupby("quintil").agg(peso_rel=("peso_rel", "mean"), L_ida=("L_ida_rel", "mean"),
                                L_ret=("L_ret_rel", "mean"), n=("ciclo_id", "size")).round(2)
P("Por quintil de peso (desvío respecto a la media de su ruta):")
P(tab.to_string())
open("out/prueba_peso.txt", "w", encoding="utf-8").write("\n".join(out))
print("\n".join(out))

# tabla para la figura: media e IC95 por quintil de peso, en % respecto a la media de la ruta
for v in ["v_sube_ida", "v_sube_ret"]:
    dd[v + "_rel"] = 100 * (dd[v] / dd[v].groupby(dd.grupo).transform("mean") - 1)
dd["peso_rep_rel"] = dentro(dd.peso_rep, dd.grupo)
filas = []
for qn, g in dd.groupby("quintil"):
    f = dict(quintil=qn + 1, peso_rel=g.peso_rel.mean(), n=len(g))
    for v in ["L_ida", "L_ret", "v_sube_ida", "v_sube_ret"]:
        s = g[v + "_rel"].dropna()
        f[v] = s.mean(); f[v + "_ic"] = 1.96 * s.std() / np.sqrt(len(s))
    filas.append(f)
pd.DataFrame(filas).round(3).to_csv("out/prueba_peso_quintiles.csv", index=False)
dd[["peso_rel", "peso_rep_rel"]].round(2).to_csv("out/prueba_peso_dispersion.csv", index=False)
