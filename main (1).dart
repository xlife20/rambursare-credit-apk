import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(MaterialApp(
      title: 'Rambursare Credit',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF007EAE)),
        useMaterial3: true,
      ),
      home: const ScadentarPage(),
    ));

class RandInput {
  String dataScadenta;
  double rata, anticipata, comision;
  RandInput({
    required this.dataScadenta,
    this.rata = 0.0,
    this.anticipata = 0.0,
    this.comision = 0.0,
  });

  Map<String, dynamic> toJson() => {
        'd': dataScadenta,
        'r': rata,
        'a': anticipata,
        'c': comision,
      };

  factory RandInput.fromJson(Map<String, dynamic> j) => RandInput(
        dataScadenta: j['d'],
        rata: (j['r'] ?? 0).toDouble(),
        anticipata: (j['a'] ?? 0).toDouble(),
        comision: (j['c'] ?? 0).toDouble(),
      );
}

class ScadentarPage extends StatefulWidget {
  const ScadentarPage({super.key});
  @override
  State<ScadentarPage> createState() => _ScadentarPageState();
}

class _ScadentarPageState extends State<ScadentarPage> {
  static const double soldIni = 28000.00,
      dobAn = 0.075,
      comPct = 0.01,
      rataStd = 484.12;
  List<RandInput> _baza = [];
  String _token = "", _status = "Salvat offline";
  final _fmt = NumberFormat("#,##0.00", "en_US");

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    _token = p.getString('gh_token') ?? "";
    final s = p.getString('credit_v1');
    if (s != null) {
      setState(() => _baza =
          (jsonDecode(s) as List).map((e) => RandInput.fromJson(e)).toList());
    } else {
      List<String> dt = ["29.01.2026"];
      for (int i = 0; i < 71; i++) {
        dt.add(DateFormat('dd.MM.yyyy').format(DateTime(2026, 3 + i, 1)));
      }
      setState(() => _baza = List.generate(
          dt.length,
          (i) => RandInput(
                dataScadenta: dt[i],
                rata: i == 0 ? 17.26 : (i <= 10 ? 484.12 : 0),
                anticipata: i == 9 ? 657.29 : 0,
                comision: i == 9 ? 6.57 : 0,
              )));
      await _save();
    }
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
        'credit_v1', jsonEncode(_baza.map((e) => e.toJson()).toList()));
    try {
      final dir = await getApplicationDocumentsDirectory();
      String csv =
          "Dată Scadență,Rată Lunară Plătită,Plată Anticipată,Comision 1%\n";
      for (var r in _baza) {
        csv += "${r.dataScadenta},${r.rata},${r.anticipata},${r.comision}\n";
      }
      await File('${dir.path}/backup_credit.csv').writeAsString(csv);
      setState(() => _status =
          "✅ Salvat local (${DateFormat('HH:mm').format(DateTime.now())})");
      if (_token.isNotEmpty) {
        final u = Uri.parse(
            "https://api.github.com/repos/xlife20/credit/contents/date_rambursare.csv");
        final h = {
          "Authorization": "token $_token",
          "Accept": "application/vnd.github.v3+json"
        };
        final g = await http.get(u, headers: h);
        String? sha = g.statusCode == 200 ? jsonDecode(g.body)['sha'] : null;
        final res = await http.put(
          u,
          headers: h,
          body: jsonEncode({
            "message": "Backup Android",
            "content": base64Encode(utf8.encode(csv)),
            if (sha != null) "sha": sha
          }),
        );
        if (res.statusCode == 200 || res.statusCode == 201) {
          setState(() => _status =
              "☁️ Sincronizat GitHub (${DateFormat('HH:mm').format(DateTime.now())})");
        }
      }
    } catch (_) {}
  }

  double _r2(double v) => (v * 100).roundToDouble() / 100;
  String _feur(double v) => v > 0 ? "${_fmt.format(v)} €" : "";

  void _edit(int i) {
    final rc = TextEditingController(
        text: _baza[i].rata > 0 ? _baza[i].rata.toString() : "");
    final ac = TextEditingController(
        text: _baza[i].anticipata > 0 ? _baza[i].anticipata.toString() : "");
    final cc = TextEditingController(
        text: _baza[i].comision > 0 ? _baza[i].comision.toString() : "");
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text("Scadență: ${_baza[i].dataScadenta}"),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: rc,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: "Rată Lunară (€)"),
            ),
            TextField(
              controller: ac,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration:
                  const InputDecoration(labelText: "Plată Anticipată (€)"),
              onChanged: (v) {
                double a = double.tryParse(v.replaceAll(',', '.')) ?? 0;
                cc.text = a > 0 ? _r2(a * comPct).toString() : "";
              },
            ),
            TextField(
              controller: cc,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: "Comision 1% (€)"),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Anulează"),
          ),
          FilledButton(
            onPressed: () {
              setState(() {
                _baza[i].rata =
                    double.tryParse(rc.text.replaceAll(',', '.')) ?? 0;
                _baza[i].anticipata =
                    double.tryParse(ac.text.replaceAll(',', '.')) ?? 0;
                _baza[i].comision =
                    double.tryParse(cc.text.replaceAll(',', '.')) ?? 0;
              });
              _save();
              Navigator.pop(ctx);
            },
            child: const Text("Salvează"),
          ),
        ],
      ),
    );
  }

  void _setari() {
    final tc = TextEditingController(text: _token);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Backup Cloud GitHub"),
        content: TextField(
          controller: tc,
          decoration: const InputDecoration(labelText: "GitHub Token (ghp_...)"),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Închide"),
          ),
          FilledButton(
            onPressed: () async {
              final p = await SharedPreferences.getInstance();
              await p.setString('gh_token', tc.text.trim());
              setState(() => _token = tc.text.trim());
              await _save();
              if (mounted) Navigator.pop(ctx);
            },
            child: const Text("Salvează"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_baza.isEmpty) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    double soldC = soldIni,
        soldS = soldIni,
        dobIni = 17.26,
        luniIni = 1.0,
        dobP = 0,
        soldP = soldIni,
        luniP = 0;
    for (int i = 0; i < 71; i++) {
      if (soldS > 0) {
        double d = _r2(soldS * dobAn / 12), cd = _r2(rataStd - d);
        if (soldS >= cd) {
          luniIni += 1;
          soldS = _r2(soldS - cd);
        } else {
          luniIni += soldS / cd;
          soldS = 0;
        }
        dobIni += d;
      }
    }
    List<Map<String, dynamic>> vis = [];
    int ult = -1;
    double totR = 0, totD = 0, totC = 0, totA = 0, totCom = 0;

    for (int i = 0; i < _baza.length; i++) {
      double rv = _baza[i].rata,
          av = _baza[i].anticipata,
          cv = _baza[i].comision,
          dob = 0,
          capT = 0,
          com = 0,
          soldR = 0,
          sIni = 0;
      if ((rv > 0 || av > 0) && soldC > 0) {
        ult = i;
        dob = i == 0 ? 17.26 : _r2(soldC * dobAn / 12);
        double capR = rv > 0 ? min(soldC, _r2(max(0, rv - dob))) : 0;
        av = av > 0 ? min(_r2(soldC - capR), av) : 0;
        com = cv > 0 ? cv : (av > 0 ? _r2(av * comPct) : 0);
        capT = _r2(capR + av);
        soldR = _r2(max(0, soldC - capT));
        sIni = soldC;
        soldC = soldR;
        totR += rv;
        totD += dob;
        totC += capT;
        totA += av;
        totCom += com;
      } else if (i == ult + 1 && soldC > 0) {
        sIni = soldC;
      }

      if (soldP > 0) {
        if (i == 0) {
          double dp = 17.26,
              rp = rv > 0 ? rv : 17.26,
              cp = _r2(max(0, rp - dp));
          luniP += 1;
          soldP = _r2(max(0, soldP - cp - min(soldP - cp, av)));
          dobP += dp;
        } else {
          double dp = _r2(soldP * dobAn / 12),
              rp = rv > 0 ? rv : rataStd,
              cd = _r2(max(0, rp - dp)),
              cp = soldP >= cd ? cd : soldP;
          luniP += soldP >= cd ? 1 : (cd > 0 ? soldP / cd : 0);
          soldP = _r2(max(0, soldP - cp - min(soldP - cp, av)));
          dobP += dp;
        }
      }
      if (i <= ult || (i == ult + 1 && soldC > 0)) {
        vis.add({
          'i': i,
          'dt': _baza[i].dataScadenta,
          'si': sIni,
          'r': rv,
          'd': dob,
          'c': capT,
          'a': av,
          'cm': com,
          'sr': soldR
        });
      }
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: const Row(
          children: [
            Icon(Icons.star, color: Color(0xFF007EAE)),
            SizedBox(width: 6),
            Text(
              "CaixaBank",
              style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                  fontSize: 19),
            ),
            SizedBox(width: 6),
            Text("| Rambursare Credit", style: TextStyle(fontSize: 15)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.cloud_sync, color: Color(0xFF007EAE)),
            onPressed: _setari,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: const Color(0xFFF4F8FA),
            padding: const EdgeInsets.all(10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "TOTAL: ${_fmt.format(totR)} € | Dob: ${_fmt.format(totD)} €",
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                      Text(
                        "Cap: ${_fmt.format(totC)} € | Ant: ${_fmt.format(totA)} € | Com: ${_fmt.format(totCom)} €",
                        style: const TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      "🟢 Econ: ${_fmt.format(max(0, _r2(dobIni - dobP)))} €",
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.green,
                          fontSize: 12),
                    ),
                    Text(
                      "⏱️ -${max(0, (luniIni - luniP).ceil())} luni • $_status",
                      style:
                          const TextStyle(fontSize: 10, color: Colors.black54),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.vertical,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  headingRowColor:
                      WidgetStateProperty.all(const Color(0xFFEBF3F7)),
                  columns: const [
                    DataColumn(label: Text("Dată")),
                    DataColumn(label: Text("Sold Inițial")),
                    DataColumn(label: Text("Rată ✏️")),
                    DataColumn(label: Text("Dobândă")),
                    DataColumn(label: Text("Capital")),
                    DataColumn(label: Text("Anticipat ✏️")),
                    DataColumn(label: Text("Comision ✏️")),
                    DataColumn(label: Text("Sold Rămas")),
                  ],
                  rows: vis.map((r) {
                    int idx = r['i'];
                    return DataRow(
                      color: WidgetStateProperty.resolveWith<Color?>(
                        (states) =>
                            r['a'] > 0 ? const Color(0xFFE8F5E9) : null,
                      ),
                      cells: [
                        DataCell(Text(r['dt'])),
                        DataCell(Text(_feur(r['si']))),
                        DataCell(Text(_feur(r['r'])), onTap: () => _edit(idx)),
                        DataCell(Text(_feur(r['d']))),
                        DataCell(Text(_feur(r['c']))),
                        DataCell(Text(_feur(r['a'])), onTap: () => _edit(idx)),
                        DataCell(Text(_feur(r['cm'])), onTap: () => _edit(idx)),
                        DataCell(Text(
                          _feur(r['sr']),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        )),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
