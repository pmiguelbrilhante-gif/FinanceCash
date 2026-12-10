import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/models.dart';
import '../services/storage.dart';
import '../services/extrato_importer.dart';
import '../services/relatorio_exporter.dart';
import '../services/notificacao_service.dart';
import '../services/auto_tracker_service.dart';
import '../main.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'dart:async';
import 'package:notification_listener_service/notification_listener_service.dart';
import '../services/parser.dart';
import '../services/idioma_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const kBlue = Color(0xFF1d4ed8);
const kBorder = Color(0xFF27272A);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  List<Transaction> _transactions = [];
  List<FixedExpense> _fixed = [];
  List<IncomeSource> _incomesList = [];
  List<Investment> _investments = [];
  List<CreditCard> _cards = [];
  List<CategoryBudget> _budgets = [];

  int _tab = 0;
  final _pageCtrl = PageController();
  NumberFormat get _fmt => IdiomaService.formatadorMoeda();

  bool _leitorAtivo = false;

  final List<String> _shortcuts = [
    'Pix',
    'Transferência',
    'Pagamento',
    'Mercado',
    'Combustível',
    'Farmácia',
    'Lazer',
    'Ifood',
    'Cinema',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    IdiomaService.carregar();
    AutoTrackerService.addListener(_onAutoTx);
    _verificarStatusLeitor();

    FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) {
        _loadAll(user.uid);
      } else {
        _loadAll('visitante');
      }
    });
  }

  void _onAutoTx() {
    if (mounted) _loadAll();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AutoTrackerService.removeListener(_onAutoTx);
    _pageCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _verificarStatusLeitor();
      AutoTrackerService.iniciar();
    }
  }

  Future<void> _loadAll([String? activeUid]) async {
    final uid = activeUid ?? Storage.currentUid ?? 'visitante';
    final t = await Storage.loadTransactions(uid);
    final f = await Storage.loadFixed(uid);
    final inc = await Storage.loadIncomes(uid);
    final inv = await Storage.loadInvestments(uid);
    final c = await Storage.loadCards(uid);
    final b = await Storage.loadBudgets(uid);

    final atualizadas = await _sincronizarRecorrenciasMensais(t, f, inc, uid);

    if (mounted) {
      setState(() {
        _transactions = atualizadas;
        _fixed = f;
        _incomesList = inc;
        _investments = inv;
        _cards = c;
        _budgets = b;
      });
      _verificarVencimentosProximos();
    }
  }

  Future<List<Transaction>> _sincronizarRecorrenciasMensais(
    List<Transaction> txs,
    List<FixedExpense> fixas,
    List<IncomeSource> rendas,
    String uid,
  ) async {
    final now = DateTime.now();
    final ym = '${now.year}_${now.month.toString().padLeft(2, '0')}';
    final chavesExistentes =
        txs.map((t) => t.recurrenceKey).whereType<String>().toSet();

    final novas = <Transaction>[];

    for (final fix in fixas) {
      if (!fix.autoRepeat) continue;
      final chave = 'fixo_${fix.id}_$ym';
      if (chavesExistentes.contains(chave)) continue;

      final diaSeguro = fix.dueDay.clamp(1, 28);
      novas.add(Transaction(
        id: 'rec_$chave',
        description: fix.name,
        value: fix.value,
        type: 'despesa',
        category: 'Casa',
        date: DateTime(now.year, now.month, diaSeguro, 9, 0),
        automatic: true,
        paymentMethod: 'pix',
        status: now.day >= diaSeguro ? 'pago' : 'pendente',
        recurrenceKey: chave,
      ));
    }

    for (final inc in rendas) {
      if (!inc.autoRepeat) continue;
      if (inc.receiveMonth != null && inc.receiveMonth != now.month) continue;
      final chave = 'renda_${inc.id}_$ym';
      if (chavesExistentes.contains(chave)) continue;

      final diaSeguro = inc.receiveDay.clamp(1, 28);
      novas.add(Transaction(
        id: 'rec_$chave',
        description: inc.name,
        value: inc.value,
        type: 'receita',
        category: 'Salário',
        date: DateTime(now.year, now.month, diaSeguro, 8, 0),
        automatic: true,
        paymentMethod: 'pix',
        status: now.day >= diaSeguro ? 'pago' : 'pendente',
        recurrenceKey: chave,
      ));
    }

    if (novas.isNotEmpty) {
      final listaFinal = [...novas, ...txs]
        ..sort((a, b) => b.date.compareTo(a.date));
      await Storage.saveTransactions(listaFinal, uid);
      return listaFinal;
    }

    return txs;
  }

  void _verificarVencimentosProximos() {
    final hoje = DateTime.now().day;
    for (int i = 0; i < _fixed.length; i++) {
      final f = _fixed[i];
      int diasRestantes = f.dueDay - hoje;
      if (diasRestantes >= 0 && diasRestantes <= 3) {
        final textoDia = diasRestantes == 0
            ? 'vence hoje!'
            : 'vence em $diasRestantes dia(s) (Dia ${f.dueDay}).';

        NotificacaoService.mostrarAlerta(
          id: 100 + i,
          titulo: 'Conta próxima do vencimento',
          corpo: '${f.name} (${_fmt.format(f.value)}) $textoDia',
        );
      }
    }
  }

  Future<void> _verificarStatusLeitor() async {
    try {
      final granted = await NotificationListenerService.isPermissionGranted();
      if (mounted) setState(() => _leitorAtivo = granted);
      if (granted) {
        await AutoTrackerService.iniciar();
      }
    } catch (e) {
      debugPrint('Erro ao verificar leitor: $e');
    }
  }

  Future<void> _solicitarPermissaoLeitor() async {
    // Aviso que aparece lá na Play Store fuleira
    final concordou = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.notifications_active, color: kBlue),
            SizedBox(width: 8),
            Expanded(child: Text('Leitura Automática de Transações')),
          ],
        ),
        content: const Text(
          'O FinanceCash solicita acesso às notificações do dispositivo para identificar automaticamente avisos de compras, PIX e transferências enviados pelos seus aplicativos bancários.\n\n'
          '• Os textos das notificações são processados para extrair apenas o valor, descrição e categoria do lançamento.\n'
          '• Nenhuma notificação pessoal ou mensagem de conversa é armazenada ou compartilhada com terceiros.\n\n'
          'Deseja abrir as configurações do Android para ativar essa permissão?',
          style: TextStyle(fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Agora não'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: kBlue, foregroundColor: Colors.white),
            child: const Text('Concordar e Ativar'),
          ),
        ],
      ),
    );

    if (concordou == true) {
      await NotificationListenerService.requestPermission();
      await _verificarStatusLeitor();
    }
  }

  double get _totalProventos {
    final hoje = DateTime.now();
    return _incomesList.where((i) {
      if (i.autoRepeat) return false;
      final mesValido = i.receiveMonth == null || i.receiveMonth == hoje.month;
      final diaValido = hoje.day >= i.receiveDay;
      return mesValido && diaValido;
    }).fold(0, (s, i) => s + i.value);
  }

  // apenas os lançamentos pagos e que não sejam crédito vão entrar no Saldo Atual
  double get _incomesTx => _transactions
      .where((t) => t.type == 'receita' && t.status == 'pago')
      .fold(0, (s, t) => s + t.value);
  double get _expensesTx => _transactions
      .where((t) =>
          t.type == 'despesa' &&
          t.status == 'pago' &&
          t.paymentMethod != 'credito')
      .fold(0, (s, t) => s + t.value);
  double get _fixedTotal =>
      _fixed.where((f) => !f.autoRepeat).fold(0, (s, f) => s + f.value);
  double get _balance =>
      _totalProventos + _incomesTx - _expensesTx - _fixedTotal;

  // fatura aberta do mês atual
  double get _faturaAtualTotal {
    final now = DateTime.now();
    return _transactions
        .where((t) =>
            t.type == 'despesa' &&
            t.paymentMethod == 'credito' &&
            t.date.year == now.year &&
            t.date.month == now.month)
        .fold(0, (s, t) => s + t.value);
  }

  // parcelas futuras
  double get _faturaFuturaTotal {
    final now = DateTime.now();
    final fimMesAtual = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
    return _transactions
        .where((t) =>
            t.type == 'despesa' &&
            t.paymentMethod == 'credito' &&
            t.date.isAfter(fimMesAtual))
        .fold(0, (s, t) => s + t.value);
  }

  void _goToTab(int i) {
    setState(() => _tab = i);
    _pageCtrl.animateToPage(i,
        duration: const Duration(milliseconds: 300), curve: Curves.easeInOut);
  }

  void _showSnack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgCard = isDark ? const Color(0xFF121212) : Colors.white;

    return ValueListenableBuilder<String>(
      valueListenable: IdiomaService.idiomaAtual,
      builder: (context, lang, _) => Scaffold(
        appBar: AppBar(
          elevation: 0,
          title: const Text('FinanceCash',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 22)),
        ),
        body: PageView(
          controller: _pageCtrl,
          dragStartBehavior: DragStartBehavior.start,
          onPageChanged: (i) => setState(() => _tab = i),
          children: [
            _buildDashboard(bgCard, isDark),
            _buildFinanceiro(bgCard, isDark),
            _buildConfiguracoes(bgCard, isDark),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _goToTab,
          destinations: [
            NavigationDestination(
                icon: const Icon(Icons.dashboard_outlined),
                selectedIcon: const Icon(Icons.dashboard),
                label: IdiomaService.t('início', lang)),
            NavigationDestination(
                icon: const Icon(Icons.account_balance_wallet_outlined),
                selectedIcon: const Icon(Icons.account_balance_wallet),
                label: IdiomaService.t('financeiro', lang)),
            NavigationDestination(
                icon: const Icon(Icons.settings_outlined),
                selectedIcon: const Icon(Icons.settings),
                label: IdiomaService.t('configuracoes', lang)),
          ],
        ),
        floatingActionButton: _tab == 0
            ? FloatingActionButton(
                onPressed: () => _showTxForm(),
                backgroundColor: kBlue,
                child: const Icon(Icons.add, color: Colors.white),
              )
            : null,
      ),
    );
  }

  // ABA 1: INÍCIO

  Widget _buildDashboard(Color bgCard, bool isDark) {
    final now = DateTime.now();
    final inicioMes = DateTime(now.year, now.month, 1);
    final txMes = _transactions
        .where((t) =>
            t.date.isAfter(inicioMes.subtract(const Duration(seconds: 1))))
        .toList();

    return RefreshIndicator(
      onRefresh: () => _loadAll(),
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: Theme.of(context).brightness == Brightness.dark
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF1C1C1E), Color(0xFF09090B)],
                  )
                : const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFFFFFFF), Color(0xFFF1F5F9)],
                  ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF27272A)
                  : const Color(0xFFE2E8F0),
            ),
          ),
          child: Column(children: [
            Text(IdiomaService.t('saldo_atual'),
                style: const TextStyle(color: Colors.grey, fontSize: 13)),
            const SizedBox(height: 4),
            Text(_fmt.format(_balance),
                style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.bold,
                    color: _balance >= 0 ? Colors.green : Colors.red)),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _resumoItem(IdiomaService.t('entradas'),
                    _totalProventos + _incomesTx, Colors.green),
                _resumoItem(IdiomaService.t('saidas'),
                    _expensesTx + _fixedTotal, Colors.red),
              ],
            ),
            if (_faturaAtualTotal > 0 || _faturaFuturaTotal > 0) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Divider(height: 1, color: kBorder),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _resumoItem('Fatura Atual', _faturaAtualTotal, Colors.orange),
                  _resumoItem(
                      'Parcelas Futuras', _faturaFuturaTotal, Colors.amber),
                ],
              ),
            ],
          ]),
        ),
        const SizedBox(height: 16),

        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: bgCard,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: kBlue.withValues(alpha: 0.4))),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.upload_file, color: kBlue, size: 20),
              const SizedBox(width: 8),
              Text(IdiomaService.t('importar_extrato'),
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 15)),
            ]),
            const SizedBox(height: 4),
            Text(IdiomaService.t('importar_desc'),
                style: const TextStyle(color: Colors.grey, fontSize: 12)),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _importarExtrato,
                icon: const Icon(Icons.folder_open_outlined, size: 18),
                label: Text(IdiomaService.t('selecionar_csv')),
                style: ElevatedButton.styleFrom(
                    backgroundColor: kBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10))),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 16),

        const Text('Atalhos de Lançamento',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: _shortcuts
              .map((s) => ActionChip(
                    label: Text(s),
                    backgroundColor: bgCard,
                    onPressed: () => _showTxForm(initialDesc: s),
                  ))
              .toList(),
        ),
        const SizedBox(height: 20),

        Text(IdiomaService.t('evolucao_mensal'),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        const SizedBox(height: 8),
        if (txMes.isNotEmpty) ...[
          Builder(builder: (context) {
            final int diasNoMes = DateTime(now.year, now.month + 1, 0).day;
            List<FlSpot> despesasSpots = [];
            List<FlSpot> receitasSpots = [];
            double maxValor = 0;

            for (int i = 1; i <= diasNoMes; i++) {
              double d = txMes
                  .where((t) => t.date.day == i && t.type == 'despesa')
                  .fold(0.0, (s, t) => s + t.value);
              double r = txMes
                  .where((t) => t.date.day == i && t.type == 'receita')
                  .fold(0.0, (s, t) => s + t.value);
              if (d > maxValor) maxValor = d;
              if (r > maxValor) maxValor = r;
              despesasSpots.add(FlSpot(i.toDouble(), d));
              receitasSpots.add(FlSpot(i.toDouble(), r));
            }

            final double topoGrafico = maxValor > 0 ? maxValor * 1.2 : 100.0;

            return Container(
              height: 250,
              padding: const EdgeInsets.only(
                  top: 24, bottom: 12, left: 12, right: 24),
              decoration: BoxDecoration(
                  color: bgCard, borderRadius: BorderRadius.circular(16)),
              child: LineChart(
                LineChartData(
                  minY: 0,
                  maxY: topoGrafico,
                  gridData: const FlGridData(show: false),
                  titlesData: FlTitlesData(
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (val, meta) {
                          if (val.toInt() % 5 != 0) return const SizedBox();
                          return Text('${val.toInt()}',
                              style: const TextStyle(
                                  fontSize: 10, color: Colors.grey));
                        },
                      ),
                    ),
                    leftTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                  ),
                  borderData: FlBorderData(show: false),
                  lineBarsData: [
                    LineChartBarData(
                      spots: receitasSpots,
                      isCurved: true,
                      color: Colors.green,
                      barWidth: 3,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(
                          show: true,
                          color: Colors.green.withValues(alpha: 0.1)),
                    ),
                    LineChartBarData(
                      spots: despesasSpots,
                      isCurved: true,
                      color: Colors.red,
                      barWidth: 3,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(
                          show: true, color: Colors.red.withValues(alpha: 0.1)),
                    ),
                  ],
                ),
              ),
            );
          }),
        ] else
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
                color: bgCard, borderRadius: BorderRadius.circular(16)),
            alignment: Alignment.center,
            child: const Text('Nenhuma movimentação este mês.',
                style: TextStyle(color: Colors.grey)),
          ),

        const SizedBox(height: 24),

        // Aqui em tese é onde era pra aparecer a lista dos ultimos lançamentos
        const Text('Últimos Lançamentos',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        const SizedBox(height: 8),
        if (_transactions.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            alignment: Alignment.center,
            child: const Text('Nenhum histórico encontrado.',
                style: TextStyle(color: Colors.grey)),
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _transactions.length > 10 ? 10 : _transactions.length,
            itemBuilder: (context, i) {
              final tx = _transactions[i];
              final isDespesa = tx.type == 'despesa';

              return Card(
                color: bgCard,
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                child: ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  leading: CircleAvatar(
                    backgroundColor: isDespesa
                        ? Colors.red.withValues(alpha: 0.1)
                        : Colors.green.withValues(alpha: 0.1),
                    child: Icon(
                        isDespesa ? Icons.arrow_downward : Icons.arrow_upward,
                        color: isDespesa ? Colors.red : Colors.green,
                        size: 20),
                  ),
                  title: Text(
                    tx.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  subtitle: Text(
                    '${DateFormat('dd/MM/yyyy').format(tx.date)} • ${tx.category} • ${tx.paymentMethod.toUpperCase()}'
                    '${tx.installmentTotal != null && tx.installmentTotal! > 1 ? ' (${tx.installmentCurrent}/${tx.installmentTotal})' : ''}'
                    '${tx.status == 'pendente' ? ' • Pendente' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color:
                          tx.status == 'pendente' ? Colors.amber : Colors.grey,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        (isDespesa ? '- ' : '+ ') + _fmt.format(tx.value),
                        style: TextStyle(
                            color: isDespesa ? Colors.red : Colors.green,
                            fontWeight: FontWeight.bold,
                            fontSize: 14),
                      ),
                      const SizedBox(width: 4),
                      if (tx.status == 'pendente')
                        IconButton(
                          tooltip: 'Marcar como pago',
                          icon: const Icon(Icons.check_circle_outline,
                              size: 18, color: Colors.green),
                          onPressed: () {
                            setState(() => tx.status = 'pago');
                            Storage.saveTransactions(_transactions);
                            _showSnack('Lançamento marcado como pago!');
                          },
                        ),
                      IconButton(
                        icon: const Icon(Icons.edit, size: 18),
                        onPressed: () => _showTxForm(editing: tx),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete,
                            size: 18, color: Colors.red),
                        onPressed: () {
                          setState(() =>
                              _transactions.removeWhere((t) => t.id == tx.id));
                          Storage.saveTransactions(_transactions);
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        const SizedBox(height: 80),
      ]),
    );
  }

  // ABA 2: FINANCEIRO

  Widget _buildFinanceiro(Color bgCard, bool isDark) {
    final now = DateTime.now();
    final despesasMes = _transactions
        .where((t) =>
            t.type == 'despesa' &&
            t.date.year == now.year &&
            t.date.month == now.month)
        .toList();

    final Map<String, double> gastosPorCategoria = {};
    for (final tx in despesasMes) {
      gastosPorCategoria[tx.category] =
          (gastosPorCategoria[tx.category] ?? 0) + tx.value;
    }
    final categoriasOrdenadas = gastosPorCategoria.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final totalDespesasMes = despesasMes.fold(0.0, (s, tx) => s + tx.value);

    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text('Orçamento por Categoria (Mês)',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          IconButton(
              icon: const Icon(Icons.add_chart, color: kBlue),
              onPressed: () => _showOrcamentoForm()),
        ],
      ),
      const SizedBox(height: 4),
      if (_budgets.isEmpty)
        const Text('Nenhum teto de gastos definido para categorias.',
            style: TextStyle(color: Colors.grey, fontSize: 12))
      else
        ..._budgets.map((orc) {
          final gastoAtual = gastosPorCategoria[orc.category] ?? 0.0;
          final progresso =
              orc.monthlyLimit > 0 ? (gastoAtual / orc.monthlyLimit) : 0.0;
          final corBarra = progresso >= 1.0
              ? Colors.red
              : progresso >= 0.8
                  ? Colors.orange
                  : Colors.green;

          return Card(
            color: bgCard,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          orc.category,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${_fmt.format(gastoAtual)} / ${_fmt.format(orc.monthlyLimit)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: corBarra,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit, size: 16),
                            padding: const EdgeInsets.only(left: 8),
                            constraints: const BoxConstraints(),
                            onPressed: () => _showOrcamentoForm(editing: orc),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete,
                                size: 16, color: Colors.red),
                            padding: const EdgeInsets.only(left: 8),
                            constraints: const BoxConstraints(),
                            onPressed: () {
                              setState(() =>
                                  _budgets.removeWhere((b) => b.id == orc.id));
                              Storage.saveBudgets(_budgets);
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: progresso.clamp(0.0, 1.0),
                      minHeight: 8,
                      backgroundColor: Colors.grey.withValues(alpha: 0.2),
                      valueColor: AlwaysStoppedAnimation<Color>(corBarra),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${(progresso * 100).toStringAsFixed(0)}% utilizado',
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ),
            ),
          );
        }),
      const SizedBox(height: 20),

      const Text('Gastos por Categoria (Mês Atual)',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      if (categoriasOrdenadas.isEmpty)
        const Text('Nenhuma despesa registrada neste mês.',
            style: TextStyle(color: Colors.grey, fontSize: 12))
      else
        Container(
          height: 220,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: bgCard, borderRadius: BorderRadius.circular(16)),
          child: Row(
            children: [
              Expanded(
                flex: 1,
                child: PieChart(
                  PieChartData(
                    centerSpaceRadius: 38,
                    sectionsSpace: 2,
                    sections: categoriasOrdenadas.asMap().entries.map((e) {
                      const cores = [
                        Colors.blue,
                        Colors.redAccent,
                        Colors.orange,
                        Colors.teal,
                        Colors.purpleAccent,
                        Colors.amber,
                        Colors.green,
                      ];
                      return PieChartSectionData(
                        value: e.value.value,
                        color: cores[e.key % cores.length],
                        radius: 28,
                        showTitle: false,
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 1,
                child: ListView.builder(
                  shrinkWrap: true,
                  physics: const BouncingScrollPhysics(),
                  itemCount: categoriasOrdenadas.length,
                  itemBuilder: (context, i) {
                    final item = categoriasOrdenadas[i];
                    const cores = [
                      Colors.blue,
                      Colors.redAccent,
                      Colors.orange,
                      Colors.teal,
                      Colors.purpleAccent,
                      Colors.amber,
                      Colors.green,
                    ];
                    final pct = totalDespesasMes > 0
                        ? (item.value / totalDespesasMes) * 100
                        : 0.0;

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10.0),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: cores[i % cores.length],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.key,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  '${pct.toStringAsFixed(1)}% (${_fmt.format(item.value)})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 10, color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 20),

      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text('Fontes de Renda',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          IconButton(
              icon: const Icon(Icons.add_circle, color: kBlue),
              onPressed: () => _showProventoForm()),
        ],
      ),
      const SizedBox(height: 4),
      if (_incomesList.isEmpty)
        const Text('Nenhuma fonte de renda cadastrada.',
            style: TextStyle(color: Colors.grey, fontSize: 12))
      else
        ..._incomesList.map((inc) => Card(
              color: bgCard,
              child: ListTile(
                title: Text(inc.name),
                subtitle: Text(_fmt.format(inc.value)),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                      icon: const Icon(Icons.edit, size: 18),
                      onPressed: () => _showProventoForm(editing: inc)),
                  IconButton(
                    icon: const Icon(Icons.delete, size: 18, color: Colors.red),
                    onPressed: () {
                      setState(() =>
                          _incomesList.removeWhere((i) => i.id == inc.id));
                      Storage.saveIncomes(_incomesList);
                    },
                  ),
                ]),
              ),
            )),
      const SizedBox(height: 20),

      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text('Cartões de Crédito',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          IconButton(
              icon: const Icon(Icons.add_card, color: Colors.purpleAccent),
              onPressed: () => _showCartaoForm()),
        ],
      ),
      const SizedBox(height: 4),
      if (_cards.isEmpty)
        const Text('Nenhum cartão de crédito cadastrado.',
            style: TextStyle(color: Colors.grey, fontSize: 12))
      else
        ..._cards.map((card) {
          final now = DateTime.now();
          final usado = _transactions
              .where((t) =>
                  t.type == 'despesa' &&
                  t.paymentMethod == 'credito' &&
                  t.cardId == card.id &&
                  (t.date.year > now.year ||
                      (t.date.year == now.year && t.date.month >= now.month)))
              .fold(0.0, (s, t) => s + t.value);
          final disponivel =
              (card.totalLimit - usado).clamp(0.0, double.infinity);

          return Card(
            color: bgCard,
            child: ListTile(
              leading:
                  const Icon(Icons.credit_card, color: Colors.purpleAccent),
              title: Text(card.name),
              subtitle: Text(
                'Fecha dia ${card.closingDay} • Vence dia ${card.dueDay}\n'
                'Disponível: ${_fmt.format(disponivel)} de ${_fmt.format(card.totalLimit)}',
              ),
              isThreeLine: true,
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                    icon: const Icon(Icons.edit, size: 18),
                    onPressed: () => _showCartaoForm(editing: card)),
                IconButton(
                  icon: const Icon(Icons.delete, size: 18, color: Colors.red),
                  onPressed: () {
                    setState(() => _cards.removeWhere((c) => c.id == card.id));
                    Storage.saveCards(_cards);
                  },
                ),
              ]),
            ),
          );
        }),
      const SizedBox(height: 20),

      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text('Contas Fixas',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          IconButton(
              icon: const Icon(Icons.add_circle, color: Colors.orange),
              onPressed: () => _showFixoForm()),
        ],
      ),
      const SizedBox(height: 4),
      if (_fixed.isEmpty)
        const Text('Nenhuma conta fixa cadastrada.',
            style: TextStyle(color: Colors.grey, fontSize: 12))
      else
        ..._fixed.map((fix) => Card(
              color: bgCard,
              child: ListTile(
                leading: const Icon(Icons.receipt_long, color: Colors.orange),
                title: Text(fix.name),
                subtitle:
                    Text('Vence dia ${fix.dueDay} • ${_fmt.format(fix.value)}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                      icon: const Icon(Icons.edit, size: 18),
                      onPressed: () => _showFixoForm(editing: fix)),
                  IconButton(
                    icon: const Icon(Icons.delete, size: 18, color: Colors.red),
                    onPressed: () {
                      setState(() => _fixed.removeWhere((f) => f.id == fix.id));
                      Storage.saveFixed(_fixed);
                    },
                  ),
                ]),
              ),
            )),
      const SizedBox(height: 20),

      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text('Investimentos',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          IconButton(
              icon: const Icon(Icons.add_circle, color: Colors.green),
              onPressed: () => _showInvestimentoForm()),
        ],
      ),
      const SizedBox(height: 4),
      if (_investments.isEmpty)
        const Text('Nenhum investimento cadastrado.',
            style: TextStyle(color: Colors.grey, fontSize: 12))
      else ...[
        ..._investments.map((inv) => Card(
              color: bgCard,
              child: ListTile(
                leading: const Icon(Icons.trending_up, color: Colors.green),
                title: Text('${inv.name} (${inv.type})'),
                subtitle: Text(
                    'Capital: ${_fmt.format(inv.amount)} • Rendimento: ${inv.yieldRate}% a.m.'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                      icon: const Icon(Icons.edit, size: 18),
                      onPressed: () => _showInvestimentoForm(editing: inv)),
                  IconButton(
                    icon: const Icon(Icons.delete, size: 18, color: Colors.red),
                    onPressed: () {
                      setState(() =>
                          _investments.removeWhere((i) => i.id == inv.id));
                      Storage.saveInvestments(_investments);
                    },
                  ),
                ]),
              ),
            )),
        const SizedBox(height: 16),

        // essa parte gera um gráfico bacaninha
        Container(
          height: 220,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: bgCard, borderRadius: BorderRadius.circular(16)),
          child: Row(
            children: [
              Expanded(
                flex: 1,
                child: PieChart(
                  PieChartData(
                    centerSpaceRadius: 40,
                    sectionsSpace: 2,
                    sections: _investments.asMap().entries.map((e) {
                      final cores = [
                        Colors.teal,
                        Colors.blue,
                        Colors.orange,
                        Colors.purple,
                        Colors.red,
                        Colors.green
                      ];
                      return PieChartSectionData(
                        value: e.value.amount,
                        color: cores[e.key % cores.length],
                        radius: 30,
                        showTitle: false,
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                flex: 1,
                child: ListView.builder(
                  shrinkWrap: true,
                  physics: const BouncingScrollPhysics(),
                  itemCount: _investments.length,
                  itemBuilder: (context, i) {
                    final inv = _investments[i];
                    final cores = [
                      Colors.teal,
                      Colors.blue,
                      Colors.orange,
                      Colors.purple,
                      Colors.red,
                      Colors.green
                    ];
                    final total =
                        _investments.fold(0.0, (s, val) => s + val.amount);
                    final pct = total > 0 ? (inv.amount / total) * 100 : 0.0;

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12.0),
                      child: Row(
                        children: [
                          Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: cores[i % cores.length])),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(inv.name,
                                    style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold),
                                    overflow: TextOverflow.ellipsis),
                                Text(
                                    '${pct.toStringAsFixed(1)}% (${_fmt.format(inv.amount)})',
                                    style: const TextStyle(
                                        fontSize: 10, color: Colors.grey)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              )
            ],
          ),
        ),
      ],
      const SizedBox(height: 20),

      // parte do PDF
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: bgCard, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Gerar relatório em PDF',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 4),
          const Text('Exporte gráficos e o histórico completo do mês.',
              style: TextStyle(color: Colors.grey, fontSize: 12)),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => _exportarRelatorio(_transactions),
              icon: const Icon(Icons.picture_as_pdf, size: 18),
              label: const Text('Baixar Relatório'),
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.black, foregroundColor: Colors.white),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 80),
    ]);
  }

  // ABA 3: CONFIGURAÇÕES

  Widget _buildConfiguracoes(Color bgCard, bool isDark) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        final user = snapshot.data;

        return ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Aparência',
              style: TextStyle(
                  color: Colors.grey,
                  fontSize: 12,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          SwitchListTile(
            title: Text(IdiomaService.t('modo_claro')),
            subtitle: Text(IdiomaService.t('modo_claro_desc')),
            value: !isDark,
            activeThumbColor: kBlue,
            onChanged: (val) {
              themeNotifier.value = val ? ThemeMode.light : ThemeMode.dark;
            },
          ),
          const SizedBox(height: 8),
          Card(
            color: bgCard,
            child: ListTile(
              leading: const Icon(Icons.language, color: kBlue),
              title: Text(IdiomaService.t('idioma')),
              subtitle: Text(IdiomaService.t('idioma_desc')),
              trailing: DropdownButton<String>(
                value: IdiomaService.idiomaAtual.value,
                underline: const SizedBox(),
                items: const [
                  DropdownMenuItem(value: 'pt', child: Text('Português')),
                  DropdownMenuItem(value: 'en', child: Text('English')),
                  DropdownMenuItem(value: 'es', child: Text('Español')),
                ],
                onChanged: (novoIdioma) async {
                  if (novoIdioma != null) {
                    await IdiomaService.alterarIdioma(novoIdioma);
                  }
                },
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(IdiomaService.t('configuracoes'),
              style: const TextStyle(
                  color: Colors.grey,
                  fontSize: 12,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Card(
            color: bgCard,
            child: ListTile(
              leading: const Icon(Icons.history, color: kBlue),
              title: const Text('Histórico Completo'),
              subtitle:
                  const Text('Ver, editar ou apagar todos os lançamentos'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 16),
              onTap: () => _showHistoricoCompleto(bgCard),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            color: bgCard,
            child: SwitchListTile(
              secondary: Icon(
                _leitorAtivo
                    ? Icons.auto_awesome
                    : Icons.notifications_off_outlined,
                color: _leitorAtivo ? Colors.green : Colors.grey,
              ),
              title: const Text('Lançamento automático via notificações'),
              subtitle: Text(
                _leitorAtivo
                    ? 'Ativo: lendo alertas bancários automaticamente'
                    : 'Toque para permitir leitura de alertas bancários',
              ),
              value: _leitorAtivo,
              activeThumbColor: kBlue,
              onChanged: (val) async {
                if (val) {
                  await _solicitarPermissaoLeitor();
                } else {
                  await NotificationListenerService.requestPermission();
                  await _verificarStatusLeitor();
                }
              },
            ),
          ),
          const SizedBox(height: 24),
          const Text('Conta Google',
              style: TextStyle(
                  color: Colors.grey,
                  fontSize: 12,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (user != null)
            Card(
              color: bgCard,
              child: ListTile(
                leading: CircleAvatar(
                    backgroundImage: user.photoURL != null
                        ? NetworkImage(user.photoURL!)
                        : null),
                title: Text(user.displayName ?? 'Usuário'),
                subtitle: Text(user.email ?? ''),
                trailing: IconButton(
                  icon: const Icon(Icons.logout, color: Colors.red),
                  onPressed: _sairConta,
                ),
              ),
            )
          else
            SizedBox(
              width: double.infinity,
              height: 52,
              child: OutlinedButton(
                onPressed: _loginGoogle,
                style: OutlinedButton.styleFrom(
                  backgroundColor:
                      Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xFF121212)
                          : Colors.white,
                  foregroundColor:
                      Theme.of(context).brightness == Brightness.dark
                          ? Colors.white
                          : const Color(0xFF1F2937),
                  elevation: 0,
                  side: BorderSide(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFF27272A)
                        : const Color(0xFFD1D5DB),
                    width: 1.2,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CustomPaint(
                      size: const Size(20, 20),
                      painter: _GoogleLogoPainter(),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'Continuar com o Google',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 24),
          const Text('Sobre e Legal',
              style: TextStyle(
                  color: Colors.grey,
                  fontSize: 12,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Card(
            color: bgCard,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined,
                      color: Colors.grey),
                  title: const Text('Política de Privacidade'),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => _showDocumentoLegal(
                    titulo: 'Política de Privacidade',
                    conteudo: _textoPoliticaPrivacidade,
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.description_outlined,
                      color: Colors.grey),
                  title: const Text('Termos de Uso'),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  onTap: () => _showDocumentoLegal(
                    titulo: 'Termos de Uso',
                    conteudo: _textoTermosUso,
                  ),
                ),
                const Divider(height: 1),
                const ListTile(
                  leading: Icon(Icons.info_outline, color: Colors.grey),
                  title: Text('Versão do Aplicativo'),
                  trailing: Text(
                    'v1.1.1',
                    style: TextStyle(
                      color: Colors.grey,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 80),
        ]);
      },
    );
  }

  void _showTxForm({String? initialDesc, Transaction? editing}) {
    String desc = editing?.description ?? initialDesc ?? '';
    double val = editing?.value ?? 0;

    String type = editing?.type ??
        ((desc.toLowerCase().contains('transferência') ||
                desc.toLowerCase().contains('pix'))
            ? 'receita'
            : 'despesa');

    String cat = editing?.category ?? 'Outros';

    if (editing == null) {
      if (desc.toLowerCase().contains('mercado') ||
          desc.toLowerCase().contains('ifood')) {
        cat = 'Alimentação';
        type = 'despesa';
      } else if (desc.toLowerCase().contains('combustível')) {
        cat = 'Transporte';
        type = 'despesa';
      } else if (desc.toLowerCase().contains('farmácia')) {
        cat = 'Saúde';
        type = 'despesa';
      }
    }

    String dropdownCat = kCategories.contains(cat) ? cat : 'Outros';
    String paymentMethod = editing?.paymentMethod ?? 'pix';
    String? selectedCardId =
        editing?.cardId ?? (_cards.isNotEmpty ? _cards.first.id : null);
    String status = editing?.status ?? 'pago';
    bool parcelado = (editing?.installmentTotal ?? 1) > 1;
    int parcelas = editing?.installmentTotal ?? 2;

    final descCtrl = TextEditingController(text: desc);
    final valCtrl =
        TextEditingController(text: val > 0 ? val.toStringAsFixed(2) : '');
    final accountCtrl = TextEditingController(text: editing?.accountName ?? '');
    final customCatCtrl = TextEditingController(
        text: dropdownCat == 'Outros' && editing != null ? cat : '');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setStateModal) {
          final valorDigitado =
              double.tryParse(valCtrl.text.replaceAll(',', '.')) ?? 0;
          final valorParcela = parcelado && parcelas > 0
              ? valorDigitado / parcelas
              : valorDigitado;

          return Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
                top: 20,
                left: 20,
                right: 20),
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(editing == null ? 'Novo Lançamento' : 'Editar Lançamento',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                        value: 'despesa',
                        label: Text('Saída'),
                        icon: Icon(Icons.arrow_downward, color: Colors.red)),
                    ButtonSegment(
                        value: 'receita',
                        label: Text('Entrada'),
                        icon: Icon(Icons.arrow_upward, color: Colors.green)),
                  ],
                  selected: {type},
                  onSelectionChanged: (Set<String> newSelection) =>
                      setStateModal(() {
                    type = newSelection.first;
                    if (type == 'receita' && paymentMethod == 'credito') {
                      paymentMethod = 'pix';
                      parcelado = false;
                    }
                  }),
                ),
                const SizedBox(height: 12),
                TextField(
                    controller: descCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Descrição', border: OutlineInputBorder())),
                const SizedBox(height: 8),
                TextField(
                    controller: valCtrl,
                    onChanged: (_) => setStateModal(() {}),
                    decoration: InputDecoration(
                        labelText:
                            parcelado ? 'Valor Total (R\$)' : 'Valor (R\$)',
                        border: const OutlineInputBorder()),
                    keyboardType: TextInputType.number),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: paymentMethod,
                  items: [
                    const DropdownMenuItem(value: 'pix', child: Text('Pix')),
                    const DropdownMenuItem(
                        value: 'debito', child: Text('Débito')),
                    if (type == 'despesa')
                      const DropdownMenuItem(
                          value: 'credito', child: Text('Cartão de Crédito')),
                    const DropdownMenuItem(
                        value: 'dinheiro', child: Text('Dinheiro')),
                  ],
                  onChanged: (v) => setStateModal(() {
                    paymentMethod = v!;
                    if (paymentMethod != 'credito') parcelado = false;
                  }),
                  decoration: const InputDecoration(
                      labelText: 'Meio de Pagamento',
                      border: OutlineInputBorder()),
                ),
                if (paymentMethod == 'credito' && _cards.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: selectedCardId,
                    items: _cards
                        .map((c) =>
                            DropdownMenuItem(value: c.id, child: Text(c.name)))
                        .toList(),
                    onChanged: (v) => setStateModal(() => selectedCardId = v),
                    decoration: const InputDecoration(
                        labelText: 'Cartão de Crédito',
                        border: OutlineInputBorder()),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                    controller: accountCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Conta Bancária / Origem (Opcional)',
                        border: OutlineInputBorder())),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: dropdownCat,
                  items: kCategories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) => setStateModal(() => dropdownCat = v!),
                  decoration: const InputDecoration(
                      labelText: 'Categoria', border: OutlineInputBorder()),
                ),
                if (dropdownCat == 'Outros') ...[
                  const SizedBox(height: 8),
                  TextField(
                      controller: customCatCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Digite a categoria',
                          border: OutlineInputBorder())),
                ],
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  items: const [
                    DropdownMenuItem(
                        value: 'pago', child: Text('Pago / Recebido')),
                    DropdownMenuItem(
                        value: 'pendente', child: Text('Pendente / Agendado')),
                  ],
                  onChanged: (v) => setStateModal(() => status = v!),
                  decoration: const InputDecoration(
                      labelText: 'Status', border: OutlineInputBorder()),
                ),
                if (editing == null &&
                    type == 'despesa' &&
                    paymentMethod == 'credito') ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Compra Parcelada'),
                    subtitle: parcelado && valorParcela > 0
                        ? Text(
                            '${parcelas}x de ${_fmt.format(valorParcela)}',
                            style: const TextStyle(color: Colors.amber),
                          )
                        : null,
                    value: parcelado,
                    onChanged: (v) => setStateModal(() => parcelado = v),
                  ),
                  if (parcelado)
                    DropdownButtonFormField<int>(
                      initialValue: parcelas,
                      items: List.generate(23, (i) => i + 2)
                          .map((n) => DropdownMenuItem(
                              value: n, child: Text('${n}x parcelas')))
                          .toList(),
                      onChanged: (v) => setStateModal(() => parcelas = v!),
                      decoration: const InputDecoration(
                          labelText: 'Quantidade de Parcelas',
                          border: OutlineInputBorder()),
                    ),
                ],
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () {
                    val =
                        double.tryParse(valCtrl.text.replaceAll(',', '.')) ?? 0;
                    if (descCtrl.text.isEmpty || val <= 0) return;

                    String categoriaFinal =
                        dropdownCat == 'Outros' && customCatCtrl.text.isNotEmpty
                            ? customCatCtrl.text
                            : dropdownCat;

                    if (editing == null) {
                      final agora = DateTime.now();
                      final baseId = agora.millisecondsSinceEpoch.toString();

                      if (parcelado &&
                          type == 'despesa' &&
                          paymentMethod == 'credito' &&
                          parcelas > 1) {
                        final unitario =
                            double.parse((val / parcelas).toStringAsFixed(2));
                        final cartaoSelecionado = _cards
                            .cast<CreditCard?>()
                            .firstWhere((c) => c?.id == selectedCardId,
                                orElse: () => null);
                        final int offsetFechamento =
                            (cartaoSelecionado != null &&
                                    agora.day >= cartaoSelecionado.closingDay)
                                ? 1
                                : 0;

                        final novasParcelas = <Transaction>[];
                        for (int i = 0; i < parcelas; i++) {
                          final mesAlvo = agora.month + offsetFechamento + i;
                          final dataParcela = DateTime(
                            agora.year,
                            mesAlvo,
                            agora.day.clamp(1, 28),
                            agora.hour,
                            agora.minute,
                          );
                          novasParcelas.add(Transaction(
                            id: '${baseId}_${i + 1}',
                            description: descCtrl.text,
                            value: unitario,
                            type: type,
                            category: categoriaFinal,
                            date: dataParcela,
                            paymentMethod: paymentMethod,
                            accountName: accountCtrl.text.trim().isEmpty
                                ? null
                                : accountCtrl.text.trim(),
                            cardId: selectedCardId,
                            status: i == 0 && offsetFechamento == 0
                                ? status
                                : 'pendente',
                            installmentGroupId: baseId,
                            installmentCurrent: i + 1,
                            installmentTotal: parcelas,
                          ));
                        }
                        setState(() => _transactions = [
                              ...novasParcelas,
                              ..._transactions
                            ]);
                      } else {
                        final tx = Transaction(
                          id: baseId,
                          description: descCtrl.text,
                          value: val,
                          type: type,
                          category: categoriaFinal,
                          date: agora,
                          paymentMethod: paymentMethod,
                          accountName: accountCtrl.text.trim().isEmpty
                              ? null
                              : accountCtrl.text.trim(),
                          cardId: paymentMethod == 'credito'
                              ? selectedCardId
                              : null,
                          status: status,
                        );
                        setState(() => _transactions = [tx, ..._transactions]);
                      }
                    } else {
                      setState(() {
                        editing.description = descCtrl.text;
                        editing.value = val;
                        editing.type = type;
                        editing.category = categoriaFinal;
                        editing.paymentMethod = paymentMethod;
                        editing.accountName = accountCtrl.text.trim().isEmpty
                            ? null
                            : accountCtrl.text.trim();
                        editing.cardId =
                            paymentMethod == 'credito' ? selectedCardId : null;
                        editing.status = status;
                      });
                    }

                    Storage.saveTransactions(_transactions);
                    Navigator.pop(ctx);
                  },
                  child: const Text('Salvar'),
                ),
                const SizedBox(height: 20),
              ]),
            ),
          );
        },
      ),
    );
  }

  void _showCartaoForm({CreditCard? editing}) {
    final nameCtrl = TextEditingController(text: editing?.name ?? '');
    final limitCtrl = TextEditingController(
        text: editing != null ? editing.totalLimit.toStringAsFixed(2) : '');
    final closingCtrl = TextEditingController(
        text: editing != null ? editing.closingDay.toString() : '5');
    final dueCtrl = TextEditingController(
        text: editing != null ? editing.dueDay.toString() : '12');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(editing == null ? 'Novo Cartão' : 'Editar Cartão'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: nameCtrl,
              decoration:
                  const InputDecoration(labelText: 'Nome (Ex: Nubank, Inter)')),
          const SizedBox(height: 8),
          TextField(
              controller: limitCtrl,
              decoration:
                  const InputDecoration(labelText: 'Limite Total (R\$)'),
              keyboardType: TextInputType.number),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
                child: TextField(
                    controller: closingCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Dia Fechamento'),
                    keyboardType: TextInputType.number)),
            const SizedBox(width: 8),
            Expanded(
                child: TextField(
                    controller: dueCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Dia Vencimento'),
                    keyboardType: TextInputType.number)),
          ]),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () {
              final lim =
                  double.tryParse(limitCtrl.text.replaceAll(',', '.')) ?? 0;
              final close = int.tryParse(closingCtrl.text) ?? 5;
              final due = int.tryParse(dueCtrl.text) ?? 12;
              if (nameCtrl.text.isEmpty || lim <= 0) return;

              if (editing == null) {
                _cards.add(CreditCard(
                  id: DateTime.now().millisecondsSinceEpoch.toString(),
                  name: nameCtrl.text,
                  totalLimit: lim,
                  closingDay: close.clamp(1, 31),
                  dueDay: due.clamp(1, 31),
                ));
              } else {
                editing.name = nameCtrl.text;
                editing.totalLimit = lim;
                editing.closingDay = close.clamp(1, 31);
                editing.dueDay = due.clamp(1, 31);
              }
              Storage.saveCards(_cards);
              setState(() {});
              Navigator.pop(ctx);
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
  }

  void _showProventoForm({IncomeSource? editing}) {
    final nameCtrl = TextEditingController(text: editing?.name ?? '');
    final valCtrl = TextEditingController(
        text: editing != null ? editing.value.toStringAsFixed(2) : '');
    final dayCtrl = TextEditingController(
        text: editing != null ? editing.receiveDay.toString() : '1');
    final monthCtrl =
        TextEditingController(text: editing?.receiveMonth?.toString() ?? '');
    bool autoRepeat = editing?.autoRepeat ?? true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setStateModal) => AlertDialog(
          title:
              Text(editing == null ? 'Nova Fonte de Renda' : 'Editar Provento'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                    labelText: 'Nome (Ex: Salário, Aluguel)')),
            const SizedBox(height: 8),
            TextField(
                controller: valCtrl,
                decoration: const InputDecoration(labelText: 'Valor (R\$)'),
                keyboardType: TextInputType.number),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                  child: TextField(
                      controller: dayCtrl,
                      decoration: const InputDecoration(labelText: 'Dia'),
                      keyboardType: TextInputType.number)),
              const SizedBox(width: 8),
              Expanded(
                  child: TextField(
                      controller: monthCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Mês (Opcional)'),
                      keyboardType: TextInputType.number)),
            ]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Lançar automaticamente todo mês',
                  style: TextStyle(fontSize: 13)),
              value: autoRepeat,
              onChanged: (v) => setStateModal(() => autoRepeat = v),
            ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () async {
                final v =
                    double.tryParse(valCtrl.text.replaceAll(',', '.')) ?? 0;
                final d = int.tryParse(dayCtrl.text) ?? 1;
                final m = int.tryParse(monthCtrl.text);

                if (nameCtrl.text.isEmpty || v <= 0) return;
                if (editing == null) {
                  _incomesList.add(IncomeSource(
                    id: DateTime.now().millisecondsSinceEpoch.toString(),
                    name: nameCtrl.text,
                    value: v,
                    receiveDay: d,
                    receiveMonth: m,
                    autoRepeat: autoRepeat,
                  ));
                } else {
                  editing.name = nameCtrl.text;
                  editing.value = v;
                  editing.receiveDay = d;
                  editing.receiveMonth = m;
                  editing.autoRepeat = autoRepeat;
                }
                await Storage.saveIncomes(_incomesList);
                final uid = Storage.currentUid ?? 'visitante';
                final atualizadas = await _sincronizarRecorrenciasMensais(
                    _transactions, _fixed, _incomesList, uid);
                if (mounted) {
                  setState(() => _transactions = atualizadas);
                }
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                }
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
  }

  void _showInvestimentoForm({Investment? editing}) {
    final nameCtrl = TextEditingController(text: editing?.name ?? '');
    final amtCtrl = TextEditingController(
        text: editing != null ? editing.amount.toStringAsFixed(2) : '');
    final rateCtrl = TextEditingController(
        text: editing != null ? editing.yieldRate.toStringAsFixed(2) : '');
    String selectedType = editing?.type ?? 'Renda Fixa';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setStateModal) => AlertDialog(
          title: Text(
              editing == null ? 'Novo Investimento' : 'Editar Investimento'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Nome do Ativo')),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: selectedType,
              items: [
                'Renda Fixa',
                'Ações',
                'FIIs',
                'Criptomoedas',
                'Negócio Próprio'
              ].map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
              onChanged: (v) => setStateModal(() => selectedType = v!),
              decoration: const InputDecoration(labelText: 'Categoria'),
            ),
            const SizedBox(height: 8),
            TextField(
                controller: amtCtrl,
                decoration:
                    const InputDecoration(labelText: 'Capital Investido (R\$)'),
                keyboardType: TextInputType.number),
            const SizedBox(height: 8),
            TextField(
                controller: rateCtrl,
                decoration: const InputDecoration(
                    labelText: 'Rendimento Estimado (% a.m.)'),
                keyboardType: TextInputType.number),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () {
                final a =
                    double.tryParse(amtCtrl.text.replaceAll(',', '.')) ?? 0;
                final r =
                    double.tryParse(rateCtrl.text.replaceAll(',', '.')) ?? 0;
                if (nameCtrl.text.isEmpty || a <= 0) return;

                if (editing == null) {
                  _investments.add(Investment(
                      id: DateTime.now().millisecondsSinceEpoch.toString(),
                      name: nameCtrl.text,
                      amount: a,
                      yieldRate: r,
                      type: selectedType));
                } else {
                  editing.name = nameCtrl.text;
                  editing.amount = a;
                  editing.yieldRate = r;
                  editing.type = selectedType;
                }
                Storage.saveInvestments(_investments);
                setState(() {});
                Navigator.pop(ctx);
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
  }

  void _showFixoForm({FixedExpense? editing}) {
    final nameCtrl = TextEditingController(text: editing?.name ?? '');
    final valCtrl = TextEditingController(
        text: editing != null ? editing.value.toStringAsFixed(2) : '');
    final dayCtrl = TextEditingController(
        text: editing != null ? editing.dueDay.toString() : '10');
    bool autoRepeat = editing?.autoRepeat ?? true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setStateModal) => AlertDialog(
          title:
              Text(editing == null ? 'Nova Conta Fixa' : 'Editar Conta Fixa'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                    labelText: 'Nome da Conta (Ex: Aluguel)')),
            const SizedBox(height: 8),
            TextField(
                controller: valCtrl,
                decoration:
                    const InputDecoration(labelText: 'Valor Mensal (R\$)'),
                keyboardType: TextInputType.number),
            const SizedBox(height: 8),
            TextField(
                controller: dayCtrl,
                decoration: const InputDecoration(
                    labelText: 'Dia do Vencimento (1 a 31)'),
                keyboardType: TextInputType.number),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Lançar automaticamente todo mês',
                  style: TextStyle(fontSize: 13)),
              value: autoRepeat,
              onChanged: (v) => setStateModal(() => autoRepeat = v),
            ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () async {
                final v =
                    double.tryParse(valCtrl.text.replaceAll(',', '.')) ?? 0;
                final d = int.tryParse(dayCtrl.text) ?? 10;
                if (nameCtrl.text.isEmpty || v <= 0) return;
                if (editing == null) {
                  _fixed.add(FixedExpense(
                    id: DateTime.now().millisecondsSinceEpoch.toString(),
                    name: nameCtrl.text,
                    value: v,
                    dueDay: d,
                    autoRepeat: autoRepeat,
                  ));
                } else {
                  editing.name = nameCtrl.text;
                  editing.value = v;
                  editing.dueDay = d;
                  editing.autoRepeat = autoRepeat;
                }
                await Storage.saveFixed(_fixed);
                final uid = Storage.currentUid ?? 'visitante';
                final atualizadas = await _sincronizarRecorrenciasMensais(
                    _transactions, _fixed, _incomesList, uid);
                if (mounted) {
                  setState(() => _transactions = atualizadas);
                }
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                }
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _importarExtrato() async {
    final txs = await ExtratoImporter.importar();
    if (txs.isNotEmpty) {
      setState(() => _transactions = [...txs, ..._transactions]);
      Storage.saveTransactions(_transactions);

      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${txs.length} itens importados!'),
          content: SizedBox(
            width: double.maxFinite,
            height: 300,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: txs.length,
              itemBuilder: (c, i) => ListTile(
                leading: Icon(
                    txs[i].type == 'despesa'
                        ? Icons.remove_circle
                        : Icons.add_circle,
                    color:
                        txs[i].type == 'despesa' ? Colors.red : Colors.green),
                title: Text(txs[i].description,
                    style: const TextStyle(fontSize: 14)),
                subtitle:
                    Text(txs[i].category, style: const TextStyle(fontSize: 12)),
                trailing: Text(_fmt.format(txs[i].value),
                    style: TextStyle(
                        color: txs[i].type == 'despesa'
                            ? Colors.red
                            : Colors.green,
                        fontWeight: FontWeight.bold)),
              ),
            ),
          ),
          actions: [
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Concluir'))
          ],
        ),
      );
    }
  }

  Future<void> _exportarRelatorio(List<Transaction> txs) async {
    await RelatorioExporter.exportar(
      transacoes: txs,
      gastosFixos: _fixedTotal,
      proventosTotais: _totalProventos,
    );
    _showSnack(IdiomaService.t('pdf_sucesso'));
  }

  Future<void> _loginGoogle() async {
    try {
      final googleSignIn = GoogleSignIn(
        serverClientId:
            '807376845619-vvj0bssndd4imevghkvn43vpksf06umm.apps.googleusercontent.com',
      );
      await googleSignIn.signOut();
      final googleUser = await googleSignIn.signIn();
      if (googleUser == null) return;
      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      await FirebaseAuth.instance.signInWithCredential(credential);
      _showSnack('Login com Google realizado com sucesso!');
    } catch (e) {
      _showSnack('Erro ao entrar com Google: $e');
    }
  }

  Future<void> _sairConta() async {
    try {
      await GoogleSignIn().signOut();
      await FirebaseAuth.instance.signOut();
      if (mounted) {
        setState(() {});
        _showSnack('Você saiu da conta.');
      }
    } catch (e) {
      _showSnack('Erro ao sair: $e');
    }
  }

  Widget _resumoItem(String label, double value, Color color) =>
      Column(children: [
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
        Text(_fmt.format(value),
            style: TextStyle(
                color: color, fontWeight: FontWeight.bold, fontSize: 15)),
      ]);

  void _showOrcamentoForm({CategoryBudget? editing}) {
    String selectedCat = editing?.category ?? kCategories.first;
    final limitCtrl = TextEditingController(
        text: editing != null ? editing.monthlyLimit.toStringAsFixed(2) : '');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setStateModal) => AlertDialog(
          title: Text(editing == null ? 'Novo Orçamento' : 'Editar Orçamento'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              initialValue: kCategories.contains(selectedCat)
                  ? selectedCat
                  : kCategories.first,
              items: kCategories
                  .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                  .toList(),
              onChanged: (v) => setStateModal(() => selectedCat = v!),
              decoration: const InputDecoration(labelText: 'Categoria'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: limitCtrl,
              decoration:
                  const InputDecoration(labelText: 'Limite Mensal (R\$)'),
              keyboardType: TextInputType.number,
            ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () {
                final lim =
                    double.tryParse(limitCtrl.text.replaceAll(',', '.')) ?? 0;
                if (lim <= 0) return;

                if (editing == null) {
                  final existente = _budgets.cast<CategoryBudget?>().firstWhere(
                      (b) => b?.category == selectedCat,
                      orElse: () => null);
                  if (existente != null) {
                    existente.monthlyLimit = lim;
                  } else {
                    _budgets.add(CategoryBudget(
                      id: DateTime.now().millisecondsSinceEpoch.toString(),
                      category: selectedCat,
                      monthlyLimit: lim,
                    ));
                  }
                } else {
                  editing.category = selectedCat;
                  editing.monthlyLimit = lim;
                }
                Storage.saveBudgets(_budgets);
                setState(() {});
                Navigator.pop(ctx);
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
  }

  void _showHistoricoCompleto(Color bgCard) {
    final searchCtrl = TextEditingController();
    String filtroTipo = 'todos';
    String filtroCategoria = 'Todas';
    String filtroMesAno = 'Todos';

    final mesesDisponiveis = <String>{'Todos'};
    for (final tx in _transactions) {
      mesesDisponiveis.add(DateFormat('MM/yyyy').format(tx.date));
    }

    final categoriasDisponiveis = <String>{'Todas', ...kCategories};
    for (final tx in _transactions) {
      categoriasDisponiveis.add(tx.category);
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setStateModal) {
          final termo = searchCtrl.text.trim().toLowerCase();
          final filtradas = _transactions.where((tx) {
            final bateBusca = termo.isEmpty ||
                tx.description.toLowerCase().contains(termo) ||
                tx.category.toLowerCase().contains(termo);
            final bateTipo = filtroTipo == 'todos' || tx.type == filtroTipo;
            final bateCat =
                filtroCategoria == 'Todas' || tx.category == filtroCategoria;
            final mesTx = DateFormat('MM/yyyy').format(tx.date);
            final bateMes = filtroMesAno == 'Todos' || mesTx == filtroMesAno;
            return bateBusca && bateTipo && bateCat && bateMes;
          }).toList();

          return Container(
            height: MediaQuery.of(ctx).size.height * 0.9,
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                        color: Colors.grey,
                        borderRadius: BorderRadius.circular(10))),
                const SizedBox(height: 12),
                const Text('Todos os Lançamentos',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    controller: searchCtrl,
                    onChanged: (_) => setStateModal(() {}),
                    decoration: InputDecoration(
                      hintText: 'Buscar por descrição ou categoria...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                searchCtrl.clear();
                                setStateModal(() {});
                              },
                            )
                          : null,
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('Todos'),
                        selected: filtroTipo == 'todos',
                        onSelected: (_) =>
                            setStateModal(() => filtroTipo = 'todos'),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('Entradas'),
                        selected: filtroTipo == 'receita',
                        onSelected: (_) =>
                            setStateModal(() => filtroTipo = 'receita'),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('Saídas'),
                        selected: filtroTipo == 'despesa',
                        onSelected: (_) =>
                            setStateModal(() => filtroTipo = 'despesa'),
                      ),
                      const SizedBox(width: 10),
                      DropdownButton<String>(
                        value: filtroMesAno,
                        underline: const SizedBox(),
                        items: mesesDisponiveis
                            .map((m) => DropdownMenuItem(
                                value: m,
                                child: Text(m == 'Todos' ? 'Mês: Todos' : m,
                                    style: const TextStyle(fontSize: 12))))
                            .toList(),
                        onChanged: (v) =>
                            setStateModal(() => filtroMesAno = v!),
                      ),
                      const SizedBox(width: 10),
                      DropdownButton<String>(
                        value: filtroCategoria,
                        underline: const SizedBox(),
                        items: categoriasDisponiveis
                            .map((c) => DropdownMenuItem(
                                value: c,
                                child: Text(c == 'Todas' ? 'Cat: Todas' : c,
                                    style: const TextStyle(fontSize: 12))))
                            .toList(),
                        onChanged: (v) =>
                            setStateModal(() => filtroCategoria = v!),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: filtradas.isEmpty
                      ? const Center(
                          child: Text('Nenhum lançamento encontrado.',
                              style: TextStyle(color: Colors.grey)))
                      : ListView.builder(
                          physics: const BouncingScrollPhysics(),
                          itemCount: filtradas.length,
                          itemBuilder: (context, i) {
                            final tx = filtradas[i];
                            final isDespesa = tx.type == 'despesa';

                            return Card(
                              color: bgCard,
                              margin: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 4),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 4),
                                leading: CircleAvatar(
                                  backgroundColor: isDespesa
                                      ? Colors.red.withValues(alpha: 0.1)
                                      : Colors.green.withValues(alpha: 0.1),
                                  child: Icon(
                                      isDespesa
                                          ? Icons.arrow_downward
                                          : Icons.arrow_upward,
                                      color:
                                          isDespesa ? Colors.red : Colors.green,
                                      size: 20),
                                ),
                                title: Text(
                                  tx.description,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14),
                                ),
                                subtitle: Text(
                                  '${DateFormat('dd/MM/yyyy').format(tx.date)} • ${tx.category}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12, color: Colors.grey),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      (isDespesa ? '- ' : '+ ') +
                                          _fmt.format(tx.value),
                                      style: TextStyle(
                                          color: isDespesa
                                              ? Colors.red
                                              : Colors.green,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14),
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      icon: const Icon(Icons.edit, size: 18),
                                      onPressed: () {
                                        Navigator.pop(ctx);
                                        _showTxForm(editing: tx);
                                      },
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete,
                                          size: 18, color: Colors.red),
                                      onPressed: () {
                                        setState(() => _transactions
                                            .removeWhere((t) => t.id == tx.id));
                                        setStateModal(() {});
                                        Storage.saveTransactions(_transactions);
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showDocumentoLegal({required String titulo, required String conteudo}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.85,
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              titulo,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Text(
                  conteudo,
                  style: const TextStyle(fontSize: 14, height: 1.6),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const String _textoPoliticaPrivacidade = '''
Última atualização: Novembro de 2026

Esta Política de Privacidade descreve como o aplicativo FinanceCash, desenvolvido e mantido por Paulo Miguel Leão Brilhante, coleta, utiliza, armazena e protege os dados dos usuários, em estrita conformidade com a Lei Geral de Proteção de Dados Pessoais (LGPD — Lei nº 13.709/2018), o Marco Civil da Internet (Lei nº 12.965/2014) e as Políticas do Programa para Desenvolvedores do Google Play.

1. CONTROLADOR E ENCARREGADO DE DADOS (DPO)
• Controlador: Paulo Miguel Leão Brilhante
• Canal de Atendimento e Encarregado (DPO): financecash.mb@gmail.com

2. DADOS COLETADOS, FINALIDADE E BASE LEGAL (ART. 7º DA LGPD)
O FinanceCash aplica o princípio da minimização de dados, coletando apenas o estritamente necessário para suas funcionalidades:
• Modo Visitante (Armazenamento Local): Você pode utilizar o aplicativo sem criar conta ou fornecer dados pessoais. Nesse modo, todos os registros ficam salvos exclusivamente na memória interna do seu dispositivo.
• Dados de Autenticação Google (Opcional — Base Legal: Execução de Contrato e Consentimento): Caso opte por ativar a sincronização em nuvem via Google Sign-In / Firebase Authentication, coletamos seu nome de exibição, endereço de e-mail, foto de perfil (URL pública) e identificador único (UID) exclusivamente para autenticar sua conta e vincular seus registros financeiros na nuvem.
• Registros Financeiros (Base Legal: Execução de Contrato): Receitas, despesas, contas fixas, fontes de renda e investimentos inseridos manualmente, importados via arquivos CSV ou capturados via notificações são processados unicamente para cálculo de saldos, geração de gráficos e exportação de relatórios em PDF pelo próprio usuário.
• Leitura de Notificações Bancárias (Opcional — Base Legal: Consentimento Expresso): Caso você conceda a permissão de Acesso às Notificações do Android, o aplicativo monitora localmente alertas emitidos exclusivamente por instituições financeiras e carteiras digitais reconhecidas, extraindo apenas valor, descrição e categoria da transação. Mensagens pessoais, SMS privados, e-mails ou notificações de redes sociais são ignorados imediatamente e jamais são armazenados, lidos ou transmitidos.

3. ARMAZENAMENTO, TRANSFERÊNCIA INTERNACIONAL E SEGURANÇA
• Os dados sincronizados na nuvem são armazenados na infraestrutura do Google Firebase (Google Cloud Platform), que pode operar servidores fora do Brasil, garantindo nível de proteção adequado conforme o Art. 33 da LGPD e certificações internacionais (ISO/IEC 27001 e SOC 2).
• Todas as comunicações entre o aplicativo e os servidores ocorrem sob criptografia em trânsito (HTTPS/TLS), com regras de segurança que restringem o acesso aos dados exclusivamente ao UID do titular autenticado.
• Não vendemos, alugamos, cedemos ou monetizamos dados pessoais ou financeiros com terceiros, anunciantes ou corretores de dados.

4. RETENÇÃO E EXCLUSÃO DE DADOS
• Os dados permanecem armazenados enquanto você mantiver sua conta ativa ou os registros no dispositivo.
• Você pode editar ou apagar lançamentos individualmente a qualquer momento dentro do próprio aplicativo, revogar a permissão de leitura de notificações nas configurações do Android ou desinstalar o app para apagar os dados locais.
• Para solicitar a exclusão definitiva da sua conta e de todos os registros armazenados na nuvem, envie um e-mail para financecash.mb@gmail.com com o assunto "Exclusão de Dados". A remoção será concluída em até 15 (quinze) dias úteis.

5. DIREITOS DO TITULAR (ART. 18 DA LGPD)
Você tem direito a solicitar, a qualquer momento e mediante requisição gratuita ao e-mail financecash.mb@gmail.com: confirmação da existência de tratamento; acesso aos dados; correção de dados incompletos ou desatualizados; portabilidade ou exportação (já disponível via PDF no app); revogação do consentimento; e eliminação dos dados pessoais tratados.

6. PRIVACIDADE DE MENORES DE IDADE
O FinanceCash não é direcionado a menores de 18 (dezoito) anos e não coleta intencionalmente dados de crianças ou adolescentes sem supervisão de seus responsáveis legais.

7. ALTERAÇÕES NESTA POLÍTICA
Esta Política poderá ser atualizada para refletir melhorias técnicas ou exigências legais. A data da última revisão estará sempre indicada no topo deste documento.
''';

  static const String _textoTermosUso = '''
Última atualização: Novembro de 2026

Bem-vindo ao FinanceCash. Ao baixar, instalar ou utilizar este aplicativo, você declara ter lido, compreendido e concordado integralmente com estes Termos de Uso.

1. OBJETO E NATUREZA DO SERVIÇO
O FinanceCash é uma ferramenta tecnológica de organização e controle financeiro pessoal desenvolvida por Paulo Miguel Leão Brilhante, destinada ao registro de receitas, despesas, contas fixas, investimentos, importação de extratos em CSV e geração de relatórios em PDF.

2. ISENÇÃO DE RESPONSABILIDADE FINANCEIRA, CONTÁBIL E TRIBUTÁRIA
• O FinanceCash NÃO é uma instituição financeira, banco, corretora de valores, gestor de recursos ou consultoria de investimentos, não realizando intermediação financeira, movimentação bancária ou custódia de valores.
• Os saldos, gráficos, percentuais de rendimento e relatórios apresentados têm caráter estritamente informativo e dependem exclusivamente da precisão das informações inseridas ou importadas pelo usuário.
• Nenhuma informação exibida no aplicativo constitui recomendação de investimento, consultoria financeira, parecer contábil ou orientação fiscal/tributária. Decisões financeiras tomadas com base nos registros do aplicativo são de exclusiva responsabilidade do usuário.

3. LIMITAÇÃO DE RESPONSABILIDADE TÉCNICA E AUTOMAÇÃO
• O recurso opcional de leitura automática de notificações bancárias e a importação de arquivos CSV dependem do formato de texto emitido por cada instituição financeira e das permissões/restrições de economia de bateria do sistema operacional Android. Eventuais falhas de reconhecimento, atrasos ou duplicidades decorrentes de alterações nos padrões dos bancos não geram responsabilidade civil ao desenvolvedor, cabendo ao usuário conferir periodicamente seus lançamentos.
• O desenvolvedor não se responsabiliza por perdas de dados locais decorrentes de falha física do aparelho, formatação, perda de acesso à conta Google do usuário ou desinstalação do aplicativo sem sincronização ativa na nuvem.

4. OBRIGAÇÕES DO USUÁRIO
O usuário compromete-se a utilizar o FinanceCash de forma lícita, a manter a segurança de seu dispositivo e de sua conta Google vinculada, e a não tentar descompilar, realizar engenharia reversa, explorar vulnerabilidades ou distribuir versões modificadas do aplicativo.

5. PROPRIEDADE INTELECTUAL
Todos os direitos autorais e de propriedade intelectual sobre o código-fonte, arquitetura, layout, logotipos, ícones e a marca FinanceCash pertencem exclusivamente a Paulo Miguel Leão Brilhante, sendo protegidos pela Lei de Direitos Autorais (Lei nº 9.610/1998) e pela Lei de Software (Lei nº 9.609/1998).

6. DISPOSIÇÕES GERAIS E FORO
Estes Termos são regidos pelas leis da República Federativa do Brasil. Fica eleito o foro da Comarca de Manaus, Estado do Amazonas, para dirimir quaisquer controvérsias oriundas deste instrumento, ressalvado o foro do domicílio do consumidor quando aplicável nos termos do Código de Defesa do Consumidor (Lei nº 8.078/1990).

Contato oficial e suporte: financecash.mb@gmail.com
''';
}

class _GoogleLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = w * 0.2;
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, w - stroke, h - stroke);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;

    paint.color = const Color(0xFFEA4335);
    canvas.drawArc(rect, -2.4, 1.85, false, paint);

    paint.color = const Color(0xFFFBBC05);
    canvas.drawArc(rect, 2.5, 1.38, false, paint);

    paint.color = const Color(0xFF34A853);
    canvas.drawArc(rect, 0.85, 1.65, false, paint);

    paint.color = const Color(0xFF4285F4);
    canvas.drawArc(rect, -0.05, 0.92, false, paint);

    final barPaint = Paint()
      ..color = const Color(0xFF4285F4)
      ..style = PaintingStyle.fill;
    canvas.drawRect(
      Rect.fromLTWH(w * 0.5, h * 0.41, w * 0.46, stroke * 0.92),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
