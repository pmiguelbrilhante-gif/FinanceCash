import 'dart:typed_data';
import 'dart:ui';
import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../models/models.dart';
import 'idioma_service.dart';
import 'save_file.dart';

class RelatorioExporter {
  static final _data = DateFormat('dd/MM/yyyy');

  static Future<String?> exportar({
    required List<Transaction> transacoes,
    required double gastosFixos,
    double proventosTotais = 0,
  }) async {
    final agora = DateTime.now();
    final carimbo = DateFormat('yyyy_MM_dd_HHmmss').format(agora);
    final nome = 'FinanceCash_Relatorio_$carimbo.pdf';

    final bytes = _pdf(transacoes, gastosFixos, proventosTotais, agora);

    return salvarArquivo(bytes, nome);
  }

  static Uint8List _pdf(
    List<Transaction> transacoes,
    double gastosFixos,
    double proventosTotais,
    DateTime agora,
  ) {
    final lang = IdiomaService.idiomaAtual.value;
    final moeda = IdiomaService.formatadorMoeda(lang);

    final isEn = lang == 'en';
    final isEs = lang == 'es';

    final receitasTx = transacoes
        .where((t) => t.type == 'receita')
        .fold(0.0, (s, t) => s + t.value);
    final receitas = receitasTx + proventosTotais;

    final despesasVariaveis = transacoes
        .where((t) => t.type == 'despesa')
        .fold(0.0, (s, t) => s + t.value);
    final despesasTotais = despesasVariaveis + gastosFixos;
    final saldo = receitas - despesasTotais;
    final taxaEconomia =
        receitas > 0 ? ((saldo / receitas) * 100).clamp(-999.0, 100.0) : 0.0;

    final documento = PdfDocument();
    final pagina = documento.pages.add();
    final tamanho = pagina.getClientSize();

    final fMarca =
        PdfStandardFont(PdfFontFamily.helvetica, 20, style: PdfFontStyle.bold);
    final fSubtitulo = PdfStandardFont(PdfFontFamily.helvetica, 10);
    final fSecao =
        PdfStandardFont(PdfFontFamily.helvetica, 12, style: PdfFontStyle.bold);
    final fCorpo = PdfStandardFont(PdfFontFamily.helvetica, 9.5);
    final fNegrito =
        PdfStandardFont(PdfFontFamily.helvetica, 9.5, style: PdfFontStyle.bold);
    final fCardLabel = PdfStandardFont(PdfFontFamily.helvetica, 8.5);
    final fCardValor =
        PdfStandardFont(PdfFontFamily.helvetica, 12, style: PdfFontStyle.bold);

    // banner
    pagina.graphics.drawRectangle(
      brush: PdfSolidBrush(PdfColor(18, 18, 22)),
      bounds: Rect.fromLTWH(0, 0, tamanho.width, 64),
    );
    pagina.graphics.drawString(
      isEn
          ? 'FinanceCash • Financial Report'
          : isEs
              ? 'FinanceCash • Informe Financiero'
              : 'FinanceCash • Relatório Financeiro',
      fMarca,
      brush: PdfBrushes.white,
      bounds: Rect.fromLTWH(16, 12, tamanho.width - 32, 26),
    );
    pagina.graphics.drawString(
      isEn
          ? 'Generated on ${DateFormat('MM/dd/yyyy HH:mm').format(agora)}  |  Transactions: ${transacoes.length}'
          : isEs
              ? 'Generado el ${DateFormat('dd/MM/yyyy HH:mm').format(agora)}  |  Movimientos: ${transacoes.length}'
              : 'Emitido em ${DateFormat('dd/MM/yyyy HH:mm').format(agora)}  |  Lançamentos analisados: ${transacoes.length}',
      fSubtitulo,
      brush: PdfSolidBrush(PdfColor(180, 180, 190)),
      bounds: Rect.fromLTWH(16, 40, tamanho.width - 32, 16),
    );

    double yPos = 78.0;

    const double gap = 8.0;
    final double cardW = (tamanho.width - (gap * 3)) / 4;
    const double cardH = 52.0;

    void desenharCard(
      int index,
      String tituloCard,
      String valorCard,
      PdfColor corDestaque,
    ) {
      final x = index * (cardW + gap);
      pagina.graphics.drawRectangle(
        brush: PdfSolidBrush(PdfColor(248, 250, 252)),
        pen: PdfPen(PdfColor(226, 232, 240), width: 0.8),
        bounds: Rect.fromLTWH(x, yPos, cardW, cardH),
      );
      pagina.graphics.drawRectangle(
        brush: PdfSolidBrush(corDestaque),
        bounds: Rect.fromLTWH(x, yPos, 3.5, cardH),
      );
      pagina.graphics.drawString(
        tituloCard,
        fCardLabel,
        brush: PdfSolidBrush(PdfColor(100, 116, 139)),
        bounds: Rect.fromLTWH(x + 9, yPos + 8, cardW - 12, 14),
      );
      pagina.graphics.drawString(
        valorCard,
        fCardValor,
        brush: PdfSolidBrush(corDestaque),
        bounds: Rect.fromLTWH(x + 9, yPos + 25, cardW - 12, 20),
      );
    }

    desenharCard(
      0,
      isEn ? 'Total Income' : isEs ? 'Total Ingresos' : 'Total de Entradas',
      moeda.format(receitas),
      PdfColor(22, 163, 74),
    );
    desenharCard(
      1,
      isEn ? 'Total Expenses' : isEs ? 'Total Gastos' : 'Total de Saídas',
      moeda.format(despesasTotais),
      PdfColor(220, 38, 38),
    );
    desenharCard(
      2,
      isEn ? 'Net Balance' : isEs ? 'Saldo Neto' : 'Saldo Líquido',
      moeda.format(saldo),
      saldo >= 0 ? PdfColor(29, 78, 216) : PdfColor(220, 38, 38),
    );
    desenharCard(
      3,
      isEn ? 'Savings Rate' : isEs ? 'Tasa de Ahorro' : 'Taxa de Economia',
      '${taxaEconomia.toStringAsFixed(1)}%',
      taxaEconomia >= 0 ? PdfColor(15, 118, 110) : PdfColor(220, 38, 38),
    );

    yPos += cardH + 16;

    final Map<String, double> porCategoria = {};
    for (final t in transacoes.where((t) => t.type == 'despesa')) {
      porCategoria[t.category] = (porCategoria[t.category] ?? 0) + t.value;
    }
    if (gastosFixos > 0) {
      final labelFixo =
          isEn ? 'Fixed Bills' : isEs ? 'Gastos Fijos' : 'Gastos Fixos';
      porCategoria[labelFixo] = (porCategoria[labelFixo] ?? 0) + gastosFixos;
    }
    final categoriasSorted = porCategoria.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final maiorCatNome =
        categoriasSorted.isNotEmpty ? categoriasSorted.first.key : '-';
    final maiorCatPct = (categoriasSorted.isNotEmpty && despesasTotais > 0)
        ? ((categoriasSorted.first.value / despesasTotais) * 100)
            .toStringAsFixed(1)
        : '0.0';

    final String textoDiagnostico;
    if (isEn) {
      textoDiagnostico = saldo >= 0
          ? 'Executive Summary: Your period closed with a positive balance of ${moeda.format(saldo)}, retaining ${taxaEconomia.toStringAsFixed(1)}% of total income. The highest expense concentration was in "$maiorCatNome" ($maiorCatPct% of total outflows).'
          : 'Executive Summary: Your expenses exceeded your income by ${moeda.format(saldo.abs())} in this period. The highest expense concentration was in "$maiorCatNome" ($maiorCatPct% of total outflows).';
    } else if (isEs) {
      textoDiagnostico = saldo >= 0
          ? 'Resumen Ejecutivo: El período cerró con saldo positivo de ${moeda.format(saldo)}, reteniendo el ${taxaEconomia.toStringAsFixed(1)}% de los ingresos. La mayor concentración de gastos fue en "$maiorCatNome" ($maiorCatPct% del total).'
          : 'Resumen Ejecutivo: Los gastos superaron los ingresos en ${moeda.format(saldo.abs())} en este período. La mayor concentración de gastos fue en "$maiorCatNome" ($maiorCatPct% del total).';
    } else {
      textoDiagnostico = saldo >= 0
          ? 'Diagnóstico do Período: Suas finanças fecharam no azul com saldo positivo de ${moeda.format(saldo)}, representando uma economia de ${taxaEconomia.toStringAsFixed(1)}% sobre as entradas. O maior peso no orçamento foi "$maiorCatNome" ($maiorCatPct% das saídas).'
          : 'Diagnóstico do Período: Suas saídas superaram as entradas em ${moeda.format(saldo.abs())}. Recomenda-se revisar os gastos em "$maiorCatNome", que representou $maiorCatPct% de todas as despesas do período.';
    }

    pagina.graphics.drawRectangle(
      brush: PdfSolidBrush(PdfColor(241, 245, 249)),
      bounds: Rect.fromLTWH(0, yPos, tamanho.width, 44),
    );
    pagina.graphics.drawString(
      textoDiagnostico,
      fCorpo,
      brush: PdfSolidBrush(PdfColor(30, 41, 59)),
      bounds: Rect.fromLTWH(10, yPos + 7, tamanho.width - 20, 32),
    );

    yPos += 58;

    final double fluxoTotal = receitas + despesasTotais;
    if (fluxoTotal > 0) {
      final pctRec = receitas / fluxoTotal;
      final pctDesp = despesasTotais / fluxoTotal;

      pagina.graphics.drawString(
        isEn
            ? 'Income vs. Expenses Distribution'
            : isEs
                ? 'Proporción de Ingresos vs. Gastos'
                : 'Proporção: Entradas vs. Saídas',
        fSecao,
        bounds: Rect.fromLTWH(0, yPos, tamanho.width, 18),
      );
      yPos += 20;

      final double larguraVerde = tamanho.width * pctRec;
      final double larguraVermelha = tamanho.width * pctDesp;

      if (larguraVerde > 0) {
        pagina.graphics.drawRectangle(
          brush: PdfSolidBrush(PdfColor(34, 197, 94)),
          bounds: Rect.fromLTWH(0, yPos, larguraVerde, 12),
        );
      }
      if (larguraVermelha > 0) {
        pagina.graphics.drawRectangle(
          brush: PdfSolidBrush(PdfColor(239, 68, 68)),
          bounds: Rect.fromLTWH(larguraVerde, yPos, larguraVermelha, 12),
        );
      }

      yPos += 16;
      pagina.graphics.drawString(
        '${isEn ? 'Income' : isEs ? 'Ingresos' : 'Entradas'}: ${(pctRec * 100).toStringAsFixed(1)}% (${moeda.format(receitas)})   |   '
        '${isEn ? 'Expenses' : isEs ? 'Gastos' : 'Saídas'}: ${(pctDesp * 100).toStringAsFixed(1)}% (${moeda.format(despesasTotais)})',
        fCardLabel,
        brush: PdfSolidBrush(PdfColor(71, 85, 105)),
        bounds: Rect.fromLTWH(0, yPos, tamanho.width, 15),
      );
      yPos += 24;
    }

    if (despesasTotais > 0 && categoriasSorted.isNotEmpty) {
      pagina.graphics.drawString(
        isEn
            ? 'Top Expense Categories'
            : isEs
                ? 'Principales Categorías de Gasto'
                : 'Onde o Dinheiro Foi Gasto (Top 5 Categorias)',
        fSecao,
        bounds: Rect.fromLTWH(0, yPos, tamanho.width, 18),
      );
      yPos += 22;

      final double valorMaximo = categoriasSorted.first.value;
      const double larguraMaximaBarra = 240.0;

      for (var i = 0; i < categoriasSorted.length && i < 5; i++) {
        final cat = categoriasSorted[i];
        final larguraBarra = (cat.value / valorMaximo) * larguraMaximaBarra;
        final pct = (cat.value / despesasTotais) * 100;

        pagina.graphics.drawString(
          cat.key,
          fNegrito,
          bounds: Rect.fromLTWH(0, yPos, 115, 15),
        );

        pagina.graphics.drawRectangle(
          brush: PdfSolidBrush(PdfColor(226, 232, 240)),
          bounds: Rect.fromLTWH(120, yPos + 2, larguraMaximaBarra, 10),
        );
        pagina.graphics.drawRectangle(
          brush: PdfSolidBrush(PdfColor(29, 78, 216)),
          bounds: Rect.fromLTWH(
              120, yPos + 2, larguraBarra > 4 ? larguraBarra : 4, 10),
        );

        pagina.graphics.drawString(
          '${moeda.format(cat.value)} (${pct.toStringAsFixed(1)}%)',
          fCardLabel,
          bounds: Rect.fromLTWH(370, yPos, 140, 15),
        );

        yPos += 19;
      }
      yPos += 14;
    }

    // Tabela das movimentações
    pagina.graphics.drawString(
      isEn
          ? 'Detailed Statement'
          : isEs
              ? 'Extracto Detallado de Movimientos'
              : 'Extrato Detalhado de Movimentações',
      fSecao,
      bounds: Rect.fromLTWH(0, yPos, tamanho.width, 18),
    );
    yPos += 20;

    final grade = PdfGrid();
    grade.columns.add(count: 5);
    grade.columns[0].width = 65;
    grade.columns[2].width = 95;
    grade.columns[3].width = 65;
    grade.columns[4].width = 90;

    grade.headers.add(1);
    final cabecalho = grade.headers[0];

    for (var i = 0; i < 5; i++) {
      cabecalho.cells[i].style = PdfGridCellStyle(
        backgroundBrush: PdfSolidBrush(PdfColor(18, 18, 22)),
        textBrush: PdfBrushes.white,
        font: PdfStandardFont(PdfFontFamily.helvetica, 9,
            style: PdfFontStyle.bold),
        cellPadding: PdfPaddings(left: 5, right: 5, top: 4, bottom: 4),
      );
    }

    cabecalho.cells[0].value = isEn ? 'Date' : isEs ? 'Fecha' : 'Data';
    cabecalho.cells[1].value =
        isEn ? 'Description' : isEs ? 'Descripción' : 'Descrição';
    cabecalho.cells[2].value =
        isEn ? 'Category' : isEs ? 'Categoría' : 'Categoria';
    cabecalho.cells[3].value = isEn ? 'Type' : isEs ? 'Tipo' : 'Tipo';
    cabecalho.cells[4].value = isEn ? 'Amount' : isEs ? 'Valor' : 'Valor';

    final ordenadas = transacoes.toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    for (final t in ordenadas) {
      final linha = grade.rows.add();
      final isRec = t.type == 'receita';
      linha.cells[0].value = _data.format(t.date);
      linha.cells[1].value = t.description;
      linha.cells[2].value = t.category;
      linha.cells[3].value = isRec
          ? (isEn ? 'Income' : isEs ? 'Ingreso' : 'Entrada')
          : (isEn ? 'Expense' : isEs ? 'Gasto' : 'Saída');
      linha.cells[4].value = '${isRec ? '+' : '-'} ${moeda.format(t.value)}';
    }

    if (gastosFixos > 0) {
      final linha = grade.rows.add();
      linha.cells[0].value = _data.format(agora);
      linha.cells[1].value = isEn
          ? 'Scheduled fixed bills'
          : isEs
              ? 'Gastos fijos programados'
              : 'Contas fixas programadas';
      linha.cells[2].value =
          isEn ? 'Fixed Bills' : isEs ? 'Gastos Fijos' : 'Gastos Fixos';
      linha.cells[3].value = isEn ? 'Expense' : isEs ? 'Gasto' : 'Saída';
      linha.cells[4].value = '- ${moeda.format(gastosFixos)}';
    }

    grade.style = PdfGridStyle(
      font: PdfStandardFont(PdfFontFamily.helvetica, 8.5),
      cellPadding: PdfPaddings(left: 5, right: 5, top: 4, bottom: 4),
    );

    for (var i = 0; i < grade.rows.count; i++) {
      final isReceita = grade.rows[i].cells[4].value.toString().startsWith('+');
      final brushCor = isReceita
          ? PdfSolidBrush(PdfColor(22, 163, 74))
          : PdfSolidBrush(PdfColor(220, 38, 38));
      grade.rows[i].cells[4].style = PdfGridCellStyle(
        textBrush: brushCor,
        font: PdfStandardFont(PdfFontFamily.helvetica, 8.5,
            style: PdfFontStyle.bold),
      );
      if (i.isOdd) {
        for (var c = 0; c < 4; c++) {
          grade.rows[i].cells[c].style = PdfGridCellStyle(
            backgroundBrush: PdfSolidBrush(PdfColor(248, 250, 252)),
          );
        }
      }
    }

    grade.draw(
      page: pagina,
      bounds: Rect.fromLTWH(0, yPos, tamanho.width, 0),
    );

    final arquivoBytes = documento.saveSync();
    documento.dispose();
    return Uint8List.fromList(arquivoBytes);
  }
}