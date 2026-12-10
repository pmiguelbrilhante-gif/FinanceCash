import 'dart:convert';

class CategoryBudget {
  String id;
  String category;
  double monthlyLimit;

  CategoryBudget({
    required this.id,
    required this.category,
    required this.monthlyLimit,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'category': category,
        'monthlyLimit': monthlyLimit,
      };

  factory CategoryBudget.fromJson(Map<String, dynamic> j) => CategoryBudget(
        id: j['id']?.toString() ??
            DateTime.now().millisecondsSinceEpoch.toString(),
        category: j['category']?.toString() ?? 'Outros',
        monthlyLimit:
            double.tryParse(j['monthlyLimit']?.toString() ?? '0') ?? 0.0,
      );
}

class CreditCard {
  String id;
  String name;
  double totalLimit;
  int closingDay;
  int dueDay;

  CreditCard({
    required this.id,
    required this.name,
    required this.totalLimit,
    required this.closingDay,
    required this.dueDay,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'totalLimit': totalLimit,
        'closingDay': closingDay,
        'dueDay': dueDay,
      };

  factory CreditCard.fromJson(Map<String, dynamic> j) => CreditCard(
        id: j['id']?.toString() ??
            DateTime.now().millisecondsSinceEpoch.toString(),
        name: j['name']?.toString() ?? '',
        totalLimit: double.tryParse(j['totalLimit']?.toString() ?? '0') ?? 0.0,
        closingDay: int.tryParse(j['closingDay']?.toString() ?? '1') ?? 1,
        dueDay: int.tryParse(j['dueDay']?.toString() ?? '10') ?? 10,
      );
}

class Transaction {
  String id;
  String description;
  double value;
  String type;
  String category;
  DateTime date;
  bool automatic;
  String paymentMethod;
  String? accountName;
  String? cardId;
  String status;
  String? installmentGroupId;
  int? installmentCurrent;
  int? installmentTotal;
  String? recurrenceKey;

  Transaction({
    required this.id,
    required this.description,
    required this.value,
    required this.type,
    required this.category,
    required this.date,
    this.automatic = false,
    this.paymentMethod = 'pix',
    this.accountName,
    this.cardId,
    this.status = 'pago',
    this.installmentGroupId,
    this.installmentCurrent,
    this.installmentTotal,
    this.recurrenceKey,
  });

  Transaction copyWith({
    String? description,
    double? value,
    String? type,
    String? category,
    DateTime? date,
    String? paymentMethod,
    String? accountName,
    String? cardId,
    String? status,
    String? installmentGroupId,
    int? installmentCurrent,
    int? installmentTotal,
  }) =>
      Transaction(
        id: id,
        description: description ?? this.description,
        value: value ?? this.value,
        type: type ?? this.type,
        category: category ?? this.category,
        date: date ?? this.date,
        automatic: automatic,
        paymentMethod: paymentMethod ?? this.paymentMethod,
        accountName: accountName ?? this.accountName,
        cardId: cardId ?? this.cardId,
        status: status ?? this.status,
        installmentGroupId: installmentGroupId ?? this.installmentGroupId,
        installmentCurrent: installmentCurrent ?? this.installmentCurrent,
        installmentTotal: installmentTotal ?? this.installmentTotal,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'description': description,
        'value': value,
        'type': type,
        'category': category,
        'date': date.toIso8601String(),
        'automatic': automatic,
        'paymentMethod': paymentMethod,
        'accountName': accountName,
        'cardId': cardId,
        'status': status,
        'installmentGroupId': installmentGroupId,
        'installmentCurrent': installmentCurrent,
        'installmentTotal': installmentTotal,
        'recurrenceKey': recurrenceKey,
      };

  factory Transaction.fromJson(Map<String, dynamic> j) {
    return Transaction(
      id: j['id']?.toString() ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      description: j['description']?.toString() ?? '',
      value: double.tryParse(j['value']?.toString() ?? '0') ?? 0.0,
      type: j['type']?.toString() ?? 'despesa',
      category: j['category']?.toString() ?? 'Outros',
      date: j['date'] != null
          ? DateTime.tryParse(j['date'].toString()) ?? DateTime.now()
          : DateTime.now(),
      automatic: j['automatic'] ?? false,
      paymentMethod: j['paymentMethod']?.toString() ?? 'pix',
      accountName: j['accountName']?.toString(),
      cardId: j['cardId']?.toString(),
      status: j['status']?.toString() ?? 'pago',
      installmentGroupId: j['installmentGroupId']?.toString(),
      installmentCurrent: j['installmentCurrent'] != null
          ? int.tryParse(j['installmentCurrent'].toString())
          : null,
      installmentTotal: j['installmentTotal'] != null
          ? int.tryParse(j['installmentTotal'].toString())
          : null,
      recurrenceKey: j['recurrenceKey']?.toString(),
    );
  }
}

class FixedExpense {
  String id;
  String name;
  double value;
  int dueDay;
  bool autoRepeat;

  FixedExpense({
    required this.id,
    required this.name,
    required this.value,
    this.dueDay = 10,
    this.autoRepeat = true,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'value': value,
        'dueDay': dueDay,
        'autoRepeat': autoRepeat,
      };

  factory FixedExpense.fromJson(Map<String, dynamic> j) => FixedExpense(
        id: j['id']?.toString() ??
            DateTime.now().millisecondsSinceEpoch.toString(),
        name: j['name']?.toString() ?? '',
        value: double.tryParse(j['value']?.toString() ?? '0') ?? 0.0,
        dueDay: int.tryParse(j['dueDay']?.toString() ?? '10') ?? 10,
        autoRepeat: j['autoRepeat'] ?? true,
      );
}

class IncomeSource {
  String id;
  String name;
  double value;
  int receiveDay;
  int? receiveMonth;
  bool autoRepeat;

  IncomeSource({
    required this.id,
    required this.name,
    required this.value,
    this.receiveDay = 1,
    this.receiveMonth,
    this.autoRepeat = true,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'value': value,
        'receiveDay': receiveDay,
        'receiveMonth': receiveMonth,
        'autoRepeat': autoRepeat,
      };

  factory IncomeSource.fromJson(Map<String, dynamic> j) => IncomeSource(
        id: j['id']?.toString() ??
            DateTime.now().millisecondsSinceEpoch.toString(),
        name: j['name']?.toString() ?? '',
        value: double.tryParse(j['value']?.toString() ?? '0') ?? 0.0,
        receiveDay: int.tryParse(j['receiveDay']?.toString() ?? '1') ?? 1,
        receiveMonth: j['receiveMonth'] != null
            ? int.tryParse(j['receiveMonth'].toString())
            : null,
        autoRepeat: j['autoRepeat'] ?? true,
      );
}

class Investment {
  String id;
  String name;
  double amount;
  double yieldRate;
  String type;

  Investment(
      {required this.id,
      required this.name,
      required this.amount,
      this.yieldRate = 0.0,
      this.type = 'Renda Fixa'});

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'amount': amount,
        'yieldRate': yieldRate,
        'type': type
      };

  factory Investment.fromJson(Map<String, dynamic> j) => Investment(
        id: j['id']?.toString() ??
            DateTime.now().millisecondsSinceEpoch.toString(),
        name: j['name']?.toString() ?? '',
        amount: double.tryParse(j['amount']?.toString() ?? '0') ?? 0.0,
        yieldRate: double.tryParse(j['yieldRate']?.toString() ?? '0') ?? 0.0,
        type: j['type']?.toString() ?? 'Renda Fixa',
      );
}

const List<String> kCategories = [
  'Alimentação',
  'Transporte',
  'Casa',
  'Saúde',
  'Educação',
  'Lazer',
  'Salário',
  'Fatura',
  'Investimentos',
  'Outros',
];
