import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:torch_flashlight/torch_flashlight.dart';
import 'package:permission_handler/permission_handler.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await TorchFlashlight.init();
  runApp(const FlutterWebApp());
}

class FlutterWebApp extends StatelessWidget {
  const FlutterWebApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flashlight Family',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF080A10),
        colorScheme: const ColorScheme.dark(
          primary: Colors.white,
          surface: Color(0xFF080A10),
        ),
        useMaterial3: true,
      ),
      home: const WebHomePage(),
    );
  }
}

class WebHomePage extends StatefulWidget {
  const WebHomePage({super.key});

  @override
  State<WebHomePage> createState() => _WebHomePageState();
}

class _WebHomePageState extends State<WebHomePage> {
  late final WebViewController _controller;
  bool _isLoading = true;
  bool _hasError = false;

  Timer? _blinkTimer;
  bool _torchOn = false;

  @override
  void initState() {
    super.initState();
    _initPermissions();
    _initWebView();
  }

  Future<void> _initPermissions() async {
    await Permission.camera.request();
    await Permission.notification.request();
  }

  void _initWebView() {
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF080A10))
      ..addJavaScriptChannel('NativeTorch', onMessageReceived: _onNativeCall)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (!mounted) return;
            setState(() {
              _isLoading = true;
              _hasError = false;
            });
          },
          onPageFinished: (_) {
            if (!mounted) return;
            setState(() => _isLoading = false);
          },
          onWebResourceError: (error) {
            if (!mounted) return;
            setState(() {
              _isLoading = false;
              _hasError = true;
            });
          },
        ),
      )
      ..loadFlutterAsset('assets/index.html');
  }

  Future<void> _onNativeCall(JavaScriptMessage msg) async {
    final parts = msg.message.split(':');
    final cmd = parts[0];
    final arg = parts.length > 1 ? int.tryParse(parts[1]) ?? 400 : 400;

    switch (cmd) {
      case 'on':
        _stopBlink();
        await _enableTorch(true);
        break;
      case 'off':
        _stopBlink();
        await _enableTorch(false);
        break;
      case 'blink':
        _stopBlink();
        await _enableTorch(true);
        _startBlink(arg);
        break;
      case 'blinkstop':
        _stopBlink();
        await _enableTorch(false);
        break;
    }
  }

  Future<void> _enableTorch(bool on) async {
    try {
      if (on) {
        await TorchFlashlight.enableTorchInBackground(
          foregroundServiceTitle: 'Flashlight Family aktif',
          foregroundServiceDescription: 'Senter dikontrol oleh orang tua',
          foregroundServiceNotificationIcon: '@mipmap/ic_launcher',
        );
      } else {
        await TorchFlashlight.disableTorchInBackground();
      }
      _torchOn = on;
    } catch (e) {
      debugPrint('Torch error: $e');
    }
  }

  void _startBlink(int ms) {
    final interval = ms.clamp(120, 2000);
    _blinkTimer = Timer.periodic(Duration(milliseconds: interval), (_) async {
      _torchOn = !_torchOn;
      try {
        if (_torchOn) {
          await TorchFlashlight.enableTorch();
        } else {
          await TorchFlashlight.disableTorch();
        }
      } catch (e) {
        debugPrint('Blink tick error: $e');
      }
    });
  }

  void _stopBlink() {
    _blinkTimer?.cancel();
    _blinkTimer = null;
  }

  @override
  void dispose() {
    _stopBlink();
    TorchFlashlight.disableTorchInBackground();
    super.dispose();
  }

  Future<void> _reload() async {
    setState(() {
      _isLoading = true;
      _hasError = false;
    });
    await _controller.reload();
  }

  Future<void> _handleBack() async {
    if (await _controller.canGoBack()) {
      await _controller.goBack();
    } else {
      await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        body: SafeArea(
          child: Stack(
            children: [
              WebViewWidget(controller: _controller),
              if (_isLoading)
                const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                ),
              if (_hasError)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline,
                          size: 60,
                          color: Colors.white,
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Halaman gagal dimuat',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: _reload,
                          child: const Text('Coba Lagi'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
