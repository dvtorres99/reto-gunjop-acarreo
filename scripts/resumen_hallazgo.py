"""Cifras del hallazgo para el README y la presentación (una sola fuente de verdad).

Salida: out/resumen_hallazgo.txt y out/peso_por_pala.csv, out/peso_por_camion.csv
"""
import sys
import pandas as pd

sys.stdout.reconfigure(encoding="utf-8")
c = pd.read_pickle("data/ciclos.pkl")
q = pd.read_csv("out/ciclos_calidad.csv", usecols=["ciclo_id", "cobertura", "litros", "n_pts"])
c = c.merge(q, on="ciclo_id", how="left")
L = []
P = lambda *a: L.append(" ".join(str(v) for v in a))

ini, fin = c.llega_carguio.min(), c.fin.max()
dias = (fin - ini).total_seconds() / 86400
P(f"Periodo: {ini:%d-%b-%Y} a {fin:%d-%b-%Y} ({dias:.1f} días) · {len(c)} ciclos · {c.camion.nunique()} camiones")

v = c.dropna(subset=["toneladas", "toneladas_reales"])
v = v[v.toneladas_reales > 0]
P(f"Ciclos con ambos pesos (> 0): {len(v)}  (excluidos: {len(c) - len(v)})")
P(f"Peso reportado: media {v.toneladas.mean():.1f} t, σ {v.toneladas.std():.1f} t · "
  f"real: media {v.toneladas_reales.mean():.1f} t, σ {v.toneladas_reales.std():.1f} t")
dif = v.toneladas_reales - v.toneladas
P(f"Diferencia por ciclo: media {dif.mean():+.1f} t ({100 * dif.sum() / v.toneladas.sum():+.1f} % sobre lo reportado)")
P(f"Total del periodo: reportado {v.toneladas.sum() / 1e3:,.0f} kt · real {v.toneladas_reales.sum() / 1e3:,.0f} kt · "
  f"no registrado {dif.sum() / 1e3:,.0f} kt  (≈ {dif.sum() / dias * 30 / 1e3:,.0f} kt por mes de 30 días)")
P(f"Ciclos con real > reportado: {100 * (dif > 0).mean():.1f} %  ·  real > reportado + 20 t: {100 * (dif > 20).mean():.1f} %")
P(f"Ciclos con real > 260 t: {(v.toneladas_reales > 260).sum()}  ·  real < 180 t: {(v.toneladas_reales < 180).sum()}")
P(f"toneladas_reales = 0: {(c.toneladas_reales == 0).sum()} ciclos · nulos: {c.toneladas_reales.isna().sum()}")

sinfr = v[v.pala != "FR01"]
fr = v[v.pala == "FR01"]
P(f"\nSin FR01: diferencia {sinfr.toneladas_reales.sub(sinfr.toneladas).mean():+.1f} t/ciclo "
  f"({100 * sinfr.toneladas_reales.sub(sinfr.toneladas).sum() / sinfr.toneladas.sum():+.1f} %)")
P(f"FR01 (cargador frontal, {len(fr)} ciclos): reportado {fr.toneladas.mean():.1f} t · real {fr.toneladas_reales.mean():.1f} t "
  f"→ {fr.toneladas_reales.sub(fr.toneladas).mean():+.1f} t/ciclo (al revés)")

pp = v.groupby("pala").agg(ciclos=("ciclo_id", "size"), reportado=("toneladas", "mean"),
                            real=("toneladas_reales", "mean")).round(1)
pp["dif_pct"] = (100 * (pp.real / pp.reportado - 1)).round(1)
pp = pp.sort_values("ciclos", ascending=False)
pp.to_csv("out/peso_por_pala.csv", encoding="utf-8")
P("\nPor pala:\n" + pp.to_string())

pc = v.groupby("camion").agg(ciclos=("ciclo_id", "size"), reportado=("toneladas", "mean"),
                              real=("toneladas_reales", "mean"), no_registrado_kt=("toneladas", "size")).round(1)
pc["no_registrado_kt"] = (v.groupby("camion").apply(lambda g: (g.toneladas_reales - g.toneladas).sum()) / 1e3).round(1)
pc.to_csv("out/peso_por_camion.csv", encoding="utf-8")
P("\nPor camión:\n" + pc.to_string())

# combustible por tonelada: con el peso reportado se sobreestima
b = c[(c.cobertura >= 90) & (c.toneladas_reales > 0) & ~c.camion.isin(["CA04"])].dropna(subset=["toneladas"])
lt_rep = 100 * b.litros.sum() / b.toneladas.sum()
lt_real = 100 * b.litros.sum() / b.toneladas_reales.sum()
P(f"\nCombustible (ciclos con >= 90 % de telemetría, sin CA04): {b.litros.sum():,.0f} L en {len(b)} ciclos")
P(f"  L cada 100 t con peso reportado: {lt_rep:.2f} · con peso real: {lt_real:.2f} → el KPI se sobreestima {100 * (lt_rep / lt_real - 1):.1f} %")

# telemetría
tel = c.groupby("camion").agg(ciclos=("ciclo_id", "size"), sin_dato=("n_pts", lambda s: (s.fillna(0) == 0).sum()),
                               completos=("cobertura", lambda s: (s >= 95).sum()))
tel["sin_dato_pct"] = (100 * tel.sin_dato / tel.ciclos).round(1)
P("\nTelemetría por camión:\n" + tel.to_string())
P(f"Total ciclos sin ningún punto: {tel.sin_dato.sum()} ({100 * tel.sin_dato.sum() / len(c):.1f} %)")

open("out/resumen_hallazgo.txt", "w", encoding="utf-8").write("\n".join(L))
print("\n".join(L))
