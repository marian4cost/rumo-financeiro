# Rumo Financeiro

Aplicativo Flutter para Android. O perfil, orçamento, reservas, lista de ativos, operações e proventos ficam em um arquivo versionado no armazenamento privado do aplicativo. O Android está configurado para não incluir o banco local no backup automático. Desinstalar ou limpar os dados do app apaga o histórico. O modo de demonstração tem dados fictícios e pode ser apagado pelo Perfil.

## Executar e validar

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

Abra **Configurar meu perfil** para começar com dados próprios. Use **Explorar demonstração** para percorrer as telas com BBAS3, TAEE11, MXRF11 e IVVB11.

## Fluxo financeiro

- O orçamento usa a renda base mais receitas adicionais. O caixa para aporte respeita a regra do mês, o saldo disponível, a provisão de despesas essenciais e investimentos já lançados. Lançamentos com zero parcelas repetem mensalmente.
- O radar retém para a emergência até o valor da meta, separa o percentual de oportunidade e distribui o restante em unidades inteiras. Exibe o saldo sem alocação e pode simular o uso de até 25% da reserva de oportunidade para um ativo de alta convicção mais de 15% abaixo do teto, com a emergência completa. Perfil conservador mantém a simulação sem renda variável.
- O score combina queda, preço-teto manual ou Bazin, limiares de P/L e P/VP e espaço para rebalancear. Os limites usados são P/L positivo até 12 e P/VP positivo até 1,5. A estratégia simula compras e não executa ordens.
- A carteira calcula custo médio pelo histórico de compras, vendas e bonificações. O resultado mostra a posição aberta. Reservas entram na renda fixa. A evolução usa registros diários locais feitos ao atualizar posições, reservas ou cotações. O calendário soma como recebidos os pagamentos com data já alcançada.

## Dados de mercado

A [BRAPI](https://brapi.dev/docs/acoes) fornece cotações da B3. O [plano grátis](https://brapi.dev/pricing) anuncia 1.000 requisições mensais, um ticker por consulta e até três meses de histórico. A atualização no Radar consulta um ticker por vez e conserva o valor anterior em caso de erro. Informe a chave no Perfil. Ela permanece em memória enquanto o app estiver aberto.

O app importa cotação, data, P/L quando disponível, variação mensal, referência de aproximadamente 90 dias e distância da máxima de 52 semanas. Cobertura varia por ativo e plano. Demais fundamentos, preço-teto e proventos podem ser registrados manualmente. O app não sugere compras com cotações de produção com mais de sete dias. A ficha e a agenda usam registros próprios.

A [carteira do Investidor10](https://investidor10.com.br/amp/conteudo/gerenciador-de-carteira-de-investimentos-como-funciona-e-quais-recursos-oferece-121429/) serviu de referência para o resumo patrimonial, os gráficos de evolução e composição e o histórico de operações e proventos. O tema escuro, os cards e a navegação foram inspirados no app Gestão de gastos.

## Motor TypeScript e esquema Supabase

O motor puro está em [engine/recommend.ts](engine/recommend.ts). O Flutter usa a versão em [lib/engine.dart](lib/engine.dart), com as mesmas regras. Ambos usam centavos inteiros e percentuais de 0 a 100.

A [migração SQL](supabase/migrations/20261216000000_finance.sql) define as oito tabelas, vínculos com Supabase Auth e políticas RLS por usuário. É um entregável opcional para futura sincronização. O APK funciona localmente, sem login remoto. Para integrar o esquema, grave operações e projeções de posição em uma transação no backend ou derive a posição no servidor.
