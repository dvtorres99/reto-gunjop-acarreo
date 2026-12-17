function graficar_calidad()
%GRAFICAR_CALIDAD  Por camión: mejor ciclo, peor por datos y peor por consumo.
%   Lee out/seleccion_calidad.csv y out/corredores.csv (scripts/calidad_rutas.py y
%   scripts/seleccion_calidad.py) y la caché data/datos_matlab.mat (graficar_ciclo).
%   Genera figuras/calidad_<CAM>.png

raiz = fileparts(fileparts(mfilename('fullpath')));
S = load(fullfile(raiz, 'data', 'datos_matlab.mat')); T = S.T; C = S.C;
o = detectImportOptions(fullfile(raiz, 'out', 'seleccion_calidad.csv'), 'TextType', 'string', 'Encoding', 'UTF-8');
o = setvartype(o, {'camion', 'tipo', 'operador', 'turno', 'carguio', 'pala', 'descarga', 'od', 'llega_carguio'}, 'string');
M = readtable(fullfile(raiz, 'out', 'seleccion_calidad.csv'), o);
o = detectImportOptions(fullfile(raiz, 'out', 'corredores.csv'), 'TextType', 'string', 'Encoding', 'UTF-8');
o = setvartype(o, 'od', 'string');
K = readtable(fullfile(raiz, 'out', 'corredores.csv'), o);

tipos  = ["mejor", "peor_datos", "peor_consumo"];
nombre = containers.Map(tipos, {'MEJOR', 'PEOR POR DATOS', 'PEOR POR CONSUMO'});
color  = containers.Map(tipos, {[0.13 0.55 0.13], [0.93 0.55 0.05], [0.80 0.10 0.10]});
outdir = fullfile(raiz, 'figuras'); if ~exist(outdir, 'dir'), mkdir(outdir); end

for cam = unique(M.camion, 'stable')'
    mm = M(M.camion == cam, :);
    fig = figure('Color', 'w', 'Position', [30 30 1700 1150], 'Visible', 'off');
    tl = tiledlayout(fig, 6, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
    title(tl, sprintf('%s  ·  mejor ciclo, peor por datos y peor por consumo   (%d ciclos; %d sin ningún punto de telemetría)', ...
        cam, mm.n_ciclos(1), mm.sin_telemetria(1)), 'FontWeight', 'bold', 'FontSize', 14, 'Interpreter', 'none');

    axM = nexttile(tl, 1, [4 1]); hold(axM, 'on'); grid(axM, 'on'); box(axM, 'on'); axis(axM, 'equal');
    axD = nexttile(tl, 2); hold(axD, 'on'); box(axD, 'on');
    axV = nexttile(tl, 4); hold(axV, 'on'); grid(axV, 'on'); box(axV, 'on');
    axL = nexttile(tl, 6, [2 1]); hold(axL, 'on'); grid(axL, 'on'); box(axL, 'on');

    % corredor normal de la ruta de cada ciclo, en un tono claro de su color
    for r = 1:height(mm)
        k = K(K.od == mm.od(r), :);
        if ~isempty(k)
            scatter(axM, k.x, k.y, 16, 0.25 * color(mm.tipo(r)) + 0.75, 's', 'filled', ...
                'DisplayName', sprintf('Ruta normal de %s', mm.od(r)));
        end
    end
    xmax = 0; filas = {};
    for r = 1:height(mm)
        f = mm(r, :); tp = f.tipo; col = color(tp);
        c = C(C.ciclo_id == f.ciclo_id, :);
        ev = [c.llega_carguio, c.sale_cargado, c.llega_descarga, c.sale_vacio, c.fin];
        X = T(T.camion == "CA-" + extractAfter(cam, 2) & T.fecha_hora >= ev(1) & T.fecha_hora <= ev(end), :);
        X.caudal(X.caudal < 0) = NaN;
        dur = minutes(ev(end) - ev(1)); xmax = max(xmax, dur);
        tm = minutes(X.fecha_hora - ev(1));
        lbl = sprintf('%s · ciclo %d', nombre(tp), f.ciclo_id);

        % mapa: viaje cargado grueso, resto fino
        enIda = X.fecha_hora >= ev(2) & X.fecha_hora <= ev(3);
        plot(axM, X.x, X.y, '-', 'Color', [col 0.45], 'LineWidth', 0.8, 'HandleVisibility', 'off');
        plot(axM, X.x(enIda), X.y(enIda), '.-', 'Color', col, 'LineWidth', 2, 'MarkerSize', 8, 'DisplayName', lbl);

        % disponibilidad de datos: barra por ciclo, rojo = hueco > 30 s
        y0 = 4 - r;
        bordes = [0; tm; dur];
        for j = 1:numel(bordes) - 1
            d = bordes(j + 1) - bordes(j);
            if d > 0.51     % > 30 s
                rectangle(axD, 'Position', [bordes(j), y0 - 0.3, d, 0.6], 'FaceColor', [1 0.75 0.75], 'EdgeColor', 'none');
            end
        end
        plot(axD, tm, y0 * ones(size(tm)), '|', 'Color', col, 'MarkerSize', 9);
        plot(axD, [dur dur], y0 + [-0.35 0.35], 'k-', 'LineWidth', 1.5);
        text(axD, dur + xmax * 0.005, y0, sprintf(' %.0f %%', f.cobertura), 'FontSize', 9, 'FontWeight', 'bold', 'Color', col);

        plot(axV, tm, X.velocidad, '-', 'Color', col, 'LineWidth', 1.1, 'DisplayName', lbl);
        dt = [0; seconds(diff(X.fecha_hora))]; dt(dt > 30) = 0;
        q = fillmissing(X.caudal, 'previous'); q(isnan(q)) = 0;
        plot(axL, tm, cumsum(q .* dt / 3600), '-', 'Color', col, 'LineWidth', 1.8, 'DisplayName', lbl);

        filas(end + 1, :) = {nombre(tp), sprintf('%d', f.ciclo_id), ...
            sprintf('%s %s', extractBefore(f.llega_carguio, 17), f.turno), ...
            char(f.carguio + " / " + f.pala + " → " + f.descarga), ...
            sprintf('%.1f t (%.1f)', f.toneladas_reales, f.toneladas), sprintf('%.1f min', dur), ...
            sprintf('%.0f %%  ·  %d pts  ·  hueco máx %.0f s', f.cobertura, f.n_pts, f.hueco_max_s), ...
            sprintf('%.1f %%', f.fallas_pct), fmt(f.fuera_ruta, '%.0f %%'), ...
            sprintf('%.1f L  ·  %.1f L/100 t', f.litros, 100 * f.l_por_t), fmt(f.exceso_pct, '%+.0f %%')}; %#ok<AGROW>
    end
    legend(axM, 'Location', 'best', 'FontSize', 9, 'Interpreter', 'none');
    title(axM, 'Recorrido (grueso = viaje cargado; cuadros claros = ruta normal de cada ciclo)');
    xlabel(axM, 'x (m)'); ylabel(axM, 'y (m)');

    yticks(axD, 1:3); yticklabels(axD, {'P. CONSUMO', 'P. DATOS', 'MEJOR'});
    ylim(axD, [0.4 3.6]); xlim(axD, [0 xmax * 1.07]);
    title(axD, 'Datos recibidos (| = punto de telemetría, rosado = hueco > 30 s, % = cobertura)');
    ylabel(axV, 'Velocidad (km/h)'); ylabel(axL, 'Combustible acumulado (L)');
    xlabel(axL, 'Minutos desde la llegada al carguío');
    for ax = [axV axL], xlim(ax, [0 xmax * 1.07]); end
    legend(axV, 'Location', 'northeast', 'FontSize', 8, 'Interpreter', 'none');
    if cam == "CA04"
        text(axL, 0.02, 0.95, {'Sin "peor por consumo": el caudal de CA04 marca 0 en el 70 % de sus puntos', ...
            '(27 % aun a > 20 km/h), su consumo no es comparable (IRREGULARIDADES T4)'}, 'Units', 'normalized', ...
            'VerticalAlignment', 'top', 'Color', [0.6 0 0], 'FontSize', 9);
    end

    % --- Tabla de indicadores ---
    axT = nexttile(tl, 9, [2 2]); axis(axT, 'off');
    campos = {'', 'Ciclo', 'Fecha / turno', 'Ruta (zona / pala → destino)', 'Toneladas reales (reportadas)', 'Duración', ...
              'Telemetría', 'Fallas de sensor', 'Fuera de ruta normal', 'Combustible', 'Consumo vs mediana de su ruta'};
    xs = [0 0.20 0.47 0.74];
    for j = 1:numel(campos)
        y = 1 - (j - 0.5) / numel(campos);
        text(axT, xs(1), y, campos{j}, 'Units', 'normalized', 'FontWeight', 'bold', 'FontSize', 9.5);
        for r = 1:size(filas, 1)
            v = filas{r, j};
            text(axT, xs(r + 1), y, v, 'Units', 'normalized', 'FontSize', 9.5, 'Interpreter', 'none', ...
                'Color', color(mm.tipo(r)), 'FontWeight', ifelse(j == 1, 'bold', 'normal'));
        end
    end
    f = fullfile(outdir, sprintf('calidad_%s.png', cam));
    exportgraphics(fig, f, 'Resolution', 120); close(fig);
    fprintf('%s\n', f);
end
end

function s = fmt(v, p)
if isnan(v), s = 'sin dato'; else, s = sprintf(p, v); end
end

function r = ifelse(c, a, b)
if c, r = a; else, r = b; end
end
