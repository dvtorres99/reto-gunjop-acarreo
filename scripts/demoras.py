"""Demoras dentro del ciclo: colas en carguío, combustible con el camión detenido y paradas largas.

1. Cola en carguío (solo con la tabla ciclos): en cada equipo de carguío, un camión espera
   si llega antes de que salga cargado el camión anterior de ese mismo equipo.
     cola  = max(0, sale_cargado del anterior - llega_carguio)
     carga = sale_cargado - max(llega_carguio, sale_cargado del anterior)
   Límite: solo hay 6 camiones en los datos; si el equipo atiende a otros camiones,
   la cola real es MAYOR que la estimada (esto es un piso).
2. Combustible con el camión detenido (telemetría, < 2 km/h, sin huecos), por fase.
3. Paradas de más de 3 min fuera del carguío y la descarga (viaje cargado y retorno).
Salida: out/demoras.txt
"""
import sys
import numpy as np
import pandas as pd

sys.stdout.reconfigure(encoding="utf-8")
L = []
P = lambda *a: L.append(" ".join(str(v) for v in a))

c = pd.read_pickle("data/ciclos.pkl").sort_values("llega_carguio")
c["fase_carguio"] = (c.sale_cargado - c.llega_carguio).dt.total_seconds() / 60

# ---------- 1. colas ----------
c = c.sort_values(["pala", "sale_cargado"])
c["prev_sale"] = c.groupby("pala").sale_cargado.shift()
c["cola"] = ((c.prev_sale - c.llega_carguio).dt.total_seconds() / 60).clip(lower=0).fillna(0)
ini_carga = c[["llega_carguio", "prev_sale"]].max(axis=1)
c["carga"] = (c.sale_cargado - ini_carga).dt.total_seconds() / 60
ok = c.fase_carguio.between(0, 120)
d = c[ok]
P(f"=== 1. COLA EN CARGUÍO (estimada con los 6 camiones; es un piso) — {len(d)} ciclos")
P(f"Fase 'carguío' registrada: media {d.fase_carguio.mean():.1f} min · cola estimada {d.cola.mean():.1f} min · carga {d.carga.mean():.1f} min")
P(f"Ciclos que esperaron > 1 min: {100 * (d.cola > 1).mean():.1f} %  ·  > 5 min: {100 * (d.cola > 5).mean():.1f} %")
horas = d.cola.sum() / 60
P(f"Horas-camión en cola en el mes: {horas:,.0f} h  (≈ {horas / 6:.0f} h por camión)")
t = d.groupby("pala").agg(ciclos=("ciclo_id", "size"), fase=("fase_carguio", "mean"), cola=("cola", "mean"),
                          carga=("carga", "mean"), horas_cola=("cola", lambda s: s.sum() / 60),
                          pct_espera=("cola", lambda s: 100 * (s > 1).mean())).round(1)
P(t.sort_values("horas_cola", ascending=False).to_string())
d = d.assign(hora=d.llega_carguio.dt.hour)
h = d.groupby("hora").cola.mean().round(1)
P("Cola media por hora de llegada (min): " + "  ".join(f"{k:02d}h:{v}" for k, v in h.items()))
# ciclos donde el carguío es largo sin cola (espera de la pala, no de camiones)
P(f"Carguío > 10 min sin cola (otro motivo: pala, voladura, cambio de frente): {((d.cola < 0.5) & (d.carga > 10)).sum()} ciclos")

# ---------- 2 y 3. telemetría ----------
t = pd.read_pickle("data/telemetria.pkl")
cc = pd.read_pickle("data/ciclos.pkl")
filas, paradas = [], []
for cam, g in cc.groupby("camion"):
    if cam == "CA04":          # caudal dañado
        continue
    x = t[t.camion == "CA-" + cam[2:]].sort_values("fecha_hora").reset_index(drop=True)
    ts = x.fecha_hora.values
    dt = np.r_[np.diff(ts).astype("timedelta64[ms]").astype(float) / 1000, 0]
    dt[dt > 30] = 0
    q = x.caudal.clip(lower=0).fillna(0).values
    v = x.velocidad.fillna(0).values
    g = g.sort_values("llega_carguio")
    ev = g[["llega_carguio", "sale_cargado", "llega_descarga", "sale_vacio", "fin"]].values
    for row in ev:
        b = np.searchsorted(ts, row)
        for k, nom in enumerate(["carguio", "cargado", "descarga", "retorno"]):
            sl = slice(b[k], b[k + 1])
            parado = v[sl] < 2
            filas.append((cam, nom, (q[sl] * dt[sl] * parado).sum() / 3600, (q[sl] * dt[sl]).sum() / 3600,
                          (dt[sl] * parado).sum() / 60))
            if nom in ("cargado", "retorno"):
                # paradas continuas > 3 min
                p = parado & (dt[sl] > 0)
                idx = np.flatnonzero(np.diff(np.r_[0, p.astype(int), 0]))
                for s0, s1 in zip(idx[::2], idx[1::2]):
                    dur = dt[sl][s0:s1].sum() / 60
                    if dur > 3:
                        paradas.append((cam, nom, pd.Timestamp(ts[sl][s0]), dur, (q[sl][s0:s1] * dt[sl][s0:s1]).sum() / 3600))
f = pd.DataFrame(filas, columns=["camion", "fase", "L_parado", "L_total", "min_parado"])
P("\n=== 2. COMBUSTIBLE CON EL CAMIÓN DETENIDO (< 2 km/h), CA01/03/13/23/24")
tot = f.L_total.sum(); par = f.L_parado.sum()
P(f"Total integrado en ciclos: {tot:,.0f} L · detenido: {par:,.0f} L ({100 * par / tot:.1f} %)")
P(f.groupby("fase")[["L_parado", "L_total", "min_parado"]].sum().round(0).assign(
    pct=lambda z: (100 * z.L_parado / z.L_total).round(1)).to_string())
P(f.groupby("camion")[["L_parado", "L_total"]].sum().round(0).assign(
    pct=lambda z: (100 * z.L_parado / z.L_total).round(1)).to_string())
P(f"Caudal medio detenido: {3600 * par / (60 * f.min_parado.sum()):.1f} L/h")

pp = pd.DataFrame(paradas, columns=["camion", "fase", "inicio", "min", "litros"])
P(f"\n=== 3. PARADAS > 3 MIN EN VIAJE CARGADO O RETORNO: {len(pp)}  ·  {pp['min'].sum() / 60:,.0f} h  ·  {pp.litros.sum():,.0f} L")
P(pp.groupby("fase").agg(n=("min", "size"), horas=("min", lambda s: s.sum() / 60), litros=("litros", "sum")).round(0).to_string())
hh = pp.groupby(pp.inicio.dt.hour)["min"].sum().div(60).round(1)
P("Horas de parada por hora del día: " + "  ".join(f"{k:02d}h:{v}" for k, v in hh.items()))
P("Paradas más largas:\n" + pp.nlargest(8, "min").round(1).to_string(index=False))
open("out/demoras.txt", "w", encoding="utf-8").write("\n".join(L))
print("\n".join(L))

# ---------- 4. cola real con telemetría ----------
# En la fase de carguío el camión: llega, espera (detenido o avanzando a pasos), maniobra para
# cuadrarse junto a la pala y queda inmóvil mientras lo cargan hasta salir. Se toma como CARGA
# el último tramo continuo detenido (< 2 km/h) que termina al salir cargado, y como COLA el resto.
filas = []
for cam, g in cc.groupby("camion"):
    x = t[t.camion == "CA-" + cam[2:]].sort_values("fecha_hora").reset_index(drop=True)
    ts = x.fecha_hora.values
    v = x.velocidad.fillna(0).values
    for r in g.itertuples():
        a, b = np.searchsorted(ts, [np.datetime64(r.llega_carguio), np.datetime64(r.sale_cargado)])
        if b - a < 5:
            continue
        tt = ts[a:b]
        if (np.diff(tt).astype("timedelta64[s]").astype(float) > 30).any():
            continue                         # con huecos no se puede separar
        mov = np.flatnonzero(v[a:b] >= 2)
        fin = np.datetime64(r.sale_cargado)
        ini_carga = tt[mov[-1]] if len(mov) else tt[0]
        total = (fin - np.datetime64(r.llega_carguio)) / np.timedelta64(1, "s") / 60
        carga = (fin - ini_carga) / np.timedelta64(1, "s") / 60
        dtt = np.diff(tt).astype("timedelta64[ms]").astype(float) / 1000
        antes = slice(0, mov[-1]) if len(mov) else slice(0, 0)
        quieto = (dtt[antes] * (v[a:b][antes] < 2)).sum() / 60     # detenido antes de cuadrarse = cola
        filas.append((cam, r.pala, r.llega_carguio, total, carga, total - carga, quieto))
k = pd.DataFrame(filas, columns=["camion", "pala", "llega", "total", "carga", "cola", "quieto"])
k = k[k.total.between(0, 120)]
P(f"\n=== 4. COLA REAL EN CARGUÍO (telemetría completa en la fase, {len(k)} ciclos)")
P(f"Fase carguío: media {k.total.mean():.1f} min · carga (último tramo inmóvil) {k.carga.mean():.1f} min · "
  f"espera/maniobra {k.cola.mean():.1f} min  (mediana {k.cola.median():.1f})")
P(f"  de esa espera/maniobra, detenido (cola pura): {k.quieto.mean():.1f} min · en movimiento (acercarse y cuadrarse): {(k.cola - k.quieto).mean():.1f} min")
P(f"  ciclos con cola pura > 2 min: {100 * (k.quieto > 2).mean():.1f} %  ·  > 5 min: {100 * (k.quieto > 5).mean():.1f} %  ·  horas-camión de cola pura extrapoladas: ≈ {k.quieto.mean() * len(cc) / 60:,.0f} h")
P(f"Ciclos con espera > 3 min: {100 * (k.cola > 3).mean():.1f} %  ·  > 10 min: {100 * (k.cola > 10).mean():.1f} %")
esc = k.cola.mean() * len(cc) / 60
P(f"Horas-camión de espera extrapoladas a los {len(cc)} ciclos: ≈ {esc:,.0f} h en el mes")
P(k.groupby("pala").agg(ciclos=("total", "size"), total=("total", "mean"), carga=("carga", "mean"),
                        espera=("cola", "mean"), espera_med=("cola", "median"), cola_pura=("quieto", "mean")).round(1)
  .sort_values("espera", ascending=False).to_string())
hh = k.groupby(k.llega.dt.hour).cola.mean().round(1)
P("Espera media por hora de llegada (min): " + "  ".join(f"{kk:02d}h:{vv}" for kk, vv in hh.items()))
open("out/demoras.txt", "w", encoding="utf-8").write("\n".join(L))
print("\n".join(L[-8:]))
