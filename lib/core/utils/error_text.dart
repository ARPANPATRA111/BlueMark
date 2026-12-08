import '../../l10n/app_localizations.dart';
import '../../services/ble_service.dart';
import '../../services/firebase_service.dart';

/// Maps internal failure codes to plain-language, localized messages.
/// Raw exception text is never shown to users.
String errorText(AppLocalizations l10n, Object error) {
  if (error is AppFailure) {
    switch (error.code) {
      case 'wrong-credentials':
        return l10n.errWrongCredentials;
      case 'network':
        return l10n.errNetwork;
      case 'too-many':
        return l10n.errTooMany;
      case 'email-in-use':
        return l10n.errEmailInUse;
      case 'institution-not-found':
        return l10n.errInstitutionNotFound;
      case 'institution-taken':
        return l10n.errInstitutionTaken;
      case 'roll-taken':
        return l10n.errRollTaken;
      case 'auth-disabled':
        return l10n.errAuthDisabled;
      case 'weak-password':
        return l10n.errPasswordShort;
    }
    return l10n.errGeneric;
  }
  if (error is BleException) {
    switch (error.code) {
      case 'bluetooth_off':
        return l10n.needsBluetooth;
      case 'permission':
        return l10n.needsPermission;
      case 'unsupported':
        return l10n.unsupportedDevice;
    }
    return l10n.errGeneric;
  }
  return l10n.errGeneric;
}
