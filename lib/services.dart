import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

final AppState app = AppState();

class Reading {
  final DateTime t;
  final double v;
  Reading(this.t, this.v);
}

class LogEvent {
  final DateTime t;
  final String type, text;
  LogEvent(this.t, this.type, this.text);
}

class Insight {
  final String title, body;
  final IconData icon;
  final int level; // 0 info, 1 warning, 2 danger
  Insight(this.title, this.body, this.icon, this.level);
}

// ---------------- Authentication (local, salted SHA-256) ----------------
class Auth {
  late SharedPreferences _p;
  String? user;

  Future<void> init() async {
    _p = await SharedPreferences.getInstance();
    user = _p.getString('session');
  }

  String _hash(String pw, String salt) =>
      sha256.convert(utf8.encode('$salt:$pw')).toString();

  Future<String?> register(String name, String pw) async {
    final u = name.trim().toLowerCase();
    if (u.length < 3) return 'Username must be at least 3 characters';
    if (pw.length < 6) return 'Password must be at least 6 characters';
    if (_p.containsKey('u_$u')) return 'This user already exists';
    final salt = Random.secure().nextInt(1 << 31).toString();
    await _p.setString('u_$u', '$salt:${_hash(pw, salt)}');
    await _p.setString('session', u);
    user = u;
    return null;
  }

  Future<String?> login(String name, String pw) async {
    final u = name.trim().toLowerCase();
    final s = _p.getString('u_$u');
    if (s == null) return 'Unknown user. Create an account first.';
    final parts = s.split(':');
    if (_hash(pw, parts[0]) != parts[1]) return 'Wrong password';
    await _p.setString('session', u);
    user = u;
    return null;
  }

  Future<void> logout() async {
    await _p.remove('session');
    user = null;
  }
}

// ---------------- App state: Bluetooth + DB + AI ----------------
class AppState extends ChangeNotifier {
  final auth = Auth();
  Database? _db;
  SharedPreferences? _prefs;

  double temp = 0;
  bool alarm = false;
  String door = 'UNKNOWN';
  bool connected = false, demo = false;
  String status = 'Disconnected';
  int limit = 30;
  bool a1 = false, a2 = false;
  final List<Reading> readings = [];
  final List<LogEvent> events = [];

  BluetoothConnection? _conn;
  StreamSubscription? _sub;
  Timer? _demoTimer;
  String _buf = '';
  int _tick = 0;

  Future<void> init() async {
    await auth.init();
    _prefs = await SharedPreferences.getInstance();
    limit = _prefs!.getInt('limit') ?? 30;
    _db = await openDatabase(
      p.join(await getDatabasesPath(), 'monitor.db'),
      version: 1,
      onCreate: (db, v) async {
        await db.execute(
            'CREATE TABLE readings(id INTEGER PRIMARY KEY AUTOINCREMENT, ts INTEGER, temp REAL)');
        await db.execute(
            'CREATE TABLE events(id INTEGER PRIMARY KEY AUTOINCREMENT, ts INTEGER, type TEXT, text TEXT)');
      },
    );
    final ev = await _db!.query('events', orderBy: 'ts DESC', limit: 300);
    for (final r in ev) {
      events.add(LogEvent(DateTime.fromMillisecondsSinceEpoch(r['ts'] as int),
          r['type'] as String, r['text'] as String));
    }
    final rd = await _db!.query('readings', orderBy: 'ts DESC', limit: 120);
    for (final r in rd.reversed) {
      readings.add(Reading(DateTime.fromMillisecondsSinceEpoch(r['ts'] as int),
          (r['temp'] as num).toDouble()));
    }
  }

  void _event(String type, String text) {
    final e = LogEvent(DateTime.now(), type, text);
    events.insert(0, e);
    _db?.insert('events',
        {'ts': e.t.millisecondsSinceEpoch, 'type': type, 'text': text});
  }

  // Parses the lines your TM4C sends: TEMP:25.3 / ALARM:1 / DOOR:OPEN / SYSTEM:READY
  void handleLine(String raw) {
    final l = raw.trim();
    if (l.startsWith('TEMP:')) {
      final v = double.tryParse(l.substring(5));
      if (v != null) {
        temp = v;
        final r = Reading(DateTime.now(), v);
        readings.add(r);
        if (readings.length > 300) readings.removeAt(0);
        _db?.insert(
            'readings', {'ts': r.t.millisecondsSinceEpoch, 'temp': v});
      }
    } else if (l.startsWith('ALARM:')) {
      final on = l.endsWith('1');
      if (on != alarm) {
        alarm = on;
        _event('ALARM', on ? 'Temperature above limit (${temp.toStringAsFixed(1)} °C)' : 'Temperature back to normal');
      }
    } else if (l.startsWith('DOOR:')) {
      final d = l.substring(5);
      if (d != door) {
        door = d;
        _event('DOOR', d == 'OPEN' ? 'Door opened' : 'Door closed');
      }
    } else if (l.startsWith('SYSTEM:')) {
      _event('SYSTEM', 'Device ready');
    }
    notifyListeners();
  }

  // ----- Bluetooth Classic (HC-05 / HC-06 on UART1) -----
  Future<List<BluetoothDevice>> bondedDevices() async {
    await FlutterBluetoothSerial.instance.requestEnable();
    return FlutterBluetoothSerial.instance.getBondedDevices();
  }

  Future<void> connect(BluetoothDevice d) async {
    stopDemo();
    status = 'Connecting...';
    notifyListeners();
    try {
      _conn = await BluetoothConnection.toAddress(d.address);
      connected = true;
      status = 'Connected to ${d.name ?? d.address}';
      _sub = _conn!.input!.listen((Uint8List data) {
        _buf += utf8.decode(data, allowMalformed: true);
        int i;
        while ((i = _buf.indexOf('\n')) >= 0) {
          handleLine(_buf.substring(0, i));
          _buf = _buf.substring(i + 1);
        }
      }, onDone: () {
        connected = false;
        status = 'Disconnected';
        notifyListeners();
      });
      send('LIMIT:$limit');
    } catch (e) {
      connected = false;
      status = 'Connection failed';
    }
    notifyListeners();
  }

  Future<void> send(String cmd) async {
    if (!connected || _conn == null) return;
    _conn!.output.add(Uint8List.fromList(utf8.encode('$cmd\n')));
    await _conn!.output.allSent;
  }

  Future<void> disconnect() async {
    await _sub?.cancel();
    await _conn?.finish();
    _conn = null;
    connected = false;
    status = 'Disconnected';
    notifyListeners();
  }

  // ----- Demo mode (simulates the board so you can test without hardware) -----
  void startDemo() {
    disconnect();
    demo = true;
    status = 'Demo mode';
    final rnd = Random();
    _demoTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _tick++;
      final t = 26 + 7 * sin(_tick / 25) + rnd.nextDouble() * 0.6;
      handleLine('TEMP:${t.toStringAsFixed(1)}');
      final lim = limit.toDouble();
      if (t > lim && !alarm) handleLine('ALARM:1');
      if (t + 0.5 <= lim && alarm) handleLine('ALARM:0');
      if (_tick % 15 == 0) handleLine(door == 'OPEN' ? 'DOOR:CLOSED' : 'DOOR:OPEN');
    });
    notifyListeners();
  }

  void stopDemo() {
    _demoTimer?.cancel();
    _demoTimer = null;
    if (demo) status = 'Disconnected';
    demo = false;
    notifyListeners();
  }

  Future<void> setLimit(int v) async {
    limit = v;
    await _prefs?.setInt('limit', v);
    send('LIMIT:$v');
    notifyListeners();
  }

  void setAppliance(int n, bool on) {
    if (n == 1) a1 = on; else a2 = on;
    send('APP$n:${on ? 1 : 0}');
    notifyListeners();
  }

  Future<void> clearHistory() async {
    events.clear();
    readings.clear();
    await _db?.delete('events');
    await _db?.delete('readings');
    notifyListeners();
  }

  // ----- On-device AI: trend regression, time-to-alarm prediction, anomaly checks -----
  List<Insight> insights() {
    if (readings.length < 10) {
      return [
        Insight('Collecting data',
            'At least 10 readings are needed (about 10 seconds). Connect the device or enable demo mode.',
            Icons.hourglass_top, 0)
      ];
    }
    final out = <Insight>[];
    final r = readings.length > 60 ? readings.sublist(readings.length - 60) : readings;
    final n = r.length;
    final ys = r.map((e) => e.v).toList();
    final mx = (n - 1) / 2;
    final my = ys.reduce((a, b) => a + b) / n;
    double num = 0, den = 0, sq = 0;
    for (var i = 0; i < n; i++) {
      num += (i - mx) * (ys[i] - my);
      den += (i - mx) * (i - mx);
      sq += (ys[i] - my) * (ys[i] - my);
    }
    final slopeMin = den == 0 ? 0.0 : (num / den) * 60; // °C per minute (1 sample ≈ 1 s)
    final sd = sqrt(sq / n);

    if (slopeMin.abs() < 0.2) {
      out.add(Insight('Stable temperature',
          'Average ${my.toStringAsFixed(1)} °C, almost no change over the last minute.',
          Icons.thermostat, 0));
    } else {
      out.add(Insight(slopeMin > 0 ? 'Temperature rising' : 'Temperature falling',
          'Changing about ${slopeMin.abs().toStringAsFixed(1)} °C per minute.',
          slopeMin > 0 ? Icons.trending_up : Icons.trending_down, 0));
    }
    if (slopeMin > 0.2 && temp < limit) {
      final mins = (limit - temp) / slopeMin;
      out.add(Insight('Alarm prediction',
          'At this rate the ${limit} °C limit is reached in about ${mins.toStringAsFixed(1)} minutes.',
          Icons.timer, mins < 5 ? 2 : 1));
    }
    if (n >= 2 && (ys.last - ys[n - 2]).abs() > 3) {
      out.add(Insight('Sudden jump',
          'The last reading changed by more than 3 °C in one second. Check the sensor wiring.',
          Icons.bolt, 1));
    }
    if (sd > 3) {
      out.add(Insight('Unstable readings',
          'High variation (σ = ${sd.toStringAsFixed(1)} °C). The sensor may be noisy or the environment is changing fast.',
          Icons.ssid_chart, 1));
    }
    if (door == 'OPEN') {
      final last = events.where((e) => e.type == 'DOOR').firstOrNull;
      if (last != null && DateTime.now().difference(last.t).inSeconds > 120) {
        out.add(Insight('Door left open',
            'Open for ${DateTime.now().difference(last.t).inMinutes} minutes. This can cause temperature loss.',
            Icons.meeting_room, 2));
      }
    }
    final since = DateTime.now().subtract(const Duration(hours: 24));
    final alarms = events.where((e) => e.type == 'ALARM' && e.text.startsWith('Temperature above') && e.t.isAfter(since)).length;
    out.add(Insight('Last 24 hours',
        '$alarms alarm(s) recorded. Highest recent reading: ${ys.reduce(max).toStringAsFixed(1)} °C.',
        Icons.insights, alarms > 3 ? 1 : 0));
    return out;
  }
}
