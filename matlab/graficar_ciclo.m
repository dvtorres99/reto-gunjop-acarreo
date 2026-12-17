function graficar_ciclo(ciclo_id, margen_min, archivo, nota, ocultar_operador)
%GRAFICAR_CICLO  Grafica un ciclo de acarreo con su telemetría.
%   graficar_ciclo(2331599)        ciclo típico de CA01 (por defecto)
%   graficar_ciclo(ID, margen_min) agrega minutos de contexto antes/después
%
%   Lee data/export/ciclos.csv.gz y telemetria.csv.gz (la primera vez los
%   descomprime y guarda una caché .mat en data/). Guarda la figura en
%   figuras/ciclo_<ID>.png

if nargin < 1, ciclo_id = 2331599; end
if nargin < 2, margen_min = 1; end
if nargin < 3, archivo = ''; end
if nargin < 4, nota = ''; end
if nargin < 5, ocultar_operador = false; end

raiz = fileparts(fileparts(mfilename('fullpath')));
[C, T] = cargar_datos(raiz);

c = C(C.ciclo_id == ciclo_id, :);
if isempty(c), error('No existe el ciclo %d', ciclo_id); end
cam = "CA-" + extractAfter(c.camion, 2);            % CA01 -> CA-01
eventos = [c.llega_carguio, c.sale_cargado, c.llega_descarga, c.sale_vacio, c.fin];
t0 = eventos(1);
ventana = [t0 - minutes(margen_min), eventos(end) + minutes(margen_min)];

T = T(T.camion == cam & T.fecha_hora >= ventana(1) & T.fecha_hora <= ventana(2), :);
if height(T) < 5, error('El ciclo %d casi no tiene telemetría (%d puntos)', ciclo_id, height(T)); end

% Limpieza mínima (ver IRREGULARIDADES.md)
T.cota(T.cota < 400 | T.cota > 1000) = NaN;
T.caudal(T.caudal < 0) = NaN;

tm = minutes(T.fecha_hora - t0);                    % minutos desde llegada a carguío
hueco = [diff(T.fecha_hora) > seconds(30); false];  % tras este punto no llegaron datos
em = minutes(eventos - t0);

% Fase de cada punto: 0 fuera del ciclo, 1..4 dentro
fase = zeros(height(T), 1);
for k = 1:4
    fase(T.fecha_hora >= eventos(k) & T.fecha_hora < eventos(k+1)) = k;
end

nombres = {'Carguío (cola + carga)', 'Viaje cargado', 'Descarga', 'Retorno vacío'};
col = [0.85 0.33 0.10;   % carguío
       0.64 0.08 0.18;   % cargado
       0.47 0.67 0.19;   % descarga
       0.00 0.45 0.74];  % vacío
gris = [0.6 0.6 0.6];

% Consumo: integral del caudal (L) y contador (L) desde el inicio
dt = [0; seconds(diff(T.fecha_hora))];
q = fillmissing(T.caudal, 'previous'); q(isnan(q)) = 0;
litros_caudal = cumsum(q .* dt / 3600);
litros_caudal = litros_caudal - interp1(tm, litros_caudal, 0, 'linear', 'extrap');
litros_cont = T.combustible - interp1(tm(~isnan(T.combustible)), T.combustible(~isnan(T.combustible)), 0, 'nearest', 'extrap');

dur = minutes(diff(eventos));
if ocultar_operador, c.operador = "operador anonimizado"; end
for v = ["camion", "operador", "turno", "pala", "carguio", "frente", "descarga"]
    if ismissing(c.(v)), c.(v) = "(sin dato)"; end
end
fig = figure('Color', 'w', 'Units', 'pixels', 'Position', [50 50 1500 1150], 'Visible', 'off');
tl = tiledlayout(fig, 5, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
title(tl, sprintf('Ciclo %d  ·  %s  ·  %s  ·  turno %s  ·  %s', ciclo_id, c.camion, ...
    datestr(t0, 'dd-mmm-yyyy HH:MM'), c.turno, c.operador), 'FontWeight', 'bold', 'FontSize', 14, 'Interpreter', 'none');
sub = sprintf('%s (%s, frente %s)  →  %s   |   PESO: reportado %.1f t   ·   real %.1f t   |   duración %.1f min', ...
    c.pala, c.carguio, c.frente, c.descarga, c.toneladas, c.toneladas_reales, minutes(eventos(end) - t0));
if ~isempty(nota), sub = [{sub}, cellstr(nota)]; end
subtitle(tl, sub, 'FontSize', 11, 'Interpreter', 'none');

% --- Mapa (columna izquierda) ---
ax = nexttile(tl, 1, [5 1]); hold(ax, 'on'); box(ax, 'on'); grid(ax, 'on');
plot(ax, T.x(fase == 0), T.y(fase == 0), '.', 'Color', gris, 'MarkerSize', 6, 'HandleVisibility', 'off');
h = gobjects(4, 1);
for k = 1:4
    m = fase == k;
    if any(m)
        [xa, ya] = romper(T.x(m), T.y(m), hueco(m) | [diff(find(m)) > 1; false]);
    else
        xa = NaN; ya = NaN;     % fase sin ningún punto: no llegó telemetría en esa fase
    end
    h(k) = plot(ax, xa, ya, '.-', 'Color', col(k, :), 'LineWidth', 1.5, 'MarkerSize', 10);
end
marcas = {'Llega a carguío', 'Sale cargado', 'Llega a descarga', 'Sale vacío'};
sim = {'o', 's', '^', 'd'};
for k = 1:4
    [~, i] = min(abs(T.fecha_hora - eventos(k)));
    plot(ax, T.x(i), T.y(i), sim{k}, 'MarkerSize', 11, 'MarkerFaceColor', col(k, :), ...
        'MarkerEdgeColor', 'k', 'HandleVisibility', 'off');
    va = {'top', 'bottom', 'bottom', 'top'}; ha = {'left', 'left', 'right', 'left'};
    pad = {"   ", "   ", "   ", "   "};
    if ha{k} == "right", lbl = marcas{k} + pad{k}; else, lbl = pad{k} + marcas{k}; end
    text(ax, T.x(i), T.y(i), lbl, 'FontSize', 9, 'FontWeight', 'bold', ...
        'VerticalAlignment', va{k}, 'HorizontalAlignment', ha{k});
end
axis(ax, 'equal'); xlabel(ax, 'x (m)'); ylabel(ax, 'y (m)');
title(ax, 'Recorrido (coordenadas de mina)');
legend(ax, h, compose('%s  %.1f min', string(nombres'), dur'), 'Location', 'best');

% --- Series de tiempo (columna derecha) ---
series = {[],          'Carga (t)';
          T.velocidad, 'Velocidad (km/h)';
          T.cota,      'Cota (m)';
          T.caudal,    'Caudal (L/h)';
          [],          'Combustible consumido (L)'};
% Carga según la tabla ciclos: 0 hasta sale_cargado, el valor del ciclo
% hasta sale_vacio y 0 después. Es un dato por ciclo, no una señal medida.
xw = minutes(ventana - t0);
xc = [xw(1), em(2), em(4), xw(2)];
carga_real = [0, c.toneladas_reales, 0, 0];
carga_rep  = [0, c.toneladas, 0, 0];
ns = size(series, 1);
for s = 1:ns
    ax = nexttile(tl, 2 * s); hold(ax, 'on'); box(ax, 'on'); grid(ax, 'on');
    if s == 1
        yl = [0, 1.15 * max([c.toneladas_reales, c.toneladas, 1], [], 'omitnan')];
    elseif s < ns
        y = series{s, 1};
        yl = [min(y, [], 'omitnan'), max(y, [], 'omitnan')];
    else
        yl = [min([litros_caudal; litros_cont], [], 'omitnan'), max([litros_caudal; litros_cont], [], 'omitnan')];
    end
    if any(isnan(yl)) || diff(yl) == 0, yl = [0 1]; end
    yl = yl + [-0.05 0.08] * diff(yl);
    for k = 1:4   % bandas de fase
        patch(ax, [em(k) em(k+1) em(k+1) em(k)], yl([1 1 2 2]), col(k, :), ...
            'FaceAlpha', 0.12, 'EdgeColor', 'none', 'HandleVisibility', 'off');
    end
    xline(ax, em, ':', 'Color', [0.3 0.3 0.3], 'HandleVisibility', 'off');
    if s == 1
        stairs(ax, xc, carga_real, '-', 'Color', 'k', 'LineWidth', 2, ...
            'DisplayName', sprintf('toneladas\\_reales = %.1f t', c.toneladas_reales));
        stairs(ax, xc, carga_rep, '--', 'Color', [0.85 0.33 0.10], 'LineWidth', 1.6, ...
            'DisplayName', sprintf('toneladas (despacho) = %.1f t', c.toneladas));
        legend(ax, 'Location', 'west');
        text(ax, mean(em(2:4)), yl(1) + 0.12 * diff(yl), ...
            {'Un valor por ciclo (tabla ciclos).', 'Llenado y vaciado no se miden en el tiempo.'}, ...
            'HorizontalAlignment', 'center', 'FontSize', 8.5, 'FontAngle', 'italic', 'Color', [0.35 0.35 0.35]);
    elseif s < ns
        [xa, ya] = romper(tm, y, hueco);
        plot(ax, xa, ya, '.-', 'Color', 'k', 'LineWidth', 1, 'MarkerSize', 6);
    else
        [xa, ya] = romper(tm, litros_caudal, hueco);
        plot(ax, xa, ya, '-', 'Color', [0.85 0.33 0.10], 'LineWidth', 1.6, 'DisplayName', '\int caudal dt');
        [xa, ya] = romper(tm, litros_cont, hueco);
        plot(ax, xa, ya, '--', 'Color', 'k', 'LineWidth', 1.2, 'DisplayName', 'contador');
        legend(ax, 'Location', 'northwest');
    end
    ylim(ax, yl); xlim(ax, minutes(ventana - t0));
    ylabel(ax, series{s, 2});
    if s == 1
        for k = 1:4
            text(ax, mean(em(k:k+1)), yl(2), nombres{k}, 'HorizontalAlignment', 'center', ...
                'VerticalAlignment', 'top', 'FontSize', 9, 'Color', col(k, :) * 0.8, 'FontWeight', 'bold');
        end
    end
    if s == ns, xlabel(ax, 'Minutos desde la llegada al carguío'); end
end

if all(isnan(T.cota))
    ax = nexttile(tl, 6); text(ax, mean(xlim(ax)), mean(ylim(ax)), 'Este camión no registra cota', ...
        'HorizontalAlignment', 'center', 'FontSize', 12, 'Color', [0.6 0 0]);
end

if isempty(archivo)
    outdir = fullfile(raiz, 'figuras'); if ~exist(outdir, 'dir'), mkdir(outdir); end
    f = fullfile(outdir, sprintf('ciclo_%d.png', ciclo_id));
else
    f = archivo;
end
exportgraphics(fig, f, 'Resolution', 150); close(fig);
fprintf('Figura: %s  (%d puntos de telemetría)\n', f, height(T));
end

% -------------------------------------------------------------------------
function [C, T] = cargar_datos(raiz)
persistent Cp Tp
if ~isempty(Cp), C = Cp; T = Tp; return, end
cache = fullfile(raiz, 'data', 'datos_matlab.mat');
if isfile(cache)
    S = load(cache); C = S.C; T = S.T; Cp = C; Tp = T; return
end
ex = fullfile(raiz, 'data', 'export');
gunzip(fullfile(ex, '*.csv.gz'), fullfile(raiz, 'data', 'csv'));
cs = fullfile(raiz, 'data', 'csv');

o = detectImportOptions(fullfile(cs, 'ciclos.csv'), 'TextType', 'string', 'Encoding', 'UTF-8');
ts = {'llega_carguio', 'sale_cargado', 'llega_descarga', 'sale_vacio', 'fin'};
o = setvartype(o, [{'camion', 'operador', 'turno', 'pala', 'carguio', 'frente', 'descarga'}, ts], 'string');
C = readtable(fullfile(cs, 'ciclos.csv'), o);
for k = 1:numel(ts), C.(ts{k}) = leer_fecha(C.(ts{k})); end

o = detectImportOptions(fullfile(cs, 'telemetria.csv'), 'TextType', 'string');
o = setvartype(o, {'camion', 'fecha_hora'}, 'string');
T = readtable(fullfile(cs, 'telemetria.csv'), o);
T.fecha_hora = leer_fecha(T.fecha_hora);
T.camion = categorical(T.camion);
T = sortrows(T, {'camion', 'fecha_hora'});
save(cache, 'C', 'T', '-v7.3');
end

function d = leer_fecha(s)
% Las marcas mezclan "yyyy-MM-dd HH:mm:ss" y "... ss.SSS"
% y PostgreSQL recorta ceros finales (".27"): se normaliza a 6 decimales.
s = string(s);
sinms = ~contains(s, ".") & ~ismissing(s);
s(sinms) = s(sinms) + ".";
s = extractBefore(s + "000000", strlength(s) + 1 - strlength(extractAfter(s, ".")) + 6);
d = datetime(s, 'InputFormat', 'yyyy-MM-dd HH:mm:ss.SSSSSS');
end

function [a, b] = romper(x, y, corte)
% Inserta NaN tras cada punto marcado: donde no llegaron datos la línea queda en blanco.
x = x(:); y = y(:); corte = corte(:);
k = find(corte);
if isempty(k), a = x; b = y; return, end
pos = (1:numel(x))' + [0; cumsum(corte(1:end - 1))];
a = NaN(numel(x) + numel(k), 1); b = a;
a(pos) = x; b(pos) = y;
end
