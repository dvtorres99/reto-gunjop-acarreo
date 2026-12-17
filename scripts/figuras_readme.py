"""Figuras resumen para el README.

figuras/peso_anotado_vs_real.png : distribución del peso anotado frente al real, y medias por equipo.
figuras/cola_carguio.png         : composición de la fase de carguío por equipo (cola, maniobra, carga).
Los valores de la cola por equipo salen de resultados/demoras.txt (scripts/demoras.py, sección 4).
"""
import numpy as np
import pandas as pd
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

AZUL, ACENTO, GRIS, ROJO, VERDE = "#0A2A55", "#C25A16", "#8A94A3", "#A3142E", "#22734A"
plt.rcParams.update({"font.size": 10, "axes.spines.top": False, "axes.spines.right": False})

c = pd.read_pickle("data/ciclos.pkl")
c = c[(c.toneladas > 0) & (c.toneladas_reales > 0)]

# ---------- 1. peso ----------
fig, (a1, a2) = plt.subplots(1, 2, figsize=(11, 4.6), gridspec_kw={"width_ratios": [1.15, 1]})
bins = np.arange(190, 280, 1.5)
a1.hist(c.toneladas_reales, bins=bins, color=ACENTO, alpha=0.85, label="Peso medido por el camión (toneladas_reales)")
a1.hist(c.toneladas, bins=bins, color=AZUL, alpha=0.9, label="Peso anotado por el despacho (toneladas)")
a1.axvline(c.toneladas.mean(), color=AZUL, ls="--", lw=1)
a1.axvline(c.toneladas_reales.mean(), color=ACENTO, ls="--", lw=1)
a1.set_xlim(190, 280)
a1.text(c.toneladas.mean() - 3, a1.get_ylim()[1] * 0.55, f"{c.toneladas.mean():.0f} t".replace(".", ","),
        ha="right", color=AZUL, fontweight="bold")
a1.text(c.toneladas_reales.mean() + 1.5, a1.get_ylim()[1] * 0.45, f"{c.toneladas_reales.mean():.0f} t",
        ha="left", color=ACENTO, fontweight="bold")
a1.set_xlabel("Toneladas por viaje")
a1.set_ylabel("Viajes")
a1.set_title(f"El despacho anota casi siempre lo mismo ({len(c):,} viajes)".replace(",", " "), loc="left", fontsize=11)
a1.legend(frameon=False, fontsize=8.5, loc="upper right")

p = c.groupby("pala")[["toneladas", "toneladas_reales"]].mean()
p["dif"] = 100 * (p.toneladas_reales / p.toneladas - 1)
p = p.sort_values("dif")
y = np.arange(len(p))
a2.barh(y - 0.2, p.toneladas, 0.4, color=AZUL, label="Anotado")
a2.barh(y + 0.2, p.toneladas_reales, 0.4, color=[ROJO if i == "FR01" else ACENTO for i in p.index], label="Real")
for i, (k, r) in enumerate(p.iterrows()):
    a2.text(max(r.toneladas, r.toneladas_reales) + 1.5, i, f"{r.dif:+.1f} %".replace(".", ","), va="center",
            fontsize=8.5, color=ROJO if k == "FR01" else "black", fontweight="bold" if k == "FR01" else None)
a2.set_yticks(y, p.index)
a2.set_xlim(150, 262)
a2.set_xlabel("Toneladas medias por viaje")
a2.set_title("Por equipo de carguío: FR01 va al revés", loc="left", fontsize=11)
from matplotlib.patches import Patch
a2.legend(handles=[Patch(color=AZUL, label="Anotado"), Patch(color=ACENTO, label="Real"),
                   Patch(color=ROJO, label="Real (FR01, menor que lo anotado)")],
          frameon=False, fontsize=8, loc="upper center", ncol=3, bbox_to_anchor=(0.45, -0.14))
fig.tight_layout()
fig.savefig("figuras/peso_anotado_vs_real.png", dpi=150)
plt.close(fig)

# ---------- 2. cola ----------
# equipo: (total, carga, espera, cola_pura) en minutos, de resultados/demoras.txt
d = {"FR01": (12.1, 4.5, 7.6, 6.7), "CF01": (7.3, 2.1, 5.2, 4.1), "EX04": (7.1, 2.3, 4.8, 3.8),
     "PH01": (6.1, 1.9, 4.2, 3.3), "CF03": (6.3, 2.2, 4.0, 3.1), "PH03": (5.7, 1.7, 4.0, 3.1),
     "PH02": (5.7, 1.9, 3.9, 2.9), "CF06": (7.3, 3.8, 3.4, 2.6), "CF02": (5.8, 2.5, 3.3, 2.5)}
q = pd.DataFrame(d, index=["total", "carga", "espera", "cola"]).T.sort_values("cola")
q["maniobra"] = q.espera - q.cola
fig, ax = plt.subplots(figsize=(9, 3.9))
y = np.arange(len(q))
ax.barh(y, q.cola, color=ROJO, label="Cola: camión detenido esperando")
ax.barh(y, q.maniobra, left=q.cola, color=GRIS, label="Acercarse y cuadrarse")
ax.barh(y, q.total - q.espera, left=q.espera, color=VERDE, label="Carga")
for i, r in enumerate(q.itertuples()):
    ax.text(r.cola / 2, i, f"{r.cola:.1f}".replace(".", ","), color="white", ha="center", va="center", fontsize=8.5, fontweight="bold")
    ax.text(r.espera + r.carga + 0.15, i, f"{r.total:.1f} min".replace(".", ","), va="center", fontsize=8.5)
ax.set_yticks(y, q.index)
ax.set_xlabel("Minutos por viaje en la fase de carguío")
ax.set_title("Más tiempo en cola que cargando: ≈ 480 horas-camión de espera en el mes (6 467 ciclos con telemetría)",
             loc="left", fontsize=10.5)
ax.legend(frameon=False, fontsize=8.5, loc="lower right", ncol=3, bbox_to_anchor=(1, -0.32))
ax.set_xlim(0, 13.5)
fig.tight_layout()
fig.savefig("figuras/cola_carguio.png", dpi=150)
plt.close(fig)
print("ok")
