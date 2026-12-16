# Migração local da v1.1.0 para a v1.2.0

A v1.1.0 armazena seus dados em `financas-v1.json` no diretório privado do aplicativo. A v1.2.0 usa `financas.sqlite` nesse mesmo diretório. Como a versão anterior gravava JSON, o caminho de atualização usa `CREATE TABLE IF NOT EXISTS` e uma importação transacional.

1. O inicializador abre o SQLite e executa [001_local_ledger.sql](../migrations/001_local_ledger.sql). A versão inicial do banco SQLite é 1.
2. Antes de abrir a interface, o app procura o marcador de inicialização no banco. Se ele estiver ausente, lê e valida o arquivo legado. Uma instalação nova usa um perfil vazio.
3. O app grava perfil, regras, saldos, configurações e evolução em metadados. As movimentações, ativos, operações, proventos e metas ficam nas tabelas correspondentes, com ordem estável. O payload JSON por registro preserva campos opcionais existentes.
4. O marcador e todos os dados entram na mesma transação. Se a leitura ou a validação falhar, a transação é revertida e a interface permite tentar novamente.
5. O arquivo legado fica intacto. Depois da primeira importação, o app reabre o SQLite e ignora o arquivo antigo para evitar a duplicação ou a perda de alterações posteriores.

O formato de backup tem versão própria. O JSON inclui `schema_version: 2`, a assinatura de formato, a data de exportação e o SHA-256 do conteúdo canônico. A restauração verifica checksum, estrutura, relações entre operações e ativos e consistência dos saldos por instituição. A substituição ocorre em uma transação depois da confirmação do usuário. O checksum verifica integridade. O arquivo é legível e deve ser guardado em um local de confiança.

O exportador oferece um CSV de fluxo mensal com parcelas e recorrências e outro de operações e proventos, usando ponto e vírgula e números em formato brasileiro. O importador B3 considera um registro repetido quando a impressão digital e a corretora conciliada coincidem. Extratos parciais com venda acima do saldo exigem a importação dos registros anteriores ou a exclusão da linha na prévia.
