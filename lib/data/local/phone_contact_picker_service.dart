import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A single contact selected by the user from the device's native contact picker.
class PickedPhoneContact {
  const PickedPhoneContact({required this.name, this.phone, this.email});

  final String name;
  final String? phone;
  final String? email;
}

/// Platform adapter for invoking the OS-provided single-contact picker
/// (no bulk contact-list permission required).
abstract interface class PhoneContactPickerAdapter {
  Future<PickedPhoneContact?> pickContact();
}

class PlatformPhoneContactPickerAdapter implements PhoneContactPickerAdapter {
  const PlatformPhoneContactPickerAdapter();

  static const _channel = MethodChannel('com.myexpensebook.app/contacts');

  @override
  Future<PickedPhoneContact?> pickContact() async {
    if (kIsWeb || !(Platform.isIOS || Platform.isAndroid)) {
      return null;
    }
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'pickPhoneContact',
      );
      if (raw == null) return null;
      final name = raw['name']?.toString().trim() ?? '';
      if (name.isEmpty) return null;
      final phone = raw['phone']?.toString().trim();
      final email = raw['email']?.toString().trim();
      return PickedPhoneContact(
        name: name,
        phone: (phone == null || phone.isEmpty) ? null : phone,
        email: (email == null || email.isEmpty) ? null : email,
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}

/// Service for picking a single contact from the user's phone address book.
class PhoneContactPickerService {
  const PhoneContactPickerService({PhoneContactPickerAdapter? adapter})
    : _adapter = adapter ?? const PlatformPhoneContactPickerAdapter();

  final PhoneContactPickerAdapter _adapter;

  Future<PickedPhoneContact?> pickContact() => _adapter.pickContact();
}
