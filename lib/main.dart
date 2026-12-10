import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const K25App());

class K25App extends StatelessWidget {
  const K25App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'K25 AI - Acik',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFFFFA23A),
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: const Color(0xFF101827),
      useMaterial3: true,
    ),
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  final tts = FlutterTts();
  final name = TextEditingController();
  final comment = TextEditingController();
  final List<Map<String, String>> history = [];
  late final AnimationController mouth;

  String kind = 'Soalan';
  String style = 'Mesra';
  String response = 'Hai! Acik sedia menemani LIVE kamu!';
  bool autoSpeak = true;
  bool speaking = false;
  double rate = 0.48;
  double pitch = 1.0;

  @override
  void initState() {
    super.initState();
    mouth = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 180),
    );
    setupTts();
    loadHistory();
  }

  Future<void> setupTts() async {
    await tts.setLanguage('ms-MY');
    await tts.setSpeechRate(rate);
    await tts.setPitch(pitch);
    tts.setStartHandler(() {
      if (!mounted) return;
      setState(() => speaking = true);
      mouth.repeat(reverse: true);
    });
    tts.setCompletionHandler(() {
      if (!mounted) return;
      setState(() => speaking = false);
      mouth.stop();
      mouth.value = 0;
    });
    tts.setErrorHandler((_) {
      if (!mounted) return;
      setState(() => speaking = false);
      mouth.stop();
    });
  }

  Future<void> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('history');
    if (raw == null) return;
    final list = (jsonDecode(raw) as List).cast<Map>();
    if (!mounted) return;
    setState(() {
      history.addAll(list.map((e) => e.map(
        (k, v) => MapEntry(k.toString(), v.toString()),
      )));
    });
  }

  Future<void> saveHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('history', jsonEncode(history));
  }

  String answerFor(String who, String text) {
    final n = who.isEmpty ? 'kawan' : who;
    if (kind == 'Pengguna baharu') {
      return 'Hai $n! Selamat datang ke LIVE kita. Terima kasih kerana singgah!';
    }
    if (kind == 'Gift') {
      return 'Wah, terima kasih banyak $n atas gift yang diberikan. Acik hargainya!';
    }
    final q = text.toLowerCase();
    String a;
    if (q.contains('nama')) {
      a = 'Nama saya Acik, pembantu AI K25 yang comel!';
    } else if (q.contains('umur')) {
      a = 'Acik ialah maskot AI, jadi Acik tidak mempunyai umur seperti manusia!';
    } else if (q.contains('apa khabar')) {
      a = 'Alhamdulillah, Acik sihat dan ceria! Apa khabar $n?';
    } else if (q.contains('siapa')) {
      a = 'Acik ialah tupai AI yang suka berborak dengan semua orang!';
    } else if (q.contains('hai') || q.contains('hello') ||
        q.contains('assalamualaikum')) {
      a = 'Hai $n! Selamat datang. Terima kasih kerana menyapa Acik!';
    } else {
      a = 'Terima kasih atas komen itu, $n! Soalan yang menarik. '
          'Acik perlukan sambungan AI untuk menjawab soalan umum dengan tepat.';
    }
    if (style == 'Lucu') return '$a Hehe! Ekor Acik bergoyang!';
    if (style == 'Bertenaga') return '$a Yeay! Teruskan bersama Acik!';
    return a;
  }

  Future<void> submit() async {
    final who = name.text.trim();
    final msg = comment.text.trim();
    if (kind == 'Soalan' && msg.isEmpty) return;
    final answer = answerFor(who, msg);
    final record = <String, String>{
      'name': who.isEmpty ? 'Pengguna' : who,
      'comment': msg.isEmpty ? kind : msg,
      'response': answer,
      'time': TimeOfDay.now().format(context),
    };
    setState(() {
      response = answer;
      history.insert(0, record);
    });
    await saveHistory();
    name.clear();
    comment.clear();
    if (autoSpeak) await speak(answer);
  }

  Future<void> speak(String text) async {
    await tts.stop();
    await tts.setSpeechRate(rate);
    await tts.setPitch(pitch);
    await tts.speak(text);
  }

  void settings() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, update) =>
        Padding(
          padding: const EdgeInsets.all(22),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('TETAPAN SUARA ACIK',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            Text('Kelajuan: ${rate.toStringAsFixed(2)}'),
            Slider(value: rate, min: .2, max: .8,
              onChanged: (v) => update(() => setState(() => rate = v))),
            Text('Nada: ${pitch.toStringAsFixed(2)}'),
            Slider(value: pitch, min: .5, max: 1.5,
              onChanged: (v) => update(() => setState(() => pitch = v))),
            FilledButton.icon(
              onPressed: () { Navigator.pop(ctx); speak('Hai! Ini suara Acik!'); },
              icon: const Icon(Icons.play_arrow), label: const Text('Uji suara')),
            const SizedBox(height: 18),
          ]),
        )),
    );
  }

  @override
  void dispose() {
    tts.stop();
    mouth.dispose();
    name.dispose();
    comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('K25 AI – Acik', style: TextStyle(fontWeight: FontWeight.bold)),
      centerTitle: true,
      actions: [IconButton(onPressed: settings, icon: const Icon(Icons.settings))],
    ),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(colors: [Color(0xFF33445F), Color(0xFF17243A)]),
        ),
        child: Column(children: [
          const Text('MASKOT K25 AI', style: TextStyle(
            color: Colors.orangeAccent, letterSpacing: 2, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          AnimatedBuilder(animation: mouth, builder: (_, __) =>
            CustomPaint(size: const Size(190, 190), painter: SquirrelPainter(mouth.value))),
          const Text('ACIK', style: TextStyle(fontSize: 28,
            fontWeight: FontWeight.bold, color: Colors.orangeAccent)),
          Text(speaking ? 'Acik sedang bercakap...' : 'Acik sedia mendengar!'),
        ]),
      ),
      const SizedBox(height: 16),
      panel('RESPONS ACIK', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(response, style: const TextStyle(fontSize: 16)),
        const SizedBox(height: 10),
        FilledButton.icon(onPressed: () => speak(response),
          icon: const Icon(Icons.volume_up), label: const Text('Dengar suara Acik')),
        TextButton.icon(onPressed: () async {
          await tts.stop();
          setState(() => speaking = false);
          mouth.stop(); mouth.value = 0;
        }, icon: const Icon(Icons.stop), label: const Text('Hentikan suara')),
      ])),
      const SizedBox(height: 16),
      panel('KOMEN LIVE', Column(children: [
        TextField(controller: name, decoration: const InputDecoration(
          labelText: 'Nama penonton', prefixIcon: Icon(Icons.person),
          border: OutlineInputBorder())),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: kind, decoration: const InputDecoration(labelText: 'Jenis interaksi'),
          items: ['Soalan', 'Pengguna baharu', 'Gift']
            .map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
          onChanged: (v) => setState(() => kind = v!)),
        const SizedBox(height: 12),
        TextField(controller: comment, maxLines: 3, decoration: const InputDecoration(
          labelText: 'Komen penonton', hintText: 'Contoh: Hai Acik, siapa nama kamu?',
          border: OutlineInputBorder())),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: style, decoration: const InputDecoration(labelText: 'Gaya percakapan'),
          items: ['Mesra', 'Lucu', 'Bertenaga']
            .map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
          onChanged: (v) => setState(() => style = v!)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Baca respons secara automatik'),
          value: autoSpeak, onChanged: (v) => setState(() => autoSpeak = v)),
        SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: submit, icon: const Icon(Icons.send),
          label: const Text('HANTAR KEPADA ACIK'))),
      ])),
      const SizedBox(height: 16),
      panel('SEJARAH LIVE', Column(children: [
        Align(alignment: Alignment.centerRight, child: Text('${history.length} rekod')),
        if (history.isEmpty) const Text('Belum ada komen.'),
        ...history.take(30).map((r) => Card(child: ListTile(
          title: Text(r['name'] ?? ''),
          subtitle: Text('${r['comment']}\nAcik: ${r['response']}'),
          isThreeLine: true, trailing: Text(r['time'] ?? '',
            style: const TextStyle(fontSize: 10))))),
        if (history.isNotEmpty) TextButton.icon(
          onPressed: () async {
            setState(history.clear);
            await saveHistory();
          }, icon: const Icon(Icons.delete_outline), label: const Text('Padam sejarah')),
      ])),
      const SizedBox(height: 24),
      const Text('Nota: komen dimasukkan secara manual. Integrasi TikTok LIVE '
        'hanya boleh ditambah melalui kaedah yang dibenarkan TikTok.',
        style: TextStyle(color: Colors.white60, fontSize: 12)),
    ]),
  );

  Widget panel(String title, Widget child) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: const Color(0xFF202E45),
      borderRadius: BorderRadius.circular(18)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: const TextStyle(color: Colors.orangeAccent,
        fontWeight: FontWeight.bold)),
      const SizedBox(height: 14), child,
    ]),
  );
}

class SquirrelPainter extends CustomPainter {
  final double mouth;
  SquirrelPainter(this.mouth);
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final fur = Paint()..color = const Color(0xFFAA6634);
    final cream = Paint()..color = const Color(0xFFFFD5A5);
    final dark = Paint()..color = const Color(0xFF59321D);
    final white = Paint()..color = Colors.white;
    final black = Paint()..color = Colors.black;
    final pink = Paint()..color = const Color(0xFFFF8F9B);
    canvas.drawCircle(Offset(c.dx + 65, c.dy + 35), 46, fur);
    canvas.drawCircle(Offset(c.dx + 76, c.dy + 20), 27, cream);
    canvas.drawCircle(Offset(c.dx - 37, c.dy - 47), 24, fur);
    canvas.drawCircle(Offset(c.dx + 37, c.dy - 47), 24, fur);
    canvas.drawOval(Rect.fromCenter(center: c, width: 125, height: 135), fur);
    canvas.drawOval(Rect.fromCenter(center: Offset(c.dx, c.dy + 20),
      width: 90, height: 75), cream);
    for (final x in [-23.0, 23.0]) {
      canvas.drawCircle(Offset(c.dx + x, c.dy - 5), 10, white);
      canvas.drawCircle(Offset(c.dx + x, c.dy - 5), 5, black);
    }
    canvas.drawCircle(Offset(c.dx, c.dy + 18), 6, pink);
    canvas.drawOval(Rect.fromCenter(center: Offset(c.dx, c.dy + 34),
      width: 17, height: 5 + mouth * 20), dark);
    canvas.drawCircle(Offset(c.dx - 43, c.dy + 23), 8, pink);
    canvas.drawCircle(Offset(c.dx + 43, c.dy + 23), 8, pink);
  }
  @override
  bool shouldRepaint(covariant SquirrelPainter old) => old.mouth != mouth;
}
