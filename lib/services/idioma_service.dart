import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

class IdiomaService {
  static final ValueNotifier<String> idiomaAtual = ValueNotifier<String>('pt');

  static Future<void> carregar() async {
    final prefs = await SharedPreferences.getInstance();
    idiomaAtual.value = prefs.getString('app_idioma') ?? 'pt';
  }

  static Future<void> alterarIdioma(String codigo) async {
    idiomaAtual.value = codigo;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_idioma', codigo);
  }

  static NumberFormat formatadorMoeda([String? codigo]) {
    final lang = codigo ?? idiomaAtual.value;
    switch (lang) {
      case 'en':
        return NumberFormat.currency(locale: 'en_US', symbol: 'US\$ ');
      case 'es':
        return NumberFormat.currency(locale: 'es_ES', symbol: '€ ');
      default:
        return NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$ ');
    }
  }

  static String t(String chave, [String? codigo]) {
    final lang = codigo ?? idiomaAtual.value;
    return _textos[lang]?[chave] ?? _textos['pt']?[chave] ?? chave;
  }

  static const Map<String, Map<String, String>> _textos = {
    'pt': {
      'início': 'Início',
      'financeiro': 'Financeiro',
      'configuracoes': 'Configurações',
      'saldo_atual': 'Saldo Real Atual',
      'entradas': 'Entradas',
      'saidas': 'Saídas',
      'importar_extrato': 'Importar Extrato Bancário',
      'importar_desc': 'Importe o extrato em CSV para registrar lançamentos automaticamente.',
      'selecionar_csv': 'Selecionar arquivo (CSV)',
      'atalhos': 'Atalhos de Lançamento',
      'evolucao_mensal': 'Evolução Mensal',
      'sem_movimentacao': 'Nenhuma movimentação este mês.',
      'ultimos_lancamentos': 'Últimos Lançamentos',
      'sem_historico': 'Nenhum histórico encontrado.',
      'fontes_renda': 'Fontes de Renda',
      'contas_fixas': 'Contas Fixas',
      'investimentos': 'Investimentos',
      'gerar_pdf': 'Gerar relatório em PDF',
      'gerar_pdf_desc': 'Exporte análise detalhada, gráficos e histórico completo.',
      'baixar_relatorio': 'Baixar Relatório PDF',
      'pdf_sucesso': 'Relatório PDF gerado com sucesso!',
      'aparencia': 'Aparência',
      'modo_claro': 'Modo Claro',
      'modo_claro_desc': 'Alternar entre tema escuro e claro',
      'idioma': 'Idioma do Aplicativo',
      'idioma_desc': 'Escolha o idioma da interface e dos relatórios',
      'historico_completo': 'Histórico Completo',
      'historico_desc': 'Ver, editar ou apagar todos os lançamentos',
      'leitor_auto': 'Lançamento automático via notificações',
      'conta_google': 'Conta Google',
      'continuar_google': 'Continuar com o Google',
      'sobre_legal': 'Sobre e Legal',
      'privacidade': 'Política de Privacidade',
      'termos': 'Termos de Uso',
      'versao': 'Versão do Aplicativo',
    },
    'en': {
      'início': 'Start',
      'financeiro': 'Finance',
      'configuracoes': 'Settings',
      'saldo_atual': 'Current Net Balance',
      'entradas': 'Income',
      'saidas': 'Expenses',
      'importar_extrato': 'Import Bank Statement',
      'importar_desc': 'Import a CSV statement to record transactions automatically.',
      'selecionar_csv': 'Select file (CSV)',
      'atalhos': 'Quick Shortcuts',
      'evolucao_mensal': 'Financial Chart',
      'sem_movimentacao': 'No transactions this month.',
      'ultimos_lancamentos': 'Recent Transactions',
      'sem_historico': 'No history found.',
      'fontes_renda': 'Income Sources',
      'contas_fixas': 'Fixed Bills',
      'investimentos': 'Investments',
      'gerar_pdf': 'Generate PDF Report',
      'gerar_pdf_desc': 'Export detailed analysis, charts, and full transaction history.',
      'baixar_relatorio': 'Download PDF Report',
      'pdf_sucesso': 'PDF report generated successfully!',
      'aparencia': 'Appearance',
      'modo_claro': 'Light Mode',
      'modo_claro_desc': 'Switch between dark and light theme',
      'idioma': 'App Language',
      'idioma_desc': 'Choose the language for the app and PDF reports',
      'historico_completo': 'Full History',
      'historico_desc': 'View, edit, or delete all transactions',
      'leitor_auto': 'Auto-tracking via notifications',
      'conta_google': 'Google Account',
      'continuar_google': 'Continue with Google',
      'sobre_legal': 'About & Legal',
      'privacidade': 'Privacy Policy',
      'termos': 'Terms of Use',
      'versao': 'App Version',
    },
    'es': {
      'início': 'Inicio',
      'financeiro': 'Finanzas',
      'configuracoes': 'Ajustes',
      'saldo_atual': 'Saldo Real Actual',
      'entradas': 'Ingresos',
      'saidas': 'Gastos',
      'importar_extrato': 'Importar Extracto Bancario',
      'importar_desc': 'Importa el extracto en CSV para registrar movimientos automáticamente.',
      'selecionar_csv': 'Seleccionar archivo (CSV)',
      'atalhos': 'Accesos Rápidos',
      'evolucao_mensal': 'Gráfico Financiero',
      'sem_movimentacao': 'Sin movimientos este mes.',
      'ultimos_lancamentos': 'Últimos Movimientos',
      'sem_historico': 'No se encontró historial.',
      'fontes_renda': 'Fuentes de Ingreso',
      'contas_fixas': 'Gastos Fijos',
      'investimentos': 'Inversiones',
      'gerar_pdf': 'Generar informe en PDF',
      'gerar_pdf_desc': 'Exporta análisis detallado, gráficos e historial completo.',
      'baixar_relatorio': 'Descargar Informe PDF',
      'pdf_sucesso': '¡Informe PDF generado con éxito!',
      'aparencia': 'Apariencia',
      'modo_claro': 'Modo Claro',
      'modo_claro_desc': 'Alternar entre tema oscuro y claro',
      'idioma': 'Idioma de la Aplicación',
      'idioma_desc': 'Elige el idioma de la interfaz y los informes',
      'historico_completo': 'Historial Completo',
      'historico_desc': 'Ver, editar o eliminar todos los movimientos',
      'leitor_auto': 'Registro automático por notificaciones',
      'conta_google': 'Cuenta de Google',
      'continuar_google': 'Continuar con Google',
      'sobre_legal': 'Acerca de y Legal',
      'privacidade': 'Política de Privacidad',
      'termos': 'Términos de Uso',
      'versao': 'Versión de la Aplicación',
    },
  };
}