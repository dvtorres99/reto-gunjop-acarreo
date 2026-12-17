function graficar_por_ruta(camiones, max_rutas, solo_faltantes)
%GRAFICAR_POR_RUTA  Una figura detallada (como graficar_ciclo) por camión y por ruta.
%   graficar_por_ruta()               los 6 camiones, todas las rutas con >= 5 ciclos
%   graficar_por_ruta({'CA01'}, 1)    prueba: solo la ruta 1 de CA01
%
%   Para cada ruta se grafica su ciclo representativo (telemetría >= 95 % y consumo
%   más cercano a la mediana de la ruta; lo elige scripts/ciclo_representativo.py).
%   El subtítulo agrega las estadísticas de toda la ruta: ciclos, peso, consumo.
%   Salida: figuras/por_camion/<CAM>/<CAM>_ruta_<NN>_<pala>_<destino>.png

raiz = fileparts(fileparts(mfilename('fullpath')));
o = detectImportOptions(fullfile(raiz, 'out', 'ruta_representativa.csv'), 'TextType', 'string', 'Encoding', 'UTF-8');
o = setvartype(o, {'camion', 'od'}, 'string');
R = readtable(fullfile(raiz, 'out', 'ruta_representativa.csv'), o);
if nargin < 1 || isempty(camiones), camiones = unique(R.camion)'; end
if nargin < 2 || isempty(max_rutas), max_rutas = Inf; end
if nargin < 3, solo_faltantes = false; end

for cam = string(camiones)
    Rc = R(R.camion == cam, :);
    d = fullfile(raiz, 'figuras', 'por_camion', cam); if ~exist(d, 'dir'), mkdir(d); end
    for k = 1:min(height(Rc), max_rutas)
        r = Rc(k, :);
        if r.cobertura_rep >= 95
            cual = 'ciclo mostrado = el típico de la ruta (consumo y duración cercanos a la mediana)';
        else
            cual = sprintf('OJO: ningún ciclo de esta ruta tiene telemetría completa; se muestra el que tiene más datos (%.0f %%)', r.cobertura_rep);
        end
        nota = sprintf('RUTA %d de %d de %s  ·  %d ciclos en el mes (sin telemetría: %d · parciales: %d)  ·  %s', ...
            r.nro, height(Rc), cam, r.ciclos, r.sin_telemetria, r.parciales, cual);
        if isnan(r.litros_mediana)
            consumo = 'consumo: sin dato (ningún ciclo con >= 90 % de telemetría)';
        else
            consumo = sprintf('consumo mediano %.1f L/ciclo (p10 %.1f – p90 %.1f)  ·  ≈ %.0f L en el mes', ...
                r.litros_mediana, r.litros_p10, r.litros_p90, r.litros_mes);
        end
        nota2 = sprintf('Toda la ruta:  peso medio real %.1f t vs reportado %.1f t  ·  duración mediana %.1f min  ·  %s', ...
            r.t_real_media, r.t_rep_media, r.min_mediana, consumo);
        partes = split(r.od, " → "); pala = strtrim(extractAfter(partes(1), "/"));
        nombre = regexprep(sprintf('%s_ruta_%02d_%s_%s', cam, r.nro, pala, partes(end)), '[^\w\-]', '_');
        archivo = fullfile(d, nombre + ".png");
        if solo_faltantes && isfile(archivo), continue, end
        try
            graficar_ciclo(r.ciclo_id, 1, archivo, {nota, nota2});
        catch e
            if contains(e.message, 'casi no tiene telemetr')
                sin_telemetria(archivo, r, nota, nota2);   % la ruta existe pero no llegaron datos
            else
                fprintf('  %s ruta %d (ciclo %d): %s\n', cam, r.nro, r.ciclo_id, e.message);
            end
        end
    end
    fprintf('%s listo: %d rutas\n', cam, min(height(Rc), max_rutas));
end
end

function sin_telemetria(archivo, r, nota, nota2)
% Ruta sin ningún ciclo con telemetría: figura que lo deja a la vista.
fig = figure('Color', 'w', 'Position', [50 50 1500 600], 'Visible', 'off');
ax = axes(fig, 'Position', [0 0 1 1]); axis(ax, 'off'); xlim(ax, [0 1]); ylim(ax, [0 1]);
text(ax, 0.5, 0.80, sprintf('%s  ·  %s', r.camion, r.od), 'HorizontalAlignment', 'center', ...
    'FontWeight', 'bold', 'FontSize', 16, 'Interpreter', 'none');
text(ax, 0.5, 0.68, {nota, nota2}, 'HorizontalAlignment', 'center', 'FontSize', 11, 'Interpreter', 'none');
text(ax, 0.5, 0.38, {'SIN TELEMETRÍA', sprintf(['Ninguno de los %d ciclos de esta ruta tiene datos suficientes ' ...
    '(el mejor: %.0f %% del ciclo).'], r.ciclos, r.cobertura_rep), ...
    'No se puede saber por dónde fue el camión, a qué velocidad ni cuánto combustible gastó.'}, ...
    'HorizontalAlignment', 'center', 'FontSize', 14, 'Color', [0.75 0 0], 'FontWeight', 'bold');
exportgraphics(fig, archivo, 'Resolution', 110); close(fig);
end
