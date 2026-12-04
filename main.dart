import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const CreditApp());

class CreditApp extends StatelessWidget {
  const CreditApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rambursare Credit - CaixaBank',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF007EAE)), useMaterial3: true),
      home: const ScadentarPage(),
    );
  }
}

class RandInput {
  String dataScadenta;
  double rata, anticipata, comision;
  RandInput({required this.dataScadenta, this.rata = 0.0, this.anticipata = 0.0, this.comision = 0.0});
  Map<String, dynamic> toJson() => {'dataScadenta': dataScadenta, 'rata': rata, 'anticipata': anticipata, 'comision': comision};
  factory RandInput.fromJson(Map<String, dynamic> j) => RandInput(
      dataScadenta: j['dataScadenta'], rata: (j['rata'] ?? 0.0).toDouble(), anticipata: (j['anticipata'] ?? 0.0).toDouble(), comision: (j['comision'] ?? 0.0).toDouble());
}

class RandCalculat {
  final int index;
  final String dataScadenta;
  final double soldInitial, rata, dobanda, capitalRambursat, anticipata, comision, soldRamas;
  RandCalculat({required this.index, required this.dataScadenta, required this.soldInitial, required this.rata, required this.dobanda, required this.capitalRambursat, required this.anticipata, required this.comision, required this.soldRamas});
}

class ScadentarPage extends StatefulWidget {
  const ScadentarPage({super.key});
  @override
  State<ScadentarPage> createState() => _ScadentarPageState();
}

class _ScadentarPageState extends State<ScadentarPage> {
  static const double soldIniCredit = 28000.00, dobandaAnuala = 0.075, comisionPct = 0.01, rataStandard = 484.12;
  static const String githubRepo = "xlife20/credit", csvPath = "date_rambursare.csv";
  List<RandInput> _dateBaza = [];
  String _githubToken = "", _statusBackup = "Salvat offline";
  final NumberFormat _fmt = NumberFormat("#,##0.00", "en_US");

  @override
  void initState() { super.initState(); _incarcaDate(); }

  List<RandInput> _genereazaDateImplicite() {
    List<String> date = ["29.01.2026"];
    DateTime start = DateTime(2026, 3, 1);
    for (int i = 0; i < 71; i++) {
      date.add(DateFormat('dd.MM.yyyy').format(DateTime(start.year, start.month + i, 1)));
    }
    return List.generate(date.length, (i) => RandInput(
        dataScadenta: date[i], rata: i == 0 ? 17.26 : (i <= 10 ? 484.12 : 0.0), anticipata: i == 9 ? 657.29 : 0.0, comision: i == 9 ? 6.57 : 0.0));
  }

  Future<void> _incarcaDate() async {
    final prefs = await SharedPreferences.getInstance();
    _githubToken = prefs.getString('github_token') ?? "";
    final jsonStr = prefs.getString('scadentar_data');
    if (jsonStr != null) {
      setState(() => _dateBaza = (jsonDecode(jsonStr) as List).map((e) => RandInput.fromJson(e)).toList());
    } else {
      setState(() => _dateBaza = _genereazaDateImplicite());
      await _salveazaAutomat();
    }
  }

  Future<void> _salveazaAutomat() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('scadentar_data', jsonEncode(_dateBaza.map((e) => e.toJson()).toList()));
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/backup_credit.csv');
      String csv = "Dată Scadență,Rată Lunară Plătită,Plată Anticipată,Comision 1%\n";
      for (var r in _dateBaza) { csv += "${r.dataScadenta},${r.rata},${r.anticipata},${r.comision}\n"; }
      await file.writeAsString(csv);
      setState(() => _statusBackup = "✅ Salvat local (${DateFormat('HH:mm').format(DateTime.now())})");
      if (_githubToken.isNotEmpty) _syncGithub(csv);
    } catch (_) {}
  }

  Future<void> _syncGithub(String csvContent) async {
    try {
      final url = Uri.parse("https://" + "api." + "github.com" + "/repos/$githubRepo/contents/$csvPath");
      final headers = {"Authorization": "token $_githubToken", "Accept": "application/vnd.github.v3+json"};
      String? sha;
      final getRes = await http.get(url, headers: headers);
      if (getRes.statusCode == 200) sha = jsonDecode(getRes.body)['sha'];
      final body = {"message": "Backup Android", "content": base64Encode(utf8.encode(csvContent)), if (sha != null) "sha": sha};
      final putRes = await http.put(url, headers: headers, body: jsonEncode(body));
      if (putRes.statusCode == 200 || putRes.statusCode == 201) {
        setState(() => _statusBackup = "☁️ Sincronizat GitHub (${DateFormat('HH:mm').format(DateTime.now())})");
      }
    } catch (_) {}
  }

  double _r2(double v) => (v * 100).roundToDouble() / 100;

  Map<String, dynamic> _calculeazaTot() {
    List<RandCalculat> vizibile = [];
    double soldC = soldIniCredit, soldStd = soldIniCredit, dobIni = 17.26, luniIni = 1.0;
    for (int i = 0; i < 71; i++) {
      if (soldStd > 0) {
        double d = _r2(soldStd * (dobandaAnuala / 12)), cd = _r2(rataStandard - d);
        if (soldStd >= cd) { luniIni += 1.0; soldStd = _r2(soldStd - cd); } else { luniIni += soldStd / cd; soldStd = 0.0; }
        dobIni += d;
      }
    }
    double dobProiectata = 0.0, soldProiectie = soldIniCredit, luniProiectate = 0.0;
    int ultIdx = -1;
    for (int i = 0; i < _dateBaza.length; i++) {
      var row = _dateBaza[i];
      double rv = row.rata, av = row.anticipata, cv = row.comision, dob = 0, capTot = 0, com = 0, soldR = 0, sIni = 0;
      if ((rv > 0 || av > 0) && soldC > 0) {
        ultIdx = i;
        dob = i == 0 ? 17.26 : _r2(soldC * (dobandaAnuala / 12));
        double capR = rv > 0 ? min(soldC, _r2(max(0.0, rv - dob))) : 0.0;
        av = av > 0 ? min(_r2(soldC - capR), av) : 0.0;
        com = cv > 0 ? cv : (av > 0 ? _r2(av * comisionPct) : 0.0);
        capTot = _r2(capR + av);
        soldR = _r2(max(0.0, soldC - capTot));
        sIni = soldC;
        soldC = soldR;
      } else if (i == ultIdx + 1 && soldC > 0) { sIni = soldC; }

      if (soldProiectie > 0) {
        if (i == 0) {
          double dp = 17.26, rp = rv > 0 ? rv : 17.26, cp = _r2(max(0.0, rp - dp));
          luniProiectate += 1.0;
          soldProiectie = _r2(max(0.0, soldProiectie - cp - min(soldProiectie - cp, av)));
          dobProiectata += dp;
        } else {
          double dp = _r2(soldProiectie * (dobandaAnuala / 12)), rp = rv > 0 ? rv : rataStandard, cd = _r2(max(0.0, rp - dp)), cp = 0;
          if (soldProiectie >= cd) { luniProiectate += 1.0; cp = cd; } else { luniProiectate += cd > 0 ? (soldProiectie / cd) : 0.0; cp = soldProiectie; }
          soldProiectie = _r2(max(0.0, soldProiectie - cp - min(soldProiectie - cp, av)));
          dobProiectata += dp;
        }
      }
      if (i <= ultIdx || (i == ultIdx + 1 && soldC > 0)) {
        vizibile.add(RandCalculat(index: i, dataScadenta: row.dataScadenta, soldInitial: sIni, rata: rv, dobanda: dob, capitalRambursat: capTot, anticipata: av, comision: com, soldRamas: soldR));
      }
    }
    return {'vizibile': vizibile, 'dobEconomisita': max(0.0, _r2(dobIni - dobProiectata)), 'luniScurtate': max(0, (luniIni - luniProiectate).ceil())};
  }

  String _feur(double v) => v > 0 ? "${_fmt.format(v)} €" : "";

  void _editeazaRand(RandCalculat r) {
    final rataCtrl = TextEditingController(text: r.rata > 0 ? r.rata.toString() : "");
    final antCtrl = TextEditingController(text: r.anticipata > 0 ? r.anticipata.toString() : "");
    final comCtrl = TextEditingController(text: r.comision > 0 ? r.comision.toString() : "");
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("Scadență: ${r.dataScadenta}"),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: rataCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: "Rată Lunară Plătită (€)")),
          const SizedBox(height: 10),
          TextField(
            controller: antCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: "Plată Anticipată (€)"),
            onChanged: (val) { double a = double.tryParse(val.replaceAll(',', '.')) ?? 0.0; comCtrl.text = a > 0 ? _r2(a * comisionPct).toString() : ""; },
          ),
          const SizedBox(height: 10),
          TextField(controller: comCtrl, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: "Comision 1% (€)")),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Anulează")),
          FilledButton(
            onPressed: () {
              setState(() {
                _dateBaza[r.index].rata = double.tryParse(rataCtrl.text.replaceAll(',', '.')) ?? 0.0;
                _dateBaza[r.index].anticipata = double.tryParse(antCtrl.text.replaceAll(',', '.')) ?? 0.0;
                _dateBaza[r.index].comision = double.tryParse(comCtrl.text.replaceAll(',', '.')) ?? 0.0;
              });
              _salveazaAutomat();
              Navigator.pop(ctx);
            },
            child: const Text("Salvează"),
          ),
        ],
      ),
    );
  }

  void _deschideSetariBackup() {
    final tokenCtrl = TextEditingController(text: _githubToken);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Backup Automat Cloud (GitHub)"),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text("Introdu token-ul GitHub pentru sincronizare automată în cloud:"),
          const SizedBox(height: 10),
