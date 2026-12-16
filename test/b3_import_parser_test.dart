import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rumo_financeiro/b3_import_parser.dart';

void main() {
  test(
    'lê negociações em CSV pt-BR com aspas e identifica a linha inválida',
    () {
      final parsed = _csv(
        '\ufeffExtrato de negociação\r\n'
        'Data do Negócio;Tipo de Movimentação;Código de Negociação;'
        'Instituição;Quantidade;Preço;Valor\r\n'
        '02/01/2026;Compra;PETR4F;"CORRETORA; ""A""";1.000;R\$ 32,51;32.510,00\r\n'
        '2026-01-06;Venda;PETR4;;0,12345678;33,275;4,11\r\n'
        '31/02/2026;Compra;PETR4;;1;32,00;32,00\r\n',
      );

      expect(parsed.entries, hasLength(2));
      final [buy, sale] = parsed.entries;
      expect(
        (buy.date, buy.ticker, buy.broker, buy.quantityAtoms, buy.priceCents),
        ('2026-01-02', 'PETR4', 'CORRETORA; "A"', 100000000000, 3251),
      );
      expect(buy.amountCents, 3251000);
      expect(
        (sale.type, sale.quantityAtoms, sale.priceCents),
        ('Venda', 12345678, 3328),
      );
      expect(parsed.issues, ['Linha 5: Data inválida.']);
    },
  );

  test('lê os tipos de provento no extrato de Movimentação', () {
    final parsed = _csv(
      'Entrada/Saída;Data;Movimentação;Produto;Instituição;'
      'Quantidade;Preço unitário;Valor da Operação\n'
      'Crédito;30/12/2021;Dividendo;AAAA3;"Corretora\nUm";1000;R\$ 0,13;R\$ 133,40\n'
      'Crédito;02/01/2022;Juros Sobre Capital Próprio;PETR4 - PETROBRAS;Corretora 2;;;52,45\n'
      'Crédito;03/01/2022;Rendimento;MXRF11 - MAXI RENDA;Corretora 3;;;4,91\n'
      'Crédito;04/01/2022;Bonificação;PETR4;Corretora 2;;;3,50\n',
    );

    expect(parsed.entries.map((entry) => (entry.type, entry.amountCents)), [
      ('Dividendo', 13340),
      ('JCP', 5245),
      ('Rendimento', 491),
    ]);
    expect(parsed.entries.first.broker, 'Corretora\nUm');
    expect(parsed.issues.single, startsWith('Linha 6:'));
  });

  test(
    'prioriza o valor líquido e preserva linhas válidas em CSV truncado',
    () {
      final parsed = _csv(
        'Data de Pagamento,Ativo,Tipo de Evento,Corretora,Valor Bruto,Valor Líquido\n'
        '2026-01-02,PETR4,JCP,"Banco, S.A.",40.50,"35,50"\n'
        '2026-01-03,VALE3,Dividendos,"Banco incompleto\n',
      );
      expect(parsed.entries.single.amountCents, 3550);
      expect(parsed.entries.single.broker, 'Banco, S.A.');
      expect(parsed.issues.single, startsWith('Linha 3:'));
    },
  );

  test('lê múltiplas abas XLSX com strings compartilhadas e datas Excel', () {
    final parsed = B3ImportParser.parse(_workbook(), filename: 'b3.XLSX');

    expect(parsed.entries, hasLength(2));
    final [operation, payout] = parsed.entries;
    expect(
      (
        operation.ticker,
        operation.date,
        operation.type,
        operation.quantityAtoms,
        operation.priceCents,
      ),
      ('PETR4', '2026-01-02', 'Compra', 123400000, 3251),
    );
    expect(
      (payout.ticker, payout.date, payout.type, payout.amountCents),
      ('MXRF11', '2026-01-03', 'Rendimento', 491),
    );
    expect(payout.broker, '');
    expect(parsed.issues, [
      'Negociação, linha 9: Código de negociação inválido.',
    ]);
  });

  test(
    'mantém a impressão digital entre CSV e XLSX e distingue os valores',
    () {
      final xlsx = B3ImportParser.parse(_workbook(), filename: 'b3.xlsx');
      final csv = _csv(
        'Data;Ticker;Tipo;Quantidade;Preço;Valor;Instituição\n'
        '2026-01-02;PETR4;Compra;1,234;32,51;40,12;Outro banco\n'
        '03/01/2026;MXRF11;Rendimento;;;4,91;Outro banco\n'
        '03/01/2026;MXRF11;Rendimento;;;4,92;Outro banco\n',
      );
      expect(csv.issues, isEmpty);
      expect(csv.entries[0].fingerprint, xlsx.entries[0].fingerprint);
      expect(csv.entries[1].fingerprint, xlsx.entries[1].fingerprint);
      expect(csv.entries[2].fingerprint, isNot(xlsx.entries[1].fingerprint));
    },
  );

  test('aponta XLSX inválido e CSV sem um cabeçalho reconhecido', () {
    final invalid = B3ImportParser.parse(Uint8List(4), filename: 'b3.xlsx');
    expect(invalid.entries, isEmpty);
    expect(invalid.issues.single, contains('XLSX'));
    expect(_csv('Data;Produto;Posição\n').issues.single, contains('cabeçalho'));
  });
}

B3ImportResult _csv(String contents) =>
    B3ImportParser.parse(utf8.encode(contents), filename: 'b3.csv');

Uint8List _workbook() {
  int excelDay(int day) =>
      DateTime.utc(2026, 1, day).difference(DateTime.utc(1904, 1, 1)).inDays;
  final shared = [
    'Data do Negócio',
    'Código de Negociação',
    'Tipo de Movimentação',
    'Quantidade',
    'Preço',
    'PETR4',
    'Compra',
    'Data de Pagamento',
    'Produto',
    'Valor Líquido',
  ];
  String sharedCell(String reference, int index) =>
      '<c r="$reference" t="s"><v>$index</v></c>';
  String numericCell(String reference, Object number) =>
      '<c r="$reference"><v>$number</v></c>';
  String inline(String reference, String value) =>
      '<c r="$reference" t="inlineStr"><is><t>$value</t></is></c>';
  String row(int number, List<String> cells) =>
      '<row r="$number">${cells.join()}</row>';

  const main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  const documentRels =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const packageRels =
      'http://schemas.openxmlformats.org/package/2006/relationships';
  const contentTypes =
      'application/vnd.openxmlformats-officedocument.spreadsheetml';
  String worksheet(List<String> rows) =>
      '<worksheet xmlns="$main"><sheetData>${rows.join()}</sheetData></worksheet>';

  final files = {
    '[Content_Types].xml':
        '''
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/xl/workbook.xml" ContentType="$contentTypes.sheet.main+xml"/>
  <Override PartName="/xl/sharedStrings.xml" ContentType="$contentTypes.sharedStrings+xml"/>
  <Override PartName="/xl/worksheets/trades.xml" ContentType="$contentTypes.worksheet+xml"/>
  <Override PartName="/xl/worksheets/summary.xml" ContentType="$contentTypes.worksheet+xml"/>
  <Override PartName="/xl/worksheets/payouts.xml" ContentType="$contentTypes.worksheet+xml"/>
</Types>''',
    '_rels/.rels':
        '''
<Relationships xmlns="$packageRels">
  <Relationship Id="rId1" Type="$documentRels/officeDocument" Target="xl/workbook.xml"/>
</Relationships>''',
    'xl/workbook.xml':
        '''
<workbook xmlns="$main" xmlns:r="$documentRels">
  <workbookPr date1904="1"/>
  <sheets>
    <sheet name="Resumo" sheetId="1" r:id="rId1"/>
    <sheet name="Negociação" sheetId="2" r:id="rId2"/>
    <sheet name="Rendimentos" sheetId="3" r:id="rId3"/>
  </sheets>
</workbook>''',
    'xl/_rels/workbook.xml.rels':
        '''
<Relationships xmlns="$packageRels">
  <Relationship Id="rId1" Type="$documentRels/worksheet" Target="worksheets/summary.xml"/>
  <Relationship Id="rId2" Type="$documentRels/worksheet" Target="/xl/worksheets/trades.xml"/>
  <Relationship Id="rId3" Type="$documentRels/worksheet" Target="worksheets/payouts.xml"/>
  <Relationship Id="rId4" Type="$documentRels/sharedStrings" Target="sharedStrings.xml"/>
</Relationships>''',
    'xl/sharedStrings.xml':
        '<sst xmlns="$main">${shared.map((text) => '<si><t>$text</t></si>').join()}</sst>',
    'xl/worksheets/summary.xml': worksheet([
      row(1, [inline('A1', 'Resumo')]),
    ]),
    'xl/worksheets/trades.xml': worksheet([
      row(1, [inline('A1', 'Relatório de negociação')]),
      row(3, [
        sharedCell('B3', 0),
        sharedCell('C3', 1),
        sharedCell('D3', 2),
        sharedCell('F3', 3),
        sharedCell('G3', 4),
      ]),
      row(4, [
        numericCell('B4', '${excelDay(2)}.75'),
        sharedCell('C4', 5),
        sharedCell('D4', 6),
        numericCell('F4', '1.234'),
        numericCell('G4', '3.251E1'),
      ]),
      row(9, [
        inline('B9', '02/01/2026'),
        inline('C9', 'Sem ticker'),
        sharedCell('D9', 6),
        numericCell('F9', 10),
        numericCell('G9', '32.51'),
      ]),
    ]),
    'xl/worksheets/payouts.xml': worksheet([
      row(1, [sharedCell('A1', 7), sharedCell('B1', 8), sharedCell('C1', 9)]),
      row(2, [
        numericCell('A2', excelDay(3)),
        '<c r="B2" t="inlineStr"><is><r><t>MXRF</t></r><r><t>11</t></r></is></c>',
        numericCell('C2', '4.91'),
      ]),
    ]),
  };
  final archive = Archive();
  for (final MapEntry(:key, :value) in files.entries) {
    final bytes = utf8.encode(value);
    archive.addFile(ArchiveFile(key, bytes.length, bytes));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}
