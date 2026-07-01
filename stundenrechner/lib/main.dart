import 'package:flutter/material.dart';
import 'package:flutter/services.dart'; // für Clipboard (Einfügen aus Zwischenablage)

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Arbeitszeit Rechner Universal',
      theme: ThemeData(
        primarySwatch: Colors.indigo,
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            foregroundColor: Colors.white,
            backgroundColor: Colors.indigo,
          ),
        ),
      ),
      home: const TimeManagerTabs(),
      debugShowCheckedModeBanner: false,
    );
  }
}

// --- Hauptstruktur mit Tabs ---
class TimeManagerTabs extends StatelessWidget {
  const TimeManagerTabs({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('⏱️ Arbeitszeit Rechner', style: TextStyle(color: Colors.white)),
          backgroundColor: Theme.of(context).primaryColor,
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(text: 'Parser (Rohdaten)', icon: Icon(Icons.analytics)),
              Tab(text: 'Manuelle Eingabe', icon: Icon(Icons.edit_note)),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            TimeLogParser(),
            TimeCalculator(),
          ],
        ),
      ),
    );
  }
}

// --- Pausenregel-Logik (Unverändert) ---
class PauseLogic {
  
  // Definition der Schwellenwerte in Minuten
  static const int H_5_50 = 330; // 5.5h
  static const int H_5_75 = 345; // 5.75h
  static const int H_7_00 = 420; // 7.0h
  static const int H_7_25 = 435; // 7.25h
  static const int H_9_00 = 540; // 9.0h
  static const int H_9_50 = 570; // 9.50h

  static const int R_15_MIN = 15;
  static const int R_30_MIN = 30;
  static const int R_60_MIN = 60;

  static int _durationToMinutes(Duration duration) {
    return duration.inMinutes;
  }

  // PRÄZISE BERECHNUNG DER ERFORDERLICHEN MINDESTPAUSE
  static Duration calculateMinimumRequiredBreak(Duration totalWorkDuration) {
    final workMinutes = _durationToMinutes(totalWorkDuration);
    int requiredBreakMinutes = 0;

    if (workMinutes <= H_5_50) {
      requiredBreakMinutes = 0;
    } else if (workMinutes <= H_5_75) {
      requiredBreakMinutes = workMinutes - H_5_50;
    } else if (workMinutes <= H_7_00) {
      requiredBreakMinutes = R_15_MIN;
    } else if (workMinutes <= H_7_25) {
      requiredBreakMinutes = R_15_MIN + (workMinutes - H_7_00);
    } else if (workMinutes <= H_9_00) {
      requiredBreakMinutes = R_30_MIN;
    } else if (workMinutes <= H_9_50) {
      requiredBreakMinutes = R_30_MIN + (workMinutes - H_9_00);
    } else { 
      requiredBreakMinutes = R_60_MIN;
    }
    
    // Sicherstellen, dass die Mindestanforderungen der Stufen nicht unterschritten werden
    if (workMinutes > H_7_25 && workMinutes <= H_9_00) {
      requiredBreakMinutes = R_30_MIN;
    }
    if (workMinutes > H_5_75 && workMinutes <= H_7_00) {
      requiredBreakMinutes = R_15_MIN;
    }
    
    return Duration(minutes: requiredBreakMinutes);
  }

  static Map<String, Duration> calculateNetWorkTime({
    required Duration totalWork,
    required Duration totalBreak,
  }) {
    final requiredBreak = calculateMinimumRequiredBreak(totalWork);
    
    Duration deduction = Duration.zero;

    if (totalBreak < requiredBreak) {
      deduction = requiredBreak - totalBreak;
    }
    
    final netWorkTime = totalWork - deduction;
    
    return {
      'netWorkTime': netWorkTime,
      'requiredBreak': requiredBreak,
      'deduction': deduction,
    };
  }

  static String formatAdjustment(Duration deduction, Duration requiredBreak) {
    if (deduction == Duration.zero) {
      return '✔ Genommen >= Erforderlich (${_formatDuration(requiredBreak)})';
    }
    
    final sign = 'Fehlend: -';
    return '$sign ${_formatDuration(deduction)} (Erf.: ${_formatDuration(requiredBreak)})';
  }

  static String _formatDuration(Duration duration) {
    final absDuration = duration.abs();
    final h = absDuration.inHours.toString().padLeft(2, '0');
    final m = (absDuration.inMinutes % 60).toString().padLeft(2, '0');
    final s = (absDuration.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}


// --- Tab 1: Zeitstempel-Parser (mit Spracherkennung) ---
class TimeLogParser extends StatefulWidget {
  const TimeLogParser({super.key});
  @override
  State<TimeLogParser> createState() => _TimeLogParserState();
}

class _TimeLogParserState extends State<TimeLogParser> {
  // Englische Beispiel-Daten für den Test
  final TextEditingController _logController = TextEditingController(
    text: 
    'Clock-in/-out08.01.2026\n06:44:07\nPostedClock-in/-out08.01.2026\n12:27:55\nPostedClock-in/-out08.01.2026\n12:53:05\nPosted'
  );
  
  String _totalWorkTime = '00:00:00';
  String _totalBreakTime = '00:00:00';
  String _netWorkTime = '00:00:00';
  String _pauseAdjustment = '---'; 
  String _statusMessage = 'Bereit zur Analyse.';
  Duration _requiredBreak = Duration.zero; 
  String _language = 'N/A'; // Zeigt erkannte Sprache an

  @override
  void dispose() {
    _logController.dispose();
    super.dispose();
  }

  String _formatDuration(Duration duration) {
    final h = duration.inHours.toString().padLeft(2, '0');
    final m = (duration.inMinutes % 60).toString().padLeft(2, '0');
    final s = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  void parseAndCalculate() {
    final rawLogs = _logController.text.trim();
    if (rawLogs.isEmpty) {
      setState(() {
        _statusMessage = 'Bitte Zeitstempel einfügen.';
        _totalWorkTime = '00:00:00'; _totalBreakTime = '00:00:00'; _netWorkTime = '00:00:00'; _pauseAdjustment = '---'; _requiredBreak = Duration.zero;
      });
      return;
    }

    // Zeilenenden vereinheitlichen: Windows (\r\n) und Mac (\r) -> \n.
    // Ausserdem alle Whitespace-Varianten (Tabs, mehrfache Leerzeilen)
    // stoeren nicht mehr, da wir die Zeitstempel direkt aus dem Text ziehen.
    final normalized = rawLogs.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

    // Sprache nur zur Anzeige erkennen (nicht mehr fuer das Parsen noetig).
    if (normalized.contains('Posted')) {
      _language = 'Englisch';
    } else if (normalized.contains('Gebucht')) {
      _language = 'Deutsch';
    } else {
      _language = 'Unbekannt';
    }

    // ROBUST: Jeden Zeitstempel (Datum + Uhrzeit) direkt aus dem Text ziehen,
    // egal welche Beschriftungen ("Kommen oder Gehen", "Clock-in/-out",
    // Kopfzeilen wie "Zeitereignisse"), Tabs oder Leerzeilen dazwischen stehen.
    // \s+ deckt Zeilenumbruch, Tab und Leerzeichen zwischen Datum und Uhrzeit ab.
    final regex = RegExp(
        r'(\d{2})\.(\d{2})\.(\d{4})\s+(\d{2}):(\d{2}):(\d{2})');
    final matches = regex.allMatches(normalized).toList();

    if (matches.isEmpty) {
      setState(() {
        _statusMessage =
            'Fehler: Keine Zeitstempel im Format TT.MM.JJJJ HH:MM:SS gefunden.';
        _totalWorkTime = '00:00:00'; _totalBreakTime = '00:00:00'; _netWorkTime = '00:00:00'; _pauseAdjustment = '---'; _requiredBreak = Duration.zero;
      });
      return;
    }

    List<DateTime> timestamps = [];
    for (final m in matches) {
      final day = int.parse(m.group(1)!);
      final month = int.parse(m.group(2)!);
      final year = int.parse(m.group(3)!);
      final hour = int.parse(m.group(4)!);
      final minute = int.parse(m.group(5)!);
      final second = int.parse(m.group(6)!);
      timestamps.add(DateTime(year, month, day, hour, minute, second));
    }

    timestamps.sort((a, b) => a.compareTo(b));
    
    // Block bis zur aktuellen Zeit
    if (timestamps.length % 2 != 0) {
      final now = DateTime.now(); 
      final lastTimestamp = timestamps.isNotEmpty ? timestamps.last : now;

      if (now.isAfter(lastTimestamp)) {
        timestamps.add(now);
        _statusMessage = 'Letzter Block (${_formatDuration(now.difference(lastTimestamp))}) bis zur aktuellen Zeit berechnet.';
      } else {
        _statusMessage = 'Log-Ende ist in der Zukunft. Berechnung abgeschlossen.';
      }
    } else {
      _statusMessage = 'Alle Blöcke geschlossen und berechnet.';
    }

    Duration totalWork = Duration.zero;
    Duration totalBreak = Duration.zero;

    for (int i = 0; i < timestamps.length - 1; i++) {
      final start = timestamps[i];
      final end = timestamps[i + 1];
      final duration = end.difference(start);

      if (i % 2 == 0) {
        totalWork += duration;
      } else {
        totalBreak += duration;
      }
    }
    
    final results = PauseLogic.calculateNetWorkTime(
      totalWork: totalWork,
      totalBreak: totalBreak,
    );

    setState(() {
      _totalWorkTime = _formatDuration(totalWork);
      _totalBreakTime = _formatDuration(totalBreak);
      _netWorkTime = _formatDuration(results['netWorkTime']!);
      _requiredBreak = results['requiredBreak']!;
      _pauseAdjustment = PauseLogic.formatAdjustment(results['deduction']!, _requiredBreak);
    });
  }

  // Löscht die Vorschau sofort, fügt den aktuellen Inhalt der Zwischenablage
  // ein und berechnet direkt die Zeit.
  Future<void> pasteAndCalculate() async {
    // 1. Vorschau/aktuellen Inhalt sofort löschen
    setState(() {
      _logController.clear();
      _statusMessage = 'Füge aus Zwischenablage ein ...';
      _totalWorkTime = '00:00:00';
      _totalBreakTime = '00:00:00';
      _netWorkTime = '00:00:00';
      _pauseAdjustment = '---';
      _requiredBreak = Duration.zero;
      _language = 'N/A';
    });

    // 2. Aktuellen Inhalt der Zwischenablage holen
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final pasted = data?.text ?? '';

    if (pasted.trim().isEmpty) {
      setState(() {
        _statusMessage = 'Zwischenablage ist leer – nichts eingefügt.';
      });
      return;
    }

    // 3. Einfügen und 4. direkt berechnen
    _logController.text = pasted;
    parseAndCalculate();
  }

  @override
  Widget build(BuildContext context) {
    final calculateButtonColor = Colors.indigo.shade700;
    final statusBoxColor = Colors.indigo.shade50; 
    
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Modus A: Analysiert Rohdaten (Deutsch: "Gebucht" oder Englisch: "Posted"). Aktuell erkannt: $_language',
            style: TextStyle(fontStyle: FontStyle.italic, color: Colors.indigo.shade800, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _logController,
            maxLines: 8,
            style: const TextStyle(color: Colors.black),
            decoration: const InputDecoration(
              labelText: 'Rohdaten (Kommen/Gehen-Logs)',
              hintText: 'Kommen oder Gehen08.01.2026\n06:44:07\nGebucht / Clock-in/-out08.01.2026...\nPosted',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: pasteAndCalculate,
            icon: const Icon(Icons.content_paste_go),
            label: const Text('Einfügen & berechnen (aus Zwischenablage)'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green.shade700,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 15),
            ),
          ),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed: parseAndCalculate,
            icon: const Icon(Icons.analytics),
            label: const Text('Zeitblöcke analysieren und berechnen'),
            style: ElevatedButton.styleFrom(
              backgroundColor: calculateButtonColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 15),
            ),
          ),
          const SizedBox(height: 20),
          
          _buildResultCard(title: 'Gesamte Arbeitszeit (Brutto)', time: _totalWorkTime, icon: Icons.timer, color: Colors.blue.shade600),
          const SizedBox(height: 10),
          _buildResultCard(title: 'Gestempelte Pausenzeit', time: _totalBreakTime, icon: Icons.coffee, color: Colors.orange.shade600),
          const SizedBox(height: 10),
          _buildResultCard(
            title: 'Pausenanpassung', 
            time: _pauseAdjustment, 
            icon: _pauseAdjustment.contains('Fehlend') ? Icons.warning : Icons.check_circle, 
            color: _pauseAdjustment.contains('Fehlend') ? Colors.red.shade600 : Colors.green.shade600,
          ),
          const SizedBox(height: 10),
          _buildResultCard(title: 'Netto-Arbeitszeit (Endsumme)', time: _netWorkTime, icon: Icons.work, color: Colors.indigo.shade700),
          
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: statusBoxColor,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.indigo.shade200),
            ),
            child: Text(
              'Status: $_statusMessage',
              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey.shade900),
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildResultCard({required String title, required String time, required IconData icon, required Color color}) {
    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            Icon(icon, size: 30, color: color),
            const SizedBox(width: 15),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 14, color: Colors.black)),
                Text(time, style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: color)),
                Text('h:m:s', style: TextStyle(color: Colors.grey.shade700, fontSize: 10)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// --- Tab 2: Manuelle Zeileneingabe (Unverändert) ---
class TimeCalculator extends StatefulWidget {
  const TimeCalculator({super.key});
  @override
  State<TimeCalculator> createState() => _TimeCalculatorState();
}

class _TimeCalculatorState extends State<TimeCalculator> {
  final List<TextEditingController> fromControllers = [];
  final List<TextEditingController> toControllers = [];
  String _totalWorkTime = '00:00:00';
  String _netWorkTime = '00:00:00';
  String _pauseAdjustment = '---'; 
  Duration _requiredBreak = Duration.zero;

  @override
  void initState() {
    super.initState();
    addRow();
  }

  @override
  void dispose() {
    for (var controller in fromControllers) {
      controller.dispose();
    }
    for (var controller in toControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  void addRow() {
    setState(() {
      fromControllers.add(TextEditingController());
      toControllers.add(TextEditingController());
    });
  }
  
  void removeRow(int index) {
    setState(() {
      fromControllers[index].dispose();
      toControllers[index].dispose();
      fromControllers.removeAt(index);
      toControllers.removeAt(index);
      _totalWorkTime = '00:00:00';
      _netWorkTime = '00:00:00';
      _pauseAdjustment = '---';
      _requiredBreak = Duration.zero;
    });
  }

  Duration parseTime(String v) {
    try {
      final parts = v.split(':').map(int.parse).toList();
      if (parts.length == 3) {
        return Duration(hours: parts[0], minutes: parts[1], seconds: parts[2]);
      }
    } catch (e) {
      // Ignoriert ungültige Eingabe
    }
    return Duration.zero;
  }

  void calculateTotalTime() {
    Duration totalWork = Duration.zero;
    
    for (int i = 0; i < fromControllers.length; i++) {
      String fromText = fromControllers[i].text.trim();
      String toText = toControllers[i].text.trim();

      if (fromText.isEmpty || toText.isEmpty) {
        continue;
      }

      final from = parseTime(fromText);
      final to = parseTime(toText);
      
      Duration difference = to - from;
      
      if (difference.isNegative) {
        difference += const Duration(hours: 24); 
      }
      
      totalWork += difference;
    }
    
    final requiredBreak = PauseLogic.calculateMinimumRequiredBreak(totalWork);

    setState(() {
      _totalWorkTime = PauseLogic._formatDuration(totalWork);
      _netWorkTime = _totalWorkTime; 
      _requiredBreak = requiredBreak;
      _pauseAdjustment = 'Erforderlich: ${PauseLogic._formatDuration(requiredBreak)}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final resultBoxColor = Colors.indigo.shade100;
    
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text(
            'Modus B: Manuelle Eingabe von Arbeitsblöcken. Es wird die *erforderliche* Mindestpause basierend auf der Gesamt-Arbeitszeit angezeigt. Es können keine Abzüge berechnet werden, da gestempelte Pausen fehlen.',
            style: TextStyle(fontStyle: FontStyle.italic, color: Colors.grey.shade900),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: fromControllers.length,
            itemBuilder: (context, i) {
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: fromControllers[i],
                          keyboardType: TextInputType.datetime,
                          style: const TextStyle(color: Colors.black),
                          decoration: const InputDecoration(
                            labelText: 'Startzeit (HH:MM:SS)',
                            hintText: '08:00:00',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: toControllers[i],
                          keyboardType: TextInputType.datetime,
                          style: const TextStyle(color: Colors.black),
                          decoration: const InputDecoration(
                            labelText: 'Endzeit (HH:MM:SS)',
                            hintText: '17:00:30',
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                        onPressed: () => removeRow(i),
                        tooltip: 'Zeile entfernen',
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        // Unterer Bereich
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: addRow,
                      icon: const Icon(Icons.add),
                      label: const Text('Zeile hinzufügen'),
                      style: ElevatedButton.styleFrom(
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: calculateTotalTime,
                      icon: const Icon(Icons.calculate),
                      label: const Text('Gesamtzeit berechnen'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.indigo.shade700,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              // Ergebnis-Container
              Container(
                padding: const EdgeInsets.all(12),
                width: double.infinity,
                decoration: BoxDecoration(
                  color: resultBoxColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(
                  child: Column(
                    children: [
                      Text(
                        'Gesamt: $_totalWorkTime h:m:s',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).primaryColor,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Pausenpflicht: $_pauseAdjustment',
                        style: TextStyle(
                          fontSize: 16,
                          color: Colors.red.shade700,
                          fontWeight: FontWeight.bold
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}