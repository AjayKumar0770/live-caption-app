import 'dart:async';
import 'package:flutter/material.dart';
import 'package:live_caption_app/database/db_helper.dart';
import 'package:live_caption_app/services/speech_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const LiveSpeakApp());
}

class LiveSpeakApp extends StatelessWidget {
  const LiveSpeakApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LiveSpeak',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0F121D),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF0DCDA4), // Teal
          secondary: Color(0xFF3A86FF), // Neon Blue
          surface: Color(0xFF181D2E), // Card Dark Blue
          background: const Color(0xFF0F121D),
        ),
        fontFamily: 'Roboto',
      ),
      home: const DashboardScreen(),
    );
  }
}

/// The main application dashboard where captioning occurs.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with SingleTickerProviderStateMixin {
  final SpeechService _speechService = SpeechService();
  
  final ScrollController _scrollController = ScrollController();

  // Active transcription state
  final List<String> _transcriptSegments = [];
  String _currentWords = '';
  String _status = 'Ready';
  bool _isProcessing = false;
  bool _isListening = false;
  
  // Animation controller for pulsing record button
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.25).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // Request permissions proactively on start
    _initSpeechService();
  }

  Future<void> _initSpeechService() async {
    await _speechService.initialize(
      onStatus: _handleStatus,
      onError: _handleError,
    );
  }

  void _handleStatus(String status) {
    if (!mounted) return;
    setState(() {
      if (status == 'listening') {
        _status = 'Listening...';
        _isListening = true;
        if (!_pulseController.isAnimating) {
          _pulseController.repeat(reverse: true);
        }
      } else if (status == 'notListening') {
        _status = 'Stopping...';
        _isListening = false;
      } else if (status == 'done') {
        _status = 'Ready';
        _isListening = false;
        _pulseController.stop();
        _pulseController.reset();
        if (_currentWords.isNotEmpty) {
          _transcriptSegments.add(_currentWords);
          _currentWords = '';
        }
        _saveSession();
      } else {
        _status = status;
      }
    });
  }

  void _handleError(String error) {
    if (!mounted) return;
    setState(() {
      _status = 'Ready';
      _isListening = false;
      _pulseController.stop();
      _pulseController.reset();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Speech Recognition Error: $error')),
    );
  }

  Future<void> _saveSession() async {
    if (_transcriptSegments.isNotEmpty) {
      final String fullText = _transcriptSegments.join(' ');
      final String title = "Live Session - ${DateTime.now().toLocal().toString().split('.')[0].substring(5, 16)}";
      await DatabaseHelper.insertSession(title, fullText);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Session saved to local database'),
          backgroundColor: Color(0xFF0DCDA4),
        ),
      );
    }
  }

  /// Toggle start/stop audio recording and transcription pipeline.
  Future<void> _toggleCaptioning() async {
    if (_isListening) {
      // STOP recording
      setState(() {
        _status = 'Stopping...';
      });
      _pulseController.stop();
      _pulseController.reset();
      await _speechService.stopListening();
    } else {
      // START recording
      final hasPermission = await _speechService.initialize(
        onStatus: _handleStatus,
        onError: _handleError,
      );
      if (!mounted) return;
      if (!hasPermission) {
        showDialog(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Permission Required'),
            content: const Text('Microphone and Speech Recognition permissions are required for LiveSpeak to transcribe event audio.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              )
            ],
          ),
        );
        return;
      }

      setState(() {
        _transcriptSegments.clear();
        _currentWords = '';
        _status = 'Initializing...';
        _isListening = true;
        _isProcessing = false;
      });

      _pulseController.repeat(reverse: true);

      try {
        await _speechService.startListening(
          onResult: (text, isFinal) {
            if (!mounted) return;
            setState(() {
              _currentWords = text;
              _isProcessing = !isFinal;
              
              if (isFinal && text.isNotEmpty) {
                _transcriptSegments.add(text);
                _currentWords = '';
              }
            });
            Timer(const Duration(milliseconds: 100), _scrollToBottom);
          },
          onError: (e) {
            _handleError(e);
          },
        );
      } catch (e) {
        _pulseController.stop();
        _pulseController.reset();
        setState(() {
          _status = 'Ready';
          _isListening = false;
          _isProcessing = false;
        });
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to start speech recognition: $e')),
        );
      }
    }
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    }
  }

  /// Open SQLite History Panel
  void _showHistoryPanel() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF151928),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const HistoryBottomSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isRecording = _isListening;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.hearing, color: Color(0xFF0DCDA4)),
            SizedBox(width: 8),
            Text(
              'LiveSpeak',
              style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.5),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF0F121D),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.history, size: 28),
            tooltip: 'Session History',
            onPressed: _showHistoryPanel,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // Top Status bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            decoration: BoxDecoration(
              color: const Color(0xFF181D2E),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF222B45)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: isRecording 
                              ? (_isProcessing ? Colors.orange : Colors.red)
                              : Colors.green,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Engine: $_status',
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Lightweight STT',
                  style: TextStyle(color: Colors.grey, fontSize: 12),
                ),
              ],
            ),
          ),

          // Scrollable Caption Text Board
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF181D2E),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.2),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  )
                ],
              ),
              child: _transcriptSegments.isEmpty && _currentWords.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.mic_none,
                            size: 60,
                            color: Colors.grey.withOpacity(0.4),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            isRecording 
                                ? 'Listening for speech...' 
                                : 'Tap the microphone to start captioning',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 16,
                              color: Colors.grey.withOpacity(0.8),
                            ),
                          ),
                        ],
                      ),
                    )
                  : Scrollbar(
                      controller: _scrollController,
                      child: ListView.builder(
                        controller: _scrollController,
                        physics: const BouncingScrollPhysics(),
                        itemCount: _transcriptSegments.length + (_currentWords.isNotEmpty ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index < _transcriptSegments.length) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8.0),
                              child: Text(
                                _transcriptSegments[index],
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w500,
                                  height: 1.4,
                                  color: Colors.white,
                                ),
                              ),
                            );
                          } else {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8.0),
                              child: Text(
                                _currentWords,
                                style: TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w500,
                                  height: 1.4,
                                  color: const Color(0xFF0DCDA4).withOpacity(0.85),
                                ),
                              ),
                            );
                          }
                        },
                      ),
                    ),
            ),
          ),

          // Bottom Control Deck
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40.0),
            child: Column(
              children: [
                GestureDetector(
                  onTap: _toggleCaptioning,
                  child: ScaleTransition(
                    scale: isRecording ? _pulseAnimation : const AlwaysStoppedAnimation(1.0),
                    child: Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: isRecording
                              ? [const Color(0xFFFF4D6D), const Color(0xFFFF0A54)]
                              : [const Color(0xFF0DCDA4), const Color(0xFF05B98A)],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: (isRecording ? const Color(0xFFFF0A54) : const Color(0xFF0DCDA4)).withOpacity(0.4),
                            blurRadius: 20,
                            spreadRadius: 2,
                            offset: const Offset(0, 4),
                          )
                        ],
                      ),
                      child: Icon(
                        isRecording ? Icons.stop : Icons.mic,
                        size: 38,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  isRecording ? 'TAP TO STOP & SAVE' : 'TAP TO START CAPTIONING',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.5,
                    color: isRecording ? const Color(0xFFFF4D6D) : const Color(0xFF0DCDA4),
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

/// History bottom panel listing saved sessions.
class HistoryBottomSheet extends StatefulWidget {
  const HistoryBottomSheet({super.key});

  @override
  State<HistoryBottomSheet> createState() => _HistoryBottomSheetState();
}

class _HistoryBottomSheetState extends State<HistoryBottomSheet> {
  List<Map<String, dynamic>> _sessions = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  Future<void> _loadSessions() async {
    final list = await DatabaseHelper.getAllSessions();
    setState(() {
      _sessions = list;
      _isLoading = false;
    });
  }

  Future<void> _deleteSession(int id) async {
    await DatabaseHelper.deleteSession(id);
    _loadSessions();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Session deleted')),
    );
  }

  void _viewSessionDetails(Map<String, dynamic> session) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(session[DatabaseHelper.colTitle]),
        backgroundColor: const Color(0xFF181D2E),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Text(
              session[DatabaseHelper.colText],
              style: const TextStyle(fontSize: 18, height: 1.4, color: Colors.white),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close', style: TextStyle(color: Color(0xFF0DCDA4))),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Transcription History',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              )
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFF0DCDA4)))
                : _sessions.isEmpty
                    ? const Center(
                        child: Text(
                          'No saved transcripts yet.',
                          style: TextStyle(color: Colors.grey),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _sessions.length,
                        physics: const BouncingScrollPhysics(),
                        itemBuilder: (context, index) {
                          final session = _sessions[index];
                          final int sessionId = session[DatabaseHelper.colId];
                          final String title = session[DatabaseHelper.colTitle];
                          final String text = session[DatabaseHelper.colText];
                          final String dateStr = session[DatabaseHelper.colCreatedAt].toString().substring(0, 10);

                          return Card(
                            color: const Color(0xFF1F263E),
                            margin: const EdgeInsets.symmetric(vertical: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              title: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    title,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                  ),
                                  Text(
                                    dateStr,
                                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                                  ),
                                ],
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 6.0),
                                child: Text(
                                  text,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                                ),
                              ),
                              onTap: () => _viewSessionDetails(session),
                              trailing: IconButton(
                                icon: const Icon(Icons.delete_outline, color: Color(0xFFFF4D6D)),
                                onPressed: () => _deleteSession(sessionId),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
