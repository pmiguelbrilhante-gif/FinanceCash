import 'package:flutter_test/flutter_test.dart';
import 'package:financecash/models/models.dart';
import 'package:financecash/services/extrato_importer.dart';
import 'package:financecash/services/parser.dart';
import 'package:financecash/services/idioma_service.dart';

void main() {
  group('1. Modelos e Compatibilidade Retroativa', () {
    test('Transaction.fromJson antigo sem campos novos mantém valores padrão', () {
      final jsonAntigo = {
        'id': '1001',
        'description': 'Supermercado Líder',
        'value': 150.75,
        'type': 'despesa',
        'category': 'Alimentação',
        'date': '2026-12-10T10:00:00.000',
        'automatic': false,
      };

      final tx = Transaction.fromJson(jsonAntigo);

      expect(tx.id, '1001');
      expect(tx.description, 'Supermercado Líder');
      expect(tx.value, 150.75);
      expect(tx.paymentMethod, 'pix');
      expect(tx.status, 'pago');
      expect(tx.cardId, isNull);
      expect(tx.installmentTotal, isNull);
    });

    test('CreditCard serializa e desserializa corretamente', () {
      final card = CreditCard(
        id: 'card_1',
        name: 'Nubank',
        totalLimit: 3500.0,
        closingDay: 5,
        dueDay: 12,
      );

      final restaurado = CreditCard.fromJson(card.toJson());
      expect(restaurado.name, 'Nubank');
      expect(restaurado.totalLimit, 3500.0);
      expect(restaurado.closingDay, 5);
      expect(restaurado.dueDay, 12);
    });

    test('CategoryBudget serializa e desserializa corretamente', () {
      final orc = CategoryBudget(
        id: 'orc_1',
        category: 'Alimentação',
        monthlyLimit: 800.0,
      );

      final restaurado = CategoryBudget.fromJson(orc.toJson());
      expect(restaurado.category, 'Alimentação');
      expect(restaurado.monthlyLimit, 800.0);
    });
  });

  group('2. Regras de Negócio: Saldo Real, Crédito, Parcelamento e Orçamento', () {
    test('Compras no crédito e itens pendentes NÃO abatem o Saldo Real Atual', () {
      final txs = <Transaction>[
        Transaction(
          id: '1',
          description: 'Salário',
          value: 3000.0,
          type: 'receita',
          category: 'Salário',
          date: DateTime(2026, 12, 5),
          paymentMethod: 'pix',
          status: 'pago',
        ),
        Transaction(
          id: '2',
          description: 'Mercado Pix',
          value: 400.0,
          type: 'despesa',
          category: 'Alimentação',
          date: DateTime(2026, 12, 6),
          paymentMethod: 'pix',
          status: 'pago',
        ),
        Transaction(
          id: '3',
          description: 'Notebook Crédito',
          value: 1200.0,
          type: 'despesa',
          category: 'Educação',
          date: DateTime(2026, 12, 7),
          paymentMethod: 'credito',
          status: 'pago',
        ),
        Transaction(
          id: '4',
          description: 'Conta Agendada',
          value: 250.0,
          type: 'despesa',
          category: 'Casa',
          date: DateTime(2026, 12, 20),
          paymentMethod: 'pix',
          status: 'pendente',
        ),
      ];

      final receitasPagas = txs
          .where((t) => t.type == 'receita' && t.status == 'pago')
          .fold(0.0, (s, t) => s + t.value);

      final despesasAvistaPagas = txs
          .where((t) =>
              t.type == 'despesa' &&
              t.status == 'pago' &&
              t.paymentMethod != 'credito')
          .fold(0.0, (s, t) => s + t.value);

      final faturaCredito = txs
          .where((t) => t.type == 'despesa' && t.paymentMethod == 'credito')
          .fold(0.0, (s, t) => s + t.value);

      final saldoReal = receitasPagas - despesasAvistaPagas;

      expect(saldoReal, 2600.0);
      expect(faturaCredito, 1200.0);
    });

    test('Geração de parcelas distribui nos meses seguintes e respeita fechamento', () {
      const total = 1000.0;
      const parcelas = 4;
      const unitario = total / parcelas;
      final dataCompra = DateTime(2026, 12, 10);
      const closingDay = 5; 
      const offsetFechamento = 10 >= closingDay ? 1 : 0;

      final geradas = List.generate(parcelas, (i) {
        return Transaction(
          id: 'parc_${i + 1}',
          description: 'Celular Novo',
          value: unitario,
          type: 'despesa',
          category: 'Outros',
          date: DateTime(dataCompra.year, dataCompra.month + offsetFechamento + i, 10),
          paymentMethod: 'credito',
          cardId: 'card_1',
          status: 'pendente',
          installmentGroupId: 'grupo_1',
          installmentCurrent: i + 1,
          installmentTotal: parcelas,
        );
      });

      expect(geradas.length, 4);
      expect(geradas.first.date.year, 2027);
      expect(geradas.first.date.month, 1);
      expect(geradas.last.date.month, 4);
      expect(geradas.every((p) => p.value == 250.0), isTrue);
      expect(geradas.every((p) => p.installmentGroupId == 'grupo_1'), isTrue);
    });

    test('Cálculo de progresso do orçamento por categoria', () {
      final orc = CategoryBudget(id: '1', category: 'Alimentação', monthlyLimit: 500.0);
      const gastoAtual = 425.0; 
      final progresso = gastoAtual / orc.monthlyLimit;

      expect(progresso, closeTo(0.85, 0.001));
      expect(progresso >= 0.8 && progresso < 1.0, isTrue);
    });
  });

  group('3. Importação CSV, Regex e Parser de Notificações', () {
    test('ExtratoImporter remove códigos numéricos e separa descrição de categoria', () {
      const csvSimulado = '''
Data;Descrição;Valor
10/12/2026;0048291 - COMPRA - SUPERMERCADO ATACADAO;-185,50
10/12/2026;987654 POSTO IPIRANGA COMBUSTIVEL;-120,00
10/12/2026;PIX RECEBIDO - JOAO SILVA;500,00
''';

      final lista = ExtratoImporter.processarCsv(csvSimulado);

      expect(lista.length, 3);

      expect(lista[0].description, 'Supermercado Atacadao');
      expect(lista[0].category, 'Alimentação');
      expect(lista[0].type, 'despesa');
      expect(lista[0].value, 185.50);

      expect(lista[1].description, 'Posto Ipiranga Combustivel');
      expect(lista[1].category, 'Transporte');
      expect(lista[1].value, 120.00);

      expect(lista[2].description, 'Joao Silva');
      expect(lista[2].type, 'receita');
      expect(lista[2].value, 500.00);
    });

    test('Parser de notificações extrai compra, PIX enviado e PIX recebido', () {
      final compra = parseNotificacaoSync('Compra de R\$ 45,90 aprovada em Padaria.');
      expect(compra, isNotNull);
      expect(compra!.value, 45.90);
      expect(compra.type, 'despesa');
      expect(compra.category, 'Alimentação');

      final pixEnviado = parseNotificacaoSync('Você enviou R\$ 80,00 para Carlos Souza.');
      expect(pixEnviado, isNotNull);
      expect(pixEnviado!.value, 80.00);
      expect(pixEnviado.type, 'despesa');

      final pixRecebido = parseNotificacaoSync('PIX recebido de R\$ 250,00 de Maria Oliveira.');
      expect(pixRecebido, isNotNull);
      expect(pixRecebido!.value, 250.00);
      expect(pixRecebido.type, 'receita');
    });

    test('IdiomaService retorna textos padronizados e chave início', () {
      expect(IdiomaService.t('início', 'pt'), 'Início');
      expect(IdiomaService.t('evolucao_mensal', 'pt'), 'Evolução Mensal');
    });
  });

  group('4. Recorrência Mensal Automática sem Duplicidade', () {
    test('Gera lançamento mensal para conta fixa e impede duplicação no mesmo mês', () {
      final fixas = [
        FixedExpense(id: 'f1', name: 'Aluguel', value: 1100.0, dueDay: 10, autoRepeat: true),
        FixedExpense(id: 'f2', name: 'Seguro Opcional', value: 90.0, dueDay: 15, autoRepeat: false),
      ];

      final now = DateTime.now();
      final ym = '${now.year}_${now.month.toString().padLeft(2, '0')}';
      final txs = <Transaction>[];

      List<Transaction> rodarSincronizacao(List<Transaction> atuais) {
        final chaves = atuais.map((t) => t.recurrenceKey).whereType<String>().toSet();
        final novas = <Transaction>[];

        for (final fix in fixas) {
          if (!fix.autoRepeat) continue;
          final chave = 'fixo_${fix.id}_$ym';
          if (chaves.contains(chave)) continue;

          novas.add(Transaction(
            id: 'rec_$chave',
            description: fix.name,
            value: fix.value,
            type: 'despesa',
            category: 'Casa',
            date: DateTime(now.year, now.month, fix.dueDay.clamp(1, 28)),
            automatic: true,
            recurrenceKey: chave,
          ));
        }
        return [...novas, ...atuais];
      }

      
      final aposPrimeira = rodarSincronizacao(txs);
      expect(aposPrimeira.length, 1);
      expect(aposPrimeira.first.description, 'Aluguel');

      
      final aposSegunda = rodarSincronizacao(aposPrimeira);
      expect(aposSegunda.length, 1);
    });
  });

  group('5. Radar Financeiro, Orçamento Personalizado, Parcelamentos e Idiomas (PT/EN/ES)', () {
    test('Orçamento personalizado ("Outros") soma por categoria ou palavra-chave na descrição', () {
      final despesasMes = [
        Transaction(
          id: '1',
          description: 'Compras Mercado Líder',
          value: 320.50,
          date: DateTime(2026, 12, 5),
          type: 'despesa',
          category: 'Outros',
          paymentMethod: 'debito',
        ),
        Transaction(
          id: '2',
          description: 'Supermercado DB',
          value: 179.50,
          date: DateTime(2026, 12, 8),
          type: 'despesa',
          category: 'Alimentação',
          paymentMethod: 'pix',
        ),
        Transaction(
          id: '3',
          description: 'Uber Centro',
          value: 25.00,
          date: DateTime(2026, 12, 9),
          type: 'despesa',
          category: 'Transporte',
          paymentMethod: 'pix',
        ),
      ];

      const categoriaTeto = 'Mercado';
      final catLower = categoriaTeto.toLowerCase();

      final gastoAtual = despesasMes
          .where((tx) =>
              tx.category.toLowerCase() == catLower ||
              tx.description.toLowerCase().contains(catLower))
          .fold<double>(0.0, (s, tx) => s + tx.value);

      expect(gastoAtual, 500.0);
    });

    test('Calcula margem segura do mês atual, previsão do próximo mês e meta de poupança', () {
      const saldoRealAtual = 2500.0;
      const receitasPendentesMes = 500.0;
      const despesasPendentesAvistaMes = 300.0;
      const faturaAtualCartao = 900.0;

      const limiteSeguro = saldoRealAtual +
          receitasPendentesMes -
          despesasPendentesAvistaMes -
          faturaAtualCartao;

      expect(limiteSeguro, 1800.0);

      const rendaPrevistaProxMes = 2000.0;
      const fixasPrevistas = 1300.0;
      const faturaProxMes = 950.0;

      const compromissosProxMes = fixasPrevistas + faturaProxMes;
      const saldoProjetado = rendaPrevistaProxMes - compromissosProxMes;
      const reservaSeguranca = rendaPrevistaProxMes * 0.10;
      const quantoPoupar = saldoProjetado < reservaSeguranca
          ? (reservaSeguranca - saldoProjetado)
          : 0.0;

      expect(saldoProjetado, -250.0);
      expect(quantoPoupar, 450.0);
    });

    test('Agrupa parcelamentos ativos e calcula parcelas restantes e saldo a quitar', () {
      final inicioMes = DateTime(2026, 12, 1);
      final txs = [
        Transaction(
          id: 'p1',
          description: 'Celular',
          value: 300.0,
          date: DateTime(2026, 11, 15),
          type: 'despesa',
          category: 'Outros',
          paymentMethod: 'credito',
          status: 'pago',
          installmentGroupId: 'grp_cel',
          installmentCurrent: 1,
          installmentTotal: 4,
        ),
        Transaction(
          id: 'p2',
          description: 'Celular',
          value: 300.0,
          date: DateTime(2026, 12, 15),
          type: 'despesa',
          category: 'Outros',
          paymentMethod: 'credito',
          status: 'pago',
          installmentGroupId: 'grp_cel',
          installmentCurrent: 2,
          installmentTotal: 4,
        ),
        Transaction(
          id: 'p3',
          description: 'Celular',
          value: 300.0,
          date: DateTime(2027, 1, 15),
          type: 'despesa',
          category: 'Outros',
          paymentMethod: 'credito',
          status: 'pendente',
          installmentGroupId: 'grp_cel',
          installmentCurrent: 3,
          installmentTotal: 4,
        ),
        Transaction(
          id: 'p4',
          description: 'Celular',
          value: 300.0,
          date: DateTime(2027, 2, 15),
          type: 'despesa',
          category: 'Outros',
          paymentMethod: 'credito',
          status: 'pendente',
          installmentGroupId: 'grp_cel',
          installmentCurrent: 4,
          installmentTotal: 4,
        ),
      ];

      final futurasOuAtuais = txs
          .where((t) => !t.date.isBefore(inicioMes) || t.status == 'pendente')
          .toList();

      expect(futurasOuAtuais.length, 3);
      expect(futurasOuAtuais.first.installmentCurrent, 2);
      expect(futurasOuAtuais.fold<double>(0.0, (s, t) => s + t.value), 900.0);
    });

    test('IdiomaService traduz todas as chaves novas em PT, EN e ES', () {
      const chavesNovas = [
        'radar_financeiro',
        'livre_gastar_mes',
        'previsao_prox_mes',
        'parcelamentos_andamento',
        'orcamento_categoria',
        'gastos_categoria',
        'cartoes_credito',
        'risco_vermelho',
        'saude_ok',
      ];

      for (final lang in ['pt', 'en', 'es']) {
        IdiomaService.idiomaAtual.value = lang;
        for (final chave in chavesNovas) {
          final traducao = IdiomaService.t(chave);
          expect(traducao.isNotEmpty, isTrue);
          expect(traducao, isNot(equals(chave)));
        }
      }

      IdiomaService.idiomaAtual.value = 'pt';
    });
  });
}