# FinanceCash

O **FinanceCash** é um aplicativo de controle financeiro pessoal feito em Flutter. A ideia do projeto veio de uma necessidade simples: um app rápido e com visual limpo para acompanhar para onde o dinheiro está indo no dia a dia.

Além de permitir lançar gastos e ganhos manualmente, o app conta com importação de extratos bancários em CSV e um leitor opcional de notificações que identifica alertas de Pix, transferências e compras dos principais bancos do Brasil para registrar tudo automaticamente.

---

## O que o app faz hoje

- **Resumo em tempo real:** Mostra o saldo atual considerando entradas, saídas do mês, fontes de renda e contas fixas cadastradas.
- **Lançamento automático por notificação (Android):** Com a permissão do usuário, o app lê apenas alertas de aplicativos bancários reconhecidos (Nubank, Inter, Itaú, Bradesco, Caixa, BB, PicPay, Mercado Pago, C6, entre outros) e já preenche valor, descrição e categoria.
- **Importação de extrato CSV:** Dá para subir o extrato do banco e importar várias movimentações de uma vez.
- **Gráficos simples de entender:** Evolução diária de entradas e saídas no mês e gráfico de distribuição da carteira de investimentos.
- **Controle de contas fixas e proventos:** Cadastro de salário, aluguel e contas recorrentes, com aviso local quando alguma conta está perto do vencimento.
- **Relatório em PDF:** Exporta o histórico e o resumo financeiro do mês em um arquivo PDF pronto para salvar ou compartilhar.
- **Funciona offline ou na nuvem:** Dá para usar no modo visitante (salvando tudo no próprio celular) ou conectar uma conta Google para manter os dados sincronizados via Firebase.

---

## Tecnologias usadas

- **Flutter & Dart** (interface e lógica do aplicativo)
- **Firebase Authentication & Cloud** (login opcional com Google e sincronização)
- **FL Chart** (gráficos de linha e pizza)
- **Notification Listener Service & Flutter Local Notifications** (leitura de alertas bancários e avisos de vencimento)
- **Shared Preferences** (armazenamento local rápido)

---

## Estrutura básica do projeto

```text
lib/
  models/          # Modelos de transações, contas fixas, proventos e investimentos
  screens/         # Telas principais (Onboarding e Home/Dashboard/Financeiro/Configurações)
  services/        # Leitor de notificações, parser de texto, importador CSV, PDF e storage
  widgets/         # Componentes reutilizáveis da interface
  main.dart        # Ponto de entrada, configuração de temas e inicialização de serviços