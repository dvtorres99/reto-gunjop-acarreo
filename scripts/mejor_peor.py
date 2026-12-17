"""Selecciona el mejor y el peor ciclo de cada camión.

Criterio (para que la comparación sea justa):
  * Misma ruta para todos: la más frecuente de la flota, TAJO JUSTA -> BOT-700-DES_RAM_S
    (es la ruta principal de los 6 camiones).
  * Ciclo válido: toneladas_reales 150-280 t, telemetría cubre >= 90 % del ciclo,
    distancia recorrida entre 85 % y 125 % de la mediana de la ruta (descarta ciclos
    cortados o que se desviaron a otro sitio).
  * Mejor = mayor productividad (t/h = toneladas_reales / duración del ciclo).
    Peor   = menor productividad.

Uso: python scripts/mejor_peor.py   (requiere out/metricas_ciclo.csv)
Salida: out/mejor_peor.csv
"""
import sys
import pandas as pd
from pathlib import Path

sys.stdout.reconfigure(encoding="utf-8")
R = Path(__file__).resolve().parents[1]
m = pd.read_csv(R / "out/metricas_ciclo.csv")
RUTA = "TAJO JUSTA → BOT-700-DES_RAM_S"

r = m[(m.ruta == RUTA) & m.toneladas_reales.between(150, 280) & (m.cobertura >= 0.9)].copy()
med_km = r.dist_km.median()
r = r[r.dist_km.between(0.85 * med_km, 1.25 * med_km)]

sel = []
for cam, g in r.groupby("camion"):
    g = g.sort_values("t_h")
    for tipo, fila in (("mejor", g.iloc[-1]), ("peor", g.iloc[0])):
        f = fila.copy()
        f["tipo"] = tipo
        f["n_validos"] = len(g)
        f["t_h_mediana"] = g.t_h.median()
        f["min_mediana"] = g.min_total.median()
        sel.append(f)
s = pd.DataFrame(sel)
cols = ["camion", "tipo", "ciclo_id", "operador", "turno", "pala", "llega_carguio", "toneladas", "toneladas_reales",
        "min_carga", "min_ida", "min_descarga", "min_retorno", "min_total", "t_h", "t_h_mediana", "min_mediana",
        "litros", "l_por_t", "dist_km", "par_carga", "par_ida", "par_descarga", "par_retorno",
        "sube_ida", "n_validos", "cobertura"]
s[cols].to_csv(R / "out/mejor_peor.csv", index=False, encoding="utf-8")
print(f"Ruta: {RUTA}  | mediana distancia {med_km:.2f} km | ciclos válidos {len(r)}")
print(s[cols].round(1).to_string(index=False))
