import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../upi/upi_uri.dart';
import '../money/add_money_screen.dart';
import '../money/correct_screen.dart';
import '../money/fixed_screen.dart';
import '../money/invested_screen.dart';
import '../money/owes_me_screen.dart';
import '../pay/pay_screen.dart';
import '../shell.dart';
import '../widgets/common.dart';
import '../widgets/icons.dart';
import 'scanner_window.dart';
import '../profile/backup_flow.dart';
import '../money/accounts_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.scanning});
  final bool scanning;

  /// Opens Correct. A higher bank SMS balance waiting to be checked is
  /// filled in, and its gold dot clears once he has looked at it.
  static Future<void> openCorrect(BuildContext context) {
    final s = AppScope.read(context);
    final v = s.smsCheck;
    if (v != null) s.clearSmsCheck();
    // More money in the bank than Pause knows: that's money in, so Add
    // money (Received) opens with the difference filled in.
    if (v != null && v > s.balance) {
      return Navigator.push(
        context,
        pzRoute(AddMoneyScreen(receivedPaise: v - s.balance)),
      );
    }
    return Navigator.push(context, pzRoute(CorrectScreen(initialPaise: v)));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final pz = Pz.of(context);
    final shell = Shell.of(context);

    void openPay(PayArgs args) =>
        Navigator.push(context, pzRoute(PayScreen(args: args)));

    final fixedNow = s.fixedThisMonth();
    final paidCount = fixedNow.where((f) => f.paid != null).length;
    final budget = s.budget;
    final left = s.budgetLeft;
    final spent = s.spentThisMonth;
    // The eye button hides every money figure on Home, not just the balance.
    String money(int paise) => s.hideBalance ? '₹ ******' : inr(paise);

    final body = ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
      children: [
        if (s.smsCheck case final v?) ...[
          PzCard(
            key: const ValueKey('sms-check'),
            onTap: () => openCorrect(context),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Row(
              children: [
                const PzDot(),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Bank SMS: ${money(v)}',
                    style: inter(14, w: FontWeight.w500, c: pz.text),
                  ),
                ),
                Text(
                  'Check',
                  style: inter(14, w: FontWeight.w600, c: pz.accentInk),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        PzCard(
          onTap: () => shell.go(PzTab.insights),
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${monthName(s.monthIndex)} spending',
                      style: inter(15, w: FontWeight.w600, c: pz.text),
                    ),
                  ),
                  PzIcon(PzIcons.chevronRight, size: 18, color: pz.muted),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                budget == null
                    ? money(spent)
                    : (left! < 0 && !s.hideBalance
                          ? '−${inr(left)}'
                          : money(left)),
                style: inter(
                  32,
                  w: FontWeight.w600,
                  c: pz.text,
                  h: 38,
                  ls: -0.5,
                ),
              ),
              if (budget != null) ...[
                const SizedBox(height: 2),
                Text(
                  '${left! < 0 ? 'Over budget' : 'Available to spend'} · ${s.daysLeft} ${s.daysLeft == 1 ? 'day' : 'days'} left',
                  style: inter(13, c: pz.muted),
                ),
                const SizedBox(height: 12),
                ClipRect(
                  child: SizedBox(
                    height: 4,
                    child: LayoutBuilder(
                      builder: (_, box) => Stack(
                        children: [
                          Container(color: pz.chipGround),
                          TweenAnimationBuilder<double>(
                            tween: Tween(
                              begin: 0,
                              end: budget == 0
                                  ? 1
                                  : (spent / budget).clamp(0, 1),
                            ),
                            duration: const Duration(milliseconds: 700),
                            curve: pzEase,
                            builder: (_, f, _) => Container(
                              width: box.maxWidth * f,
                              color: pz.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        PzCard(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Action(
                icon: PzIcons.bank,
                label: 'My accounts',
                solid: true,
                onTap: () =>
                    Navigator.push(context, pzRoute(const AccountsScreen())),
              ),
              _Action(
                icon: PzIcons.at,
                label: 'To people',
                onTap: () => openPay(const PayArgs(source: PaySource.upiId)),
              ),
              _Action(
                icon: PzIcons.add,
                label: 'Add money',
                onTap: () =>
                    Navigator.push(context, pzRoute(const AddMoneyScreen())),
              ),
              _Action(
                icon: PzIcons.correct,
                label: 'Correct',
                onTap: () => openCorrect(context),
              ),
            ],
          ),
        ),
        // No backup for 7 days: one small row (Afsal, Dec 4).
        if (s.backupDue) ...[
          const SizedBox(height: 12),
          PzCard(
            child: InkWell(
              key: const ValueKey('backup-due'),
              onTap: () => runBackup(context, s),
              child: SizedBox(
                height: 48,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      const PzDot(),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Backup due',
                          style: inter(14, w: FontWeight.w600, c: pz.text),
                        ),
                      ),
                      PzIcon(PzIcons.chevronRight, size: 16, color: pz.muted),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        const PzLabel(
          'Your money',
          padding: EdgeInsets.only(left: 4, bottom: 8),
        ),
        PzCard(
          child: Column(
            children: [
              _MoneyRow(
                label: 'Invested',
                value: money(s.investedTotal),
                onTap: () =>
                    Navigator.push(context, pzRoute(const InvestedScreen())),
              ),
              Divider(height: 1, thickness: 1, color: pz.line),
              _MoneyRow(
                label: 'Owes me',
                value: money(s.owedTotal),
                onTap: () =>
                    Navigator.push(context, pzRoute(const OwesMeScreen())),
              ),
              Divider(height: 1, thickness: 1, color: pz.line),
              _MoneyRow(
                label: 'I owe',
                value: money(s.owingTotal),
                onTap: () => Navigator.push(
                  context,
                  pzRoute(const OwesMeScreen(iOwe: true)),
                ),
              ),
              Divider(height: 1, thickness: 1, color: pz.line),
              _MoneyRow(
                label: 'Fixed this month',
                value: fixedNow.isEmpty
                    ? '0'
                    : '$paidCount of ${fixedNow.length} paid',
                onTap: () =>
                    Navigator.push(context, pzRoute(const FixedScreen())),
              ),
            ],
          ),
        ),
      ],
    );

    return Column(
      children: [
        PzHeader(balance: s.balance, onBalanceTap: () => openCorrect(context)),
        Expanded(
          child: Stack(
            children: [
              PzRise(child: body),
              if (scanning) ...[
                Positioned.fill(
                  child: GestureDetector(
                    onTap: () => shell.setScanning(false),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 280),
                      builder: (_, t, _) => BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 8 * t, sigmaY: 8 * t),
                        child: Container(
                          color: pz.ground.withValues(alpha: 0.35 * t),
                        ),
                      ),
                    ),
                  ),
                ),
                Center(
                  child: ScannerWindow(
                    onFound: (UpiPayRequest r) {
                      shell.setScanning(false);
                      openPay(PayArgs.fromQr(r));
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    this.solid = false,
  });
  final String icon;
  final String label;
  final VoidCallback onTap;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    return Expanded(
      child: Pressable(
        onTap: onTap,
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: solid ? pz.accent : null,
                border: solid
                    ? null
                    : Border.all(
                        color: pz.line == Pz.light.line
                            ? const Color(0xFFD9D9D6)
                            : pz.line,
                      ),
              ),
              alignment: Alignment.center,
              child: PzIcon(
                icon,
                size: 22,
                color: solid ? Colors.white : pz.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: inter(12, w: FontWeight.w500, c: pz.text),
            ),
          ],
        ),
      ),
    );
  }
}

class _MoneyRow extends StatelessWidget {
  const _MoneyRow({
    required this.label,
    required this.value,
    required this.onTap,
  });
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 56,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: Text(label, style: inter(15, c: pz.text)),
              ),
              Text(
                value,
                style: inter(15, w: FontWeight.w600, c: pz.text),
              ),
              const SizedBox(width: 8),
              PzIcon(PzIcons.chevronRight, size: 18, color: pz.muted),
            ],
          ),
        ),
      ),
    );
  }
}
