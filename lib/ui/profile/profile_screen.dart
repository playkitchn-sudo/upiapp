import 'package:material_ui/material_ui.dart';

import '../../security/app_lock.dart';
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
  bool _lockOk = false;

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
    final lockOk = await AppLock.available();
    if (!mounted) return;
    setState(() {
      _apps = apps;
      _current = current;
      _lockOk = lockOk;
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
                  child: UpiAppDropdown(
                    apps: apps,
                    selected: _current,
                    onPick: (pkg) async {
                      await s.setUpiApp(pkg);
                      setState(() => _current = pkg);
                    },
                  ),
                ),
                if (_lockOk) ...[
                  const SizedBox(height: 14),
                  PzCard(
                    child: SizedBox(
                      height: 56,
                      child: Row(
                        children: [
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              'Fingerprint lock',
                              style: inter(15, w: FontWeight.w600, c: pz.text),
                            ),
                          ),
                          Switch(
                            key: const ValueKey('app-lock'),
                            value: s.appLock,
                            activeThumbColor: Colors.white,
                            activeTrackColor: pz.accent,
                            onChanged: (on) async {
                              // The phone's unlock confirms both ways.
                              if (await AppLock.unlock()) {
                                await s.setAppLock(on);
                              }
                            },
                          ),
                          const SizedBox(width: 8),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Profile's UPI app picker: shows only the chosen app; tap it to open the
/// list, pick one and it closes again (Afsal, Dec 3).
class UpiAppDropdown extends StatefulWidget {
  const UpiAppDropdown({
    super.key,
    required this.apps,
    required this.selected,
    required this.onPick,
  });
  final List<UpiApp>? apps;
  final String? selected;
  final ValueChanged<String> onPick;

  @override
  State<UpiAppDropdown> createState() => _UpiAppDropdownState();
}

class _UpiAppDropdownState extends State<UpiAppDropdown> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    final list = widget.apps;
    if (list == null) return const SizedBox(height: 56);
    final chosen = list.where((a) => a.package == widget.selected).firstOrNull;
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: _open
          ? UpiAppList(
              apps: list,
              selected: widget.selected,
              onPick: (pkg) {
                setState(() => _open = false);
                widget.onPick(pkg);
              },
            )
          : InkWell(
              key: const ValueKey('upi-dropdown'),
              onTap: () => setState(() => _open = true),
              child: Container(
                height: 56,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        chosen?.name ?? '',
                        style: inter(15, w: FontWeight.w600, c: pz.text),
                      ),
                    ),
                    PzIcon(PzIcons.chevronDown, size: 18, color: pz.muted),
                  ],
                ),
              ),
            ),
    );
  }
}

/// The phone's UPI apps as tappable rows; the chosen one is ticked. Used in
/// Profile and in setup.
class UpiAppList extends StatelessWidget {
  const UpiAppList({
    super.key,
    required this.apps,
    required this.selected,
    required this.onPick,
  });
  final List<UpiApp>? apps;
  final String? selected;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    final list = apps;
    if (list == null) return const SizedBox(height: 56);
    return Column(
      children: [
        for (var i = 0; i < list.length; i++)
          InkWell(
            key: ValueKey('upi-${list[i].package}'),
            onTap: () => onPick(list[i].package),
            child: Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: selected == list[i].package ? pz.selFill : null,
                border: i == 0 ? null : Border(top: BorderSide(color: pz.line)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      list[i].name,
                      style: inter(15, w: FontWeight.w600, c: pz.text),
                    ),
                  ),
                  if (selected == list[i].package)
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
    );
  }
}
