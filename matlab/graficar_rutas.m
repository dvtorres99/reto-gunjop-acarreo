function graficar_rutas(camiones, min_ciclos, solo_primera)
%GRAFICAR_RUTAS  Recorridos de cada camión por ruta, con telemetría y consumo.
%   graficar_rutas()                       los 6 camiones
%   graficar_rutas("CA01")                 un camión
%   graficar_rutas("CA01", 10, true)       solo la primera ruta (prueba)
%
%   Ruta = zona de carguío / pala -> destino. Cada ruta con >= min_ciclos (10)
%   tiene su figura; las rutas con menos ciclos van juntas en "otras rutas".
%   Todos los ciclos de la ruta se superponen. Donde no llegó telemetría
%   (más de 30 s sin puntos) la línea se corta y queda EN BLANCO.
%   Además: figuras/rutas/<CAM>_consumo_por_ruta.png y consumo_flota.png
%
%   Requiere data/datos_matlab.mat (graficar_ciclo) y out/ciclos_calidad.csv
%   (scripts/calidad_rutas.py).

if nargin < 1 || isempty(camiones), camiones = ["CA01" "CA03" "CA04" "CA13" "CA23" "CA24"]; end
if nargin < 2, min_ciclos = 10; end
if nargin < 3, solo_primera = false; end
camiones = string(camiones);

raiz = fileparts(fileparts(mfilename('fullpath')));
S = load(fullfile(raiz, 'data', 'datos_matlab.mat')); T = S.T; C = S.C;
o = detectImportOptions(fullfile(raiz, 'out', 'ciclos_calidad.csv'), 'TextType', 'string', 'Encoding', 'UTF-8');
o.SelectedVariableNames = {'ciclo_id', 'od', 'cobertura', 'litros', 'n_pts'};
o = setvartype(o, 'od', 'string');
Q = readtable(fullfile(raiz, 'out', 'ciclos_calidad.csv'), o);
C = innerjoin(C, Q, 'Keys', 'ciclo_id');
C.min_total = minutes(C.fin - C.llega_carguio);

GAP = 30;                                   % s: más que esto = sin dato
colF = [0.85 0.33 0.10; 0.64 0.08 0.18; 0.47 0.67 0.19; 0.00 0.45 0.74];
nomF = {'Carguío', 'Viaje cargado', 'Descarga', 'Retorno vacío'};
base = fullfile(raiz, 'figuras', 'rutas'); if ~exist(base, 'dir'), mkdir(base); end
resumen = table();

for cam = camiones
    tc = "CA-" + extractAfter(cam, 2);
    X = T(T.camion == tc, :);
    X.cota(X.cota < 400 | X.cota > 1000) = NaN;     % valores imposibles = sin dato
    X.caudal(X.caudal < 0) = NaN;
    ts = posixtime(X.fecha_hora); n = numel(ts);
    Cc = C(C.camion == cam, :);
    i0 = interp1(ts, 1:n, posixtime(Cc.llega_carguio), 'next', NaN);
    i1 = interp1(ts, 1:n, posixtime(Cc.fin), 'previous', NaN);
    i0(posixtime(Cc.llega_carguio) < ts(1)) = 1;
    Cc.i0 = i0; Cc.i1 = i1;
    Cc.ok = ~isnan(i0) & ~isnan(i1) & i1 > i0;
    hayCota = any(~isnan(X.cota));

    % rutas ordenadas por número de ciclos
    [g, rutas] = findgroups(Cc.od);
    nc = splitapply(@numel, Cc.ciclo_id, g);
    [nc, ord] = sort(nc, 'descend'); rutas = rutas(ord);
    grandes = rutas(nc >= min_ciclos);
    grupos = [num2cell(grandes); {rutas(nc < min_ciclos)}];
    etiquetas = [grandes; sprintf("Otras rutas (%d rutas con menos de %d ciclos)", sum(nc < min_ciclos), min_ciclos)];
    if isempty(grupos{end}), grupos(end) = []; etiquetas(end) = []; end
    dcam = fullfile(base, cam); if ~exist(dcam, 'dir'), mkdir(dcam); end

    for kr = 1:numel(grupos)
        R = Cc(ismember(Cc.od, grupos{kr}), :);
        archivo = fullfile(dcam, sprintf('%s_r%02d.png', cam, kr));
        tope = 25000;
        for intento = 1:4      % si MATLAB no logra dibujarla (sale en blanco), menos puntos
            figura_ruta(R, X, ts, cam, kr, numel(grupos), etiquetas(kr), hayCota, archivo, tope);
            d = dir(archivo); if d.bytes > 15000, break, end
            tope = tope / 2.5; fprintf('  %s en blanco, reintento con %d puntos\n', archivo, round(tope));
        end
        if solo_primera, return, end
    end

    % resumen de consumo por ruta (todas las rutas)
    for kr = 1:numel(rutas)
        R = Cc(Cc.od == rutas(kr), :);
        buenos = R.cobertura >= 90;
        resumen = [resumen; table(cam, rutas(kr), height(R), sum(R.n_pts < 2), sum(buenos), ...
            median(R.litros(buenos), 'omitnan'), median(100 * R.litros(buenos) ./ R.toneladas_reales(buenos), 'omitnan'), ...
            median(R.min_total), mean(R.toneladas_reales, 'omitnan'), ...
            'VariableNames', {'camion', 'ruta', 'ciclos', 'sin_datos', 'completos', 'L_ciclo', 'L_100t', ...
            'min_ciclo', 't_real'})]; %#ok<AGROW>
    end
    figura_consumo(resumen(resumen.camion == cam, :), cam, fullfile(base, sprintf('%s_consumo_por_ruta.png', cam)));
    fprintf('%s listo: %d figuras de ruta\n', cam, numel(grupos));
end
resumen.L_mes_estimado = resumen.L_ciclo .* resumen.ciclos;
writetable(resumen, fullfile(raiz, 'out', 'consumo_por_ruta.csv'), 'Encoding', 'UTF-8');
if numel(camiones) == 6, figura_flota(resumen, fullfile(base, 'consumo_flota.png')); end

% =====================================================================
    function figura_ruta(R, X, ts, cam, kr, nr, etiqueta, hayCota, archivo, tope)
        fig = figure('Color', 'w', 'Position', [20 20 1750 1150], 'Visible', 'off');
        sinDatos = sum(R.n_pts < 2); completos = sum(R.cobertura >= 95);
        annotation(fig, 'textbox', [0 0.955 1 0.045], 'String', sprintf('%s  ·  ruta %d de %d:  %s', cam, kr, nr, etiqueta), ...
            'FontWeight', 'bold', 'FontSize', 14, 'Interpreter', 'none', 'EdgeColor', 'none', 'HorizontalAlignment', 'center');
        annotation(fig, 'textbox', [0 0.93 1 0.03], 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'String', sprintf(['%d ciclos superpuestos  ·  telemetría completa (>= 95 %%): %d  ·  parcial: %d  ·  ' ...
            'sin ningún punto: %d   |   los tramos EN BLANCO son datos que no llegaron (> %d s sin puntos)'], ...
            height(R), completos, height(R) - completos - sinDatos, sinDatos, GAP), 'FontSize', 10.5);

        axM = axes(fig, 'Position', [0.05 0.29 0.42 0.62]); hold(axM, 'on'); grid(axM, 'on'); box(axM, 'on');
        ejes = gobjects(4, 1);
        for e = 1:4, ejes(e) = axes(fig, 'Position', [0.55 0.29 + (4 - e) * 0.16 0.42 0.135]); hold(ejes(e), 'on'); grid(ejes(e), 'on'); box(ejes(e), 'on'); end
        alfa = max(0.08, min(0.6, 12 / height(R)));

        P = cell(4, 2); S4 = cell(4, 4);       % mapa por fase; series por variable
        npts = sum(R.i1(R.ok) - R.i0(R.ok) + 1);
        paso = max(1, ceil(npts / tope));
        for j = 1:height(R)
            if ~R.ok(j), continue, end
            idx = (R.i0(j):R.i1(j))';
            % se adelgaza a 1 de cada 'paso' puntos (render), pero los huecos se marcan
            % con los tiempos originales: un hueco real nunca desaparece
            hueco = [diff(ts(idx)) > GAP; false];
            sel = unique([1:paso:numel(idx), numel(idx)])';
            ch = cumsum([0; hueco]);
            corte = [ch(sel(2:end)) - ch(sel(1:end - 1)) > 0; false];
            idx = idx(sel);
            t = ts(idx); tm = (t - posixtime(R.llega_carguio(j))) / 60;
            dt = [diff(t); 0]; dt(corte) = 0;
            q = X.caudal(idx); qq = q; qq(isnan(qq)) = 0;
            lit = [0; cumsum(qq(1:end - 1) .* dt(1:end - 1) / 3600)];
            ev = posixtime([R.llega_carguio(j) R.sale_cargado(j) R.llega_descarga(j) R.sale_vacio(j) R.fin(j)]);
            fase = discretize(t, ev); fase(isnan(fase)) = 4;
            for f = 1:4
                m = fase == f;
                [a, b] = romper(X.x(idx(m)), X.y(idx(m)), corte(m) | [diff(find(m)) > 1; false]);
                P{f, 1} = [P{f, 1}; a; NaN]; P{f, 2} = [P{f, 2}; b; NaN];
            end
            vars = {X.velocidad(idx), X.cota(idx), q, lit};
            for e = 1:4
                [a, b] = romper(tm, vars{e}, corte);
                S4{e, 1} = [S4{e, 1}; a; NaN]; S4{e, 2} = [S4{e, 2}; b; NaN];
            end
        end
        h = gobjects(4, 1);
        for f = [4 1 3 2]       % viaje cargado al final, encima de todo
            if isempty(P{f, 1}), P{f, 1} = NaN; P{f, 2} = NaN; end
            h(f) = plot(axM, P{f, 1}, P{f, 2}, '-', 'Color', aclarar(colF(f, :), alfa * 2), 'LineWidth', 1.1);
        end
        legend(axM, h, nomF, 'Location', 'northeast');
        xlabel(axM, 'x (m)'); ylabel(axM, 'y (m)');
        title(axM, 'Recorridos (coordenadas de mina)');

        durs = R.min_total; xl = min(max(durs), prctile(durs, 95) * 1.15);
        nfuera = sum(durs > xl);
        nombresE = {'Velocidad (km/h)', 'Cota (m)', 'Caudal (L/h)', 'Combustible acumulado (L)'};
        for e = 1:4
            if isempty(S4{e, 1}), S4{e, 1} = NaN; S4{e, 2} = NaN; end
            plot(ejes(e), S4{e, 1}, S4{e, 2}, '-', 'Color', aclarar([0.1 0.1 0.1], alfa * 3), 'LineWidth', 0.7);
            xlim(ejes(e), [0 max(xl, 1)]); ylabel(ejes(e), nombresE{e});
        end
        xlabel(ejes(4), 'Minutos desde la llegada al carguío');
        if nfuera > 0
            text(ejes(1), 0.99, 0.95, sprintf('%d ciclos duran más de %.0f min (fuera del eje)', nfuera, xl), ...
                'Units', 'normalized', 'HorizontalAlignment', 'right', 'FontSize', 8.5, 'Color', [0.4 0.4 0.4]);
        end
        if ~hayCota
            text(ejes(2), 0.5, 0.5, 'Este camión no envía cota: sin dato', 'Units', 'normalized', ...
                'HorizontalAlignment', 'center', 'Color', [0.7 0 0], 'FontSize', 12);
        end
        if cam == "CA04"
            text(ejes(3), 0.5, 0.92, 'CA04: el caudal marca 0 aun en movimiento (sensor, IRREGULARIDADES T4)', ...
                'Units', 'normalized', 'HorizontalAlignment', 'center', 'Color', [0.7 0 0], 'FontSize', 9);
        end

        % consumo por ciclo
        axH = axes(fig, 'Position', [0.05 0.05 0.42 0.17]); hold(axH, 'on'); grid(axH, 'on'); box(axH, 'on');
        buenos = R.cobertura >= 90;
        L = R.litros(buenos);
        if any(L > 0)
            bordes = linspace(0, max(prctile(L, 99), 1), 31);
            cnt = histcounts(min(L, bordes(end)), bordes);
            bar(axH, (bordes(1:end-1) + bordes(2:end)) / 2, cnt, 1, 'FaceColor', [0.85 0.33 0.10], 'EdgeColor', 'w');
            yl = [0 max(cnt) * 1.15 + 1]; ylim(axH, yl);
            plot(axH, median(L) * [1 1], yl, 'k--', 'LineWidth', 1.3);
            text(axH, median(L), yl(2) * 0.95, sprintf('  mediana %.1f L', median(L)), 'VerticalAlignment', 'top');
        else
            text(axH, 0.5, 0.5, 'Sin ciclos con datos suficientes para medir consumo', 'Units', 'normalized', ...
                'HorizontalAlignment', 'center');
        end
        xlabel(axH, 'Litros por ciclo (solo ciclos con >= 90 % de telemetría)'); ylabel(axH, 'Num. de ciclos');

        axT = axes(fig, 'Position', [0.55 0.03 0.42 0.19]); axis(axT, 'off');
        lt = 100 * R.litros(buenos) ./ R.toneladas_reales(buenos);
        txt = {sprintf('Ciclos: %d   (con >= 90 %% de datos: %d)', height(R), sum(buenos)), ...
               sprintf('Telemetría: completos %d · parciales %d · sin ningún punto %d', completos, ...
                   height(R) - completos - sinDatos, sinDatos), ...
               sprintf('Duración del ciclo: mediana %.1f min  (p10 %.1f · p90 %.1f)', median(durs), ...
                   prctile(durs, 10), prctile(durs, 90)), ...
               sprintf('Toneladas reales: media %.1f t   ·   reportadas: %.1f t', mean(R.toneladas_reales, 'omitnan'), ...
                   mean(R.toneladas, 'omitnan')), ...
               sprintf('Consumo: mediana %.1f L/ciclo  ·  %.1f L cada 100 t', median(L, 'omitnan'), median(lt, 'omitnan')), ...
               sprintf('Consumo estimado del mes en esta ruta: %.0f L  (mediana x %d ciclos)', ...
                   median(L, 'omitnan') * height(R), height(R))};
        text(axT, 0, 0.95, txt, 'Units', 'normalized', 'VerticalAlignment', 'top', 'FontSize', 10.5, ...
            'Interpreter', 'none');
        axis(axM, 'equal');
        exportgraphics(fig, archivo, 'Resolution', 110); close(fig);
    end

    function figura_consumo(Rs, cam, archivo)
        Rs = sortrows(Rs, 'ciclos', 'descend');
        Rs.L_mes = Rs.L_ciclo .* Rs.ciclos;
        Rs = Rs(~isnan(Rs.L_mes), :);
        Rs = sortrows(Rs, 'L_mes', 'descend');
        top = Rs(1:min(25, height(Rs)), :);
        fig = figure('Color', 'w', 'Position', [20 20 1700 1000], 'Visible', 'off');
        tl = tiledlayout(fig, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
        title(tl, sprintf('%s  ·  consumo de combustible por ruta (las 25 de mayor consumo del mes)', cam), ...
            'FontWeight', 'bold', 'FontSize', 14);
        subtitle(tl, 'Litros por ciclo = mediana de los ciclos con >= 90 % de telemetría; consumo del mes = mediana x n.º de ciclos', ...
            'FontSize', 10);
        ax = nexttile(tl); barh(ax, top.L_mes, 'FaceColor', [0.85 0.33 0.10]); set(ax, 'YDir', 'reverse');
        yticks(ax, 1:height(top)); yticklabels(ax, top.ruta); ax.TickLabelInterpreter = 'none';
        xlabel(ax, 'Litros estimados en el mes'); grid(ax, 'on');
        for j = 1:height(top)
            text(ax, top.L_mes(j), j, sprintf('  %.0f L  (%d ciclos)', top.L_mes(j), top.ciclos(j)), 'FontSize', 8.5);
        end
        ax.XLim(2) = max(top.L_mes) * 1.3;
        ax = nexttile(tl); barh(ax, top.L_100t, 'FaceColor', [0.64 0.08 0.18]); set(ax, 'YDir', 'reverse');
        yticks(ax, 1:height(top)); yticklabels(ax, {}); grid(ax, 'on');
        xlabel(ax, 'Litros cada 100 t transportadas (mediana)');
        for j = 1:height(top)
            text(ax, top.L_100t(j), j, sprintf('  %.1f L/ciclo · %.1f L/100t · %.0f min', top.L_ciclo(j), ...
                top.L_100t(j), top.min_ciclo(j)), 'FontSize', 8.5);
        end
        ax.XLim(2) = max(top.L_100t) * 1.6;
        if cam == "CA04"
            text(ax, 0.5, 0.02, 'CA04: caudal subregistra (sensor), valores no comparables', 'Units', 'normalized', ...
                'HorizontalAlignment', 'center', 'Color', [0.7 0 0]);
        end
        exportgraphics(fig, archivo, 'Resolution', 110); close(fig);
    end

    function figura_flota(Rs, archivo)
        cams = unique(Rs.camion, 'stable');
        fig = figure('Color', 'w', 'Position', [20 20 1500 800], 'Visible', 'off');
        tl = tiledlayout(fig, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
        title(tl, 'Flota  ·  consumo estimado del mes y calidad de datos', 'FontWeight', 'bold', 'FontSize', 14);
        Lm = zeros(numel(cams), 1); cob = zeros(numel(cams), 3);
        for i = 1:numel(cams)
            r = Rs(Rs.camion == cams(i), :);
            Lm(i) = sum(r.L_ciclo .* r.ciclos, 'omitnan');
            cob(i, :) = [sum(r.completos), sum(r.ciclos) - sum(r.completos) - sum(r.sin_datos), sum(r.sin_datos)];
        end
        ax = nexttile(tl); b = bar(ax, Lm, 'FaceColor', [0.85 0.33 0.10]); xticklabels(ax, cams); grid(ax, 'on');
        ylabel(ax, 'Litros estimados en el mes'); title(ax, 'Consumo (mediana por ruta x ciclos)');
        text(ax, 1:numel(cams), Lm, compose('%.0f L', Lm), 'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom');
        text(ax, find(cams == "CA04"), 0, {'sensor', 'de caudal', 'falla'}, 'HorizontalAlignment', 'center', ...
            'VerticalAlignment', 'bottom', 'Color', 'w', 'FontWeight', 'bold');
        ax = nexttile(tl); b = bar(ax, cob, 'stacked'); xticklabels(ax, cams); grid(ax, 'on');
        b(1).FaceColor = [0.13 0.55 0.13]; b(2).FaceColor = [0.93 0.69 0.13]; b(3).FaceColor = [0.80 0.10 0.10];
        legend(ax, {'>= 90 % de telemetría', 'parcial', 'sin ningún punto'}, 'Location', 'southoutside', 'Orientation', 'horizontal');
        ylabel(ax, 'Ciclos'); title(ax, 'Ciclos según los datos que llegaron');
        exportgraphics(fig, archivo, 'Resolution', 110); close(fig);
    end
end

function c = aclarar(c, a)
% Color opaco equivalente a 'c' con transparencia 'a' sobre fondo blanco
% (la transparencia real deja la figura en blanco al exportar en modo batch).
a = min(max(a, 0.45), 1);
c = 1 - a * (1 - c);
end

function [a, b] = romper(x, y, corte)
% Inserta NaN después de cada índice marcado en 'corte' para que la línea quede en blanco.
x = x(:); y = y(:); corte = corte(:);
k = find(corte);
if isempty(k), a = x; b = y; return, end
pos = (1:numel(x))' + [0; cumsum(corte(1:end - 1))];
a = NaN(numel(x) + numel(k), 1); b = a;
a(pos) = x; b(pos) = y;
end

