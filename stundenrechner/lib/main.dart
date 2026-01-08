import 'package:flutter/material.dart';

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
        // Basis-Theme: Indigo
        primarySwatch: Colors.indigo,
        // Globaler Button-Stil mit weißer Schrift für bessere Lesbarkeit
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            foregroundColor: Colors.white, // Vordegrundfarbe (Schrift) auf Weiß setzen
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
          title: const Text('⏱️ Arbeitszeit Rechner', style: TextStyle(color: Colors.white)), // Weiße Schrift auf dunklem App-Bar-Hintergrund
          backgroundColor: Theme.of(context).primaryColor,
          bottom: const TabBar(
            labelColor: Colors.white, // Aktiver Tab-Text Weiß
            unselectedLabelColor: Colors.white70, // Inaktiver Tab-Text etwas heller Weiß
            indicatorColor: Colors.white, // Unterstrich Weiß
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


// --- Tab 1: Zeitstempel-Parser ---
class TimeLogParser extends StatefulWidget {
  const TimeLogParser({super.key});

  @override
  State<TimeLogParser> createState() => _TimeLogParserState();
}

class _TimeLogParserState extends State<TimeLogParser> {
  final TextEditingController _logController = TextEditingController(
    text: 
    'Kommen oder Gehen01.01.2026\n08:00:00\nGebuchtKommen oder Gehen01.01.2026\n12:00:00\nGebuchtKommen oder Gehen01.01.2026\n13:00:00\nGebucht\nGebuchtKommen oder Gehen01.01.2026\n17:00:00\nGebucht'
  );
  
  String _totalWorkTime = '00:00:00';
  String _totalBreakTime = '00:00:00';
  String _statusMessage = 'Bereit zur Analyse.';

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
        _totalWorkTime = '00:00:00';
        _totalBreakTime = '00:00:00';
      });
      return;
    }

    final logEntries = rawLogs.split('Gebucht').where((e) => e.isNotEmpty).toList();
    List<DateTime> timestamps = [];
    final regex = RegExp(r'(\d{2}\.\d{2}\.\d{4})\n(\d{2}:\d{2}:\d{2})');

    for (var entry in logEntries) {
      final match = regex.firstMatch(entry);
      if (match != null) {
        final dateStr = match.group(1)!;
        final timeStr = match.group(2)!;
        
        final dateParts = dateStr.split('.');
        if (dateParts.length == 3) {
           final isoDateStr = '${dateParts[2]}-${dateParts[1]}-${dateParts[0]} $timeStr';
           
           try {
             timestamps.add(DateTime.parse(isoDateStr.replaceAll(' ', 'T')));
           } catch (e) {
             setState(() {
               _statusMessage = 'Fehler beim Parsen der Zeit: $timeStr';
             });
             return;
           }
        }
      }
    }

    timestamps.sort((a, b) => a.compareTo(b));
    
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

    setState(() {
      _totalWorkTime = _formatDuration(totalWork);
      _totalBreakTime = _formatDuration(totalBreak);
    });
  }

  @override
  Widget build(BuildContext context) {
    // Farbe für den Berechnungs-Button (Dunkel -> Weiße Schrift)
    final calculateButtonColor = Colors.indigo.shade700;
    
    // Helle Farbe für Status-Boxen
    final statusBoxColor = Colors.indigo.shade50; 
    
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Modus A: Fügen Sie Ihre Zeitstempel-Rohdaten ein. Der Rechner analysiert die abwechselnden Kommen/Gehen-Blöcke und schließt den letzten offenen Block mit der aktuellen Systemzeit.',
            style: TextStyle(fontStyle: FontStyle.italic, color: Colors.grey.shade900), // Dunkle Schrift auf hellem Hintergrund
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _logController,
            maxLines: 8,
            style: const TextStyle(color: Colors.black), // Dunkle Schrift im Textfeld
            decoration: const InputDecoration(
              labelText: 'Rohdaten (Kommen/Gehen-Logs)',
              hintText: 'Kommen oder Gehen08.01.2026\n06:44:07\nGebucht...',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: parseAndCalculate,
            icon: const Icon(Icons.analytics),
            label: const Text('Zeitblöcke analysieren und berechnen'),
            style: ElevatedButton.styleFrom(
              backgroundColor: calculateButtonColor,
              foregroundColor: Colors.white, // Explizit Weiß für dunklen Hintergrund
              padding: const EdgeInsets.symmetric(vertical: 15),
            ),
          ),
          const SizedBox(height: 20),
          
          // Status/Hinweis-Box (Hell -> Dunkle Schrift)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: statusBoxColor,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.indigo.shade200),
            ),
            child: Text(
              'Status: $_statusMessage',
              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey.shade900), // Dunkle Schrift
            ),
          ),
          const SizedBox(height: 20),

          // Ergebnis-Boxen
          _buildResultCard(title: 'Gesamte Arbeitszeit', time: _totalWorkTime, icon: Icons.work, color: Colors.green.shade600),
          const SizedBox(height: 10),
          _buildResultCard(title: 'Gesamte Pausenzeit', time: _totalBreakTime, icon: Icons.coffee, color: Colors.orange.shade600),
        ],
      ),
    );
  }
  
  // Helper Widget für die Ergebnisdarstellung (Hell -> Dunkle Schrift)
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

// --- Tab 2: Manuelle Zeileneingabe ---
class TimeCalculator extends StatefulWidget {
  const TimeCalculator({super.key});

  @override
  State<TimeCalculator> createState() => _TimeCalculatorState();
}

class _TimeCalculatorState extends State<TimeCalculator> {
  final List<TextEditingController> fromControllers = [];
  final List<TextEditingController> toControllers = [];
  String _totalTime = '00:00:00';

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
      _totalTime = '00:00:00';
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
    Duration total = Duration.zero;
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
      
      total += difference;
    }

    final h = total.inHours.toString().padLeft(2, '0');
    final m = (total.inMinutes % 60).toString().padLeft(2, '0');
    final s = (total.inSeconds % 60).toString().padLeft(2, '0');

    setState(() {
      _totalTime = '$h:$m:$s';
    });
  }

  @override
  Widget build(BuildContext context) {
    // Farbe für den Ergebnis-Container (Hell)
    final resultBoxColor = Colors.indigo.shade100;
    
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text(
            'Modus B: Manuelle Eingabe von Start- und Endzeiten. Nützlich für die Erfassung einzelner klar definierter Blöcke.',
            style: TextStyle(fontStyle: FontStyle.italic, color: Colors.grey.shade900), // Dunkle Schrift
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
                          style: const TextStyle(color: Colors.black), // Dunkle Schrift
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
                          style: const TextStyle(color: Colors.black), // Dunkle Schrift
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
                        foregroundColor: Colors.white, // Dunkel -> Weiß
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
                        foregroundColor: Colors.white, // Dunkel -> Weiß
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              // Ergebnis-Container (Hell -> Dunkle Schrift)
              Container(
                padding: const EdgeInsets.all(12),
                width: double.infinity,
                decoration: BoxDecoration(
                  color: resultBoxColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(
                  child: Text(
                    'Gesamt: $_totalTime h:m:s',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).primaryColor, // Indogo Text auf Hellblau
                    ),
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