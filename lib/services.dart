import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One saved door event, stamped with the phone's clock.
class DoorEvent {
  final DateTime time;
  final bool opened;
  DoorEvent({required this.time, required this.opened});

  Map<String, dynamic> toJson() => {'t': time.toIso8601String(), 'o': opened};

  factory DoorEvent.fromJson(Map<String, dynamic> j) => DoorEvent(
        time: DateTime.tryParse(j['t'] ?? '') ?? DateTime.now(),
        opened: j['o'] == true,
      );
}

class SmartHomeController extends ChangeNotifier {
  static const _prefsLimitKey = 'smart_home_temp_limit_v2';
  static const _prefsDoorLogKey = 'smart_home_door_log_v2';

  BluetoothConnection? _connection;
  StreamSubscription<Uint8List>? _inputSub;
  String _rxBuffer = '';

  // Connection
  bool isConnecting = false;
  bool isConnected = false;
  String? connectedDeviceName;
  String? connectedDeviceAddress;
  final List<BluetoothDevice> pairedDevices = [];

  // Live state
  // LM35 works from -55 to +150 C. Anything outside that is a wiring or
  // ADC fault (e.g. a floating pin reads full scale = 330.0), not a temperature.
  static const double minValidC = -55;
  static const double maxValidC = 150;

  double? temperatureC; // last VALID reading
  double? invalidReading; // last out-of-range value, for the error message
  bool sensorError = false;
  DateTime? temperatureTime;
  bool alarmActive = false;
  int temperatureLimit = 30;
  bool lampOn = false;
  bool plugOn = false;
  String doorState = 'UNKNOWN'; // OPEN / CLOSED / UNKNOWN

  final List<DoorEvent> doorLog = []; // newest first

  /// True when the alert banner should show. Ignored while the sensor is faulty.
  bool get overLimit =>
      !sensorError &&
      (alarmActive || (temperatureC != null && temperatureC! > temperatureLimit));

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    temperatureLimit = prefs.getInt(_prefsLimitKey) ?? 30;
    final raw = prefs.getStringList(_prefsDoorLogKey) ?? [];
    for (final s in raw) {
      try {
        doorLog.add(DoorEvent.fromJson(jsonDecode(s) as Map<String, dynamic>));
      } catch (_) {}
    }
    if (doorLog.isNotEmpty) {
      doorState = doorLog.first.opened ? 'OPEN' : 'CLOSED';
    }
    notifyListeners();
  }

  // ---------------- Bluetooth ----------------

  Future<void> loadPairedDevices() async {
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
    } catch (_) {}
    notifyListeners();
  }

  /// Returns null on success, or an error message.
  Future<String?> connectToDevice(BluetoothDevice device) async {
    if (isConnecting) return null;
    isConnecting = true;
    notifyListeners();
    try {
      await disconnectBluetooth();
      final conn = await BluetoothConnection.toAddress(device.address);
      _connection = conn;
      isConnected = true;
      connectedDeviceName = device.name ?? 'HC-05';
      connectedDeviceAddress = device.address;

      _inputSub = conn.input?.listen(
        (Uint8List data) {
          _rxBuffer += utf8.decode(data, allowMalformed: true);
          while (_rxBuffer.contains('\n')) {
            final idx = _rxBuffer.indexOf('\n');
            final line = _rxBuffer.substring(0, idx).trim();
            _rxBuffer = _rxBuffer.substring(idx + 1);
            if (line.isNotEmpty) ingestLine(line);
          }
        },
        onDone: () {
          isConnected = false;
          notifyListeners();
        },
        onError: (_) {
          isConnected = false;
          notifyListeners();
        },
      );

      // Sync lamp / plug / door with the board's real state.
      await sendCommand('STATUS?');
      return null;
    } catch (e) {
      isConnected = false;
      return 'Could not connect to ${device.name ?? device.address}';
    } finally {
      isConnecting = false;
      notifyListeners();
    }
  }

  Future<void> disconnectBluetooth() async {
    await _inputSub?.cancel();
    _inputSub = null;
    try {
      await _connection?.close();
    } catch (_) {}
    _connection = null;
    isConnected = false;
    notifyListeners();
  }

  Future<void> sendCommand(String cmd) async {
    if (_connection == null || !isConnected) return;
    _connection!.output.add(utf8.encode('$cmd\n'));
    await _connection!.output.allSent;
  }

  // ---------------- Controls ----------------

  Future<void> setLamp(bool on) async {
    lampOn = on; // optimistic; ACK:LAMP:x confirms
    notifyListeners();
    await sendCommand(on ? 'LAMP:1' : 'LAMP:0');
  }

  Future<void> setPlug(bool on) async {
    plugOn = on;
    notifyListeners();
    await sendCommand(on ? 'PLUG:1' : 'PLUG:0');
  }

  Future<void> setLimit(int value) async {
    temperatureLimit = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefsLimitKey, value);
    notifyListeners();
    await sendCommand('LIMIT:$value');
  }

  Future<void> clearDoorLog() async {
    doorLog.clear();
    await _persistDoorLog();
    notifyListeners();
  }

  // ---------------- Incoming protocol ----------------

  void ingestLine(String rawLine) {
    var line = rawLine.trim();
    if (line.isEmpty) return;

    // ACK:LAMP:1 and the STATUS? reply LAMP:1 carry the same information.
    if (line.startsWith('ACK:')) line = line.substring(4);

    if (line.startsWith('TEMP:')) {
      final v = double.tryParse(line.substring(5).trim());
      if (v != null) {
        temperatureTime = DateTime.now();
        if (v >= minValidC && v <= maxValidC) {
          temperatureC = v;
          invalidReading = null;
          sensorError = false;
        } else {
          temperatureC = null;
          invalidReading = v;
          sensorError = true;
        }
      }
    } else if (line == 'ALARM:1') {
      alarmActive = true;
    } else if (line == 'ALARM:0') {
      alarmActive = false;
    } else if (line == 'LAMP:1' || line == 'LAMP:0') {
      lampOn = line.endsWith('1');
    } else if (line == 'PLUG:1' || line == 'PLUG:0') {
      plugOn = line.endsWith('1');
    } else if (line.startsWith('LIMIT:')) {
      final v = int.tryParse(line.substring(6).trim());
      if (v != null) {
        temperatureLimit = v;
        SharedPreferences.getInstance().then((p) => p.setInt(_prefsLimitKey, v));
      }
    } else if (line == 'DOOR:OPEN' || line == 'DOOR:CLOSED') {
      final opened = line == 'DOOR:OPEN';
      final newState = opened ? 'OPEN' : 'CLOSED';
      // Log only real changes, so the STATUS? reply does not add duplicates.
      if (newState != doorState) {
        doorState = newState;
        doorLog.insert(0, DoorEvent(time: DateTime.now(), opened: opened));
        if (doorLog.length > 500) doorLog.removeRange(500, doorLog.length);
        _persistDoorLog();
      }
    }
    notifyListeners();
  }

  Future<void> _persistDoorLog() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _prefsDoorLogKey,
      doorLog.map((e) => jsonEncode(e.toJson())).toList(),
    );
  }
}
