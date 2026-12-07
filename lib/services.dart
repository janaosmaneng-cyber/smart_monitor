import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

class TelemetryReading {
  final DateTime timestamp;
  final double? temperatureC;
  final bool? alarmActive;
  final String? doorState; // 'OPEN' or 'CLOSED'
  final String rawLine;

  TelemetryReading({
    required this.timestamp,
    this.temperatureC,
    this.alarmActive,
    this.doorState,
    required this.rawLine,
  });

  Map<String, dynamic> toJson() => {
        'timestamp': timestamp.toIso8601String(),
        'temperatureC': temperatureC,
        'alarmActive': alarmActive,
        'doorState': doorState,
        'rawLine': rawLine,
      };

  factory TelemetryReading.fromJson(Map<String, dynamic> json) => TelemetryReading(
        timestamp: DateTime.tryParse(json['timestamp'] ?? '') ?? DateTime.now(),
        temperatureC: (json['temperatureC'] as num?)?.toDouble(),
        alarmActive: json['alarmActive'] as bool?,
        doorState: json['doorState'] as String?,
        rawLine: json['rawLine'] as String? ?? '',
      );
}

class AiDiagnosticReport {
  final String riskLevel; // 'NORMAL', 'WARNING', 'CRITICAL'
  final String summary;
  final double predictedTempNextMin;
  final List<String> recommendations;

  AiDiagnosticReport({
    required this.riskLevel,
    required this.summary,
    required this.predictedTempNextMin,
    required this.recommendations,
  });
}

class SmartMonitorController extends ChangeNotifier {
  static const _prefsHistoryKey = 'smart_monitor_history_v1';
  static const _prefsLimitKey = 'smart_monitor_temp_limit_v1';
  static const _prefsApiUrlKey = 'smart_monitor_api_url_v1';
  static const _prefsAuthUserKey = 'smart_monitor_auth_user_v1';

  BluetoothConnection? _connection;
  StreamSubscription<Uint8List>? _inputSub;
  String _rxBuffer = '';

  bool isAuthenticated = false;
  String currentUser = '';
  bool isConnecting = false;
  bool isConnected = false;
  String? connectedDeviceName;
  String? connectedDeviceAddress;
  String systemStatus = 'WAITING FOR SYSTEM:READY';

  double? latestTemperatureC;
  bool alarmActive = false;
  String doorState = 'UNKNOWN';
  double temperatureLimitC = 30.0;
  String cloudApiUrl = '';

  final List<TelemetryReading> history = [];
  final List<BluetoothDevice> pairedDevices = [];

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    currentUser = prefs.getString(_prefsAuthUserKey) ?? '';
    isAuthenticated = currentUser.isNotEmpty;
    temperatureLimitC = prefs.getDouble(_prefsLimitKey) ?? 30.0;
    cloudApiUrl = prefs.getString(_prefsApiUrlKey) ?? '';

    final rawList = prefs.getStringList(_prefsHistoryKey) ?? [];
    history
      ..clear()
      ..addAll(
        rawList.map((item) {
          try {
            return TelemetryReading.fromJson(jsonDecode(item) as Map<String, dynamic>);
          } catch (_) {
            return TelemetryReading(
              timestamp: DateTime.now(),
              rawLine: item,
            );
          }
        }),
      );
    for (final item in history.reversed) {
      if (item.temperatureC != null) {
        latestTemperatureC = item.temperatureC;
        break;
      }
    }
    notifyListeners();
  }

  Future<bool> login(String username, String pinOrPassword) async {
    final cleanUser = username.trim();
    if (cleanUser.isEmpty || pinOrPassword.trim().length < 4) {
      return false;
    }
    currentUser = cleanUser;
    isAuthenticated = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsAuthUserKey, currentUser);
    notifyListeners();
    return true;
  }

  Future<void> logout() async {
    await disconnectBluetooth();
    isAuthenticated = false;
    currentUser = '';
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsAuthUserKey);
    notifyListeners();
  }

  Future<void> updateSettings({required double tempLimitC, required String apiUrl}) async {
    temperatureLimitC = tempLimitC;
    cloudApiUrl = apiUrl.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_prefsLimitKey, temperatureLimitC);
    await prefs.setString(_prefsApiUrlKey, cloudApiUrl);
    notifyListeners();
  }

  Future<void> requestPermissionsAndLoadDevices() async {
    await [
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
      Permission.locationWhenInUse,
    ].request();

    try {
      final bonded = await FlutterBluetoothSerial.instance.getBondedDevices();
      pairedDevices
        ..clear()
        ..addAll(bonded);
    } catch (e) {
      ingestLine('ERR:BLUETOOTH_LIST:${e.toString()}');
    }
    notifyListeners();
  }

  Future<void> connectToDevice(BluetoothDevice device) async {
    if (isConnecting) return;
    isConnecting = true;
    notifyListeners();

    try {
      await disconnectBluetooth();
      final conn = await BluetoothConnection.toAddress(device.address);
      _connection = conn;
      isConnected = true;
      connectedDeviceName = device.name ?? 'HC-05 / Tiva UART';
      connectedDeviceAddress = device.address;

      _inputSub = conn.input?.listen(
        (Uint8List data) {
          _rxBuffer += utf8.decode(data, allowMalformed: true);
          while (_rxBuffer.contains('\n')) {
            final idx = _rxBuffer.indexOf('\n');
            final line = _rxBuffer.substring(0, idx).trim();
            _rxBuffer = _rxBuffer.substring(idx + 1);
            if (line.isNotEmpty) {
              ingestLine(line);
            }
          }
        },
        onDone: () {
          isConnected = false;
          notifyListeners();
        },
        onError: (err) {
          ingestLine('ERR:STREAM:$err');
          isConnected = false;
          notifyListeners();
        },
      );
    } catch (e) {
      ingestLine('ERR:CONNECT:$e');
      isConnected = false;
    } finally {
      isConnecting = false;
      notifyListeners();
    }
  }

  Future<void> disconnectBluetooth() async {
    await _inputSub?.cancel();
    _inputSub = null;
    await _connection?.close();
    _connection = null;
    isConnected = false;
    notifyListeners();
  }

  Future<void> sendCommand(String cmd) async {
    final normalized = cmd.endsWith('\n') ? cmd : '$cmd\n';
    if (_connection != null && isConnected) {
      _connection!.output.add(utf8.encode(normalized));
      await _connection!.output.allSent;
    }
    ingestLine('TX:$cmd');
  }

  /// Parses lines emitted by your C firmware:
  /// - SYSTEM:READY
  /// - TEMP:25.4
  /// - ALARM:1 / ALARM:0
  /// - DOOR:OPEN / DOOR:CLOSED
  void ingestLine(String rawLine) {
    final line = rawLine.trim();
    if (line.isEmpty) return;

    double? parsedTemp;
    bool? parsedAlarm;
    String? parsedDoor;

    if (line == 'SYSTEM:READY') {
      systemStatus = 'SYSTEM:READY (1ms SysTick Active)';
    } else if (line.startsWith('TEMP:')) {
      final valStr = line.substring(5).trim();
      final val = double.tryParse(valStr);
      if (val != null) {
        parsedTemp = val;
        latestTemperatureC = val;
      }
    } else if (line == 'ALARM:1') {
      parsedAlarm = true;
      alarmActive = true;
    } else if (line == 'ALARM:0') {
      parsedAlarm = false;
      alarmActive = false;
    } else if (line == 'DOOR:OPEN') {
      parsedDoor = 'OPEN';
      doorState = 'OPEN';
    } else if (line == 'DOOR:CLOSED') {
      parsedDoor = 'CLOSED';
      doorState = 'CLOSED';
    }

    final reading = TelemetryReading(
      timestamp: DateTime.now(),
      temperatureC: parsedTemp,
      alarmActive: parsedAlarm,
      doorState: parsedDoor,
      rawLine: line,
    );

    history.insert(0, reading);
    if (history.length > 250) {
      history.removeRange(250, history.length);
    }

    _persistHistory();
    if (cloudApiUrl.isNotEmpty) {
      unawaited(_syncToCloudApi(reading));
    }
    notifyListeners();
  }

  Future<void> _persistHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = history.take(100).map((e) => jsonEncode(e.toJson())).toList();
    await prefs.setStringList(_prefsHistoryKey, encoded);
  }

  Future<void> _syncToCloudApi(TelemetryReading reading) async {
    try {
      final uri = Uri.tryParse(cloudApiUrl);
      if (uri == null || (!uri.isScheme('http') && !uri.isScheme('https'))) return;
      await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'device': 'tiva-smart-monitor',
              'operator': currentUser,
              ...reading.toJson(),
            }),
          )
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // Offline / unreachable endpoint should never crash local monitoring
    }
  }

  /// On-device AI heuristic & linear-trend diagnostic engine
  AiDiagnosticReport runAiDiagnostics() {
    final temps = history
        .where((e) => e.temperatureC != null)
        .map((e) => e.temperatureC!)
        .toList()
        .reversed
        .toList();

    final recentDoorEvents = history.where((e) => e.doorState != null).take(15).toList();
    final doorOpenCount = recentDoorEvents.where((e) => e.doorState == 'OPEN').length;

    double currentT = latestTemperatureC ?? 24.0;
    double slopePerSample = 0.0;
    if (temps.length >= 3) {
      final n = math.min(temps.length, 10);
      final slice = temps.sublist(temps.length - n);
      double sumX = 0, sumY = 0, sumXY = 0, sumXX = 0;
      for (int i = 0; i < n; i++) {
        sumX += i;
        sumY += slice[i];
        sumXY += i * slice[i];
        sumXX += i * i;
      }
      final denom = (n * sumXX - sumX * sumX);
      if (denom != 0) {
        slopePerSample = (n * sumXY - sumX * sumY) / denom;
      }
    }

    final predictedNext = currentT + slopePerSample * 5.0;
    final recommendations = <String>[];
    String risk = 'NORMAL';

    if (alarmActive || currentT > temperatureLimitC) {
      risk = 'CRITICAL';
      recommendations.add('Temperature exceeded ${temperatureLimitC.toStringAsFixed(1)}°C limit (PF1 Red LED active).');
      recommendations.add('Verify cooling/actuator output and wait for >=0.5°C hysteresis drop to clear alarm.');
    } else if (predictedNext > temperatureLimitC - 0.5 || slopePerSample > 0.25) {
      risk = 'WARNING';
      recommendations.add('AI trend predicts temperature rising toward ${predictedNext.toStringAsFixed(1)}°C.');
      recommendations.add('Check airflow or thermal load before crossing the alarm threshold.');
    } else {
      recommendations.add('Thermal profile is stable within safe operating bounds.');
    }

    if (doorState == 'OPEN') {
      if (risk == 'NORMAL') risk = 'WARNING';
      recommendations.add('Door is currently OPEN (PF2 Blue LED OFF after 30ms debounce). Close door to stabilize enclosure.');
    }
    if (doorOpenCount >= 5) {
      recommendations.add('Frequent door openings detected ($doorOpenCount recent transitions); check latch/sensor debounce.');
    }

    final summary =
        'Current: ${currentT.toStringAsFixed(1)}°C | AI 5-step forecast: ${predictedNext.toStringAsFixed(1)}°C | Door: $doorState';

    return AiDiagnosticReport(
      riskLevel: risk,
      summary: summary,
      predictedTempNextMin: predictedNext,
      recommendations: recommendations,
    );
  }

  void simulateSampleTelemetry() {
    final demoLines = [
      'SYSTEM:READY',
      'TEMP:27.8',
      'DOOR:CLOSED',
      'TEMP:31.2',
      'ALARM:1',
      'DOOR:OPEN',
    ];
    final nextIdx = history.length % demoLines.length;
    ingestLine(demoLines[nextIdx]);
  }
}