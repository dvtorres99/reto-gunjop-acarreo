function graficar_mejor_peor()
%GRAFICAR_MEJOR_PEOR  Compara el mejor y el peor ciclo de cada camión con su telemetría.
%   Lee out/mejor_peor.csv (generado por scripts/mejor_peor.py) y la caché de
%   datos de graficar_ciclo. Genera figuras/mejor_peor_<CAM>.png y
%   figuras/mejor_peor_resumen.png

raiz = fileparts(fileparts(mfilename('fullpath')));
S = load(fullfile(raiz, 'data', 'datos_matlab.mat'));   % creada por graficar_ciclo
T = S.T;
o = detectImportOptions(fullfile(raiz, 'out', 'mejor_peor.csv'), 'TextType', 'string', 'Encoding', 'UTF-8');
o = setvartype(o, {'camion', 'tipo', 'operador', 'turno', 'pala', 'llega_carguio'}, 'string');
M = readtable(fullfile(raiz, 'out', 'mejor_peor.csv'), o);
C = S.C;

colTipo = struct('mejor', [0.13 0.55 0.13], 'peor', [0.80 0.10 0.10]);
colFase = [0.85 0.33 0.10; 0.64 0.08 0.18; 0.47 0.67 0.19; 0.00 0.45 0.74];
nomFase = {'Carguío', 'Viaje cargado', 'Descarga', 'Retorno vacío'};
outdir = fullfile(raiz, 'figuras'); if ~exist(outdir, 'dir'), mkdir(outdir); end

camiones = unique(M.camion, 'stable');
for ic = 1:numel(camiones)
    cam = camiones(ic);
    fig = figure('Color', 'w', 'Position', [40 40 1600 1100], 'Visible', 'off');
    tl = tiledlayout(fig, 5, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
    mm = M(M.camion == cam, :);
    title(tl, sprintf('%s  ·  mejor vs peor ciclo en TAJO JUSTA → BOT-700-DES_RAM_S  (%d ciclos válidos, mediana %.1f min y %.0f t/h)', ...
        cam, mm.n_validos(1), mm.min_mediana(1), mm.t_h_mediana(1)), 'FontWeight', 'bold', 'FontSize', 14, 'Interpreter', 'none');

    axMap = nexttile(tl, 1, [3 1]); hold(axMap, 'on'); grid(axMap, 'on'); box(axMap, 'on');
    axV = nexttile(tl, 2); axZ = nexttile(tl, 4); axL = nexttile(tl, 6);
    for ax = [axV axZ axL], hold(ax, 'on'); grid(ax, 'on'); box(ax, 'on'); end

    dat = struct(); hayCota = false;
    for tipo = ["peor", "mejor"]
        f = mm(mm.tipo == tipo, :);
        c = C(C.ciclo_id == f.ciclo_id, :);
        ev = [c.llega_carguio, c.sale_cargado, c.llega_descarga, c.sale_vacio, c.fin];
        tc = "CA-" + extractAfter(cam, 2);
        X = T(T.camion == tc & T.fecha_hora >= ev(1) & T.fecha_hora <= ev(end), :);
        X.cota(X.cota < 400 | X.cota > 1000) = NaN;
        X.caudal(X.caudal < 0) = NaN;
        tm = minutes(X.fecha_hora - ev(1));
        em = minutes(ev - ev(1));
        dt = [0; seconds(diff(X.fecha_hora))]; dt(dt > 30) = 0;
        q = fillmissing(X.caudal, 'previous'); q(isnan(q)) = 0;
        lit = cumsum(q .* dt / 3600);
        col = colTipo.(tipo);
        lbl = sprintf('%s: ciclo %d', upper(tipo), f.ciclo_id);

        plot(axMap, X.x, X.y, '.-', 'Color', col, 'LineWidth', 1.4, 'MarkerSize', 7, 'DisplayName', lbl);
        % puntos detenidos > 60 s acumulados: marcarlos en el mapa
        par = X.velocidad < 1;
        plot(axMap, X.x(par), X.y(par), 'o', 'Color', col, 'MarkerSize', 5, 'HandleVisibility', 'off');

        plot(axV, tm, X.velocidad, '-', 'Color', col, 'LineWidth', 1.1, 'DisplayName', lbl);
        plot(axZ, tm, X.cota, '-', 'Color', col, 'LineWidth', 1.4, 'DisplayName', lbl);
        plot(axL, tm, lit, '-', 'Color', col, 'LineWidth', 1.8, 'DisplayName', lbl);
        for ax = [axV axZ axL]
            xline(ax, em(2:4), '--', 'Color', col, 'LineWidth', 0.8, 'HandleVisibility', 'off');
        end
        hayCota = hayCota || any(~isnan(X.cota));
        dat.(tipo) = struct('f', f, 'em', em, 'lit', lit(end));
    end
    % inicio/fin
    legend(axMap, 'Location', 'best'); axis(axMap, 'equal'); xlabel(axMap, 'x (m)'); ylabel(axMap, 'y (m)');
    title(axMap, 'Recorrido (círculos = detenido)');
    ylabel(axV, 'Velocidad (km/h)'); ylabel(axZ, 'Cota (m)'); ylabel(axL, 'Combustible (L)');
    xlabel(axL, 'Minutos desde la llegada al carguío  (líneas punteadas = cambio de fase)');
    legend(axV, 'Location', 'northeast');
    xmax = max(dat.peor.em(end), dat.mejor.em(end));
    for ax = [axV axZ axL], xlim(ax, [0 xmax]); end
    if ~hayCota
        text(axZ, xmax / 2, 0.5, 'Este camión no registra cota', 'Units', 'data', ...
            'HorizontalAlignment', 'center', 'Color', [0.6 0 0], 'FontSize', 12); ylim(axZ, [0 1]);
    end
    if dat.peor.lit < 1 && dat.mejor.lit < 1
        text(axL, xmax / 2, 0.5, 'Caudal de este camión registra 0 (sensor, ver IRREGULARIDADES T4)', ...
            'HorizontalAlignment', 'center', 'Color', [0.6 0 0], 'FontSize', 11); ylim(axL, [0 1]);
    end

    % --- Barras de fases ---
    axB = nexttile(tl, 7, [1 2]); hold(axB, 'on'); box(axB, 'on'); grid(axB, 'on');
    dur = [diff(dat.mejor.em); diff(dat.peor.em)];
    b = barh(axB, [1 2], dur, 'stacked', 'BarWidth', 0.6);
    for k = 1:4, b(k).FaceColor = colFase(k, :); b(k).DisplayName = nomFase{k}; end
    for r = 1:2
        x0 = 0;
        for k = 1:4
            if dur(r, k) > 1.2
                text(axB, x0 + dur(r, k) / 2, r, sprintf('%.1f', dur(r, k)), 'HorizontalAlignment', 'center', ...
                    'Color', 'w', 'FontWeight', 'bold', 'FontSize', 9);
            end
            x0 = x0 + dur(r, k);
        end
        text(axB, x0 + xmax * 0.01, r, sprintf('%.1f min', x0), 'FontWeight', 'bold');
    end
    yticks(axB, [1 2]); yticklabels(axB, {'MEJOR', 'PEOR'}); set(axB, 'YDir', 'reverse');
    xlim(axB, [0 xmax * 1.08]); xlabel(axB, 'Minutos por fase');
    legend(axB, 'Location', 'southeast', 'Orientation', 'horizontal');

    % --- Tabla resumen ---
    axT = nexttile(tl, 9, [1 2]); axis(axT, 'off');
    filas = {'', 'MEJOR', 'PEOR'};
    campos = {'Ciclo', 'Fecha / turno', 'Operador', 'Pala', 'Toneladas reales (reportadas)', 'Duración ciclo', ...
              'Productividad', 'Combustible', 'Distancia', 'Detenido en carguío / cargado / descarga / retorno'};
    vals = cell(2, numel(campos));
    tps = ["mejor", "peor"];
    for r = 1:2
        f = dat.(tps(r)).f;
        vals(r, :) = {sprintf('%d', f.ciclo_id), sprintf('%s  %s', extractBefore(f.llega_carguio, 17), f.turno), ...
            char(f.operador), char(f.pala), sprintf('%.1f t  (%.1f)', f.toneladas_reales, f.toneladas), ...
            sprintf('%.1f min', f.min_total), sprintf('%.0f t/h', f.t_h), sprintf('%.1f L', f.litros), ...
            sprintf('%.1f km', f.dist_km), sprintf('%.0f / %.0f / %.0f / %.0f s', f.par_carga, f.par_ida, f.par_descarga, f.par_retorno)};
    end
    xs = [0.00 0.30 0.62];
    for j = 1:numel(campos)
        y = 1 - (j - 0.5) / numel(campos);
        text(axT, xs(1), y, campos{j}, 'FontWeight', 'bold', 'FontSize', 9.5, 'Units', 'normalized');
        text(axT, xs(2), y, vals{1, j}, 'Color', colTipo.mejor, 'FontSize', 9.5, 'Units', 'normalized', 'Interpreter', 'none');
        text(axT, xs(3), y, vals{2, j}, 'Color', colTipo.peor, 'FontSize', 9.5, 'Units', 'normalized', 'Interpreter', 'none');
    end
    f = fullfile(outdir, sprintf('mejor_peor_%s.png', cam));
    exportgraphics(fig, f, 'Resolution', 130); close(fig);
    fprintf('%s\n', f);
end

% --- Resumen de los 6 camiones ---
fig = figure('Color', 'w', 'Position', [40 40 1500 800], 'Visible', 'off');
ax = axes(fig); hold(ax, 'on'); box(ax, 'on'); grid(ax, 'on');
etq = strings(0); D = [];
for ic = 1:numel(camiones)
    for tipo = ["mejor", "peor"]
        f = M(M.camion == camiones(ic) & M.tipo == tipo, :);
        D(end + 1, :) = [f.min_carga f.min_ida f.min_descarga f.min_retorno]; %#ok<AGROW>
        etq(end + 1) = sprintf('%s %s', camiones(ic), upper(tipo)); %#ok<AGROW>
    end
end
b = barh(ax, D, 'stacked', 'BarWidth', 0.7);
for k = 1:4, b(k).FaceColor = colFase(k, :); b(k).DisplayName = nomFase{k}; end
for r = 1:size(D, 1)
    text(ax, sum(D(r, :)) + 0.8, r, sprintf('%.1f min', sum(D(r, :))), 'FontWeight', 'bold');
end
yticks(ax, 1:numel(etq)); yticklabels(ax, etq); set(ax, 'YDir', 'reverse');
xline(ax, M.min_mediana(1), ':', sprintf('mediana %.1f min', M.min_mediana(1)), 'LineWidth', 1.2, ...
    'HandleVisibility', 'off', 'LabelVerticalAlignment', 'bottom', 'LabelOrientation', 'horizontal');
xlabel(ax, 'Minutos por fase'); legend(ax, 'Location', 'southeast');
title(ax, 'Mejor y peor ciclo de cada camión  ·  ruta TAJO JUSTA → BOT-700-DES_RAM_S', 'Interpreter', 'none');
f = fullfile(outdir, 'mejor_peor_resumen.png');
exportgraphics(fig, f, 'Resolution', 130); close(fig);
fprintf('%s\n', f);
end
