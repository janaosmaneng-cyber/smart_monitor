import 'package:flutter/material.dart';
import 'services.dart';

// ---------- Palette (taken from the mockup) ----------
const kBg = Color(0xFFF4F7FC);
const kNavy = Color(0xFF0B1F44);
const kBlue = Color(0xFF0A63E0);
const kMuted = Color(0xFF6B778C);
const kGreen = Color(0xFF1FC463);
const kGreenSoft = Color(0xFFE6F8EE);
const kRed = Color(0xFFE53935);
const kOrangeSoft = Color(0xFFFFEBD0);
const kOrangeBorder = Color(0xFFF5B35A);
const kOrangeDark = Color(0xFF8A3B00);

String formatTime(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '$h:$m ${t.hour >= 12 ? 'PM' : 'AM'}';
}

String formatDateTime(DateTime t) {
  final now = DateTime.now();
  final sameDay = t.year == now.year && t.month == now.month && t.day == now.day;
  if (sameDay) return formatTime(t);
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${months[t.month - 1]} ${t.day}, ${formatTime(t)}';
}

String updatedText(DateTime? t) {
  if (t == null) return 'Waiting for data';
  final s = DateTime.now().difference(t).inSeconds;
  if (s < 5) return 'Updated just now';
  if (s < 60) return 'Updated ${s}s ago';
  return 'Updated ${s ~/ 60} min ago';
}

class _CardBox extends StatelessWidget {
  final Widget child;
  final Color color;
  final Color? borderColor;
  final EdgeInsets padding;
  const _CardBox({
    required this.child,
    this.color = Colors.white,
    this.borderColor,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
        border: borderColor == null ? null : Border.all(color: borderColor!, width: 1.2),
        boxShadow: const [
          BoxShadow(color: Color(0x120B1F44), blurRadius: 14, offset: Offset(0, 4)),
        ],
      ),
      child: child,
    );
  }
}

class _VDivider extends StatelessWidget {
  final double height;
  const _VDivider({this.height = 48});
  @override
  Widget build(BuildContext context) =>
      Container(width: 1, height: height, color: const Color(0xFFE3E8F0));
}

class HomeScreen extends StatefulWidget {
  final SmartHomeController controller;
  const HomeScreen({super.key, required this.controller});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  SmartHomeController get c => widget.controller;

  void _snack(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  bool _requireConnection() {
    if (c.isConnected) return true;
    _snack('Connect to your HC-05 first');
    return false;
  }

  Future<void> _openDevicePicker() async {
    c.loadPairedDevices();
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => AnimatedBuilder(
        animation: c,
        builder: (ctx, _) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('Select your HC-05 device',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: kNavy)),
                    ),
                    IconButton(onPressed: c.loadPairedDevices, icon: const Icon(Icons.refresh, color: kBlue)),
                  ],
                ),
                if (c.pairedDevices.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'No paired devices found. Pair the HC-05 in Android Bluetooth settings first (PIN 1234 or 0000).',
                      style: TextStyle(color: kMuted),
                    ),
                  )
                else
                  ...c.pairedDevices.map(
                    (d) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.bluetooth, color: kBlue),
                      title: Text(d.name ?? 'Unknown device',
                          style: const TextStyle(fontWeight: FontWeight.w600, color: kNavy)),
                      subtitle: Text(d.address),
                      onTap: () async {
                        Navigator.of(ctx).pop();
                        final err = await c.connectToDevice(d);
                        if (err != null && mounted) _snack(err);
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _editLimit() async {
    final ctrl = TextEditingController(text: c.temperatureLimit.toString());
    String? error;
    final value = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Alert limit', style: TextStyle(color: kNavy, fontWeight: FontWeight.w700)),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              suffixText: '°C',
              errorText: error,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                final v = int.tryParse(ctrl.text.trim());
                if (v == null || v < 0 || v > 100) {
                  setLocal(() => error = 'Enter a whole number from 0 to 100');
                  return;
                }
                Navigator.pop(ctx, v);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (value == null) return;
    await c.setLimit(value);
    if (!c.isConnected) _snack('Saved in the app. It is sent to the board once connected.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: AnimatedBuilder(
          animation: c,
          builder: (context, _) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              _header(),
              const SizedBox(height: 14),
              _bluetoothCard(),
              if (c.overLimit) ...[
                const SizedBox(height: 14),
                _alertBanner(),
              ],
              const SizedBox(height: 14),
              _temperatureCard(),
              const SizedBox(height: 14),
              IntrinsicHeight(
                child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _applianceCard(
                      title: 'Living room lamp',
                      icon: Icons.light_rounded,
                      activeIconColor: const Color(0xFFF5B800),
                      on: c.lampOn,
                      onChanged: (v) {
                        if (_requireConnection()) c.setLamp(v);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _applianceCard(
                      title: 'Power plug',
                      icon: Icons.power_rounded,
                      activeIconColor: kBlue,
                      on: c.plugOn,
                      onChanged: (v) {
                        if (_requireConnection()) c.setPlug(v);
                      },
                    ),
                  ),
                ],
                ),
              ),
              const SizedBox(height: 14),
              _doorCard(),
              const SizedBox(height: 14),
              _doorActivityCard(),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- Header ----------
  Widget _header() {
    return Row(
      children: [
        const Icon(Icons.home_rounded, size: 52, color: kBlue),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Smart Home',
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: kNavy)),
              Text('Home control & monitoring', style: TextStyle(fontSize: 15, color: kMuted)),
            ],
          ),
        ),
      ],
    );
  }

  // ---------- Bluetooth ----------
  Widget _bluetoothCard() {
    final connected = c.isConnected;
    return _CardBox(
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: const Color(0xFFDCEBFB),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(Icons.bluetooth, color: kBlue, size: 30),
          ),
          const SizedBox(width: 12),
          const _VDivider(),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Bluetooth',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: kNavy)),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: connected ? kGreen : kRed,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        connected
                            ? (c.connectedDeviceName ?? 'Connected')
                            : (c.isConnecting ? 'Connecting...' : 'Not connected'),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, color: kNavy),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                height: 40,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: connected ? const Color(0xFFE8EEF8) : kBlue,
                    foregroundColor: connected ? kNavy : Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: c.isConnecting
                      ? null
                      : (connected ? c.disconnectBluetooth : _openDevicePicker),
                  icon: const Icon(Icons.bluetooth, size: 18),
                  label: Text(connected ? 'Disconnect' : 'Connect device',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                ),
              ),
              const SizedBox(height: 4),
              Text(connected ? 'HC-05 linked' : 'Select your HC-05 device',
                  style: const TextStyle(fontSize: 10.5, color: kMuted)),
            ],
          ),
        ],
      ),
    );
  }

  // ---------- Alert ----------
  Widget _alertBanner() {
    return _CardBox(
      color: kOrangeSoft,
      borderColor: kOrangeBorder,
      child: const Row(
        children: [
          Icon(Icons.warning_rounded, color: Color(0xFFF58A07), size: 44),
          SizedBox(width: 12),
          _VDivider(height: 44),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('TEMPERATURE ALERT',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: kOrangeDark)),
                SizedBox(height: 2),
                Text('Room temperature is above your set limit',
                    style: TextStyle(fontSize: 14, color: kNavy)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Temperature ----------
  Widget _temperatureCard() {
    final t = c.temperatureC;
    final over = c.overLimit;
    return _CardBox(
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Icon(Icons.thermostat_rounded, size: 46, color: kRed),
              ),
              const SizedBox(width: 8),
              const _VDivider(height: 78),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        t == null ? '--.- °C' : '${t.toStringAsFixed(1)} °C',
                        style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w800, color: kNavy),
                      ),
                    ),
                    const Text('Room temperature', style: TextStyle(fontSize: 14, color: kNavy)),
                    if (c.sensorError)
                      Text(
                        'Sensor error (${c.invalidReading?.toStringAsFixed(1)}). Check LM35 wiring',
                        style: const TextStyle(fontSize: 12, color: kRed, fontWeight: FontWeight.w600),
                      )
                    else
                      Text(updatedText(c.temperatureTime),
                          style: const TextStyle(fontSize: 13, color: kMuted)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _editLimit,
                child: Container(
                  width: 104,
                  padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF1F7),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text('Alert limit', style: TextStyle(fontSize: 12.5, color: kMuted)),
                          ),
                          const Icon(Icons.edit_outlined, size: 18, color: kBlue),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text('${c.temperatureLimit} °C',
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kNavy)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _TemperatureGauge(temperature: t, limit: c.temperatureLimit, over: over),
        ],
      ),
    );
  }

  // ---------- Lamp / plug ----------
  Widget _applianceCard({
    required String title,
    required IconData icon,
    required Color activeIconColor,
    required bool on,
    required ValueChanged<bool> onChanged,
  }) {
    return _CardBox(
      color: on ? kGreenSoft : Colors.white,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 34, color: on ? activeIconColor : kNavy),
              const Spacer(),
              Switch(
                value: on,
                onChanged: onChanged,
                activeColor: Colors.white,
                activeTrackColor: kGreen,
                inactiveThumbColor: Colors.white,
                inactiveTrackColor: const Color(0xFFB4BDCB),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(title,
              style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: kNavy)),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: on ? kGreen : const Color(0xFF8793A6),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(on ? 'ON' : 'OFF',
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
          ),
        ],
      ),
    );
  }

  // ---------- Door ----------
  Widget _doorCard() {
    final state = c.doorState;
    final open = state == 'OPEN';
    final unknown = state == 'UNKNOWN';
    final color = unknown ? kMuted : (open ? const Color(0xFFF58A07) : kGreen);
    final soft = unknown
        ? const Color(0xFFEEF1F7)
        : (open ? kOrangeSoft : kGreenSoft);
    return _CardBox(
      child: Row(
        children: [
          Icon(open ? Icons.meeting_room_outlined : Icons.door_front_door_outlined,
              size: 42, color: kNavy),
          const SizedBox(width: 14),
          const _VDivider(height: 52),
          const SizedBox(width: 14),
          const Expanded(
            child: Text('Front door',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: kNavy)),
          ),
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(12)),
            child: Text(unknown ? 'UNKNOWN' : state,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: unknown ? kMuted : (open ? kOrangeDark : const Color(0xFF0B6B35)))),
          ),
        ],
      ),
    );
  }

  // ---------- Door activity ----------
  Widget _doorActivityCard() {
    final events = c.doorLog.take(3).toList();
    return _CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.format_list_bulleted_rounded, color: kNavy, size: 30),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Door activity',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kNavy)),
              ),
              InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => DoorLogScreen(controller: c)),
                ),
                child: const Row(
                  children: [
                    Text('View all',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: kBlue)),
                    Icon(Icons.chevron_right_rounded, color: kBlue),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 22, color: Color(0xFFE3E8F0)),
          if (events.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text('No door activity yet', style: TextStyle(color: kMuted, fontSize: 15)),
            )
          else
            for (int i = 0; i < events.length; i++) ...[
              _DoorEventRow(event: events[i]),
              if (i != events.length - 1) const Divider(height: 18, color: Color(0xFFE3E8F0)),
            ],
        ],
      ),
    );
  }
}

class _DoorEventRow extends StatelessWidget {
  final DoorEvent event;
  const _DoorEventRow({required this.event});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.access_time_rounded, color: kMuted, size: 28),
        const SizedBox(width: 14),
        Expanded(
          child: Text(event.opened ? 'Door opened' : 'Door closed',
              style: const TextStyle(fontSize: 18, color: kNavy)),
        ),
        Text(formatDateTime(event.time), style: const TextStyle(fontSize: 16, color: kMuted)),
      ],
    );
  }
}

// ---------- Full door log ----------
class DoorLogScreen extends StatelessWidget {
  final SmartHomeController controller;
  const DoorLogScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          backgroundColor: kBg,
          foregroundColor: kNavy,
          elevation: 0,
          title: const Text('Door activity', style: TextStyle(fontWeight: FontWeight.w800)),
          actions: [
            if (controller.doorLog.isNotEmpty)
              IconButton(
                tooltip: 'Clear log',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Clear door log?'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Clear')),
                      ],
                    ),
                  );
                  if (ok == true) controller.clearDoorLog();
                },
              ),
          ],
        ),
        body: controller.doorLog.isEmpty
            ? const Center(child: Text('No door activity yet', style: TextStyle(color: kMuted)))
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: controller.doorLog.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) => _CardBox(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: _DoorEventRow(event: controller.doorLog[i]),
                ),
              ),
      ),
    );
  }
}

// ---------- Gauge ----------
class _TemperatureGauge extends StatelessWidget {
  final double? temperature;
  final int limit;
  final bool over;
  const _TemperatureGauge({required this.temperature, required this.limit, required this.over});

  static const double minT = 10, maxT = 50;

  double _pos(double v) => ((v - minT) / (maxT - minT)).clamp(0.0, 1.0).toDouble();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        const bubbleW = 72.0;
        final limitX = _pos(limit.toDouble()) * w;
        final tempX = temperature == null ? null : _pos(temperature!) * w;

        return SizedBox(
          height: 78,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // limit label
              Positioned(
                left: (limitX - 30).clamp(0.0, w - 60).toDouble(),
                top: 0,
                width: 60,
                child: Text('$limit °C',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 14, color: kNavy)),
              ),
              // temperature bubble
              if (tempX != null) ...[
                Positioned(
                  left: (tempX - bubbleW / 2).clamp(0.0, w - bubbleW).toDouble(),
                  top: -2,
                  width: bubbleW,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    decoration: BoxDecoration(
                      color: over ? kRed : kGreen,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('${temperature!.toStringAsFixed(1)} °C',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
                  ),
                ),
                Positioned(
                  left: tempX - 6,
                  top: 26,
                  child: CustomPaint(
                    size: const Size(12, 7),
                    painter: _TrianglePainter(over ? kRed : kGreen),
                  ),
                ),
              ],
              // gradient bar
              Positioned(
                left: 0,
                right: 0,
                top: 34,
                child: Container(
                  height: 14,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    gradient: const LinearGradient(colors: [
                      Color(0xFF3CCB9B),
                      Color(0xFFA5D63F),
                      Color(0xFFF7C21B),
                      Color(0xFFF58A2C),
                      Color(0xFFE53935),
                    ]),
                  ),
                ),
              ),
              // dashed limit line
              Positioned(
                left: limitX - 1,
                top: 20,
                child: CustomPaint(size: const Size(2, 38), painter: _DashedLinePainter()),
              ),
              // scale labels
              const Positioned(
                left: 0,
                bottom: 0,
                child: Text('10 °C', style: TextStyle(fontSize: 11, color: kMuted)),
              ),
              const Positioned(
                right: 0,
                bottom: 0,
                child: Text('50 °C', style: TextStyle(fontSize: 11, color: kMuted)),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TrianglePainter extends CustomPainter {
  final Color color;
  _TrianglePainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _TrianglePainter old) => old.color != color;
}

class _DashedLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = kNavy
      ..strokeWidth = 2;
    double y = 0;
    while (y < size.height) {
      canvas.drawLine(Offset(1, y), Offset(1, y + 4), paint);
      y += 7;
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
