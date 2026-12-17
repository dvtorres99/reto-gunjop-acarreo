"""Por camión y ruta (zona / pala -> destino): elige el ciclo representativo.

Representativo = ciclo con telemetría completa (>= 95 %) cuyo consumo está más cerca
de la mediana de la ruta en consumo y en duración. Si ninguno llega al 95 %, el de mayor cobertura.
Solo rutas con >= 5 ciclos. Salida: out/ruta_representativa.csv
"""
import sys
import pandas as pd

sys.stdout.reconfigure(encoding="utf-8")
MIN_CICLOS = 5
d = pd.read_csv("out/ciclos_calidad.csv")
filas = []
for cam, dc in d.groupby("camion"):
    rutas = dc.groupby("od").size().sort_values(ascending=False)
    rutas = rutas[rutas >= MIN_CICLOS]
    for nro, (od, n) in enumerate(rutas.items(), 1):
        r = d[(d.camion == cam) & (d.od == od)]
        buenos = r[r.cobertura >= 90]
        med = buenos.litros.median() if len(buenos) else float("nan")
        cand = r[r.cobertura >= 95]
        if len(cand) and pd.notna(med):
            # cerca de la mediana en consumo Y en duración (escaladas por su dispersión)
            dmed = buenos.min_total.median()
            sl = buenos.litros.std(); sl = 0.5 if pd.isna(sl) or sl < 0.5 else sl
            sd = buenos.min_total.std(); sd = 1.0 if pd.isna(sd) or sd < 1.0 else sd
            dist = ((cand.litros - med) / sl) ** 2 + ((cand.min_total - dmed) / sd).fillna(0) ** 2
            if dist.isna().all():
                dist = cand.cobertura * -1
            rep = cand.loc[dist.idxmin()]
        else:
            rep = r.loc[r.cobertura.idxmax()]
        filas.append(dict(
            camion=cam, nro=nro, od=od, ciclos=n, ciclo_id=int(rep.ciclo_id),
            cobertura_rep=round(rep.cobertura, 1),
            litros_mediana=round(med, 1), litros_p10=round(buenos.litros.quantile(.1), 1),
            litros_p90=round(buenos.litros.quantile(.9), 1),
            litros_mes=round(med * n, 0),
            t_real_media=round(r.toneladas_reales.mean(), 1), t_rep_media=round(r.toneladas.mean(), 1),
            min_mediana=round(r.min_total.median(), 1),
            sin_telemetria=int((r.n_pts == 0).sum()), parciales=int(((r.n_pts > 0) & (r.cobertura < 95)).sum()),
        ))
out = pd.DataFrame(filas)
out.to_csv("out/ruta_representativa.csv", index=False, encoding="utf-8")
print(out.groupby("camion").size().to_dict(), "total", len(out))
print((out.cobertura_rep < 95).sum(), "rutas sin un ciclo con >= 95 % de datos")
