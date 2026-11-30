import 'package:flutter/services.dart';

import '../upi/upi_uri.dart';

/// One contact the user picked: name, first phone number, and a UPI ID if
/// one is written anywhere in the contact card.
class PickedContact {
  const PickedContact({required this.name, this.phone, this.vpa});
  final String name;
  final String? phone;
  final String? vpa;
}

/// A UPI ID-looking word in free text ("abc@okhdfc"). E-mail addresses have
/// a dot in the part after @, UPI handles don't.
String? findVpa(Iterable<String?> texts) {
  final re = RegExp(
    r'[A-Za-z0-9._-]{2,256}@[A-Za-z][A-Za-z0-9]{1,63}(?![A-Za-z0-9.])',
  );
  for (final t in texts) {
    if (t == null) continue;
    for (final m in re.allMatches(t)) {
      final v = m.group(0)!;
      if (isValidVpa(v)) return v;
    }
  }
  return null;
}

/// Android's own contact picker. Only the one contact the user taps comes
/// back, so no contacts permission is needed.
class ContactPicker {
  static const _ch = MethodChannel('upi_spend_tracker/contacts');

  /// The picked contact, or null when cancelled or unavailable.
  static Future<PickedContact?> pick() async {
    try {
      final r = await _ch.invokeMapMethod<String, Object?>('pick');
      final name = (r?['name'] as String?)?.trim();
      if (name == null || name.isEmpty) return null;
      final phone = (r?['phone'] as String?)?.trim();
      final data = (r?['data'] as List?)?.whereType<String>() ?? const [];
      return PickedContact(
        name: name,
        phone: phone == null || phone.isEmpty ? null : phone,
        vpa: findVpa(data),
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
