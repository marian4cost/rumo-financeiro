# Rumo Financeiro

Aplicativo Android em Flutter para planejar o mês, acompanhar reservas e monitorar investimentos em diferentes corretoras. O tema **Areia e ameixa** segue automaticamente o modo claro ou escuro do Android.

| Aba | O que você acompanha |
| --- | --- |
| **Meu mês** | Renda, saldo e limites de contas fixas, alimentação, diversão, assinaturas, outras despesas, investimentos e reservas. Edite os percentuais do mês para somar 100% e registre receitas, despesas recorrentes e compras parceladas. |
| **Reservas** | Saldos de emergência e oportunidade, quanto falta para a meta de seis meses de custo de vida e progresso das metas pessoais. |
| **Carteira** | Posições, custo médio, rentabilidade, proventos e histórico. Filtre por corretora ou tipo, atualize cotações das posições B3 abertas e simule trocas entre os investimentos em carteira. |

Na primeira abertura, toque em **Informar renda e custo de vida**. Em **Carteira → Novo ativo**, escolha o tipo, cadastre o código ou ticker e registre a posição na ficha. Informe o nome da corretora ou custodiante para acompanhar as posições separadamente. É possível cadastrar ações, FIIs, ETFs, BDRs, stocks, REITs, cripto, fundos, Tesouro Direto e renda fixa privada.

A [BRAPI](https://brapi.dev/docs/acoes) recebe apenas os tickers das posições B3 abertas ao tocar em **Atualizar cotações**. A chave opcional em **Configurações → Chave BRAPI** fica em memória durante a sessão. Outros ativos podem ser atualizados manualmente. Operações internacionais aceitam USD e taxa histórica, com consulta opcional de PTAX na ficha. A simulação de troca usa os preços cadastrados e apresenta as quantidades estimadas sem taxas ou impostos.

## Banco Inter

Em **Carteira → Banco Inter**, importe primeiro a posição inicial a partir do informe em PDF com texto selecionável ou de um CSV com colunas `Produto;Saldo;Data de referência`. PDFs exigem Android 15 ou superior. Se houver senha, informe a senha do próprio documento.

Para atualizar o acompanhamento, selecione o mês, importe as movimentações e confira a prévia. O CSV pode usar `Data;Tipo;Produto;Valor`. O painel soma apenas aplicações do mês e mostra quanto falta para a meta da categoria **Investimentos**. A posição inicial fica disponível como referência histórica, sem duplicar as posições registradas na carteira.

## Armazenamento e atualizações

Os registros ficam no SQLite privado do Android. Em **Configurações → Backup e importação**, exporte ou restaure um JSON completo, gere relatórios CSV ou importe um extrato da B3 com prévia e conciliação por corretora. **Apagar dados locais** requer confirmação e reinicia os dados do app. Relatórios e backups já exportados continuam nos locais escolhidos durante a exportação.

Para atualizar, toque em **Configurações → Atualizações**. Em versões antigas, abra **Perfil → Atualizações**. O app verifica o tamanho, o SHA-256, a identidade do pacote, o código da versão e a assinatura antes de abrir o instalador do Android. Conclua pelo instalador para preservar a base local. Na primeira vez, o Android pode pedir autorização para instalar a partir do Rumo Financeiro.

## Desenvolvimento

Use Flutter com uma versão do Dart compatível com o [pubspec.yaml](pubspec.yaml), além do Android SDK e do JDK.

```bash
git clone https://github.com/marian4cost/rumo-financeiro.git
cd rumo-financeiro
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

Veja a [bateria de QA visual](docs/qa-visual.md) e o [histórico de migração SQLite](docs/migracao-v1.2.0.md). O [motor TypeScript](engine/recommend.ts) e o [esquema Supabase](supabase/migrations/) ficam disponíveis como referências de integração.
