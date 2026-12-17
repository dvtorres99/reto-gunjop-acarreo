"""Auditoría de calidad de datos de ciclos.csv.gz y telemetria.csv.gz.

Uso: python scripts/auditoria.py data/export
Imprime cada chequeo con su conteo. Solo lee los archivos; no modifica nada.
"""
import sys
import numpy as np
import pandas as pd

pd.set_option("display.width", 220)
pd.set_option("display.max_columns", 30)
D = sys.argv[1] if len(sys.argv) > 1 else "data/export"
TS = ["llega_carguio", "sale_cargado", "llega_descarga", "sale_vacio", "fin"]


def h(t):
    print(f"\n### {t}")


c = pd.read_csv(f"{D}/ciclos.csv.gz", encoding="utf-8")
for k in TS:
    c[k] = pd.to_datetime(c[k], format="ISO8601")
c = c.sort_values(["camion", "llega_carguio"]).reset_index(drop=True)

print("=" * 30, "CICLOS", "=" * 30)
h("C1 nulos por columna")
print(c.isna().sum()[lambda s: s > 0].to_dict())

h("C2 toneladas_reales anómalas")
r = c.toneladas_reales
print({"cero": int((r == 0).sum()), "0<r<100": int(((r > 0) & (r < 100)).sum()),
       "100<=r<180": int(((r >= 100) & (r < 180)).sum()), ">260": int((r > 260).sum())})
print("ceros por camion:", c[r == 0].camion.value_counts().to_dict())
print("ceros por pala:", c[r == 0].pala.value_counts().to_dict())

h("C3 toneladas reportadas: variación")
print(c.toneladas.describe().round(2).to_dict())
print("reportado > real (ciclos):", int((c.toneladas > c.toneladas_reales).sum()),
      "| de ellos FR01:", int(((c.toneladas > c.toneladas_reales) & (c.pala == "FR01")).sum()))
print(c.groupby("pala")[["toneladas", "toneladas_reales"]].mean().round(1).assign(
    dif=lambda d: d.toneladas_reales - d.toneladas).sort_values("dif").to_string())

h("C4 marcas de tiempo: precisión mixta (con/sin milisegundos)")
for k in TS:
    ms = (c[k].dt.microsecond != 0)
    print(k, "con ms:", int(ms.sum()), "sin ms:", int((~ms).sum()))
print("con ms por camion (llega_carguio):", c.groupby("camion").llega_carguio.apply(lambda s: int((s.dt.microsecond != 0).sum())).to_dict())

h("C5 duraciones de fase: ceros y extremos (min)")
fases = {"carga": ("llega_carguio", "sale_cargado"), "ida": ("sale_cargado", "llega_descarga"),
         "descarga": ("llega_descarga", "sale_vacio"), "retorno": ("sale_vacio", "fin")}
for n, (a, b) in fases.items():
    m = (c[b] - c[a]).dt.total_seconds() / 60
    c["min_" + n] = m
    print(f"{n:9s} <=0: {int((m <= 0).sum()):4d}  <0.5min: {int((m < 0.5).sum()):4d}  >60min: {int((m > 60).sum()):4d}  max: {m.max():.1f}")
tot = (c.fin - c.llega_carguio).dt.total_seconds() / 60
print("ciclo total: <8 min:", int((tot < 8).sum()), " >90 min:", int((tot > 90).sum()), " =120 exacto aprox:", int((tot.round(1) == 120).sum()))
print("distribución cola alta ciclo total:", tot.quantile([.99, .999]).round(1).to_dict())

h("C6 huecos y solapes entre ciclos consecutivos del mismo camión")
nxt = c.groupby("camion").llega_carguio.shift(-1)
gap = (nxt - c.fin).dt.total_seconds() / 3600
print("solapados:", int((gap < 0).sum()), "| huecos:", int((gap > 0).sum()), "| horas hueco:", round(gap[gap > 0].sum(), 1))
print(c.assign(gap=gap)[gap > 0].groupby("camion").gap.agg(["count", "sum", "max"]).round(1).to_string())

h("C7 turno vs hora de inicio (A=07-19, B=19-07)")
hr = c.llega_carguio.dt.hour + c.llega_carguio.dt.minute / 60
esperado = np.where((hr >= 7) & (hr < 19), "A", "B")
mal = c.turno != esperado
print("ciclos con turno distinto al de la hora:", int(mal.sum()))
print(c[mal].assign(h=c.llega_carguio.dt.strftime("%H:%M")).groupby(["turno"]).h.agg(["min", "max", "count"]).to_string())

h("C8 operador en dos camiones a la vez")
o = c.dropna(subset=["operador"]).sort_values(["operador", "llega_carguio"])
prev_fin = o.groupby("operador").fin.shift()
prev_cam = o.groupby("operador").camion.shift()
sol = (o.llega_carguio < prev_fin) & (o.camion != prev_cam)
print("ciclos solapados con otro camión del mismo operador:", int(sol.sum()), "| operadores:", o[sol].operador.nunique())
print(o[sol].head(5)[["operador", "camion", "llega_carguio", "fin"]].to_string(index=False))

h("C9 operador por camión y turno (cambios de operador)")
k = c.assign(dia=(c.llega_carguio - pd.Timedelta(hours=7)).dt.date)
print(k.groupby(["camion", "dia", "turno"]).operador.nunique().value_counts().sort_index().to_dict())

h("C10 códigos con escritura inconsistente")
norm = lambda s: s.str.upper().str.replace(r"[\s_\-]", "", regex=True)
for col in ["frente", "descarga", "carguio"]:
    v = c[col].dropna().drop_duplicates()
    g = v.groupby(norm(v)).agg(list)
    g = g[g.str.len() > 1]
    print(col, "->", g.to_dict())
print("con espacios raros:", [x for x in c.descarga.dropna().unique() if "  " in x or "_ " in x or " -" in x or x != x.strip()]
      + [x for x in c.frente.dropna().unique() if " " in x])

h("C11 pala en más de una zona de carguío")
pz = c.groupby("pala").carguio.unique()
print(pz[pz.str.len() > 1].apply(list).to_dict())

c.to_pickle(f"{D}/../ciclos.pkl")

print("\n" + "=" * 30, "TELEMETRIA", "=" * 30)
t = pd.read_csv(f"{D}/telemetria.csv.gz")
t["fecha_hora"] = pd.to_datetime(t.fecha_hora, format="ISO8601")
t = t.sort_values(["camion", "fecha_hora"]).reset_index(drop=True)
g = t.groupby("camion")

h("T1 nulos por camión (%)")
print((g[["cota", "rumbo", "caudal", "combustible"]].apply(lambda d: d.isna().mean() * 100)).round(1).to_string())

h("T2 duplicados")
print("timestamp repetido mismo camión:", int(t.duplicated(["camion", "fecha_hora"]).sum()),
      "| filas idénticas:", int(t.duplicated().sum()))

dt = g.fecha_hora.diff().dt.total_seconds()
t["dt"] = dt
h("T3 muestreo y huecos")
print(t.groupby("camion").dt.agg(mediana="median", p90=lambda s: s.quantile(.9)).round(1).join(
    t[t.dt > 600].groupby("camion").dt.agg(huecos_10min="count", horas=lambda s: round(s.sum() / 3600, 1))).to_string())

h("T4 cota fuera de rango físico (mina ~450-850 m)")
fuera = (t.cota < 400) | (t.cota > 1000)
print("puntos:", int(fuera.sum()), t[fuera].groupby("camion").size().to_dict())
print("valores ejemplo:", sorted(t.loc[fuera, "cota"].round(0).unique())[:8], "...", sorted(t.loc[fuera, "cota"].round(0).unique())[-5:])
dz = g.cota.diff()
print("saltos de cota > 20 m entre puntos consecutivos (dt<=10s):", int(((dz.abs() > 20) & (t.dt <= 10)).sum()))

h("T5 velocidad")
print("> 60 km/h:", int((t.velocidad > 60).sum()), t[t.velocidad > 60].groupby("camion").size().to_dict())
dxy = np.hypot(g.x.diff(), g.y.diff())
vgps = dxy / t.dt * 3.6
ok = t.dt.between(1, 10)
print("salto GPS imposible (>100 km/h implícita):", int(((vgps > 100) & ok).sum()), t[(vgps > 100) & ok].groupby("camion").size().to_dict())
quieto_gps = ok & (dxy < 0.5) & (t.velocidad > 5)
print("velocidad > 5 km/h sin moverse en GPS:", int(quieto_gps.sum()), t[quieto_gps].groupby("camion").size().to_dict())
mueve_sin_vel = ok & (vgps > 15) & (t.velocidad == 0)
print("se mueve en GPS (>15 km/h) con velocidad 0:", int(mueve_sin_vel.sum()), t[mueve_sin_vel].groupby("camion").size().to_dict())
pos_rep = ok & (dxy == 0)
print("posición idéntica a la anterior (% de puntos):", (t[pos_rep].groupby("camion").size() / g.size() * 100).round(1).to_dict())

h("T6 rumbo")
print("rumbo = 0 exacto con velocidad > 5 (%):", (t[(t.rumbo == 0) & (t.velocidad > 5)].groupby("camion").size() / g.size() * 100).round(2).to_dict())

h("T7 caudal (L/h)")
print("negativos:", t[t.caudal < 0].groupby("camion").size().to_dict(), "| min:", t.caudal.min())
print("> 300 L/h:", t[t.caudal > 300].groupby("camion").size().to_dict())
print("caudal 0 exacto (% puntos):", (t[t.caudal == 0].groupby("camion").size() / g.size() * 100).round(1).to_dict())
print("caudal 0 y velocidad > 20 (% puntos):", (t[(t.caudal == 0) & (t.velocidad > 20)].groupby("camion").size() / g.size() * 100).round(2).to_dict())

h("T8 contador combustible (L acumulados)")
dc = g.combustible.diff()
t["dc"] = dc
res = t.groupby("camion").agg(
    cero=("combustible", lambda s: int((s == 0).sum())),
    retrocesos=("dc", lambda s: int((s < 0).sum())),
    saltos_100L=("dc", lambda s: int((s > 100).sum())),
    saltos_1000L=("dc", lambda s: int((s > 1000).sum())),
    pegado_pct=("dc", lambda s: round((s == 0).mean() * 100, 1)))
lit_cont = t[t.dc.between(0, 100)].groupby("camion").dc.sum()
lit_caud = t[t.dt.between(0, 60) & (t.caudal >= 0)].assign(l=lambda d: d.caudal * d.dt / 3600).groupby("camion").l.sum()
res["L_contador"] = lit_cont.round(0)
res["L_caudal"] = lit_caud.round(0)
res["dif_%"] = ((lit_cont / lit_caud - 1) * 100).round(1)
print(res.to_string())
big = t[(t.dc > 500) & (t.dc < 5000)][["camion", "fecha_hora", "dc", "velocidad", "caudal", "dt"]]
print("saltos 500-5000 L (posibles 'consumos fantasma'):\n", big.round(1).to_string(index=False))

h("T9 cobertura: telemetría vs ciclos")
c["cam"] = "CA-" + c.camion.str[2:]
cob = []
for cam, cc in c.groupby("cam"):
    ts = t.loc[t.camion == cam, "fecha_hora"].values
    i0 = np.searchsorted(ts, cc.llega_carguio.values)
    i1 = np.searchsorted(ts, cc.fin.values)
    n = i1 - i0
    cob.append(pd.DataFrame({"camion": cam, "n": n}))
cob = pd.concat(cob)
print(cob.groupby("camion").n.agg(sin_puntos=lambda s: int((s == 0).sum()), menos_de_10=lambda s: int((s < 10).sum()), mediana="median").to_string())

t.drop(columns=["dt", "dc"]).to_pickle(f"{D}/../telemetria.pkl")
