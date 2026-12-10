
        import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const K25AiAcikApp());
}

class K25AiAcikApp extends StatelessWidget {
  const K25AiAcikApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'K25 AI - Acik Live Host',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        primaryColor: const Color(0xFFF97316),
      ),
      home: const LiveHostScreen(),
    );
  }
}

class LiveHostScreen extends StatefulWidget {
  const LiveHostScreen({super.key});

  @override
  State<LiveHostScreen> createState() => _LiveHostScreenState();
}

class _LiveHostScreenState extends State<LiveHostScreen> {
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _apiKeyController = TextEditingController();
  final FlutterTts _flutterTts = FlutterTts();

  WebViewController? _webController;
  bool _isConnected = false;
  bool _isSpeaking = false;
  bool _isExcited = false;
  bool _autoIdleChat = true;
  String _currentSpeech = 'Tempel username TikTok di atas untuk mulai jadi Host!';
  final List> _eventLogs = [];
  final Set<String> _processedIds = {};

  Timer? _scraperTimer;
  Timer? _idleTimer;
  DateTime _lastInteraction = DateTime.now();

  @override
  void initState() {
    super.initState();
    _initTts();
    _loadSettings();
  }

  Future<void> _initTts() async {
    try {
      await _flutterTts.setLanguage('id-ID');
      await _flutterTts.setPitch(1.15);
      await _flutterTts.setSpeechRate(0.52);

      _flutterTts.setStartHandler(() {
        if (mounted) setState(() => _isSpeaking = true);
      });
      _flutterTts.setCompletionHandler(() {
        if (mounted) {
          setState(() {
            _isSpeaking = false;
            _isExcited = false;
          });
        }
      });
      _flutterTts.setErrorHandler((_) {
        if (mounted) {
          setState(() {
            _isSpeaking = false;
            _isExcited = false;
          });
        }
      });
    } catch (_) {}
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _usernameController.text = prefs.getString('tiktok_username') ?? '';
        _apiKeyController.text = prefs.getString('gemini_api_key') ?? '';
      });
    } catch (_) {}
  }

  Future<void> _saveSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('tiktok_username', _usernameController.text.trim());
      await prefs.setString('gemini_api_key', _apiKeyController.text.trim());
    } catch (_) {}
  }

  void _toggleConnection() {
    if (_isConnected) {
      _disconnectLive();
    } else {
      _connectLive();
    }
  }

  void _connectLive() {
    final String rawUser = _usernameController.text.trim().replaceAll('@', '');
    if (rawUser.isEmpty) {
      _showSnack('Masukkan atau tempel username TikTok dulu!');
      return;
    }
    _saveSettings();

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(
          'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36')
      ..loadRequest(Uri.parse('https://www.tiktok.com/@$rawUser/live'));

    setState(() {
      _webController = controller;
      _isConnected = true;
      _isExcited = true;
      _processedIds.clear();
      _eventLogs.insert(0, {
        'type': 'SISTEM',
        'user': 'Acik',
        'text': 'Menyambung ke live @$rawUser...',
      });
    });

    _speakText(
        'Halo semuanya! Acik sudah masuk ke live $rawUser nih. Ayo ramaikan obrolannya!');

    _scraperTimer?.cancel();
    _scraperTimer = Timer.periodic(const Duration(milliseconds: 2500), (_) {
      _scrapeTikTokEvents();
    });

    _idleTimer?.cancel();
    _idleTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_autoIdleChat || !_isConnected || _isSpeaking) return;
      if (DateTime.now().difference(_lastInteraction).inSeconds >= 22) {
        _lastInteraction = DateTime.now();
        _triggerAcikResponse(
          eventType: 'IDLE',
          username: 'Penonton',
          content: 'Suasana live lagi sepi nih, pancing penonton biar mau komen.',
        );
      }
    });
  }

  void _disconnectLive() {
    _scraperTimer?.cancel();
    _idleTimer?.cancel();
    _flutterTts.stop();
    setState(() {
      _isConnected = false;
      _isSpeaking = false;
      _isExcited = false;
      _webController = null;
      _eventLogs.insert(0, {
        'type': 'SISTEM',
        'user': 'Acik',
        'text': 'Koneksi live diputuskan.',
      });
    });
  }

  Future<void> _scrapeTikTokEvents() async {
    if (_webController == null || !_isConnected) return;

    const jsCode = '''
      (function() {
        let events = [];
        document.querySelectorAll('[data-e2e="chat-message"]').forEach((el) => {
          let user = el.querySelector('[data-e2e="message-owner-name"]')?.innerText || 'Penonton';
          let text = el.innerText.replace(user, '').trim();
          if (text) events.push({id: 'chat_' + user + '_' + text, type: 'CHAT', user: user, text: text});
        });
        document.querySelectorAll('[data-e2e="enter-message"]').forEach((el) => {
          let user = el.innerText.replace('bergabung', '').replace('joined', '').trim();
          if (user) events.push({id: 'join_' + user, type: 'JOIN', user: user, text: 'baru masuk live'});
        });
        document.querySelectorAll('[data-e2e="gift-message"]').forEach((el) => {
          let raw = el.innerText.trim();
          if (raw) events.push({id: 'gift_' + raw + '_' + Date.now().toString().slice(0, -4), type: 'GIFT', user: 'Sultan', text: raw});
        });
        return JSON.stringify(events.slice(-5));
      })();
    ''';

    try {
      final result = await _webController!.runJavaScriptReturningResult(jsCode);
      String cleaned = result.toString();
      if (cleaned.startsWith('"') && cleaned.endsWith('"')) {
        cleaned = jsonDecode(cleaned).toString();
      }
      final dynamic decoded = jsonDecode(cleaned);
      if (decoded is! List) return;

      for (final rawItem in decoded) {
        if (rawItem is! Map) continue;
        final String id = (rawItem['id'] ?? '').toString();
        if (id.isNotEmpty && !_processedIds.contains(id)) {
          _processedIds.add(id);
          _lastInteraction = DateTime.now();

          final String type = (rawItem['type'] ?? 'CHAT').toString();
          final String user = (rawItem['user'] ?? 'Penonton').toString();
          final String text = (rawItem['text'] ?? '').toString();

          if (!mounted) return;
          setState(() {
            _eventLogs.insert(0, {'type': type, 'user': user, 'text': text});
            if (_eventLogs.length > 50) _eventLogs.removeLast();
            if (type == 'GIFT') _isExcited = true;
          });

          if (!_isSpeaking) {
            await _triggerAcikResponse(
              eventType: type,
              username: user,
              content: text,
            );
          }
          break;
        }
      }
    } catch (_) {}
  }

  Future<void> _triggerAcikResponse({
    required String eventType,
    required String username,
    required String content,
  }) async {
    final String apiKey = _apiKeyController.text.trim();
    String replyText = '';

    if (eventType == 'GIFT' && mounted) {
      setState(() => _isExcited = true);
    }

    if (apiKey.isEmpty) {
      if (eventType == 'GIFT') {
        replyText =
            'Waduh makasih banyak gift-nya kak $username! Semoga rezekinya lancar jaya dan nggak pernah kehabisan kuota!';
      } else if (eventType == 'JOIN') {
        replyText =
            'Halo kak $username, selamat datang! Jangan cuma ngintip doang dong, ayo komen di bawah!';
      } else if (eventType == 'IDLE') {
        replyText =
            'Sepi amat nih kayak dompet tanggal tua. Coba absen dulu yang nonton dari kota mana aja!';
      } else {
        replyText =
            'Kata kak $username: $content. Wah mantap banget tuh, setuju banget Acik!';
      }
    } else {
      replyText = await _askGeminiHost(apiKey, eventType, username, content);
    }

    if (replyText.isNotEmpty) {
      await _speakText(replyText);
    }
  }

  Future<String> _askGeminiHost(
      String apiKey, String eventType, String username, String content) async {
    final url = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=$apiKey');

    String situation = '';
    if (eventType == 'GIFT') {
      situation =
          'Penonton bernama "$username" baru saja mengirim GIFT ($content). Berterima kasihlah dengan sangat heboh, lucu, dan lebay!';
    } else if (eventType == 'JOIN') {
      situation =
          'Penonton baru bernama "$username" baru bergabung ke live. Sambut dia dengan pantun kilat atau candaan ramah supaya betah.';
    } else if (eventType == 'IDLE') {
      situation =
          'Kolom komentar sedang sepi. Lontarkan pertanyaan lucu, tebak-tebakan receh, atau topik obrolan seru untuk memancing penonton berkomentar.';
    } else {
      situation =
          'Penonton bernama "$username" berkomentar: "$content". Bacakan namanya dan balas komentarnya dengan gaya host yang lucu, santai, dan agak konyol.';
    }

    final prompt = '''
Kamu adalah ACIK, seorang host AI live streaming TikTok yang ramah, cerewet, lucu, dan agak konyol.
Tugasmu merespons kejadian di live streaming secara singkat (maksimal 2 kalimat pendek) agar enak didengar saat dibacakan suara.
Jangan pakai emoji atau simbol aneh karena teks ini akan langsung dibacakan oleh mesin suara.
Situasi saat ini: $situation
''';

    try {
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'contents': [
            {
              'parts': [
                {'text': prompt},
              ],
            },
          ],
        }),
      );

      if (response.statusCode == 200) {
        final dynamic data = jsonDecode(response.body);
        final dynamic reply =
            data['candidates']?[0]?['content']?['parts']?[0]?['text'];
        if (reply != null) {
          return reply.toString().replaceAll('*', '').trim();
        }
      }
    } catch (_) {}
    return 'Halo kak $username, makasih sudah mampir di live!';
  }

  Future<void> _speakText(String text) async {
    if (!mounted) return;
    setState(() => _currentSpeech = text);
    try {
      await _flutterTts.stop();
      await _flutterTts.speak(text);
    } catch (_) {}
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _openApiDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Pengaturan Otak AI Acik'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Masukkan Gemini API Key agar Acik bisa merespons komen dengan lucu dan dinamis secara otomatis.',
              style: TextStyle(fontSize: 13, color: Colors.white70),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _apiKeyController,
              decoration: const InputDecoration(
                labelText: 'Gemini API Key',
                border: OutlineInputBorder(),
                hintText: 'AIzaSy...',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              _saveSettings();
              Navigator.pop(ctx);
              _showSnack('Pengaturan disimpan!');
            },
            child:
                const Text('Simpan', style: TextStyle(color: Color(0xFFF97316))),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _scraperTimer?.cancel();
    _idleTimer?.cancel();
    _flutterTts.stop();
    _usernameController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('K25 AI – Acik Auto Host',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'Atur API Key AI',
            onPressed: _openApiDialog,
          ),
        ],
      ),
      body: Stack(
        children: [
          if (_webController != null)
            SizedBox(
              width: 1,
              height: 1,
              child: WebViewWidget(controller: _webController!),
            ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _isConnected ? Colors.greenAccent : Colors.white12,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _usernameController,
                              enabled: !_isConnected,
                              decoration: InputDecoration(
                                hintText: 'Tempel @username TikTok...',
                                filled: true,
                                fillColor: const Color(0xFF0F172A),
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          ElevatedButton(
                            onPressed: _toggleConnection,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _isConnected
                                  ? Colors.redAccent
                                  : const Color(0xFFF97316),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 14),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            child: Text(
                              _isConnected ? 'PUTUSKAN' : 'SAMBUNG',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Pancing obrolan otomatis saat sepi',
                              style:
                                  TextStyle(fontSize: 12, color: Colors.white70)),
                          SizedBox(
                            height: 30,
                            child: Switch(
                              value: _autoIdleChat,
                              activeThumbColor: const Color(0xFFF97316),
                              onChanged: (val) =>
                                  setState(() => _autoIdleChat = val),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF1E293B), Color(0xFF283548)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _isExcited
                          ? Colors.amberAccent
                          : (_isSpeaking
                              ? const Color(0xFFF97316)
                              : Colors.white12),
                      width: _isSpeaking || _isExcited ? 2 : 1,
                    ),
                  ),
                  child: Column(
                    children: [
                      GestureDetector(
                        onTap: () {
                          setState(() => _isExcited = true);
                          _triggerAcikResponse(
                            eventType: 'IDLE',
                            username: 'Penonton',
                            content:
                                'Acik baru saja dicolek penonton, beri reaksi konyol!',
                          );
                        },
                        child: AnimatedAcikMascot(
                          isSpeaking: _isSpeaking,
                          isExcited: _isExcited,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _isExcited
                            ? '🎉 ACIK LAGI HEBOH! 🎉'
                            : (_isSpeaking
                                ? '🗣️ Acik Sedang Ngomong...'
                                : '✨ Ketuk Acik untuk Colek ✨'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: _isExcited
                              ? Colors.amberAccent
                              : const Color(0xFFF97316),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A).withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '"$_currentSpeech"',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 13,
                              fontStyle: FontStyle.italic,
                              color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'AKTIVITAS LIVE (KOMEN, JOIN & GIFT)',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.white70),
                  ),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: _eventLogs.isEmpty
                      ? const Center(
                          child: Text(
                            'Belum ada aktivitas live.\nMulai live di TikTok lalu tekan SAMBUNG.',
                            textAlign: TextAlign.center,
                            style:
                                TextStyle(color: Colors.white38, fontSize: 13),
                          ),
                        )
                      : ListView.builder(
                          itemCount: _eventLogs.length,
                          itemBuilder: (ctx, i) {
                            final log = _eventLogs[i];
                            Color badgeColor = Colors.blueAccent;
                            if (log['type'] == 'GIFT') badgeColor = Colors.amber;
                            if (log['type'] == 'JOIN') {
                              badgeColor = Colors.greenAccent;
                            }
                            if (log['type'] == 'SISTEM') {
                              badgeColor = Colors.grey;
                            }

                            return Card(
                              color: const Color(0xFF1E293B),
                              margin: const EdgeInsets.only(bottom: 6),
                              child: ListTile(
                                dense: true,
                                leading: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: badgeColor.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    log['type']!,
                                    style: TextStyle(
                                        color: badgeColor,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 10),
                                  ),
                                ),
                                title: Text(log['user']!,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13)),
                                subtitle: Text(log['text']!,
                                    style: const TextStyle(fontSize: 12)),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AnimatedAcikMascot extends StatefulWidget {
  final bool isSpeaking;
  final bool isExcited;

  const AnimatedAcikMascot({
    super.key,
    required this.isSpeaking,
    required this.isExcited,
  });

  @override
  State<AnimatedAcikMascot> createState() => _AnimatedAcikMascotState();
}

class _AnimatedAcikMascotState extends State<AnimatedAcikMascot>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  bool _isBlinking = false;
  Timer? _blinkTimer;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();

    _blinkTimer = Timer.periodic(const Duration(milliseconds: 3500), (_) {
      if (!mounted) return;
      setState(() => _isBlinking = true);
      Future.delayed(const Duration(milliseconds: 160), () {
        if (mounted) setState(() => _isBlinking = false);
      });
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _blinkTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final double t = _controller.value * 2 * math.pi;

        final double bounceSpeed =
            widget.isExcited ? 3.0 : (widget.isSpeaking ? 2.0 : 1.0);
        final double bounceHeight =
            widget.isExcited ? 10.0 : (widget.isSpeaking ? 6.0 : 4.0);
        final double offsetY = math.sin(t * bounceSpeed) * bounceHeight;

        final double tiltAngle = widget.isExcited
            ? math.sin(t * 4.0) * 0.18
            : (widget.isSpeaking
                ? math.sin(t * 2.0) * 0.08
                : math.sin(t) * 0.04);

        final double mouthOpen = widget.isSpeaking
            ? (0.3 + 0.7 * ((math.sin(t * 6.0) + 1) / 2))
            : (widget.isExcited ? 0.9 : 0.1);

        final double earWiggle = math.sin(t * bounceSpeed) * 0.15;

        return Transform.translate(
          offset: Offset(0, offsetY),
          child: Transform.rotate(
            angle: tiltAngle,
            child: SizedBox(
              width: 115,
              height: 115,
              child: CustomPaint(
                painter: _AcikCharacterPainter(
                  mouthOpen: mouthOpen,
                  isBlinking: _isBlinking,
                  isExcited: widget.isExcited,
                  earWiggle: earWiggle,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AcikCharacterPainter extends CustomPainter {
  final double mouthOpen;
  final bool isBlinking;
  final bool isExcited;
  final double earWiggle;

  _AcikCharacterPainter({
    required this.mouthOpen,
    required this.isBlinking,
    required this.isExcited,
    required this.earWiggle,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2 + 5);

    final furPaint = Paint()..color = const Color(0xFFD97736);
    final innerEarPaint = Paint()..color = const Color(0xFFFDBA74);
    final muzzlePaint = Paint()..color = const Color(0xFFFEF3C7);
    final darkPaint = Paint()..color = const Color(0xFF1E1B18);
    final blushPaint = Paint()
      ..color = const Color(0xFFFB7185).withValues(alpha: 0.65);

    canvas.save();
    canvas.translate(center.dx - 32, center.dy - 28);
    canvas.rotate(-0.3 + earWiggle);
    canvas.drawCircle(Offset.zero, 16, furPaint);
    canvas.drawCircle(Offset.zero, 9, innerEarPaint);
    canvas.restore();

    canvas.save();
    canvas.translate(center.dx + 32, center.dy - 28);
    canvas.rotate(0.3 - earWiggle);
    canvas.drawCircle(Offset.zero, 16, furPaint);
    canvas.drawCircle(Offset.zero, 9, innerEarPaint);
    canvas.restore();

    final leftHandY = center.dy + 15 + (earWiggle * 35);
    final rightHandY = center.dy + 15 - (earWiggle * 35);
    canvas.drawCircle(Offset(center.dx - 44, leftHandY), 10, furPaint);
    canvas.drawCircle(Offset(center.dx + 44, rightHandY), 10, furPaint);

    canvas.drawOval(
      Rect.fromCenter(center: center, width: 84, height: 76),
      furPaint,
    );

    final tuftPath = Path()
      ..moveTo(center.dx - 8, center.dy - 36)
      ..quadraticBezierTo(
          center.dx, center.dy - 54, center.dx + 6, center.dy - 36)
      ..close();
    canvas.drawPath(tuftPath, furPaint);

    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(center.dx, center.dy + 10), width: 46, height: 34),
      muzzlePaint,
    );

    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(center.dx - 26, center.dy + 6), width: 14, height: 9),
      blushPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(center.dx + 26, center.dy + 6), width: 14, height: 9),
      blushPaint,
    );

    if (isExcited) {
      final happyEyePaint = Paint()
        ..color = const Color(0xFF1E1B18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round;

      final leftArc = Path()
        ..moveTo(center.dx - 24, center.dy - 6)
        ..quadraticBezierTo(
            center.dx - 17, center.dy - 15, center.dx - 10, center.dy - 6);
      final rightArc = Path()
        ..moveTo(center.dx + 10, center.dy - 6)
        ..quadraticBezierTo(
            center.dx + 17, center.dy - 15, center.dx + 24, center.dy - 6);

      canvas.drawPath(leftArc, happyEyePaint);
      canvas.drawPath(rightArc, happyEyePaint);
    } else if (isBlinking) {
      final blinkPaint = Paint()
        ..color = const Color(0xFF1E1B18)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(center.dx - 23, center.dy - 8),
          Offset(center.dx - 11, center.dy - 8), blinkPaint);
      canvas.drawLine(Offset(center.dx + 11, center.dy - 8),
          Offset(center.dx + 23, center.dy - 8), blinkPaint);
    } else {
      canvas.drawCircle(Offset(center.dx - 17, center.dy - 8), 6.5, darkPaint);
      canvas.drawCircle(Offset(center.dx + 17, center.dy - 8), 6.5, darkPaint);
      final shinePaint = Paint()..color = Colors.white;
      canvas.drawCircle(
          Offset(center.dx - 19, center.dy - 10), 2.2, shinePaint);
      canvas.drawCircle(
          Offset(center.dx + 15, center.dy - 10), 2.2, shinePaint);
    }

    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(center.dx, center.dy + 2), width: 11, height: 7),
      darkPaint,
    );

    final mouthPaint = Paint()..color = const Color(0xFF991B1B);
    final tonguePaint = Paint()..color = const Color(0xFFF43F5E);
    final mouthHeight = 4.0 + (mouthOpen * 14.0);
    final mouthRect = Rect.fromCenter(
      center: Offset(center.dx, center.dy + 15),
      width: 18,
      height: mouthHeight,
    );
    canvas.drawOval(mouthRect, mouthPaint);

    if (mouthOpen > 0.4) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(center.dx, center.dy + 17),
          width: 11,
          height: mouthHeight * 0.5,
        ),
        tonguePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AcikCharacterPainter oldDelegate) {
    return oldDelegate.mouthOpen != mouthOpen ||
        oldDelegate.isBlinking != isBlinking ||
        oldDelegate.isExcited != isExcited ||
        oldDelegate.earWiggle != earWiggle;
  }
}
              
