import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path/path.dart' as p;
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

final money = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);
final dateFmt = DateFormat('dd-MM-yyyy');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppDb.instance.database;
  runApp(const GurDalaliApp());
}

class Deal {
  final int? id;
  final String date, buyer, seller, item;
  final int bags;
  final double bagWeight, ratePerQuintal, buyerPaid, sellerPaid;
  const Deal({this.id, required this.date, required this.buyer, required this.seller,
    required this.item, required this.bags, required this.bagWeight,
    required this.ratePerQuintal, this.buyerPaid = 0, this.sellerPaid = 0});
  double get totalWeight => bags * bagWeight;
  double get dealValue => totalWeight / 100 * ratePerQuintal;
  double get buyerCommission => bags * 0.70;
  double get sellerCommission => bags * 0.70;
  double get totalCommission => buyerCommission + sellerCommission;
  Map<String, Object?> toMap() => {
    'date': date, 'buyer': buyer, 'seller': seller, 'item': item, 'bags': bags,
    'bag_weight': bagWeight, 'rate': ratePerQuintal,
    'buyer_paid': buyerPaid, 'seller_paid': sellerPaid,
  };
  factory Deal.fromMap(Map<String, Object?> m) => Deal(
    id: m['id'] as int, date: m['date'] as String, buyer: m['buyer'] as String,
    seller: m['seller'] as String, item: m['item'] as String,
    bags: m['bags'] as int, bagWeight: (m['bag_weight'] as num).toDouble(),
    ratePerQuintal: (m['rate'] as num).toDouble(),
    buyerPaid: (m['buyer_paid'] as num).toDouble(),
    sellerPaid: (m['seller_paid'] as num).toDouble());
}

class AppDb {
  AppDb._();
  static final instance = AppDb._();
  Database? _db;
  Future<Database> get database async {
    if (_db != null) return _db!;
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    final path = p.join(await getDatabasesPath(), 'gur_dalali.db');
    _db = await openDatabase(path, version: 1, onCreate: (db, v) async {
      await db.execute('''CREATE TABLE deals(
        id INTEGER PRIMARY KEY AUTOINCREMENT, date TEXT NOT NULL,
        buyer TEXT NOT NULL, seller TEXT NOT NULL, item TEXT NOT NULL,
        bags INTEGER NOT NULL, bag_weight REAL NOT NULL, rate REAL NOT NULL,
        buyer_paid REAL NOT NULL DEFAULT 0, seller_paid REAL NOT NULL DEFAULT 0
      )''');
    });
    return _db!;
  }
  Future<void> insert(Deal d) async => (await database).insert('deals', d.toMap());
  Future<List<Deal>> all() async {
    final rows = await (await database).query('deals', orderBy: 'date DESC, id DESC');
    return rows.map(Deal.fromMap).toList();
  }
  Future<void> updatePayment(Deal d, double buyer, double seller) async {
    await (await database).update('deals',
      {'buyer_paid': buyer, 'seller_paid': seller}, where: 'id=?', whereArgs: [d.id]);
  }
  Future<void> delete(int id) async =>
      (await database).delete('deals', where: 'id=?', whereArgs: [id]);
}

class GurDalaliApp extends StatefulWidget {
  const GurDalaliApp({super.key});
  @override State<GurDalaliApp> createState() => _GurDalaliAppState();
}
class _GurDalaliAppState extends State<GurDalaliApp> {
  bool hindi = true;
  @override Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Gur Dalali',
    theme: ThemeData(colorSchemeSeed: Colors.brown, useMaterial3: true),
    home: HomePage(hindi: hindi, toggle: () => setState(() => hindi = !hindi)),
  );
}

class HomePage extends StatefulWidget {
  final bool hindi; final VoidCallback toggle;
  const HomePage({super.key, required this.hindi, required this.toggle});
  @override State<HomePage> createState() => _HomePageState();
}
class _HomePageState extends State<HomePage> {
  List<Deal> deals = [];
  bool loading = true;
  String t(String hi, String en) => widget.hindi ? hi : en;
  @override void initState() { super.initState(); refresh(); }
  Future<void> refresh() async {
    final d = await AppDb.instance.all();
    if (mounted) setState(() { deals = d; loading = false; });
  }
  double get commission => deals.fold(0, (s, d) => s + d.totalCommission);
  double get outstanding => deals.fold(0, (s, d) =>
    s + (d.buyerCommission-d.buyerPaid).clamp(0, double.infinity) +
    (d.sellerCommission-d.sellerPaid).clamp(0, double.infinity));
  Future<void> addDeal() async {
    final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) =>
      DealForm(hindi: widget.hindi)));
    if (ok == true) refresh();
  }
  Future<void> showPayment(Deal d) async {
    final b = TextEditingController(text: d.buyerPaid.toStringAsFixed(2));
    final s = TextEditingController(text: d.sellerPaid.toStringAsFixed(2));
    final result = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text(t('भुगतान अपडेट करें', 'Update payment')),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('${t("खरीदार", "Buyer")}: ${d.buyer}  (देय ${money.format(d.buyerCommission)})'),
        TextField(controller: b, keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: t('खरीदार से प्राप्त', 'Received from buyer'))),
        const SizedBox(height: 8),
        Text('${t("विक्रेता", "Seller")}: ${d.seller}  (देय ${money.format(d.sellerCommission)})'),
        TextField(controller: s, keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: t('विक्रेता से प्राप्त', 'Received from seller'))),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('रद्द', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t('सेव', 'Save')))]
    ));
    if (result == true) {
      await AppDb.instance.updatePayment(d, double.tryParse(b.text) ?? 0, double.tryParse(s.text) ?? 0);
      refresh();
    }
  }
  Future<Uint8List> makePdf(List<Deal> items, String title) async {
    final doc = pw.Document();
    final rows = items.map((d) => [
      d.date, d.buyer, d.seller, d.bags.toString(),
      d.bagWeight.toStringAsFixed(2), d.ratePerQuintal.toStringAsFixed(2),
      d.dealValue.toStringAsFixed(2), d.totalCommission.toStringAsFixed(2),
      (d.buyerCommission-d.buyerPaid+d.sellerCommission-d.sellerPaid).toStringAsFixed(2)
    ]).toList();
    final total = items.fold<double>(0, (s,d)=>s+d.totalCommission);
    final due = items.fold<double>(0, (s,d)=>s+(d.buyerCommission-d.buyerPaid).clamp(0,double.infinity)+(d.sellerCommission-d.sellerPaid).clamp(0,double.infinity));
    doc.addPage(pw.MultiPage(pageFormat: PdfPageFormat.a4.landscape, build: (_) => [
      pw.Text('ASHISH PALIWAL', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
      pw.Text(title), pw.SizedBox(height: 8),
      pw.TableHelper.fromTextArray(headers: ['Date','Buyer','Seller','Bags','Kg/Bag','Rate/Qtl','Deal Value','Dalali','Balance'], data: rows,
        headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 8),
        cellStyle: const pw.TextStyle(fontSize: 7)),
      pw.SizedBox(height: 10),
      pw.Text('Total brokerage: Rs. ${total.toStringAsFixed(2)}    Outstanding: Rs. ${due.toStringAsFixed(2)}'),
      pw.Text('Brokerage rate: Rs. 0.70 per bag from buyer + Rs. 0.70 per bag from seller. GST not included.')
    ]));
    return doc.save();
  }
  Future<void> monthlyReport() async {
    final now = DateTime.now();
    final monthDeals = deals.where((d) {
      final dt = DateTime.tryParse(d.date);
      return dt != null && dt.year == now.year && dt.month == now.month;
    }).toList();
    final bytes = await makePdf(monthDeals, 'Monthly Gur Dalali Bill - ${DateFormat('MMMM yyyy').format(now)}');
    await Printing.layoutPdf(onLayout: (_) async => bytes);
  }
  Future<void> shareDealList() async {
    final bytes = await makePdf(deals, 'Gur Dalali Statement - All Records');
    final file = File('${Directory.systemTemp.path}/gur_dalali_statement.pdf');
    await file.writeAsBytes(bytes);
    await Share.shareXFiles([XFile(file.path)], text: 'Gur Dalali Statement - ASHISH PALIWAL');
  }
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('गुड़ बोरी दलाली', 'Gur Bag Dalali')),
      actions: [IconButton(onPressed: widget.toggle, icon: const Icon(Icons.language), tooltip: 'Hindi / English')]),
    floatingActionButton: FloatingActionButton.extended(onPressed: addDeal,
      icon: const Icon(Icons.add), label: Text(t('नया सौदा', 'New deal'))),
    body: loading ? const Center(child: CircularProgressIndicator()) : RefreshIndicator(
      onRefresh: refresh, child: ListView(padding: const EdgeInsets.all(12), children: [
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('ASHISH PALIWAL', 'ASHISH PALIWAL'), style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),
          Row(children: [Expanded(child: _stat(t('कुल दलाली', 'Total brokerage'), money.format(commission))),
            Expanded(child: _stat(t('कुल बकाया', 'Outstanding'), money.format(outstanding)))]),
          const SizedBox(height: 8),
          Text(t('दर: खरीदार ₹0.70 + विक्रेता ₹0.70 प्रति बोरी | GST नहीं', 'Rate: Buyer ₹0.70 + Seller ₹0.70 per bag | No GST')),
        ]))),
        Wrap(spacing: 8, children: [
          FilledButton.tonalIcon(onPressed: monthlyReport, icon: const Icon(Icons.picture_as_pdf), label: Text(t('मासिक PDF / प्रिंट', 'Monthly PDF / Print'))),
          OutlinedButton.icon(onPressed: shareDealList, icon: const Icon(Icons.share), label: Text(t('WhatsApp / शेयर', 'WhatsApp / Share'))),
          OutlinedButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PartyLedgerPage(deals: deals, hindi: widget.hindi))), icon: const Icon(Icons.menu_book), label: Text(t('पार्टी लेजर', 'Party Ledger'))),
        ]),
        const SizedBox(height: 8),
        Text(t('सौदों की सूची', 'Deal records'), style: Theme.of(context).textTheme.titleMedium),
        if (deals.isEmpty) Padding(padding: const EdgeInsets.all(30), child: Center(child: Text(t('अभी कोई सौदा नहीं है। + दबाकर जोड़ें।', 'No deals yet. Tap + to add one.')))),
        ...deals.map((d) => Card(child: ListTile(
          title: Text('${d.buyer}  ←  ${d.seller}', style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text('${dateFmt.format(DateTime.parse(d.date))} • ${d.item} • ${d.bags} ${t("बोरी", "bags")} × ${d.bagWeight} kg\n${t("रेट", "Rate")}: ₹${d.ratePerQuintal}/qtl • ${t("सौदा", "Deal")}: ${money.format(d.dealValue)}\n${t("दलाली", "Brokerage")}: ${money.format(d.totalCommission)} • ${t("बकाया", "Due")}: ${money.format((d.buyerCommission-d.buyerPaid).clamp(0,double.infinity)+(d.sellerCommission-d.sellerPaid).clamp(0,double.infinity))}'),
          isThreeLine: true, onTap: () => showPayment(d),
          trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () async {
            await AppDb.instance.delete(d.id!); refresh();
          }),
        ))),
        const SizedBox(height: 80),
      ]),
    ),
  );
  Widget _stat(String label, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label), const SizedBox(height: 4), Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))
  ]);
}


class _PartyEntry {
  final Deal deal;
  final bool isBuyer;
  const _PartyEntry(this.deal, this.isBuyer);
  String get party => isBuyer ? deal.buyer : deal.seller;
  double get charge => deal.bags * 0.70;
  double get received => isBuyer ? deal.buyerPaid : deal.sellerPaid;
  double get balance => charge - received;
}

class PartyLedgerPage extends StatelessWidget {
  final List<Deal> deals;
  final bool hindi;
  const PartyLedgerPage({super.key, required this.deals, required this.hindi});
  String t(String hi, String en) => hindi ? hi : en;

  @override
  Widget build(BuildContext context) {
    final Map<String, List<_PartyEntry>> ledger = {};
    for (final d in deals) {
      ledger.putIfAbsent(d.buyer, () => []).add(_PartyEntry(d, true));
      ledger.putIfAbsent(d.seller, () => []).add(_PartyEntry(d, false));
    }
    final names = ledger.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return Scaffold(
      appBar: AppBar(title: Text(t('पार्टी लेजर', 'Single Party Ledger'))),
      body: names.isEmpty
          ? Center(child: Text(t('अभी कोई पार्टी रिकॉर्ड नहीं है।', 'No party records yet.')))
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: names.length,
              itemBuilder: (context, i) {
                final name = names[i];
                final entries = ledger[name]!;
                final total = entries.fold<double>(0, (v, e) => v + e.charge);
                final received = entries.fold<double>(0, (v, e) => v + e.received);
                final balance = total - received;
                return Card(
                  child: ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.person)),
                    title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('${t("सौदे", "Deals")}: ${entries.length}  •  ${t("कुल दलाली", "Total")}: ${money.format(total)}\n${t("जमा", "Received")}: ${money.format(received)}  •  ${t("बकाया", "Balance")}: ${money.format(balance)}'),
                    isThreeLine: true,
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PartyLedgerDetailPage(party: name, entries: entries, hindi: hindi))),
                  ),
                );
              },
            ),
    );
  }
}

class PartyLedgerDetailPage extends StatelessWidget {
  final String party;
  final List<_PartyEntry> entries;
  final bool hindi;
  const PartyLedgerDetailPage({super.key, required this.party, required this.entries, required this.hindi});
  String t(String hi, String en) => hindi ? hi : en;

  @override
  Widget build(BuildContext context) {
    final total = entries.fold<double>(0, (v, e) => v + e.charge);
    final received = entries.fold<double>(0, (v, e) => v + e.received);
    final balance = total - received;
    return Scaffold(
      appBar: AppBar(title: Text(party)),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(party, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text('${t("कुल दलाली", "Total brokerage")}: ${money.format(total)}'),
          Text('${t("कुल जमा", "Total received")}: ${money.format(received)}'),
          Text('${t("बाकी बकाया", "Outstanding balance")}: ${money.format(balance)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        ]))),
        Text(t('लेन-देन विवरण', 'Transaction details'), style: Theme.of(context).textTheme.titleMedium),
        ...entries.map((e) => Card(child: ListTile(
          title: Text('${dateFmt.format(DateTime.parse(e.deal.date))} • ${e.deal.item}'),
          subtitle: Text('${e.isBuyer ? t("खरीदार", "Buyer") : t("विक्रेता", "Seller")} • ${e.deal.bags} ${t("बोरी", "bags")} × ₹0.70\n${t("दलाली", "Charge")}: ${money.format(e.charge)} • ${t("जमा", "Received")}: ${money.format(e.received)}'),
          trailing: Text(money.format(e.balance), style: TextStyle(fontWeight: FontWeight.bold, color: e.balance > 0 ? Colors.red : Colors.green)),
          isThreeLine: true,
        ))),
      ]),
    );
  }
}

class DealForm extends StatefulWidget {
  final bool hindi;
  const DealForm({super.key, required this.hindi});
  @override State<DealForm> createState() => _DealFormState();
}
class _DealFormState extends State<DealForm> {
  final buyer = TextEditingController(), seller = TextEditingController(),
    bags = TextEditingController(), weight = TextEditingController(text: '50'),
    rate = TextEditingController(), item = TextEditingController(text: 'गुड़');
  DateTime date = DateTime.now();
  String t(String hi, String en) => widget.hindi ? hi : en;
  int get bagCount => int.tryParse(bags.text) ?? 0;
  double get kg => double.tryParse(weight.text) ?? 0;
  double get qRate => double.tryParse(rate.text) ?? 0;
  @override void dispose() { buyer.dispose(); seller.dispose(); bags.dispose(); weight.dispose(); rate.dispose(); item.dispose(); super.dispose(); }
  Future<void> save() async {
    if (buyer.text.trim().isEmpty || seller.text.trim().isEmpty || bagCount <= 0 || kg <= 0 || qRate <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('कृपया सभी जरूरी जानकारी भरें।', 'Please fill all required fields.')))); return;
    }
    await AppDb.instance.insert(Deal(date: DateFormat('yyyy-MM-dd').format(date),
      buyer: buyer.text.trim(), seller: seller.text.trim(), item: item.text.trim().isEmpty ? 'Gur' : item.text.trim(),
      bags: bagCount, bagWeight: kg, ratePerQuintal: qRate));
    if (mounted) Navigator.pop(context, true);
  }
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('नया गुड़ सौदा', 'New Gur Deal'))),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      OutlinedButton.icon(onPressed: () async {
        final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(2020), lastDate: DateTime(2100));
        if (d != null) setState(() => date = d);
      }, icon: const Icon(Icons.calendar_month), label: Text('${t("तारीख", "Date")}: ${dateFmt.format(date)}')),
      const SizedBox(height: 10),
      _field(buyer, t('खरीदार का नाम', 'Buyer name')),
      _field(seller, t('विक्रेता का नाम', 'Seller name')),
      _field(item, t('माल / आइटम', 'Item / commodity')),
      _field(bags, t('बोरियों की संख्या', 'Number of bags'), number: true),
      _field(weight, t('प्रति बोरी वजन (किलो)', 'Weight per bag (kg)'), number: true),
      _field(rate, t('गुड़ का रेट (₹ प्रति क्विंटल)', 'Gur rate (₹ per quintal)'), number: true),
      const SizedBox(height: 12),
      Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${t("कुल वजन", "Total weight")}: ${(bagCount*kg).toStringAsFixed(2)} kg'),
        Text('${t("सौदे की कुल कीमत", "Total deal value")}: ${money.format(bagCount*kg/100*qRate)}'),
        Text('${t("खरीदार की दलाली", "Buyer brokerage")}: ${money.format(bagCount*.70)}'),
        Text('${t("विक्रेता की दलाली", "Seller brokerage")}: ${money.format(bagCount*.70)}'),
        Text('${t("कुल दलाली", "Total brokerage")}: ${money.format(bagCount*1.40)}', style: const TextStyle(fontWeight: FontWeight.bold)),
      ]))),
      const SizedBox(height: 12),
      FilledButton.icon(onPressed: save, icon: const Icon(Icons.save), label: Text(t('सौदा सेव करें', 'Save deal'))),
    ]),
  );
  Widget _field(TextEditingController c, String label, {bool number = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(controller: c, keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      onChanged: (_) => setState((){}), decoration: InputDecoration(labelText: label, border: const OutlineInputBorder())),
  );
}
