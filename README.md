# Rumo Financeiro

Aplicativo Android em Flutter para planejar o orçamento, acompanhar reservas e consolidar investimentos de várias corretoras. O orçamento estima o caixa para aportes, e o Radar simula quanto desse valor pode ir para as reservas e para cada ativo da B3.

## O que você pode fazer

| Área | Recursos |
| --- | --- |
| **Perfil** | Definir renda, custo de vida, objetivo de investimento, tolerância ao risco e metas de alocação. |
| **Orçamento** | Personalizar a regra 50–30–20, registrar receitas e despesas, controlar assinaturas e parcelas e acompanhar os tetos do mês. |
| **Reservas e Radar** | Acompanhar a meta de emergência de seis meses, configurar as retenções, comparar preço-teto e margem de segurança e simular aportes em reais e unidades inteiras. |
| **Carteira** | Registrar compras, vendas, bonificações e proventos, filtrar por instituição e ver patrimônio, custo médio, evolução e alocação consolidados. |
| **Mercado** | Buscar ativos da B3 por ticker ou nome, filtrar por tipo ou setor e consultar rankings, indicadores econômicos e referências de Tesouro Direto e criptomoedas. |

## Executar no Android

Instale o Flutter com uma versão do Dart compatível com o [pubspec.yaml](pubspec.yaml), o Android SDK e o JDK. Para rodar em um celular, conecte-o por USB e habilite a depuração nas opções do desenvolvedor.

```bash
git clone https://github.com/marian4cost/rumo-financeiro.git
cd rumo-financeiro
flutter pub get
flutter devices
flutter run
```

Na primeira abertura, use **Configurar meu perfil** para inserir seus dados ou **Explorar demonstração** para testar com BBAS3, TAEE11, MXRF11 e IVVB11.

Para validar o código e gerar um APK de depuração:

```bash
flutter analyze
flutter test
flutter build apk --debug
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

## Como funciona o aporte

1. O orçamento considera a renda base, as receitas adicionais, as despesas registradas, a provisão de despesas essenciais e o limite mensal de investimento.
2. O Radar reserva o percentual configurado para emergência até completar a meta e direciona parte do restante para a reserva de oportunidade.
3. O motor ranqueia os ativos conforme objetivo, queda, desconto em relação ao preço-teto, múltiplos e espaço na alocação. O preço-teto pode ser manual ou calculado pelo dividendo anual médio dividido por 6%.
4. A simulação distribui o caixa disponível em unidades inteiras e mostra o saldo que sobrou. Com a emergência completa, ela pode sugerir o uso de até 25% da reserva de oportunidade para um ativo de alta convicção mais de 15% abaixo do teto.

O Radar produz simulações. As compras e vendas são registradas manualmente na carteira.

## Investimentos em várias corretoras

Em **Carteira → Novo ativo**, escolha o tipo e informe um ticker ou código próprio. Abra a ficha do ativo e registre a operação com o nome da corretora, banco ou custodiante. A opção **Todas as corretoras** mostra o consolidado. Toque em um lançamento existente para editar a instituição.

A carteira aceita ações BR, FIIs, ETFs, BDRs, ações estrangeiras, REITs, cripto, commodities, fundos, Tesouro Direto e renda fixa privada. Os valores são registrados em reais e as quantidades aceitam até oito casas decimais. Para ativos com o mesmo símbolo em bolsas diferentes, use códigos distintos. Para renda fixa, é possível informar emissor, taxa ou indexador e vencimento.

## Dados e privacidade

O app grava perfil, lançamentos, reservas, posições e proventos no armazenamento privado do Android. Desinstalar o app ou limpar seus dados remove esses registros. O Supabase é uma opção de integração futura.

O catálogo da B3 usa a [BRAPI](https://brapi.dev/docs/acoes/list). A chave de API, quando informada pelo Perfil, fica em memória durante a sessão. A cobertura de cotações, índices, Tesouro Direto e cripto varia conforme o ativo e o plano. Ativos fora da B3 e indicadores indisponíveis podem ser atualizados manualmente. Selic, CDI e IPCA são consultados no [Banco Central do Brasil](https://dadosabertos.bcb.gov.br/).

## Estrutura do projeto

| Caminho | Responsabilidade |
| --- | --- |
| [lib/](lib/) | Telas Flutter, regras financeiras, integração de mercado e armazenamento local. |
| [lib/engine.dart](lib/engine.dart) | Motor de simulação usado pelo app Android. |
| [engine/recommend.ts](engine/recommend.ts) | Motor equivalente em TypeScript para integração com outros clientes. |
| [supabase/migrations/](supabase/migrations/) | Esquema PostgreSQL, políticas RLS e migração para posições em várias corretoras. |
| [test/](test/) | Testes de orçamento, aportes, persistência, navegação, consolidação e compatibilidade com registros antigos. |

O painel patrimonial se inspira no [Investidor10](https://investidor10.com.br/amp/conteudo/gerenciador-de-carteira-de-investimentos-como-funciona-e-quais-recursos-oferece-121429/). O tema escuro e a navegação foram inspirados no app Gestão de gastos.

## Backup, conciliação e câmbio na v1.2.0

- Em **Perfil → Backup e importação**, exporte ou restaure um JSON completo, gere CSVs e importe negociações e proventos da B3. Revise os lançamentos e mapeie as corretoras antes de salvar.
- No **Orçamento**, crie metas pessoais e defina o percentual da renda base. A simulação separa recursos para as metas após as reservas e estima o prazo de acordo com o caixa simulado. Atualize o valor já guardado conforme seus aportes reais.
- Na ficha de renda fixa, informe indexador, taxa, vencimento e liquidez. Títulos com liquidez diária marcados como emergência entram no saldo correspondente. Registre manualmente em **Atualizar reservas** somente a parcela guardada fora da carteira.
- No **Radar**, expanda **Por que esta sugestão?** e **Por que este ativo?** para ver os valores usados no cálculo. O checklist da ficha usa os critérios e a nota mínima definidos no Perfil. A calculadora de Bazin usa cinco anos completos de proventos por unidade informados no editor de preço-teto.
- Para ativos do exterior, a ficha permite registrar a operação e a cotação em USD. Informe a taxa da operação ou consulte a PTAX de venda da data. A variação em USD aparece quando a cotação atual e o custo histórico na moeda estão disponíveis.

Veja o [plano de migração SQLite](docs/migracao-v1.2.0.md) e a [bateria de QA](docs/qa-v1.2.0.md).

## Atualizar pelo aplicativo

A partir da v1.2.1, abra **Perfil → Atualizações**. A opção também aparece na primeira tela, antes de configurar o perfil. O app consulta a release estável do GitHub e baixa o APK em cache. Ele verifica o tamanho, o SHA-256, o identificador do aplicativo, o código da versão e a assinatura antes de abrir o instalador.

Na primeira atualização pelo app, o Android pode solicitar a autorização para instalar a partir do Rumo Financeiro. Volte ao app e toque em **Instalar atualização** para confirmar a instalação no Android. A atualização usa o mesmo aplicativo e a mesma assinatura, preservando o banco SQLite. Mantenha instalada a versão atual até concluir a atualização.

## Banco Inter

Em **Carteira → Banco Inter**, importe primeiro a posição inicial. Use o informe em PDF com texto selecionável ou um CSV com colunas `Produto;Saldo;Data de referência`. Se o PDF estiver protegido, digite a senha do próprio documento quando o app pedir. A leitura de PDF usa o leitor local do Android 15 ou superior. O CSV é a alternativa para versões anteriores ou para documentos em imagem.

Depois, selecione o mês e importe um extrato com movimentações. O CSV pode usar `Data;Tipo;Produto;Valor`. A prévia permite editar e desmarcar registros antes de confirmar. O acompanhamento mensal usa aplicações, aportes e compras de investimentos da data selecionada e calcula quanto falta para a meta de investimentos do orçamento. O informe anual fica como referência histórica, fora do patrimônio consolidado da carteira, para evitar dupla contagem.

A bateria de [QA visual](docs/qa-visual.md) compara capturas de celular e tablet com os arquivos de referência.
