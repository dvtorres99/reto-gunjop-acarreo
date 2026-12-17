function graficar_prueba_peso()
%GRAFICAR_PRUEBA_PESO  ¿toneladas_reales mide algo físico? (datos de scripts/prueba_peso.py)
%   Dentro de la misma ruta (mismo camión, pala y destino), los ciclos se agrupan en
%   5 grupos por su peso real. Si el peso es real: el viaje cargado gasta más y sube
%   más lento con más peso, y el retorno vacío (control) no cambia.
%   Salida: figuras/prueba_peso.png

raiz = fileparts(fileparts(mfilename('fullpath')));
Q = readtable(fullfile(raiz, 'out', 'prueba_peso_quintiles.csv'));
D = readtable(fullfile(raiz, 'out', 'prueba_peso_dispersion.csv'));
txt = fileread(fullfile(raiz, 'out', 'prueba_peso.txt'));

rojo = [0.64 0.08 0.18]; azul = [0.00 0.45 0.74]; nar = [0.85 0.33 0.10];
fig = figure('Color', 'w', 'Position', [20 20 1800 620], 'Visible', 'off');
annotation(fig, 'textbox', [0 0.93 1 0.07], 'EdgeColor', 'none', 'HorizontalAlignment', 'center', ...
    'FontWeight', 'bold', 'FontSize', 15, 'String', ...
    '¿El peso real es una medición física?  Sí: explica el combustible y la velocidad del viaje cargado');
annotation(fig, 'textbox', [0 0.885 1 0.05], 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 10.5, ...
    'String', sprintf(['%d ciclos con telemetría completa de CA01, CA03, CA13 y CA24, comparados solo contra ciclos de su misma ruta ' ...
    '(mismo camión, pala y destino).  Barras = intervalo de confianza 95 %%.'], sum(Q.n)));

% A: dispersión del peso real vs reportado
ax = axes(fig, 'Position', [0.04 0.12 0.27 0.68]); hold(ax, 'on'); box(ax, 'on'); grid(ax, 'on');
e = -40:2:40;
histogram(ax, D.peso_rep_rel, e, 'FaceColor', nar, 'EdgeColor', 'w', 'DisplayName', 'reportado por despacho');
histogram(ax, D.peso_rel, e, 'FaceColor', [0.2 0.2 0.2], 'FaceAlpha', 0.55, 'EdgeColor', 'w', 'DisplayName', 'real (toneladas\_reales)');
xlabel(ax, 'Peso del ciclo menos el promedio de su ruta (t)'); ylabel(ax, 'Ciclos');
title(ax, 'A.  El despacho reporta casi siempre lo mismo', 'FontSize', 11);
legend(ax, 'Location', 'northeast');
text(ax, -38, max(ylim(ax)) * 0.6, sprintf('real: ±%.1f t\nreportado: ±%.1f t', std(D.peso_rel, 'omitnan'), std(D.peso_rep_rel, 'omitnan')), 'FontSize', 10);

% B: combustible cargado vs vacío
ax = axes(fig, 'Position', [0.37 0.12 0.27 0.68]); hold(ax, 'on'); box(ax, 'on'); grid(ax, 'on');
errorbar(ax, Q.peso_rel, Q.L_ida, Q.L_ida_ic, '-o', 'Color', rojo, 'MarkerFaceColor', rojo, 'LineWidth', 1.8, ...
    'DisplayName', 'viaje cargado');
errorbar(ax, Q.peso_rel + 0.4, Q.L_ret, Q.L_ret_ic, '--s', 'Color', azul, 'MarkerFaceColor', azul, 'LineWidth', 1.4, ...
    'DisplayName', 'retorno vacío (control)');
yline(ax, 0, 'k:', 'HandleVisibility', 'off');
xlabel(ax, 'Peso real respecto al promedio de su ruta (t)'); ylabel(ax, 'Combustible en movimiento vs. promedio de la ruta (%)');
title(ax, 'B.  Más peso, más combustible, solo cuando va cargado', 'FontSize', 11);
legend(ax, 'Location', 'northwest');
s = regexp(txt, 'VIAJE CARGADO  litros:  ([+\-\d.]+) %/t   IC95 \[([+\-\d.]+), ([+\-\d.]+)\]', 'tokens', 'once');
text(ax, 0, min(ylim(ax)) + 0.08 * diff(ylim(ax)), sprintf('cargado: %s %% por tonelada  (IC95 %s a %s)', s{:}), ...
    'HorizontalAlignment', 'center', 'FontSize', 9.5, 'Color', rojo);

% C: velocidad subiendo
ax = axes(fig, 'Position', [0.70 0.12 0.27 0.68]); hold(ax, 'on'); box(ax, 'on'); grid(ax, 'on');
errorbar(ax, Q.peso_rel, Q.v_sube_ida, Q.v_sube_ida_ic, '-o', 'Color', rojo, 'MarkerFaceColor', rojo, 'LineWidth', 1.8, ...
    'DisplayName', 'subiendo cargado');
errorbar(ax, Q.peso_rel + 0.4, Q.v_sube_ret, Q.v_sube_ret_ic, '--s', 'Color', azul, 'MarkerFaceColor', azul, 'LineWidth', 1.4, ...
    'DisplayName', 'subiendo vacío (control)');
yline(ax, 0, 'k:', 'HandleVisibility', 'off');
xlabel(ax, 'Peso real respecto al promedio de su ruta (t)'); ylabel(ax, 'Velocidad en subida vs. promedio de la ruta (%)');
title(ax, 'C.  Más peso, sube más lento (solo cargado)', 'FontSize', 11);
legend(ax, 'Location', 'northeast');

exportgraphics(fig, fullfile(raiz, 'figuras', 'prueba_peso.png'), 'Resolution', 130); close(fig);
end
