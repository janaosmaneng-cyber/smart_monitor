import 'package:flutter/material.dart';
import 'services.dart';

class LoginScreen extends StatefulWidget {
  final SmartMonitorController controller;
  const LoginScreen({super.key, required this.controller});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _userCtrl = TextEditingController(text: 'engineer');
  final _pinCtrl = TextEditingController(text: '1234');
  String? _errorText;
  bool _submitting = false;

  Future<void> _handleLogin() async {
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    final ok = await widget.controller.login(_userCtrl.text, _pinCtrl.text);
    if (!mounted) return;
    setState(() => _submitting = false);
    if (!ok) {
      setState(() => _errorText = 'Enter an operator name and at least a 4-character PIN/passcode.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                elevation: 3,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(Icons.sensors, size: 52, color: Colors.teal),
                      const SizedBox(height: 12),
                      Text(
                        'Smart Monitor AI',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Real-Time Temperature Alarm & Debounced Door Console',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      TextField(
                        controller: _userCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Operator Username',
                          prefixIcon: Icon(Icons.person_outline),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _pinCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Access PIN / Passcode',
                          prefixIcon: Icon(Icons.lock_outline),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      if (_errorText != null) ...[
                        const SizedBox(height: 12),
                        Text(_errorText!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                      ],
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: _submitting ? null : _handleLogin,
                        icon: const Icon(Icons.login),
                        label: Text(_submitting ? 'Signing in...' : 'Sign In'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class DashboardScreen extends StatelessWidget {
  final SmartMonitorController controller;
  final VoidCallback onOpenAiTab;

  const DashboardScreen({
    super.key,
    required this.controller,
    required this.onOpenAiTab,
  });

  @override
  Widget build(BuildContext context) {
    final tempText = controller.latestTemperatureC != null
        ? '${controller.latestTemperatureC!.toStringAsFixed(1)} °C'
        : '--.- °C';
    final overLimit = (controller.latestTemperatureC ?? 0) > controller.temperatureLimitC || controller.alarmActive;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 650;
        final cards = [
          _MetricCard(
            title: 'Temperature',
            value: tempText,
            subtitle: 'Limit: ${controller.temperatureLimitC.toStringAsFixed(1)} °C (0.5°C hyst.)',
            icon: Icons.thermostat,
            accentColor: overLimit ? Colors.red : Colors.teal,
          ),
          _MetricCard(
            title: 'Alarm State',
            value: controller.alarmActive ? 'ALARM:1 (PF1)' : 'ALARM:0 (PF3)',
            subtitle: controller.alarmActive ? 'Threshold exceeded' : 'Normal thermal state',
            icon: Icons.warning_amber_rounded,
            accentColor: controller.alarmActive ? Colors.red : Colors.green,
          ),
          _MetricCard(
            title: 'Door Sensor (30ms)',
            value: controller.doorState,
            subtitle: controller.doorState == 'OPEN' ? 'PF2 Blue LED OFF' : 'PF2 Blue LED ON',
            icon: controller.doorState == 'OPEN' ? Icons.door_front_door_outlined : Icons.door_front_door,
            accentColor: controller.doorState == 'OPEN' ? Colors.orange : Colors.blue,
          ),
        ];

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: ListTile(
                leading: Icon(
                  controller.isConnected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                ),
                title: Text(controller.systemStatus),
                subtitle: Text(
                  controller.isConnected
                      ? 'Connected to ${controller.connectedDeviceName ?? "Device"}'
                      : 'Bluetooth disconnected — use Devices tab or test with sample frame',
                ),
                trailing: Wrap(
                  spacing: 8,
                  children: [
                    IconButton(
                      tooltip: 'Inject test telemetry frame',
                      onPressed: controller.simulateSampleTelemetry,
                      icon: const Icon(Icons.science),
                    ),
                    FilledButton.tonal(
                      onPressed: onOpenAiTab,
                      child: const Text('AI Insights'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (isWide)
              Row(
                children: cards
                    .map((c) => Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: c)))
                    .toList(),
              )
            else
              ...cards.map((c) => Padding(padding: const EdgeInsets.only(bottom: 12), child: c)),
            const SizedBox(height: 16),
            Text('Recent Telemetry & UART Log', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (controller.history.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('No telemetry packets received yet.'),
                ),
              )
            else
              ...controller.history.take(12).map(
                    (r) => AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          leading: const Icon(Icons.data_object),
                          title: Text(r.rawLine, style: const TextStyle(fontFamily: 'monospace')),
                          subtitle: Text(r.timestamp.toLocal().toString()),
                        ),
                      ),
                    ),
                  ),
          ],
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accentColor;

  const _MetricCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: accentColor),
                const SizedBox(width: 8),
                Text(title, style: Theme.of(context).textTheme.titleSmall),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: accentColor,
                  ),
            ),
            const SizedBox(height: 4),
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class AiDiagnosticsScreen extends StatelessWidget {
  final SmartMonitorController controller;
  const AiDiagnosticsScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final report = controller.runAiDiagnostics();
    final color = report.riskLevel == 'CRITICAL'
        ? Colors.red
        : report.riskLevel == 'WARNING'
            ? Colors.orange
            : Colors.green;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.auto_awesome, color: color),
                    const SizedBox(width: 8),
                    Text(
                      'AI Risk Level: ${report.riskLevel}',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(color: color, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(report.summary),
                const Divider(height: 24),
                Text('Recommendations', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                ...report.recommendations.map(
                  (rec) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.check_circle_outline, size: 20),
                        const SizedBox(width: 8),
                        Expanded(child: Text(rec)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class DevicesAndSettingsScreen extends StatefulWidget {
  final SmartMonitorController controller;
  const DevicesAndSettingsScreen({super.key, required this.controller});

  @override
  State<DevicesAndSettingsScreen> createState() => _DevicesAndSettingsScreenState();
}

class _DevicesAndSettingsScreenState extends State<DevicesAndSettingsScreen> {
  late final TextEditingController _limitCtrl;
  late final TextEditingController _apiCtrl;

  @override
  void initState() {
    super.initState();
    _limitCtrl = TextEditingController(text: widget.controller.temperatureLimitC.toStringAsFixed(1));
    _apiCtrl = TextEditingController(text: widget.controller.cloudApiUrl);
    widget.controller.requestPermissionsAndLoadDevices();
  }

  @override
  void dispose() {
    _limitCtrl.dispose();
    _apiCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveConfig() async {
    final parsedLimit = double.tryParse(_limitCtrl.text.trim()) ?? widget.controller.temperatureLimitC;
    await widget.controller.updateSettings(tempLimitC: parsedLimit, apiUrl: _apiCtrl.text);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved threshold & API settings')));
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Threshold & Cloud API Sync', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                TextField(
                  controller: _limitCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Alarm Temperature Limit (°C)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _apiCtrl,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Optional Telemetry POST Endpoint URL',
                    hintText: 'https://example.com/api/telemetry',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _saveConfig,
                  icon: const Icon(Icons.save),
                  label: const Text('Save Configuration'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Paired Bluetooth Devices', style: Theme.of(context).textTheme.titleMedium),
            IconButton(
              onPressed: widget.controller.requestPermissionsAndLoadDevices,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (widget.controller.pairedDevices.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No paired Bluetooth devices found. Pair your HC-05 / Bluetooth module in Android settings first.'),
            ),
          )
        else
          ...widget.controller.pairedDevices.map(
            (dev) => Card(
              child: ListTile(
                leading: const Icon(Icons.bluetooth),
                title: Text(dev.name ?? 'Unknown Device'),
                subtitle: Text(dev.address),
                trailing: widget.controller.isConnected && widget.controller.connectedDeviceAddress == dev.address
                    ? FilledButton.tonal(
                        onPressed: widget.controller.disconnectBluetooth,
                        child: const Text('Disconnect'),
                      )
                    : FilledButton(
                        onPressed: widget.controller.isConnecting ? null : () => widget.controller.connectToDevice(dev),
                        child: Text(widget.controller.isConnecting ? 'Connecting...' : 'Connect'),
                      ),
              ),
            ),
          ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: widget.controller.logout,
          icon: const Icon(Icons.logout),
          label: Text('Sign Out (${widget.controller.currentUser})'),
        ),
      ],
    );
  }
}