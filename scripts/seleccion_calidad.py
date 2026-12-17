"""Mejor ciclo, peor por datos y peor por consumo de cada camión.

Uso: python scripts/seleccion_calidad.py   (requiere out/ciclos_calidad.csv)
Salida: out/seleccion_calidad.csv

MEJOR         datos completos (cobertura >= 98 %, fallas de sensor < 2 %), dentro de su ruta
              normal (fuera_ruta <= 2 %) y con el menor L/t frente a la mediana de su ruta.
              Se descartan excesos < -40 % (consumo imposiblemente bajo = caudal sin dato).
PEOR_DATOS    menor cobertura de telemetría entre los ciclos que tienen al menos 2 puntos
              (desempate: hueco más largo). Además se informa cuántos ciclos no tienen ninguno.
PEOR_CONSUMO  mayor exceso de L/t frente a la mediana del mismo camión en la misma ruta,
              solo con datos confiables (cobertura >= 95 %, fallas < 5 %).
              CA04 no se evalúa: su caudal marca 0 (ver IRREGULARIDADES T4).
"""
import sys
import pandas as pd
from pathlib import Path

sys.stdout.reconfigure(encoding="utf-8")
R = Path(__file__).resolve().parents[1]
m = pd.read_csv(R / "out/ciclos_calidad.csv")
m = m[m.toneladas_reales.between(100, 300)]
# Se excluyen los ciclos que terminan después del fin del período de telemetría (14-sep 23:59:58);
# su "hueco" es el corte de la extracción, no una falla del camión
m = m[pd.to_datetime(m.fin, format="ISO8601") <= pd.Timestamp("2026-09-15 00:00:00")]
SIN_CONSUMO = {"CA04"}

sel = []
for cam, g in m.groupby("camion"):
    mejor = g[(g.cobertura >= 98) & (g.fallas_pct < 2) & (g.fuera_ruta <= 2) & g.ruta_normal
              & (g.exceso_pct > -40)].sort_values("exceso_pct")
    datos = g[g.n_pts >= 2].sort_values(["cobertura", "hueco_max_s"], ascending=[True, False])
    cons = g[(g.cobertura >= 95) & (g.fallas_pct < 5)].sort_values("exceso_pct", ascending=False)
    cands = [("mejor", mejor), ("peor_datos", datos)]
    if cam not in SIN_CONSUMO:
        cands.append(("peor_consumo", cons))
    for tipo, d in cands:
        if len(d):
            f = d.iloc[0].copy()
            f["tipo"] = tipo
            f["sin_telemetria"] = int((g.n_pts < 2).sum())
            f["n_ciclos"] = len(g)
            sel.append(f)
s = pd.DataFrame(sel)
cols = ["camion", "tipo", "ciclo_id", "operador", "turno", "carguio", "pala", "descarga", "od", "llega_carguio",
        "toneladas", "toneladas_reales", "n_pts", "cobertura", "hueco_max_s", "fallas_pct", "fuera_ruta",
        "litros", "l_por_t", "l_por_t_med", "exceso_pct", "sin_telemetria", "n_ciclos"]
s[cols].to_csv(R / "out/seleccion_calidad.csv", index=False, encoding="utf-8")
print(s[cols].drop(columns=["od", "operador", "carguio"]).round(2).to_string(index=False))
