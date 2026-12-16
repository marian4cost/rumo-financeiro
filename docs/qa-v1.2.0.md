# QA da versão 1.2.0

## Verificações automatizadas

Execute na raiz do projeto:

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

| Área | Casos cobertos |
| --- | --- |
| Atualização e SQLite | Migração de um arquivo de teste no formato v1.1 para SQLite, preservação do original, reabertura sem repetir a migração e ordem de gravação. |
| Backup e CSV | JSON completo, checksum, recusa a arquivo adulterado e a conteúdo estruturalmente inválido, confirmação da substituição e CSV com valores em reais sem interpretar conteúdo de usuário como fórmula. |
| Extratos B3 | CSV com campos entre aspas, XLSX com várias abas, datas e textos compartilhados, normalização de cabeçalhos, registros inválidos e proventos. |
| Conciliação | Reimportação sem duplicar, execução idêntica em corretoras distintas, mapeamento de nome e rejeição de venda acima da posição. |
| Reservas e metas | Só renda fixa diária designada compõe a emergência, respeito à ordem das retenções, estimativa de meses conforme o caixa do mês e abertura do formulário. |
| Radar e Bazin | Cálculo da margem, unidades inteiras, explicação do caixa, revisão de critérios e média de cinco anos, incluindo anos sem proventos. |
| Câmbio | Compra e venda fracionadas, custo histórico em BRL e USD, cotação atual e indisponibilidade do custo original nos registros legados em BRL. |
| Regressões | Orçamento recorrente e parcelado, posições por corretora, alocação e navegação. |

## Roteiro de aceitação Android

Use uma carteira de demonstração ou um conjunto de dados de teste.

1. Instale o APK sobre a v1.1.0 com `adb install -r` e confirme que o perfil e a carteira continuam acessíveis. Feche e abra novamente.
2. Em **Perfil → Backup e importação**, salve um JSON e os dois CSVs no seletor Android. A restauração de um arquivo íntegro só aplica depois da confirmação.
3. Importe os formatos de negociação e movimentação da B3. Confira corretoras, datas, preços, quantidade, linhas ignoradas e itens selecionados antes de confirmar. Repita a importação para conferir os duplicados.
4. Cadastre um CDB diário destinado à emergência e um título com liquidez no vencimento. Confira o saldo da emergência e crie uma meta percentual no Orçamento.
5. No Radar, confira a explicação. Avalie e reavalie um ativo, calcule Bazin com cinco valores anuais e altere o preço-teto manualmente.
6. Na ficha de um ativo internacional, registre uma compra em USD. Preencha a cotação em USD/BRL da operação, registre uma nova cotação e confira o resultado nos dois valores monetários.

Os testes XLSX/CSV usam dados fictícios e cabeçalhos de Movimentação documentados no [guia da B3](https://www.b3.com.br/data/files/15/64/1A/AD/CDD8F710C3D7B7F7AC094EA8/Material_IR22_Area_logada_v4.pdf#page=12). O layout de Negociação é coberto com um arquivo sintético. A consulta PTAX depende de um dia com publicação pelo Banco Central. A taxa pode ser digitada quando o serviço está indisponível.
