function graficar_galeria(camiones, min_ciclos, max_paginas)
%GRAFICAR_GALERIA  Galería por ruta: cada ciclo en su propio panel (no superpuestos).
%   graficar_galeria()                    los 6 camiones
%   graficar_galeria({'CA01'}, 10, 1)     prueba: solo la primera página de la primera ruta
%
%   Ruta = zona de carguío / pala -> destino. Rutas con >= min_ciclos (10) tienen su
%   galería; las demás van juntas en "otras rutas". 20 ciclos por página, en orden
%   cronológico. Cada panel: recorrido (mapa), velocidad y combustible acumulado.
%   Donde no llegó telemetría (> 30 s sin puntos) la línea se corta: queda EN BLANCO.
%   Salida: figuras/galeria/<CAM>/<CAM>_r<NN>_p<PP>.png

if nargin < 1 || isempty(camiones), camiones = {'CA01', 'CA03', 'CA04', 'CA13', 'CA23', 'CA24'}; end
if nargin < 2, min_ciclos = 10; end
if nargin < 3, max_paginas = Inf; end
camiones = string(camiones);

raiz = fileparts(fileparts(mfilename('fullpath')));
S = load(fullfile(raiz, 'data', 'datos_matlab.mat')); T = S.T; C = S.C;
o = detectImportOptions(fullfile(raiz, 'out', 'ciclos_calidad.csv'), 'TextType', 'string', 'Encoding', 'UTF-8');
o.SelectedVariableNames = {'ciclo_id', 'od', 'cobertura', 'litros', 'n_pts'};
o = setvartype(o, 'od', 'string');
C = innerjoin(C, readtable(fullfile(raiz, 'out', 'ciclos_calidad.csv'), o), 'Keys', 'ciclo_id');

GAP = 30; NC = 5; NF = 4; POR_PAG = NC * NF;
colF = [0.85 0.33 0.10; 0.75 0.05 0.15; 0.30 0.60 0.10; 0.00 0.45 0.74];
base = fullfile(raiz, 'figuras', 'galeria');

for cam = camiones
    X = T(T.camion == "CA-" + extractAfter(cam, 2), :);
    X.caudal(X.caudal < 0) = NaN;
    ts = posixtime(X.fecha_hora); n = numel(ts);
    Cc = sortrows(C(C.camion == cam, :), 'llega_carguio');
    Cc.i0 = interp1(ts, 1:n, posixtime(Cc.llega_carguio), 'next', NaN);
    Cc.i1 = interp1(ts, 1:n, posixtime(Cc.fin), 'previous', NaN);
    Cc.ok = ~isnan(Cc.i0) & ~isnan(Cc.i1) & Cc.i1 > Cc.i0;

    [g, rutas] = findgroups(Cc.od);
    nc = splitapply(@numel, Cc.ciclo_id, g);
    [nc, ord] = sort(nc, 'descend'); rutas = rutas(ord);
    grupos = num2cell(rutas(nc >= min_ciclos));
    etiq = rutas(nc >= min_ciclos);
    if any(nc < min_ciclos)
        grupos{end + 1} = rutas(nc < min_ciclos); %#ok<AGROW>
        etiq(end + 1) = sprintf("Otras rutas (%d rutas con menos de %d ciclos)", sum(nc < min_ciclos), min_ciclos); %#ok<AGROW>
    end
    dcam = fullfile(base, cam); if ~exist(dcam, 'dir'), mkdir(dcam); end

    for kr = 1:numel(grupos)
        R = Cc(ismember(Cc.od, grupos{kr}), :);
        % escalas comunes en toda la ruta para poder comparar paneles
        idxR = cell2mat(arrayfun(@(a, b) (a:b)', R.i0(R.ok), R.i1(R.ok), 'UniformOutput', false));
        if isempty(idxR), lim = [0 1 0 1]; else
            lim = [prctile(X.x(idxR), [0.5 99.5]); prctile(X.y(idxR), [0.5 99.5])]'; lim = lim(:)';
            lim = lim + [-1 1 -1 1] * 60;
        end
        Lmax = max(5, prctile(R.litros(R.cobertura >= 90), 98));
        npag = ceil(height(R) / POR_PAG);
        for p = 1:min(npag, max_paginas)
            filas = (p - 1) * POR_PAG + 1 : min(p * POR_PAG, height(R));
            pagina(R(filas, :), X, ts, cam, kr, numel(grupos), etiq(kr), p, npag, height(R), lim, Lmax, ...
                fullfile(dcam, sprintf('%s_r%02d_p%02d.png', cam, kr, p)));
        end
        if max_paginas < Inf, return, end
    end
    fprintf('%s listo: %d rutas\n', cam, numel(grupos));
end

% ---------------------------------------------------------------------
    function pagina(R, X, ts, cam, kr, nr, etiqueta, p, npag, ntot, lim, Lmax, archivo)
        fig = figure('Color', 'w', 'Position', [10 10 2200 1500], 'Visible', 'off');
        annotation(fig, 'textbox', [0 0.965 1 0.035], 'String', ...
            sprintf('%s  ·  ruta %d de %d:  %s   ·   página %d de %d  (%d ciclos)', cam, kr, nr, etiqueta, p, npag, ntot), ...
            'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontWeight', 'bold', 'FontSize', 15, 'Interpreter', 'none');
        annotation(fig, 'textbox', [0 0.945 1 0.022], 'EdgeColor', 'none', 'HorizontalAlignment', 'center', 'FontSize', 10.5, ...
            'String', ['Mapa: naranja = carguío · rojo = viaje cargado · verde = descarga · azul = retorno vacío.   ' ...
            'Derecha: velocidad (km/h) y combustible acumulado (L).   EN BLANCO = datos que no llegaron (> 30 s sin puntos).']);
        W = 1 / NC; H = 0.935 / NF;
        for j = 1:height(R)
            c = mod(j - 1, NC); f = floor((j - 1) / NC);
            x0 = c * W; y0 = 0.935 - (f + 1) * H;
            r = R(j, :);
            col = [0 0 0]; if r.cobertura < 50, col = [0.75 0 0]; elseif r.cobertura < 95, col = [0.8 0.45 0]; end
            annotation(fig, 'textbox', [x0 + 0.004, y0 + H - 0.028, W - 0.008, 0.026], 'EdgeColor', 'none', ...
                'FontSize', 9, 'Interpreter', 'none', 'Color', col, 'String', ...
                sprintf('%d · %s %s · %.0f min · %.0f t · %s · datos %.0f%%', r.ciclo_id, ...
                datestr(r.llega_carguio, 'dd-mmm HH:MM'), r.turno, minutes(r.fin - r.llega_carguio), ...
                r.toneladas_reales, litros_txt(r), r.cobertura));
            hu = H - 0.045;      % alto útil de la celda
            axM = axes(fig, 'Position', [x0 + 0.006, y0 + 0.016 + hu * 0.45, W - 0.012, hu * 0.53]);
            axV = axes(fig, 'Position', [x0 + 0.018, y0 + 0.016, W * 0.42, hu * 0.36]);
            axL = axes(fig, 'Position', [x0 + 0.018 + W * 0.50, y0 + 0.016, W * 0.42, hu * 0.36]);
            for a = [axM axV axL]
                hold(a, 'on'); box(a, 'on'); set(a, 'FontSize', 7, 'XGrid', 'on', 'YGrid', 'on');
            end
            set(axM, 'XTickLabel', [], 'YTickLabel', []);
            axis(axM, 'equal'); axis(axM, lim);
            dur = minutes(r.fin - r.llega_carguio);
            xlim(axV, [0 max(dur, 1)]); ylim(axV, [0 60]); xlim(axL, [0 max(dur, 1)]); ylim(axL, [0 Lmax]);
            title(axV, 'velocidad (km/h)', 'FontSize', 7, 'FontWeight', 'normal');
            title(axL, 'combustible (L)', 'FontSize', 7, 'FontWeight', 'normal');
            if ~r.ok
                text(axM, mean(lim(1:2)), mean(lim(3:4)), 'SIN TELEMETRÍA', 'HorizontalAlignment', 'center', ...
                    'Color', [0.75 0 0], 'FontWeight', 'bold', 'FontSize', 9);
                continue
            end
            idx = (r.i0:r.i1)'; t = ts(idx); tm = (t - posixtime(r.llega_carguio)) / 60;
            corte = [diff(t) > GAP; false];
            ev = posixtime([r.llega_carguio r.sale_cargado r.llega_descarga r.sale_vacio r.fin]);
            fase = discretize(t, ev); fase(isnan(fase)) = 4;
            for k = 1:4
                m = fase == k;
                cm = corte(m) | [diff(find(m)) > 1; false];
                [a, b] = romper(X.x(idx(m)), X.y(idx(m)), cm);
                plot(axM, a, b, '-', 'Color', colF(k, :), 'LineWidth', 1.1);
                [a, b] = romper(tm(m), X.velocidad(idx(m)), cm);
                plot(axV, a, b, '-', 'Color', colF(k, :), 'LineWidth', 0.9);
            end
            dt = [diff(t); 0]; dt(corte) = 0;
            q = X.caudal(idx); q(isnan(q)) = 0;
            lit = [0; cumsum(q(1:end - 1) .* dt(1:end - 1) / 3600)];
            [a, b] = romper(tm, lit, corte);
            plot(axL, a, b, '-', 'Color', [0.2 0.2 0.2], 'LineWidth', 1.2);
            xline(axV, (ev(2:4) - ev(1)) / 60, ':', 'Color', [0.5 0.5 0.5]);
            xline(axL, (ev(2:4) - ev(1)) / 60, ':', 'Color', [0.5 0.5 0.5]);
        end
        exportgraphics(fig, archivo, 'Resolution', 90); close(fig);
    end
end

function s = litros_txt(r)
if r.cobertura >= 90, s = sprintf('%.1f L', r.litros); else, s = sprintf('%.1f L*', r.litros); end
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
