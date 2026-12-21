# QA visual do Rumo Financeiro

A bateria usa dados fictícios e uma data fixa. Compara a renderização das telas com capturas PNG e detecta erros de layout, como estouro de largura. Renderiza a fonte Manrope e os ícones do Flutter usados no aplicativo.

| Cenário | Tela e inspeção |
| --- | --- |
| Primeira abertura | Ordem das ações e legibilidade do botão de configuração. |
| Meu mês | Leitura da moeda, indicadores, hierarquia e barras por categoria. |
| Reservas com privacidade | Valores mascarados, títulos, ações e navegação preservados. |
| Carteira no celular | Patrimônio, corretoras, atalho do Inter e posições. |
| Posição expandida | Dados da posição e comandos de ficha e preço-teto em largura móvel. |
| Primeira importação do Inter | Tela estreita de 360 px com texto a 125%, incluindo ação principal. |
| Aportes do Inter | Mês, progresso, quanto falta e acesso ao saldo histórico. |
| Revisão da importação | Cabeçalhos, linha longa, caixas de seleção e confirmação. |
| Carteira no tablet | Distribuição dos indicadores e posições a 840 px. |
| Meu mês, Reservas e Carteira no escuro | Paleta Areia e ameixa em resposta ao tema definido pelo sistema. |

Para comparar com as referências versionadas em [test/goldens](../test/goldens/):

```bash
flutter test test/visual_qa_test.dart
```

Para atualizar as capturas depois de uma mudança visual intencional:

```bash
flutter test --update-goldens test/visual_qa_test.dart
```

Confira as novas imagens antes de versioná-las. Execute a comparação no mesmo ambiente Flutter/Linux para evitar diferenças de rasterização entre plataformas. Esta bateria cobre a aparência das telas com dados de demonstração.
