import 'dart:convert';
import 'package:http/http.dart' as http;
import '../utils/constants.dart';

/// WhatsAppService — Sends alert messages via the Meta WhatsApp Cloud API.
///
/// Uses the Graph API v17.0 endpoint to send a text message to the
/// configured recipient when a fall is detected.
///
/// Prerequisites:
///   - A Meta Business Account with WhatsApp Cloud API access.
///   - A valid access token, phone number ID, and recipient number
///     configured in [constants.dart].
///
/// See: https://developers.facebook.com/docs/whatsapp/cloud-api/get-started
class WhatsAppService {
  /// Sends a fall alert WhatsApp message.
  ///
  /// [timestamp] — The time the fall was detected, included in the message.
  ///
  /// Returns `true` if the API responded with 2xx, `false` otherwise.
  /// Errors are caught and printed (not thrown).
  Future<bool> sendFallAlert(DateTime timestamp) async {
    final url = Uri.parse(
      'https://graph.facebook.com/v17.0/$kWhatsAppPhoneNumberId/messages',
    );

    final body = jsonEncode({
      'messaging_product': 'whatsapp',
      'to': kWhatsAppRecipientNumber,
      'type': 'text',
      'text': {
        'body':
            '⚠️ Fall detected for patient ($kDefaultPatientId) '
            'at ${timestamp.toIso8601String()}. '
            'Please check immediately.',
      },
    });

    try {
      final response = await http.post(
        url,
        headers: {
          'Authorization': 'Bearer $kWhatsAppAccessToken',
          'Content-Type': 'application/json',
        },
        body: body,
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        print('[WhatsAppService] Alert sent successfully.');
        return true;
      } else {
        print(
          '[WhatsAppService] Failed to send alert. '
          'Status: ${response.statusCode}, Body: ${response.body}',
        );
        return false;
      }
    } catch (e) {
      print('[WhatsAppService] Error sending alert: $e');
      return false;
    }
  }
}
