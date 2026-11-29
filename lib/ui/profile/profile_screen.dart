import 'package:material_ui/material_ui.dart';

import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../upi/upi_channel.dart';
import '../pay/pay_screen.dart';
import '../widgets/common.dart';
import '../widgets/icons.dart';

/// Profile (top-right icon): the UPI app payments open in.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  List<UpiApp>? _apps;
  String? _current;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = AppScope.read(context);
    List<UpiApp> apps;
    try {
      apps = await UpiChannel.installedApps();
    } catch (_) {
      apps = const [];
    }
    final current = await preferredUpiApp(s);
    if (!mounted) return;
    setState(() {
      _apps = apps;
      _current = current;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final pz = Pz.of(context);
    final apps = _apps;
    return Scaffold(
      backgroundColor: pz.ground,
      body: Column(
        children: [
          PzHeader(balance: s.balance, leading: const PzBackRow()),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                PzCard(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  child: Row(
                    children: [
                      PzAvatar(s.name, size: 44, ring: true),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          s.name,
                          style: inter(17, w: FontWeight.w600, c: pz.text),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                const PzLabel(
                  'UPI app',
                  padding: EdgeInsets.only(left: 4, bottom: 8),
                ),
                PzCard(
                  child: apps == null
                      ? const SizedBox(height: 56)
                      : Column(
                          children: [
                            for (var i = 0; i < apps.length; i++)
                              InkWell(
                                key: ValueKey('upi-${apps[i].package}'),
                                onTap: () async {
                                  await s.setUpiApp(apps[i].package);
                                  setState(() => _current = apps[i].package);
                                },
                                child: Container(
                                  height: 56,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _current == apps[i].package
                                        ? pz.selFill
                                        : null,
                                    border: i == 0
                                        ? null
                                        : Border(
                                            top: BorderSide(color: pz.line),
                                          ),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          apps[i].name,
                                          style: inter(
                                            15,
                                            w: FontWeight.w600,
                                            c: pz.text,
                                          ),
                                        ),
                                      ),
                                      if (_current == apps[i].package)
                                        PzIcon(
                                          PzIcons.check,
                                          size: 18,
                                          color: pz.accentInk,
                                          stroke: 2.2,
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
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
