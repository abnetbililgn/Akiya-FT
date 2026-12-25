import 'package:flutter/material.dart';
import 'package:flutter_sms_inbox/flutter_sms_inbox.dart';
import 'package:permission_handler/permission_handler.dart';

void main() => runApp(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF0F6B4F)),
      home: const Home(),
    ));

// የላኪ ስም -> ባንክ። በስልክዎ ላይ ስሙ የተለየ ከሆነ እዚህ ይጨምሩ
const banks = {
  'cbe': 'CBE',
  'cbebirr': 'CBE Birr',
  '127': 'telebirr',
  'telebirr': 'telebirr',
  'boa': 'Abyssinia',
  'dashenbank': 'Dashen',
  'dashen': 'Dashen',
  'awashbank': 'Awash',
  'awash bank': 'Awash',
};

class Tx {
  Tx(this.account, this.amount, this.income, this.balance, this.date);
  final String account;
  final double amount;
  final bool income;
  final double? balance;
  final DateTime date;
}

double number(String s) => double.parse(s.replaceAll(',', ''));

const money = r'(?:ETB|Birr)\.?\s*([0-9][0-9,]*(?:\.[0-9]+)?)';

Tx? parse(SmsMessage m) {
  final bank = banks[(m.address ?? '').trim().toLowerCase()];
  final body = m.body ?? '';
  final date = m.date;
  if (bank == null || date == null) return null;
  if (RegExp(r'otp|failed|verification', caseSensitive: false)
      .hasMatch(body)) {
    return null;
  }
  final kind = RegExp(
          r'credited|received|debited|transfer+ed|paid|withdrawn|sent|purchased|recharged',
          caseSensitive: false)
      .firstMatch(body);
  if (kind == null) return null;
  final bal = RegExp('balance[^0-9]{0,30}?$money', caseSensitive: false)
      .firstMatch(body);
  RegExpMatch? amount;
  for (final a in RegExp(money, caseSensitive: false).allMatches(body)) {
    // የቀሪ ሂሳቡን ቁጥር እንደ ግብይት አትቁጠር
    if (bal == null || a.end != bal.end) {
      amount = a;
      break;
    }
  }
  if (amount == null) return null;
  final word = kind.group(0)!.toLowerCase();
  // telebirr አንድ አካውንት ነው፤ በመልዕክቱ ያለ ሌላ ቁጥር አይቆጠርም
  final acc = bank == 'telebirr'
      ? null
      : RegExp(r'\d\*+(\d+)').firstMatch(body)?.group(1);
  return Tx(
    acc == null ? bank : '$bank …$acc',
    number(amount.group(1)!),
    word == 'credited' || word == 'received',
    bal == null ? null : number(bal.group(1)!),
    date,
  );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<Tx> txs = [];
  String? message = 'መልዕክቶችን በማንበብ ላይ...';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      if (!await Permission.sms.request().isGranted) {
        setState(() => message = 'የ SMS ፍቃድ ያስፈልጋል');
        return;
      }
      final sms = await SmsQuery().querySms(kinds: [SmsQueryKind.inbox]);
      final list = sms.map(parse).whereType<Tx>().toList()
        ..sort((a, b) => b.date.compareTo(a.date));
      setState(() {
        txs = list;
        message = list.isEmpty ? 'የባንክ መልዕክት አልተገኘም' : null;
      });
    } catch (e) {
      setState(() => message = 'ስህተት፦ $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    // የእያንዳንዱ አካውንት የቅርብ ጊዜ ቀሪ
    final balances = <String, double>{};
    for (final t in txs) {
      if (t.balance != null) balances.putIfAbsent(t.account, () => t.balance!);
    }
    final now = DateTime.now();
    double sum(bool income) => txs
        .where((t) =>
            t.income == income &&
            t.date.year == now.year &&
            t.date.month == now.month)
        .fold(0.0, (s, t) => s + t.amount);
    String birr(double v) => '${v.toStringAsFixed(2)} ብር';

    return Scaffold(
      appBar: AppBar(title: const Text('የብር መከታተያ'), actions: [
        IconButton(icon: const Icon(Icons.refresh), onPressed: load),
        const IconButton(
            icon: Icon(Icons.settings), onPressed: openAppSettings),
      ]),
      body: message != null
          ? Center(child: Text(message!))
          : ListView(children: [
              ListTile(
                title: const Text('ጠቅላላ ቀሪ'),
                subtitle: Text(
                    birr(balances.values.fold(0.0, (a, b) => a + b)),
                    style: Theme.of(context).textTheme.headlineMedium),
              ),
              for (final b in balances.entries)
                ListTile(
                    dense: true,
                    title: Text(b.key),
                    trailing: Text(birr(b.value))),
              const Divider(),
              ListTile(
                title: Text('የዚህ ወር ወጪ፦ ${birr(sum(false))}'),
                subtitle: Text('ገቢ፦ ${birr(sum(true))}'),
              ),
              const Divider(),
              for (final t in txs.take(100))
                ListTile(
                  title: Text(t.account),
                  subtitle: Text(t.date.toString().substring(0, 16)),
                  trailing: Text(
                      '${t.income ? '+' : '-'}${birr(t.amount)}',
                      style: TextStyle(
                          color: t.income ? Colors.green : Colors.red)),
                ),
            ]),
    );
  }
}
