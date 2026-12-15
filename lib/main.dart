import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(const BudgetApp());
}

class BudgetApp extends StatelessWidget {
  const BudgetApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Compte Caisse - Budget Quotidien',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(primarySwatch: Colors.green),
      home: const HomePage(),
    );
  }
}

class Operation {
  String libelle;
  double montant;
  bool estDebit;
  String categorie;
  String heure;
  Operation({required this.libelle, required this.montant, required this.estDebit, required this.categorie, required this.heure});

  Map<String, dynamic> toMap() => {'libelle': libelle, 'montant': montant, 'estDebit': estDebit, 'categorie': categorie, 'heure': heure};
  factory Operation.fromMap(Map<String, dynamic> m) => Operation(libelle: m['libelle'], montant: (m['montant'] as num).toDouble(), estDebit: m['estDebit'], categorie: m['categorie'], heure: m['heure']);
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Operation> journal = [];
  Operation? derniereSupprimee;
  int? indexSupprime;
  bool chargement = true;

  @override
  void initState() {
    super.initState();
    chargerJournal();
  }

  // SAUVEGARDE DANS LA BASE DE DONNEES LOCALE
  Future<void> sauvegarderJournal() async {
    final prefs = await SharedPreferences.getInstance();
    String json = jsonEncode(journal.map((o) => o.toMap()).toList());
    await prefs.setString('journal_caisse', json);
  }

  Future<void> chargerJournal() async {
    final prefs = await SharedPreferences.getInstance();
    String? json = prefs.getString('journal_caisse');
    if (json != null) {
      List list = jsonDecode(json);
      setState(() {
        journal = list.map((e) => Operation.fromMap(e)).toList();
        chargement = false;
      });
    } else {
      // Premier lancement : exemples pour montrer au jury
      setState(() {
        journal = [
          Operation(libelle: 'Vente au marché', montant: 80000, estDebit: true, categorie: 'Vente', heure: '08:00'),
          Operation(libelle: 'Taxi Limete', montant: 10000, estDebit: false, categorie: 'Transport', heure: '09:30'),
          Operation(libelle: 'Pondu - Marché Matete', montant: 15000, estDebit: false, categorie: 'Nourriture', heure: '12:00'),
        ];
        chargement = false;
      });
      sauvegarderJournal();
    }
  }

  double get totalDebit {
    double t = 0;
    for (var o in journal) { if (o.estDebit) t += o.montant; }
    return t;
  }
  double get totalCredit {
    double t = 0;
    for (var o in journal) { if (!o.estDebit) t += o.montant; }
    return t;
  }
  double get soldeCaisse => totalDebit - totalCredit;

  String get conseilIA {
    if (soldeCaisse < 0) return 'ALERTE : Caisse négative ! Tu as dépensé plus que tu as encaissé.';
    if (totalDebit == 0) return 'Caisse vide, tu n\'as pas encore encaissé aujourd\'hui.';
    if (totalCredit > totalDebit * 0.8) return 'Attention, tu as déjà dépensé 80% de ce que tu as encaissé. La caisse diminue vite.';
    return 'Très bien ! Il reste ${soldeCaisse.toInt()} Fc dans ta caisse.';
  }

  String get emojiIA {
    if (soldeCaisse < 0) return '⚠️';
    if (totalCredit > totalDebit * 0.8) return '🤖';
    return '✅';
  }

  void supprimerOperation(int index) {
    setState(() {
      derniereSupprimee = journal[index];
      indexSupprime = index;
      journal.removeAt(index);
    });
    sauvegarderJournal();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${derniereSupprimee!.libelle} supprimée'),
        action: SnackBarAction(label: 'ANNULER', onPressed: annulerSuppression),
      ),
    );
  }

  void annulerSuppression() {
    if (derniereSupprimee != null && indexSupprime != null) {
      setState(() {
        journal.insert(indexSupprime!, derniereSupprimee!);
        derniereSupprimee = null;
      });
      sauvegarderJournal();
    }
  }

  void annulerDerniereAction() {
    if (journal.isNotEmpty) supprimerOperation(journal.length - 1);
  }

  void ajouterOperation(bool estDebit) {
    TextEditingController libelleCtrl = TextEditingController();
    TextEditingController montantCtrl = TextEditingController();
    String cat = estDebit ? 'Vente' : 'Nourriture';
    List<String> cats = estDebit ? ['Vente','Salaire','Tontine','Aide','Autre Entrée'] : ['Nourriture','Transport','Logement','Santé','Ecole','Crédit Tél','Autre Sortie'];
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: Text(estDebit ? 'Encaisser - DÉBIT' : 'Dépenser - CRÉDIT'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: libelleCtrl, decoration: const InputDecoration(labelText: 'Libellé')),
            TextField(controller: montantCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Montant en Fc')),
            DropdownButton<String>(value: cat, isExpanded: true, items: cats.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) { setStateDialog(() { cat = v!; }); }),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: estDebit ? Colors.green : Colors.red),
              onPressed: () {
                if (libelleCtrl.text.isNotEmpty && montantCtrl.text.isNotEmpty) {
                  setState(() {
                    journal.add(Operation(libelle: libelleCtrl.text, montant: double.tryParse(montantCtrl.text) ?? 0, estDebit: estDebit, categorie: cat, heure: '${DateTime.now().hour}:${DateTime.now().minute}'));
                  });
                  sauvegarderJournal();
                  Navigator.pop(context);
                }
              },
              child: Text(estDebit ? 'Débit - Encaisser' : 'Crédit - Dépenser'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (chargement) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Compte Caisse - Journal Quotidien'),
        actions: [IconButton(icon: const Icon(Icons.undo), tooltip: 'Annuler dernière action', onPressed: annulerDerniereAction)],
      ),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Card(
            color: Colors.green[50],
            child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('Total DÉBIT (Entrées)', style: TextStyle(fontWeight: FontWeight.bold)),
                Text('${totalDebit.toInt()} Fc', style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
              ]),
              const SizedBox(height: 6),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('Total CRÉDIT (Sorties)', style: TextStyle(fontWeight: FontWeight.bold)),
                Text('${totalCredit.toInt()} Fc', style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
              ]),
              const Divider(),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('SOLDE CAISSE', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                Text('${soldeCaisse.toInt()} Fc', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: soldeCaisse >= 0 ? Colors.green : Colors.red)),
              ]),
              const SizedBox(height: 4),
              const Text('Solde = Débit - Crédit | Sauvegarde automatique ✓', style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic)),
            ])),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.purple[50], borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.purple.shade200)),
            child: Row(children: [
              Container(padding: const EdgeInsets.all(10), decoration: const BoxDecoration(color: Colors.purple, shape: BoxShape.circle), child: const Icon(Icons.smart_toy, color: Colors.white, size: 28)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('ASSISTANT IA - CONSEIL DU JOUR', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.purple)),
                const SizedBox(height: 4),
                Text('$emojiIA $conseilIA', style: const TextStyle(fontSize: 14)),
              ])),
            ]),
          ),
          const SizedBox(height: 12),
          const Text('Grand Livre Caisse :', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Container(
            color: Colors.grey[300],
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
            child: const Row(children: [
              Expanded(flex: 3, child: Text('LIBELLÉ', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
              Expanded(flex: 2, child: Text('DÉBIT (+)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.green))),
              Expanded(flex: 2, child: Text('CRÉDIT (-)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.red))),
              SizedBox(width: 30, child: Text('')),
            ]),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: journal.length,
              itemBuilder: (context, index) {
                var o = journal[index];
                return Container(
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.grey.shade300))),
                  child: Row(children: [
                    Expanded(flex: 3, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(o.libelle, style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text('${o.categorie} - ${o.heure}', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                    ])),
                    Expanded(flex: 2, child: Text(o.estDebit ? '${o.montant.toInt()}' : '-', style: const TextStyle(color: Colors.green))),
                    Expanded(flex: 2, child: Text(o.estDebit ? '-' : '${o.montant.toInt()}', style: const TextStyle(color: Colors.red))),
                    IconButton(icon: const Icon(Icons.delete, color: Colors.grey, size: 20), onPressed: () => supprimerOperation(index)),
                  ]),
                );
              },
            ),
          ),
          Row(children: [
            Expanded(child: ElevatedButton.icon(onPressed: () => ajouterOperation(true), icon: const Icon(Icons.add), label: const Text('DÉBIT - ENCAISSER'), style: ElevatedButton.styleFrom(backgroundColor: Colors.green, padding: const EdgeInsets.symmetric(vertical: 14)))),
            const SizedBox(width: 10),
            Expanded(child: ElevatedButton.icon(onPressed: () => ajouterOperation(false), icon: const Icon(Icons.remove), label: const Text('CRÉDIT - DÉPENSER'), style: ElevatedButton.styleFrom(backgroundColor: Colors.red, padding: const EdgeInsets.symmetric(vertical: 14)))),
          ]),
        ]),
      ),
    );
  }
}