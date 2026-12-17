"""Reporte para la operación: peso no registrado, combustible por ruta y telemetría que no llega.

Uso (después de exportar la base y correr auditoria.py y calidad_rutas.py):
    python scripts/reporte_operacion.py
Genera reporte/reporte.html (un solo archivo, se abre en cualquier navegador).

Qué responde, en este orden:
  1. ¿Cuánto mineral movimos que el despacho no registró? (por pala y por camión)
  2. ¿Qué rutas gastan más combustible, medido con el peso REAL?
  3. ¿Qué camiones no están enviando telemetría (y por tanto no se pueden controlar)?
  4. ¿Qué ciclos hay que revisar a mano? (sin peso real, sobre 260 t)
"""
import html
import sys
from pathlib import Path

import pandas as pd

sys.stdout.reconfigure(encoding="utf-8")
RAIZ = Path(__file__).resolve().parents[1]
c = pd.read_pickle(RAIZ / "data" / "ciclos.pkl")
q = pd.read_csv(RAIZ / "out" / "ciclos_calidad.csv", usecols=["ciclo_id", "od", "cobertura", "litros", "n_pts"])
c = c.merge(q, on="ciclo_id", how="left")
ini, fin = c.llega_carguio.min(), c.fin.max()
dias = (fin - ini).total_seconds() / 86400

v = c.dropna(subset=["toneladas", "toneladas_reales"])
v = v[v.toneladas_reales > 0].assign(dif=lambda d: d.toneladas_reales - d.toneladas)
kt_no = v.dif.sum() / 1e3
pct = 100 * v.dif.sum() / v.toneladas.sum()

# combustible: solo ciclos con >= 90 % de telemetría y caudal confiable (CA04 tiene el sensor dañado)
b = c[(c.cobertura >= 90) & (c.toneladas_reales > 0) & (c.camion != "CA04")].dropna(subset=["toneladas"])
lt_rep = 100 * b.litros.sum() / b.toneladas.sum()
lt_real = 100 * b.litros.sum() / b.toneladas_reales.sum()


def tabla(df, fmt=None, marca=None):
    fmt = fmt or {}
    cab = "".join(f"<th>{html.escape(str(k))}</th>" for k in df.columns)
    filas = []
    for _, r in df.iterrows():
        clase = f' class="{marca(r)}"' if marca and marca(r) else ""
        celdas = "".join(f"<td>{html.escape(fmt.get(k, '{}').format(r[k]))}</td>" for k in df.columns)
        filas.append(f"<tr{clase}>{celdas}</tr>")
    return f"<table><thead><tr>{cab}</tr></thead><tbody>{''.join(filas)}</tbody></table>"


# 1. peso por pala y camión
pp = (v.groupby("pala").agg(ciclos=("ciclo_id", "size"), reportado=("toneladas", "mean"),
                            real=("toneladas_reales", "mean"), kt=("dif", "sum"))
      .assign(kt=lambda d: d.kt / 1e3, pct=lambda d: 100 * (d.real / d.reportado - 1))
      .sort_values("kt", ascending=False).reset_index())
pp.columns = ["Pala", "Ciclos", "t reportada (media)", "t real (media)", "kt no registradas", "Diferencia %"]
pc = (v.groupby("camion").agg(ciclos=("ciclo_id", "size"), kt=("dif", "sum"),
                              s260=("toneladas_reales", lambda s: (s > 260).sum()))
      .assign(kt=lambda d: d.kt / 1e3).reset_index())
pc.columns = ["Camión", "Ciclos", "kt no registradas", "Ciclos > 260 t"]

# 2. combustible por ruta (camión x pala x destino), con peso real
r = (b.groupby(["camion", "od"]).agg(ciclos=("ciclo_id", "size"), l_ciclo=("litros", "median"),
                                     t_real=("toneladas_reales", "sum"), t_rep=("toneladas", "sum"),
                                     litros=("litros", "sum"))
     .query("ciclos >= 10").reset_index())
total_ciclos = c.groupby(["camion", "od"]).size().rename("ciclos_mes")
r = r.join(total_ciclos, on=["camion", "od"])
r["l_100t_real"] = 100 * r.litros / r.t_real
r["l_100t_rep"] = 100 * r.litros / r.t_rep
r["l_mes"] = r.l_ciclo * r.ciclos_mes
med = r.l_100t_real.median()
r = r.sort_values("l_mes", ascending=False).head(20)
rt = r[["camion", "od", "ciclos_mes", "l_ciclo", "l_mes", "l_100t_real", "l_100t_rep"]]
rt.columns = ["Camión", "Ruta (zona / pala → destino)", "Ciclos en el periodo", "L por ciclo (mediana)",
              "L estimados en el periodo", "L cada 100 t (peso real)", "L cada 100 t (peso reportado)"]

# 3. telemetría
tel = c.groupby("camion").agg(ciclos=("ciclo_id", "size"), sin=("n_pts", lambda s: (s.fillna(0) == 0).sum()),
                              completos=("cobertura", lambda s: (s >= 95).sum())).reset_index()
tel["pct_sin"] = 100 * tel.sin / tel.ciclos
tel["pct_completos"] = 100 * tel.completos / tel.ciclos
nota_cam = {"CA04": "caudal en 0 el 70 % del tiempo: su consumo no es confiable",
            "CA13": "sin cota; contador de combustible corrupto (usar caudal)",
            "CA23": "sin cota ni rumbo; contador corrupto; caudal parece bajo"}
tel["nota"] = tel.camion.map(nota_cam).fillna("")
tt = tel[["camion", "ciclos", "sin", "pct_sin", "pct_completos", "nota"]]
tt.columns = ["Camión", "Ciclos", "Ciclos sin ningún dato", "% sin datos", "% con datos completos", "Sensor"]

# 4. ciclos a revisar
rev = c[(c.toneladas_reales.isna()) | (c.toneladas_reales == 0) | (c.toneladas_reales > 260)].copy()
rev["motivo"] = rev.toneladas_reales.map(lambda x: "sin peso real" if pd.isna(x) or x == 0 else "más de 260 t")
rev = rev.sort_values(["motivo", "camion", "llega_carguio"])[
    ["ciclo_id", "camion", "llega_carguio", "pala", "descarga", "toneladas", "toneladas_reales", "motivo"]]
rev.columns = ["Ciclo", "Camión", "Inicio", "Pala", "Destino", "t reportada", "t real", "Motivo"]
rev["Inicio"] = rev["Inicio"].dt.strftime("%d-%m %H:%M")

f1 = {"t reportada (media)": "{:.1f}", "t real (media)": "{:.1f}", "kt no registradas": "{:+.1f}", "Diferencia %": "{:+.1f} %",
      "Ciclos": "{:,}"}
f3 = {"L por ciclo (mediana)": "{:.1f}", "L estimados en el periodo": "{:,.0f}", "L cada 100 t (peso real)": "{:.1f}",
      "L cada 100 t (peso reportado)": "{:.1f}"}
f4 = {"% sin datos": "{:.1f} %", "% con datos completos": "{:.1f} %"}
f5 = {"t reportada": "{:.1f}", "t real": "{:.1f}"}

doc = f"""<!DOCTYPE html><html lang="es"><head><meta charset="utf-8">
<title>Reporte de acarreo · {ini:%d-%m-%Y} a {fin:%d-%m-%Y}</title>
<style>
body{{font-family:system-ui,Segoe UI,Arial,sans-serif;max-width:1150px;margin:2rem auto;padding:0 1rem;color:#1d1d1f;line-height:1.45}}
h1{{font-size:1.6rem;margin-bottom:.2rem}} h2{{margin-top:2.2rem;border-bottom:2px solid #ddd;padding-bottom:.3rem}}
.kpis{{display:flex;gap:1rem;flex-wrap:wrap;margin:1.2rem 0}}
.kpi{{flex:1 1 220px;border:1px solid #ddd;border-radius:8px;padding:.8rem 1rem}}
.kpi b{{display:block;font-size:1.7rem}} .kpi span{{color:#555;font-size:.9rem}}
table{{border-collapse:collapse;width:100%;font-size:.88rem;margin:.6rem 0}}
th,td{{border-bottom:1px solid #e5e5e5;padding:.35rem .5rem;text-align:right}}
th{{background:#f5f5f7;text-align:right}} td:nth-child(-n+2),th:nth-child(-n+2){{text-align:left}}
tr.alerta td{{background:#fdecea}} tr.ojo td{{background:#fff6e0}}
.nota{{color:#555;font-size:.9rem}} details{{margin:.6rem 0}}
</style></head><body>
<h1>Reporte de acarreo</h1>
<div class="nota">Periodo {ini:%d-%m-%Y} a {fin:%d-%m-%Y} ({dias:.0f} días) · {len(c):,} ciclos · {c.camion.nunique()} camiones ·
generado con <code>scripts/reporte_operacion.py</code></div>
<div class="kpis">
<div class="kpi"><b>{kt_no:,.0f} kt</b><span>movidas y no registradas por el despacho ({pct:+.1f} %)</span></div>
<div class="kpi"><b>{v.toneladas.mean():.0f} t → {v.toneladas_reales.mean():.0f} t</b><span>peso por viaje: registrado vs. medido por el camión</span></div>
<div class="kpi"><b>{lt_rep:.2f} → {lt_real:.2f}</b><span>L cada 100 t: con peso registrado vs. real (el KPI se infla {100 * (lt_rep / lt_real - 1):.0f} %)</span></div>
<div class="kpi"><b>{100 * tel.sin.sum() / len(c):.0f} %</b><span>de los ciclos sin ningún dato de telemetría ({tel.sin.sum():,})</span></div>
</div>

<h2>1. Peso no registrado, por pala</h2>
<p class="nota">El despacho registra casi siempre ~212 t por viaje. El peso medido por el camión (<code>toneladas_reales</code>) es en promedio
{v.toneladas_reales.mean() - v.toneladas.mean():.0f} t mayor. En rojo, donde el registro <b>sobreestima</b> (el cargador frontal FR01 carga menos de lo que se anota).</p>
{tabla(pp, f1, lambda r: "alerta" if r["Diferencia %"] < 0 else "")}
<details><summary>Por camión</summary>{tabla(pc, {"kt no registradas": "{:+.1f}", "Ciclos": "{:,}"})}</details>
<p class="nota"><b>Qué hacer:</b> que el despacho tome el peso de <code>toneladas_reales</code> en vez de un factor fijo; mientras tanto,
corregir los KPI de producción y de costo por tonelada con este reporte. Para la consulta diaria directo en la base: <code>sql/10_reporte_peso.sql</code>.</p>

<h2>2. Combustible por ruta (las 20 que más gastan en el periodo)</h2>
<p class="nota">Solo ciclos con ≥ 90 % de telemetría y sin CA04 (sensor de caudal dañado). En amarillo, rutas que gastan más del doble por tonelada
que la ruta mediana ({med:.1f} L cada 100 t): son las primeras a revisar, considerando que una ruta más larga gasta más por naturaleza.</p>
{tabla(rt, f3, lambda r: "ojo" if r["L cada 100 t (peso real)"] > 2 * med else "")}

<h2>3. Telemetría que no llega</h2>
<p class="nota">Un ciclo sin datos no se puede controlar: no se sabe por dónde fue el camión, cuánto se detuvo ni cuánto gastó.
En rojo, camiones con más del 10 % de ciclos sin ningún dato.</p>
{tabla(tt, f4, lambda r: "alerta" if r["% sin datos"] > 10 else "")}

<h2>4. Ciclos para revisar a mano ({len(rev)})</h2>
<details><summary>Ver lista</summary>{tabla(rev, f5)}</details>
</body></html>"""
out = RAIZ / "reporte"
out.mkdir(exist_ok=True)
(out / "reporte.html").write_text(doc, encoding="utf-8")
print(f"reporte/reporte.html  ·  {kt_no:,.0f} kt no registradas ({pct:+.1f} %)  ·  L/100t {lt_rep:.2f} -> {lt_real:.2f}")
