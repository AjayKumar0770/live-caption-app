import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:live_caption_app/main.dart';

void main() {
  // Initialize the test binding and mock path_provider / speech_to_text MethodChannel
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (MethodCall methodCall) async {
        if (methodCall.method == 'getApplicationDocumentsDirectory') {
          return '/mock/application_documents_directory';
        }
        return null;
      },
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/speech_to_text'),
      (MethodCall methodCall) async {
        if (methodCall.method == 'initialize') {
          return true;
        }
        return null;
      },
    );
  });

  group('LiveSpeak Widget Tests', () {
    testWidgets('App dashboard screen renders successfully', (WidgetTester tester) async {
      // Build our app and trigger a frame.
      await tester.pumpWidget(const LiveSpeakApp());

      // Verify that the title is shown in the AppBar
      expect(find.text('LiveSpeak'), findsOneWidget);
      
      // Verify that the initial captioning prompt is displayed
      expect(find.text('Tap the microphone to start captioning'), findsOneWidget);
      
      // Verify that the status bar shows the Ready state
      expect(find.text('Engine: Ready'), findsOneWidget);
      
      // Verify that the microphone button exists
      expect(find.byIcon(Icons.mic), findsOneWidget);
    });
  });
}
