%% 
function pareto_SASA(arquivo_csv)
% PARETO_SASA
% Lê o arquivo 'historico_paradas.csv', calcula os indicadores consolidados
% (DF, UT, MTBF e MTTR) conforme as equações do artigo CONEMI e gera
% o Gráfico de Pareto das paradas por processo e por origem.

if nargin < 1
    arquivo_csv = 'historico_paradas.csv';
end

if ~isfile(arquivo_csv)
    errordlg('Arquivo "historico_paradas.csv" não encontrado. Registre ao menos uma parada primeiro.', ...
             'Arquivo Inexistente');
    return;
end

% Garante leitura consistente dos tipos de colunas mesmo com células vazias
opts = detectImportOptions(arquivo_csv, 'Delimiter', ';', 'Encoding', 'UTF-8');
colunas_texto = {'DataHora', 'ParadaProducao', 'Processos', 'Origem', ...
                 'Causa', 'Falha', 'FaixaTempo', 'DF_Inferido', ...
                 'UT_Inferida', 'Observacao'};
for k = 1:length(colunas_texto)
    if ismember(colunas_texto{k}, opts.VariableNames)
        opts = setvartype(opts, colunas_texto{k}, 'char');
    end
end
if ismember('HorasExatas', opts.VariableNames)
    opts = setvartype(opts, 'HorasExatas', 'double');
end

dados = readtable(arquivo_csv, opts);

% Solicita o número de dias do período analisado (H1 = 24 * dias)
resp_dias = inputdlg( ...
    {'Informe a quantidade de dias do período analisado (ex: 1 para diário, 30 para mensal):'}, ...
    'Período de Cálculo (H1)', [1 55], {'30'});

if isempty(resp_dias)
    return;
end
dias_periodo = str2double(strrep(resp_dias{1}, ',', '.'));
if isnan(dias_periodo) || dias_periodo <= 0
    dias_periodo = 30;
end

H1 = 24 * dias_periodo; % Horas calendário

% Considera apenas registros em que houve parada efetiva de produção
idx_parada = strcmp(strtrim(dados.ParadaProducao), 'Sim');
paradas = dados(idx_parada, :);

if isempty(paradas)
    msgbox('Não há registros com parada efetiva de produção no histórico.', 'Aviso');
    return;
end

% Define horas de cada evento (usa HorasExatas; se vazio, estima pelo ponto médio da faixa)
n_eventos = height(paradas);
horas_evento = zeros(n_eventos, 1);

for i = 1:n_eventos
    if ~isnan(paradas.HorasExatas(i)) && paradas.HorasExatas(i) > 0
        horas_evento(i) = paradas.HorasExatas(i);
    else
        switch strtrim(paradas.FaixaTempo{i})
            case '0 < 6 horas parada'
                horas_evento(i) = 3;
            case '6 < 12 horas parada'
                horas_evento(i) = 9;
            case '12 < 18 horas parada'
                horas_evento(i) = 15;
            case '18 < 24 horas parada'
                horas_evento(i) = 21;
        end
    end
end

% Separa paradas de Manutenção vs. Operação/Gerencial/Logística/Projeto
origens_manutencao = {'MECANICA / LUBRIFICAÇÃO', ...
                      'ELETRICA / AUTOMAÇÃO / INSTRUMENTAÇÃO', ...
                      'PREVENTIVA GERAL'};
eh_manut = ismember(strtrim(paradas.Origem), origens_manutencao);

H3 = sum(horas_evento(eh_manut)); % Horas paradas de manutenção
H2 = sum(horas_evento);           % Horas paradas totais
N_manut = sum(eh_manut);          % Número de intervenções de manutenção

% Cálculo dos 4 Indicadores do Artigo
DF = ((H1 - H3) / H1) * 100; % Disponibilidade Física (%)
if (H1 - H3) > 0
    UT = ((H1 - H2) / (H1 - H3)) * 100; % Utilização (%)
else
    UT = 0;
end

if N_manut > 0
    MTBF = (H1 - H3) / N_manut; % Tempo Médio Entre Falhas (h)
    MTTR = H3 / N_manut;        % Tempo Médio Para Reparo (h)
else
    MTBF = H1;
    MTTR = 0;
end

%% ========================================================================
%  AGREGAÇÃO PARA GRÁFICO DE PARETO POR PROCESSO
%  ========================================================================
lista_todos_proc = { ...
    'Corte a Laser', 'Dobramento', 'Furação', ...
    'Soldagem', 'Usinagem', 'Acabamento', 'Pintura' ...
};
horas_por_proc = zeros(size(lista_todos_proc));

for i = 1:n_eventos
    if isempty(strtrim(paradas.Processos{i}))
        continue;
    end
    procs_linha = strsplit(paradas.Processos{i}, ';');
    for j = 1:length(procs_linha)
        p_nome = strtrim(procs_linha{j});
        idx_match = strcmp(lista_todos_proc, p_nome);
        if any(idx_match)
            horas_por_proc(idx_match) = horas_por_proc(idx_match) + horas_evento(i);
        end
    end
end

mask_valid = horas_por_proc > 0;
proc_validos = lista_todos_proc(mask_valid);
horas_validas = horas_por_proc(mask_valid);

[horas_ord, ordem] = sort(horas_validas, 'descend');
proc_ord = proc_validos(ordem);
perc_acum = (cumsum(horas_ord) / sum(horas_ord)) * 100;

%% ========================================================================
%  AGREGAÇÃO PARA GRÁFICO DE PARETO POR ORIGEM
%  ========================================================================
[origens_unicas, ~, idx_u] = unique(strtrim(paradas.Origem), 'stable');
horas_por_orig = accumarray(idx_u, horas_evento);
[horas_orig_ord, ord_o] = sort(horas_por_orig, 'descend');
orig_ord = origens_unicas(ord_o);
perc_acum_orig = (cumsum(horas_orig_ord) / sum(horas_orig_ord)) * 100;

%% ========================================================================
%  EXIBIÇÃO DO PAINEL DE INDICADORES E GRÁFICOS DE PARETO
%  ========================================================================
relatorio = sprintf([ ...
    'INDICADORES CONSOLIDADOS (Período: %.0f dias | H1 = %.0f h)\n\n' ...
    '• Horas Paradas Totais (H2): %.2f h\n' ...
    '• Horas Paradas de Manutenção (H3): %.2f h\n' ...
    '• Intervenções de Manutenção: %d\n\n' ...
    '• Disponibilidade Física (DF): %.2f%%\n' ...
    '• Utilização (UT): %.2f%%\n' ...
    '• MTBF (Tempo Médio Entre Falhas): %.2f h\n' ...
    '• MTTR (Tempo Médio Para Reparo): %.2f h'], ...
    dias_periodo, H1, H2, H3, N_manut, DF, UT, MTBF, MTTR);

fprintf('\n%s\n\n', relatorio);
msgbox(relatorio, 'Indicadores de Manutenção e Produção', 'help');

figure('Name', 'Análise de Pareto - Paradas Operacionais e de Manutenção', ...
       'Color', 'w', 'Position', [120, 120, 1050, 480]);

% Subplot 1: Pareto por Processo
subplot(1, 2, 1);
if ~isempty(horas_ord)
    yyaxis left;
    b1 = bar(horas_ord, 'FaceColor', [0.12 0.25 0.45]);
    ylabel('Tempo Parado (horas)');
    ylim([0, max(horas_ord) * 1.2]);

    yyaxis right;
    plot(1:length(horas_ord), perc_acum, '-o', 'Color', [0.8 0.2 0.2], ...
         'LineWidth', 2, 'MarkerFaceColor', [0.8 0.2 0.2]);
    hold on;
    yline(80, '--k', 'Corte 80%', 'LabelHorizontalAlignment', 'left');
    ylabel('Percentual Acumulado (%)');
    ylim([0, 105]);

    set(gca, 'XTick', 1:length(proc_ord), 'XTickLabel', proc_ord, 'XTickLabelRotation', 30);
    title('Pareto de Paradas por Processo');
    grid on;
    legend(b1, 'Horas Paradas', 'Location', 'southoutside');
end

% Subplot 2: Pareto por Origem
subplot(1, 2, 2);
if ~isempty(horas_orig_ord)
    yyaxis left;
    b2 = bar(horas_orig_ord, 'FaceColor', [0.18 0.45 0.35]);
    ylabel('Tempo Parado (horas)');
    ylim([0, max(horas_orig_ord) * 1.2]);

    yyaxis right;
    plot(1:length(horas_orig_ord), perc_acum_orig, '-s', 'Color', [0.8 0.2 0.2], ...
         'LineWidth', 2, 'MarkerFaceColor', [0.8 0.2 0.2]);
    hold on;
    yline(80, '--k', 'Corte 80%', 'LabelHorizontalAlignment', 'left');
    ylabel('Percentual Acumulado (%)');
    ylim([0, 105]);

    set(gca, 'XTick', 1:length(orig_ord), 'XTickLabel', orig_ord, 'XTickLabelRotation', 25);
    title('Pareto de Paradas por Origem');
    grid on;
    legend(b2, 'Horas Paradas', 'Location', 'southoutside');
end

end