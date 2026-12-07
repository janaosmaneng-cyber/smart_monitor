import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';

import 'services.dart';

// ======================= LOGIN / REGISTER =======================
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _u = TextEditingController(), _p = TextEditingController();
  bool _register = false, _busy = false, _hide = true;
  String? _err;

  Future<void> _submit() async {
    setState(() => _busy = true);
    final e = _register
        ? await app.auth.register(_u.text, _p.text)
        : await app.auth.login(_u.text, _p.text);
    if (!mounted) return;
    if (e == null) {
      Navigator.pushReplacementNamed(context, '/home');
    } else {
      setState(() {
        _err = e;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutBack,
              builder: (_, v, child) => Opacity(
                  opacity: v.clamp(0, 1),
                  child: Transform.scale(scale: 0.8 + 0.2 * v, child: child)),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.thermostat_auto, size: 72, color: cs.primary),
                const SizedBox(height: 8),
                Text('Smart Monitor',
                    style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 4),
                const Text('Temperature • Door • Alarm'),
                const SizedBox(height: 28),
                TextField(
                    controller: _u,
                    decoration: const InputDecoration(
                        labelText: 'Username',
                        prefixIcon: Icon(Icons.person),
                        border: OutlineInputBorder())),
                const SizedBox(height: 14),
                TextField(
                    controller: _p,
                    obscureText: _hide,
                    decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock),
                        suffixIcon: IconButton(
                            icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
                            onPressed: () => setState(() => _hide = !_hide)),
                        border: const OutlineInputBorder())),
                AnimatedSize(
                  duration: const Duration(milliseconds: 250),
                  child: _err == null
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(_err!, style: TextStyle(color: cs.error))),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            child: Text(_register ? 'Create account' : 'Sign in', key: ValueKey(_register))),
                  ),
                ),
                TextButton(
                    onPressed: () => setState(() {
                          _register = !_register;
                          _err = null;
                        }),
                    child: Text(_register ? 'I already have an account' : 'Create a new account')),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

// ======================= HOME SHELL (responsive nav) =======================
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _i = 0;
  static const _tabs = [DashboardTab(), HistoryTab(), AiTab(), SettingsTab()];
  static const _dest = [
    (Icons.dashboard, 'Dashboard'),
    (Icons.history, 'History'),
    (Icons.psychology, 'AI'),
    (Icons.settings, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 700;
      final body = AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: KeyedSubtree(key: ValueKey(_i), child: _tabs[_i]));
      return Scaffold(
        appBar: AppBar(
          title: Text(_dest[_i].$2),
          actions: [
            ListenableBuilder(
              listenable: app,
              builder: (_, __) => Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Chip(
                  avatar: Icon(Icons.circle, size: 12, color: (app.connected || app.demo) ? Colors.green : Colors.grey),
                  label: Text(app.status),
                ),
              ),
            ),
          ],
        ),
        body: wide
            ? Row(children: [
                NavigationRail(
                  selectedIndex: _i,
                  onDestinationSelected: (v) => setState(() => _i = v),
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (final d in _dest)
                      NavigationRailDestination(icon: Icon(d.$1), label: Text(d.$2))
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ])
            : body,
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: _i,
                onDestinationSelected: (v) => setState(() => _i = v),
                destinations: [
                  for (final d in _dest)
                    NavigationDestination(icon: Icon(d.$1), label: d.$2)
                ],
              ),
      );
    });
  }
}

// ======================= DASHBOARD =======================
class DashboardTab extends StatelessWidget {
  const DashboardTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        return LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth;
          final cardW = w >= 700 ? (w - 48) / 2 : w - 32;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Wrap(spacing: 16, runSpacing: 16, children: [
              SizedBox(width: cardW, child: _tempCard(context)),
              SizedBox(width: cardW, child: Column(children: [
                _AlarmCard(alarm: app.alarm),
                const SizedBox(height: 16),
                _doorCard(context),
              ])),
              SizedBox(width: w >= 700 ? w - 32 : cardW, child: _chartCard(context)),
            ]),
          );
        });
      },
    );
  }

  Widget _tempCard(BuildContext context) {
    final hot = app.alarm;
    final color = hot ? Colors.red : Theme.of(context).colorScheme.primary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          const Text('Temperature'),
          const SizedBox(height: 12),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: (app.temp / 60).clamp(0.0, 1.0)),
            duration: const Duration(milliseconds: 600),
            builder: (_, v, __) => SizedBox(
              width: 170,
              height: 170,
              child: Stack(alignment: Alignment.center, children: [
                SizedBox(
                    width: 170,
                    height: 170,
                    child: CircularProgressIndicator(
                        value: v, strokeWidth: 12, color: color, backgroundColor: color.withOpacity(0.15))),
                Text('${app.temp.toStringAsFixed(1)}°C',
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(color: color, fontWeight: FontWeight.bold)),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          Text('Limit: ${app.limit} °C'),
        ]),
      ),
    );
  }

  Widget _doorCard(BuildContext context) {
    final open = app.door == 'OPEN';
    final unknown = app.door == 'UNKNOWN';
    return Card(
      child: ListTile(
        leading: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: Icon(open ? Icons.meeting_room : Icons.door_front_door,
              key: ValueKey(app.door), size: 36, color: open ? Colors.orange : Colors.teal),
        ),
        title: const Text('Door'),
        subtitle: Text(unknown ? 'Waiting for data' : (open ? 'OPEN' : 'CLOSED')),
      ),
    );
  }

  Widget _chartCard(BuildContext context) {
    final r = app.readings.length > 60 ? app.readings.sublist(app.readings.length - 60) : app.readings;
    final spots = [for (var i = 0; i < r.length; i++) FlSpot(i.toDouble(), r[i].v)];
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Last 60 readings'),
          const SizedBox(height: 12),
          SizedBox(
            height: 200,
            child: spots.length < 2
                ? const Center(child: Text('No data yet'))
                : LineChart(LineChartData(
                    minY: 0,
                    maxY: 60,
                    gridData: const FlGridData(show: true),
                    titlesData: const FlTitlesData(
                      topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    ),
                    extraLinesData: ExtraLinesData(horizontalLines: [
                      HorizontalLine(y: app.limit.toDouble(), color: Colors.red, strokeWidth: 1, dashArray: [6, 4]),
                    ]),
                    lineBarsData: [
                      LineChartBarData(
                        spots: spots,
                        isCurved: true,
                        barWidth: 3,
                        dotData: const FlDotData(show: false),
                        belowBarData: BarAreaData(show: true, color: Colors.teal.withOpacity(0.15)),
                      ),
                    ],
                  )),
          ),
        ]),
      ),
    );
  }
}

class _AlarmCard extends StatefulWidget {
  final bool alarm;
  const _AlarmCard({required this.alarm});
  @override
  State<_AlarmCard> createState() => _AlarmCardState();
}

class _AlarmCardState extends State<_AlarmCard> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final on = widget.alarm;
        return Card(
          color: on ? Color.lerp(Colors.red.shade100, Colors.red.shade300, _c.value) : null,
          child: ListTile(
            leading: Icon(on ? Icons.warning_amber_rounded : Icons.check_circle,
                size: 36 + (on ? 4 * _c.value : 0), color: on ? Colors.red.shade900 : Colors.green),
            title: const Text('Alarm', style: TextStyle(color: null)),
            subtitle: Text(on ? 'HIGH TEMPERATURE' : 'Normal'),
          ),
        );
      },
    );
  }
}

// ======================= HISTORY =======================
class HistoryTab extends StatelessWidget {
  const HistoryTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        if (app.events.isEmpty) return const Center(child: Text('No events yet'));
        return Column(children: [
          Expanded(
            child: ListView.separated(
              itemCount: app.events.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final e = app.events[i];
                final icon = switch (e.type) {
                  'ALARM' => Icons.warning_amber,
                  'DOOR' => Icons.door_front_door,
                  _ => Icons.power_settings_new,
                };
                return ListTile(
                  leading: Icon(icon, color: e.type == 'ALARM' ? Colors.red : null),
                  title: Text(e.text),
                  subtitle: Text(DateFormat('dd MMM yyyy  HH:mm:ss').format(e.t)),
                );
              },
            ),
          ),
          TextButton.icon(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: const Text('Clear all history?'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                      FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Clear')),
                    ],
                  ),
                );
                if (ok == true) app.clearHistory();
              },
              icon: const Icon(Icons.delete_outline),
              label: const Text('Clear history')),
        ]);
      },
    );
  }
}

// ======================= AI INSIGHTS =======================
class AiTab extends StatelessWidget {
  const AiTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final list = app.insights();
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: list.length,
          itemBuilder: (_, i) {
            final x = list[i];
            final col = [Colors.teal, Colors.orange, Colors.red][x.level];
            return TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Duration(milliseconds: 300 + i * 120),
              builder: (_, v, child) =>
                  Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 20 * (1 - v)), child: child)),
              child: Card(
                child: ListTile(
                  leading: CircleAvatar(backgroundColor: col.withOpacity(0.15), child: Icon(x.icon, color: col)),
                  title: Text(x.title),
                  subtitle: Text(x.body),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

// ======================= SETTINGS =======================
class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key});

  Future<void> _pickDevice(BuildContext context) async {
    final res = await [Permission.bluetoothConnect, Permission.bluetoothScan, Permission.location].request();
    if (res[Permission.bluetoothConnect]?.isDenied == true) return;
    final devices = await app.bondedDevices();
    if (!context.mounted) return;
    await showModalBottomSheet(
      context: context,
      builder: (_) => ListView(
        children: [
          const ListTile(
              title: Text('Paired devices'),
              subtitle: Text('Pair your HC-05/HC-06 in phone Bluetooth settings first (PIN 1234 or 0000)')),
          if (devices.isEmpty) const ListTile(title: Text('No paired devices found')),
          for (final BluetoothDevice d in devices)
            ListTile(
              leading: const Icon(Icons.bluetooth),
              title: Text(d.name ?? 'Unknown'),
              subtitle: Text(d.address),
              onTap: () {
                Navigator.pop(context);
                app.connect(d);
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(8),
        children: [
          ListTile(leading: const Icon(Icons.person), title: Text(app.auth.user ?? ''), subtitle: const Text('Signed in')),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.bluetooth),
            title: Text(app.connected ? 'Disconnect' : 'Connect to device'),
            subtitle: Text(app.status),
            onTap: () => app.connected ? app.disconnect() : _pickDevice(context),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.science),
            title: const Text('Demo mode'),
            subtitle: const Text('Simulated data, no hardware needed'),
            value: app.demo,
            onChanged: (v) => v ? app.startDemo() : app.stopDemo(),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.device_thermostat),
            title: Text('Temperature limit: ${app.limit} °C'),
            subtitle: Slider(
              min: 10,
              max: 60,
              divisions: 50,
              value: app.limit.toDouble(),
              label: '${app.limit}',
              onChanged: (v) => app.setLimit(v.round()),
            ),
          ),
          SwitchListTile(
              secondary: const Icon(Icons.power),
              title: const Text('Appliance 1'),
              value: app.a1,
              onChanged: (v) => app.setAppliance(1, v)),
          SwitchListTile(
              secondary: const Icon(Icons.power),
              title: const Text('Appliance 2'),
              value: app.a2,
              onChanged: (v) => app.setAppliance(2, v)),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Sign out'),
            onTap: () async {
              await app.disconnect();
              app.stopDemo();
              await app.auth.logout();
              if (context.mounted) Navigator.pushReplacementNamed(context, '/login');
            },
          ),
        ],
      ),
    );
  }
}
